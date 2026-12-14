// C# <-> Lua bridge: runs Lua (LuaJIT) inside a C# program.
//
//   var lua = new Lua();
//   lua.DoString("x = 1 + 2");                 // run Lua code
//   double x = lua.GetNumber("x");             // read a Lua value
//   lua.Register("add", args => (double)args[0] + (double)args[1]);  // C# function Lua can call
//   object[] r = lua.Call("someLuaFunction", 1, "two");  // call a Lua function from C#
//
// It talks straight to the LuaJIT library (libluajit-5.1.dylib), the same
// Lua the game uses. No extra packages and no .NET SDK needed: build it
// with Mono's csc (see build.sh).

using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;

public class LuaException : Exception
{
    public LuaException(string message) : base(message) { }
}

public class Lua : IDisposable
{
    // ------------------------------------------------------------------ LuaJIT API
    const string LIB = "luajit"; // mapped to the real file in clis.exe.config

    const int LUA_GLOBALSINDEX = -10002;
    const int LUA_MULTRET = -1;
    const int LUA_TNIL = 0, LUA_TBOOLEAN = 1, LUA_TNUMBER = 3, LUA_TSTRING = 4,
              LUA_TTABLE = 5, LUA_TFUNCTION = 6;

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    delegate int LuaCFunction(IntPtr L);

    [DllImport(LIB, CallingConvention = CallingConvention.Cdecl)] static extern IntPtr luaL_newstate();
    [DllImport(LIB, CallingConvention = CallingConvention.Cdecl)] static extern void luaL_openlibs(IntPtr L);
    [DllImport(LIB, CallingConvention = CallingConvention.Cdecl)] static extern void lua_close(IntPtr L);
    [DllImport(LIB, CallingConvention = CallingConvention.Cdecl)] static extern int luaL_loadbuffer(IntPtr L, byte[] buff, UIntPtr size, string name);
    [DllImport(LIB, CallingConvention = CallingConvention.Cdecl)] static extern int luaL_loadfile(IntPtr L, string filename);
    [DllImport(LIB, CallingConvention = CallingConvention.Cdecl)] static extern int lua_pcall(IntPtr L, int nargs, int nresults, int errfunc);
    [DllImport(LIB, CallingConvention = CallingConvention.Cdecl)] static extern int lua_gettop(IntPtr L);
    [DllImport(LIB, CallingConvention = CallingConvention.Cdecl)] static extern void lua_settop(IntPtr L, int idx);
    [DllImport(LIB, CallingConvention = CallingConvention.Cdecl)] static extern int lua_type(IntPtr L, int idx);
    [DllImport(LIB, CallingConvention = CallingConvention.Cdecl)] static extern double lua_tonumber(IntPtr L, int idx);
    [DllImport(LIB, CallingConvention = CallingConvention.Cdecl)] static extern int lua_toboolean(IntPtr L, int idx);
    [DllImport(LIB, CallingConvention = CallingConvention.Cdecl)] static extern IntPtr lua_tolstring(IntPtr L, int idx, out UIntPtr len);
    [DllImport(LIB, CallingConvention = CallingConvention.Cdecl)] static extern void lua_pushnil(IntPtr L);
    [DllImport(LIB, CallingConvention = CallingConvention.Cdecl)] static extern void lua_pushnumber(IntPtr L, double n);
    [DllImport(LIB, CallingConvention = CallingConvention.Cdecl)] static extern void lua_pushboolean(IntPtr L, int b);
    [DllImport(LIB, CallingConvention = CallingConvention.Cdecl)] static extern void lua_pushlstring(IntPtr L, byte[] s, UIntPtr len);
    [DllImport(LIB, CallingConvention = CallingConvention.Cdecl)] static extern void lua_pushcclosure(IntPtr L, LuaCFunction fn, int n);
    [DllImport(LIB, CallingConvention = CallingConvention.Cdecl)] static extern void lua_getfield(IntPtr L, int idx, string k);
    [DllImport(LIB, CallingConvention = CallingConvention.Cdecl)] static extern void lua_setfield(IntPtr L, int idx, string k);
    [DllImport(LIB, CallingConvention = CallingConvention.Cdecl)] static extern void lua_createtable(IntPtr L, int narr, int nrec);
    [DllImport(LIB, CallingConvention = CallingConvention.Cdecl)] static extern void lua_rawseti(IntPtr L, int idx, int n);
    [DllImport(LIB, CallingConvention = CallingConvention.Cdecl)] static extern void lua_rawgeti(IntPtr L, int idx, int n);
    [DllImport(LIB, CallingConvention = CallingConvention.Cdecl)] static extern UIntPtr lua_objlen(IntPtr L, int idx);
    [DllImport(LIB, CallingConvention = CallingConvention.Cdecl)] static extern int lua_next(IntPtr L, int idx);
    [DllImport(LIB, CallingConvention = CallingConvention.Cdecl)] static extern void lua_pushvalue(IntPtr L, int idx);
    [DllImport(LIB, CallingConvention = CallingConvention.Cdecl)] static extern void lua_remove(IntPtr L, int idx);

