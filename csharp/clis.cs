// clis: a C# program that runs Lua, and Lua that calls back into C#.
// Build and run:  ./build.sh   (or ./build.sh script.lua to run your own file)

using System;
using System.Collections.Generic;

class Program
{
    static int Main(string[] argv)
    {
        using (var lua = new Lua())
        {
            // ---- C# functions that Lua can call --------------------------------
            lua.Register("csharp.add", args => (double)args[0] + (double)args[1]);
            lua.Register("csharp.hello", args => "hello " + args[0] + ", from C#");
            lua.Register("csharp.time", args => DateTime.Now.ToString("HH:mm:ss"));
            lua.Register("csharp.vector", args =>
            {
                // returns several values to Lua
                double x = (double)args[0], y = (double)args[1], z = (double)args[2];
                double len = Math.Sqrt(x * x + y * y + z * z);
                return new object[] { x / len, y / len, z / len, len };
            });
            lua.Register("csharp.fail", args => { throw new InvalidOperationException("C# said no"); });

            // ---- C# values Lua can read ------------------------------------------
            lua.Set("csharpVersion", Environment.Version.ToString());
            lua.Set("player", new Dictionary<string, object> { { "name", "tester" }, { "health", 100 } });

            if (argv.Length > 0)
            {
                // run the Lua file you gave
                try { lua.DoFile(argv[0]); }
                catch (LuaException e) { Console.WriteLine("Lua error: " + e.Message); return 1; }
                return 0;
            }

            // ---- the demo ----------------------------------------------------------
            lua.DoFile("demo.lua");

            // C# reads what Lua made, and calls a Lua function
            Console.WriteLine("[C#] Lua's score = " + lua.GetNumber("score"));
            Console.WriteLine("[C#] player.health after Lua = " + lua.GetNumber("player.health"));
            object[] r = lua.Call("lerp", 10, 20, 0.25);
            Console.WriteLine("[C#] Lua lerp(10, 20, 0.25) = " + r[0]);

            // a Lua error comes back to C# as an exception
            try { lua.DoString("local t = nil; return t.x"); }
            catch (LuaException e) { Console.WriteLine("[C#] caught Lua error: " + e.Message); }
        }
        return 0;
    }
}
