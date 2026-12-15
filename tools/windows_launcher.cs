// Lua3DEngine.exe: the Windows launcher in the portable ZIP.
//
// Built on the Mac by make_windows_package.sh with Mono's C# compiler (csc),
// so no MSYS2 or Windows compiler is needed. It runs on the .NET Framework 4
// that every Windows 10/11 PC already has.
//
// It starts runtime\bin\luajit.exe main.lua from its own folder, with no
// console window, and writes the game's messages to game_log.txt so an error
// can be read afterwards.
using System;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Windows.Forms;

static class Launcher
{
    const string Title = "Lua 3D Engine";

    [STAThread]
    static int Main(string[] args)
    {
        string directory = AppDomain.CurrentDomain.BaseDirectory.TrimEnd('\\', '/');
        string runtime = Path.Combine(directory, "runtime", "bin");
        string interpreter = Path.Combine(runtime, "luajit.exe");
        string game = Path.Combine(directory, "main.lua");

        if (!File.Exists(interpreter) || !File.Exists(game))
        {
            MessageBox.Show(
                "The game files were not found next to Lua3DEngine.exe.\n\n" +
                "Extract the WHOLE ZIP first (right-click > Extract All), then " +
                "double-click Lua3DEngine.exe inside the extracted folder.",
                Title, MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }

        var start = new ProcessStartInfo(interpreter, "main.lua")
        {
            WorkingDirectory = directory,
            UseShellExecute = false,
            CreateNoWindow = true,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
        };
        // SDL2.dll and friends live in runtime\bin.
        start.EnvironmentVariables["PATH"] = runtime + ";" + Environment.GetEnvironmentVariable("PATH");
        // A normal start (not the two-window test modes).
        foreach (string name in new[] { "LUA_GAME_ROLE", "LUA_GAME_HOST", "LUA_GAME_PORT", "LUA_GAME_INSTANCE", "LUA_INIT" })
            start.EnvironmentVariables.Remove(name);
        // Extra arguments (if any) go to the game.
        if (args.Length > 0)
        {
            var extra = new StringBuilder("main.lua");
            foreach (string a in args) extra.Append(" \"").Append(a.Replace("\"", "\\\"")).Append('"');
            start.Arguments = extra.ToString();
        }

        string logPath = Path.Combine(directory, "game_log.txt");
        StreamWriter log = null;
        try { log = new StreamWriter(logPath, false, new UTF8Encoding(false)) { AutoFlush = true }; }
        catch (Exception) { /* read-only folder: play without a log */ }
        var lastErrors = new StringBuilder();
        object gate = new object();

        DataReceivedEventHandler write = (sender, e) =>
        {
            if (e.Data == null) return;
            lock (gate)
            {
                if (log != null) log.WriteLine(e.Data);
            }
        };
        DataReceivedEventHandler writeError = (sender, e) =>
        {
            if (e.Data == null) return;
            lock (gate)
            {
                if (log != null) log.WriteLine(e.Data);
                lastErrors.AppendLine(e.Data);
                if (lastErrors.Length > 1500) lastErrors.Remove(0, lastErrors.Length - 1500);
            }
        };

        int exitCode;
        try
        {
            using (Process process = new Process { StartInfo = start })
            {
                process.OutputDataReceived += write;
                process.ErrorDataReceived += writeError;
                process.Start();
                process.BeginOutputReadLine();
                process.BeginErrorReadLine();
                process.WaitForExit();
                exitCode = process.ExitCode;
            }
        }
        catch (Exception error)
        {
            MessageBox.Show("Could not start the game:\n" + error.Message +
                "\n\nExtract the whole ZIP and try again.",
                Title, MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
        finally
        {
            lock (gate) { if (log != null) log.Dispose(); log = null; }
        }

        if (exitCode != 0)
        {
            string detail;
            lock (gate) detail = lastErrors.ToString().Trim();
            MessageBox.Show("The game stopped with an error (code " + exitCode + ").\n\n" +
                (detail.Length > 0 ? detail + "\n\n" : "") +
                "The full message is in game_log.txt in the game folder.",
                Title, MessageBoxButtons.OK, MessageBoxIcon.Error);
        }
        return exitCode;
    }
}