    // ------------------------------------------------------------------ state

    IntPtr L;
    // C# functions handed to Lua must stay alive (or the garbage collector
    // frees them while Lua still holds them)
    readonly List<LuaCFunction> keepAlive = new List<LuaCFunction>();

    public Lua()
    {
        L = luaL_newstate();
        if (L == IntPtr.Zero) throw new LuaException("could not start Lua");
        luaL_openlibs(L);
        // Lua's print goes through C#'s Console (so the lines stay in order)
        Register("__csharp_print", args => { Console.WriteLine((string)args[0]); return null; });
        DoString("print = function(...) local t = {} for i = 1, select('#', ...) do t[i] = tostring((select(i, ...))) end " +
                 "__csharp_print(table.concat(t, '\\t')) end", "print");
    }

    public void Dispose()
    {
        if (L != IntPtr.Zero) { lua_close(L); L = IntPtr.Zero; }
    }

    // ------------------------------------------------------------------ running code

    /// Runs Lua code. Returns what the code returns (if anything).
    public object[] DoString(string code, string chunkName = "csharp")
    {
        byte[] bytes = Encoding.UTF8.GetBytes(code);
        int top = lua_gettop(L);
        if (luaL_loadbuffer(L, bytes, (UIntPtr)bytes.Length, chunkName) != 0) throw PopError();
        return CallLoaded(top, 0);
    }

    /// Runs a .lua file.
    public object[] DoFile(string path)
    {
        int top = lua_gettop(L);
        if (luaL_loadfile(L, path) != 0) throw PopError();
        return CallLoaded(top, 0);
    }

    /// Calls a global Lua function by name with C# values.
    public object[] Call(string function, params object[] args)
    {
        int top = lua_gettop(L);
        GetPath(function);
        if (lua_type(L, -1) != LUA_TFUNCTION)
        {
            lua_settop(L, top);
            throw new LuaException("Lua has no function called " + function);
        }
        foreach (object a in args) Push(a);
        return CallLoaded(top, args.Length);
    }

    object[] CallLoaded(int top, int nargs)
    {
        if (lua_pcall(L, nargs, LUA_MULTRET, 0) != 0) throw PopError();
        int count = lua_gettop(L) - top;
        var results = new object[count];
        for (int i = 0; i < count; i++) results[i] = ToObject(top + 1 + i);
        lua_settop(L, top);
        return results;
    }

    LuaException PopError()
    {
        string message = ToStringAt(-1) ?? "Lua error";
        lua_settop(L, -2);
        return new LuaException(message);
    }

    // ------------------------------------------------------------------ values

    /// Sets a global (or a field like "game.speed") to a C# value.
    public void Set(string name, object value)
    {
        int dot = name.LastIndexOf('.');
        if (dot < 0)
        {
            Push(value);
            lua_setfield(L, LUA_GLOBALSINDEX, name);
            return;
        }
        int top = lua_gettop(L);
        GetPath(name.Substring(0, dot));
        if (lua_type(L, -1) != LUA_TTABLE) { lua_settop(L, top); throw new LuaException(name.Substring(0, dot) + " is not a table"); }
        Push(value);
        lua_setfield(L, -2, name.Substring(dot + 1));
        lua_settop(L, top);
    }

    /// Reads a global (or "game.speed") as a C# value.
    public object Get(string name)
    {
        int top = lua_gettop(L);
        GetPath(name);
        object value = ToObject(-1);
        lua_settop(L, top);
        return value;
    }

    public double GetNumber(string name) { return Convert.ToDouble(Get(name) ?? 0.0); }
    public string GetString(string name) { object v = Get(name); return v == null ? null : v.ToString(); }

    // pushes the value at a dotted path ("a.b.c") onto the Lua stack
    void GetPath(string path)
    {
        string[] parts = path.Split('.');
        lua_getfield(L, LUA_GLOBALSINDEX, parts[0]);
        for (int i = 1; i < parts.Length; i++)
        {
            if (lua_type(L, -1) != LUA_TTABLE) { lua_settop(L, -2); lua_pushnil(L); return; }
            lua_getfield(L, -1, parts[i]);
            lua_remove(L, -2); // drop the parent table, keep the field
        }
    }

