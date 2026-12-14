// Runs the Lua 3D game (main.lua) from C#, with the C# depth buffer
// ("auto layering") switched on.
//   ./run_game.sh              play the game
//   ./run_game.sh other.lua    run another Lua file the same way
using System;
using System.IO;

class GameHost
{
    static int Main(string[] argv)
    {
        string gameDir = Path.GetFullPath(Path.Combine(AppDomain.CurrentDomain.BaseDirectory, ".."));
        string script = Path.Combine(gameDir, "main.lua");
        if (argv.Length > 0) script = Path.GetFullPath(argv[0]);
        Environment.CurrentDirectory = Path.GetDirectoryName(script);

        using (var lua = new Lua())
        {
            Expose(lua);
            lua.Set("csharpVersion", Environment.Version.ToString());
            Console.WriteLine("[C#] depth buffer on, " + Environment.ProcessorCount + " cores, running " + script);
            try { lua.DoFile(script); }
            catch (LuaException e) { Console.Error.WriteLine("Lua error: " + e.Message); return 1; }
        }
        return 0;
    }

    // CSHARP_RASTER = { triFloats=, begin=, draw=, finish=, texture=, stats=, wait= }
    static void Expose(Lua lua)
    {
        long[] p = DepthRaster.Pointers();
        lua.DoString("CSHARP_RASTER = {}");
        lua.Set("CSHARP_RASTER.triFloats", DepthRaster.TRI_FLOATS);
        string[] names = { "begin", "draw", "finish", "texture", "stats", "wait" };
        for (int i = 0; i < names.Length; i++) lua.Set("CSHARP_RASTER." + names[i], (double)p[i]);
    }
}
