-- Lua side of the demo: calls C# functions, changes C# values, and makes
-- things for C# to read.

print("[Lua] running " .. _VERSION .. (jit and (" / " .. jit.version) or ""))
print("[Lua] C# runtime: " .. csharpVersion)

print("[Lua] csharp.add(2, 3) = " .. csharp.add(2, 3))
print("[Lua] " .. csharp.hello("Lua"))
print("[Lua] time from C#: " .. csharp.time())

local nx, ny, nz, len = csharp.vector(3, 0, 4)
print(string.format("[Lua] csharp.vector(3,0,4) -> %.1f %.1f %.1f, length %.1f", nx, ny, nz, len))

-- an error thrown in C# becomes a normal Lua error
local ok, err = pcall(csharp.fail)
print("[Lua] pcall(csharp.fail) -> " .. tostring(ok) .. ", " .. tostring(err))

-- values C# gave us
print("[Lua] player from C#: " .. player.name .. ", health " .. player.health)
player.health = player.health - 25

-- values and functions for C#
score = 0
for i = 1, 10 do score = score + i end

function lerp(a, b, t)
  return a + (b - a) * t
end