    void Push(object v)
    {
        if (v == null) lua_pushnil(L);
        else if (v is bool) lua_pushboolean(L, (bool)v ? 1 : 0);
        else if (v is string)
        {
            byte[] b = Encoding.UTF8.GetBytes((string)v);
            lua_pushlstring(L, b, (UIntPtr)b.Length);
        }
        else if (v is IConvertible && !(v is char)) lua_pushnumber(L, Convert.ToDouble(v));
        else if (v is System.Collections.IDictionary)
        {
            var d = (System.Collections.IDictionary)v;
            lua_createtable(L, 0, d.Count);
            foreach (System.Collections.DictionaryEntry e in d)
            {
                Push(e.Value);
                lua_setfield(L, -2, e.Key.ToString());
            }
        }
        else if (v is System.Collections.IEnumerable)
        {
            lua_createtable(L, 0, 0);
            int i = 1;
            foreach (object item in (System.Collections.IEnumerable)v)
            {
                Push(item);
                lua_rawseti(L, -2, i++);
            }
        }
        else
        {
            byte[] b = Encoding.UTF8.GetBytes(v.ToString());
            lua_pushlstring(L, b, (UIntPtr)b.Length);
        }
    }

    string ToStringAt(int idx)
    {
        UIntPtr len;
        IntPtr p = lua_tolstring(L, idx, out len);
        if (p == IntPtr.Zero) return null;
        byte[] b = new byte[(int)len];
        Marshal.Copy(p, b, 0, b.Length);
        return Encoding.UTF8.GetString(b);
    }

    // Lua value -> C#: nil = null, number = double, string, boolean = bool,
    // table = Dictionary<object, object> (keys 1,2,3... become doubles)
    object ToObject(int idx, int depth = 0)
    {
        switch (lua_type(L, idx))
        {
            case LUA_TNIL: return null;
            case LUA_TBOOLEAN: return lua_toboolean(L, idx) != 0;
            case LUA_TNUMBER: return lua_tonumber(L, idx);
            case LUA_TSTRING: return ToStringAt(idx);
            case LUA_TTABLE:
                if (depth > 8) return "(table)";
                var d = new Dictionary<object, object>();
                lua_pushvalue(L, idx);
                lua_pushnil(L);
                while (lua_next(L, -2) != 0)
                {
                    object key = ToObject(-2, depth + 1);
                    if (key != null) d[key] = ToObject(-1, depth + 1);
                    lua_settop(L, -2); // pop the value, keep the key
                }
                lua_settop(L, -2); // pop the table copy
                return d;
            case LUA_TFUNCTION: return "(function)";
            default: return "(" + lua_type(L, idx) + ")";
        }
    }

    // ------------------------------------------------------------------ C# functions for Lua

    /// Makes a C# function callable from Lua as name(...) (or "math2.add").
    /// The arguments arrive as object[] (numbers are double); return a value,
    /// an object[] for several values, or null for none. If the C# function
    /// throws, Lua gets a normal Lua error with the message.
    public void Register(string name, Func<object[], object> fn)
    {
        LuaCFunction raw = state =>
        {
            // (state == L: one Lua state per bridge)
            int n = lua_gettop(L);
            var args = new object[n];
            for (int i = 0; i < n; i++) args[i] = ToObject(i + 1);
            object result;
            try { result = fn(args); }
            catch (Exception e)
            {
                // errors are raised on the Lua side (see the wrapper below):
                // throwing through C would not be safe
                lua_pushboolean(L, 0);
                Push(e.Message);
                return 2;
            }
            lua_pushboolean(L, 1);
            if (result == null) return 1;
            if (result is object[])
            {
                var many = (object[])result;
                foreach (object r in many) Push(r);
                return 1 + many.Length;
            }
            Push(result);
            return 2;
        };
        keepAlive.Add(raw);
        string rawName = "__csharp_" + name.Replace('.', '_');
        lua_pushcclosure(L, raw, 0);
        lua_setfield(L, LUA_GLOBALSINDEX, rawName);
        // Lua wrapper: turns a C# failure into a Lua error()
        DoString(
            "local raw = " + rawName + "\n" +
            "local function wrap(ok, ...) if not ok then error((...), 3) end return ... end\n" +
            EnsureTables(name) +
            name + " = function(...) return wrap(raw(...)) end",
            "register " + name);
    }

    // "a.b.c" -> Lua code that makes sure tables a and a.b exist
    static string EnsureTables(string name)
    {
        string[] parts = name.Split('.');
        var sb = new StringBuilder();
        string path = "";
        for (int i = 0; i < parts.Length - 1; i++)
        {
            path = path.Length == 0 ? parts[i] : path + "." + parts[i];
            sb.Append(path).Append(" = ").Append(path).Append(" or {}\n");
        }
        return sb.ToString();
    }
}
