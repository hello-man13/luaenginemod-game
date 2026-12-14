-- The revolver and shotgun models held in first person (weapon/gadgets.lua
-- draws them, moves their parts and fires).
--
--   revolver  assets/model/colt_peacemaker.glb - "Colt Peacemaker" by Wilbruh
--             (sketchfab.com/mirz1911), CC-BY-4.0. Parts: the cylinder (turns
--             after each shot), the hammer (goes back) and the rest.
--   shotgun   assets/model/shotgun.obj - your own Roblox Studio design. Parts:
--             Pump1 (slides back and forward), Part22 (the shell in the port:
--             a real shell is drawn there) and the rest; wood and metal
--             colours by material (the .mtl file is not needed).
--
-- Both are put in the gadget model space (x right, y up, z forward, metres),
-- lined up with the shapes the gadgets used before, so the hands and the
-- muzzle flash stay where they were. A model file that is missing: nil, and
-- the gadget keeps its shape model.

local H = {}

-- Fewer triangles: corners closer together than `cell` (metres) become one,
-- and triangles that shrink to nothing go. Each triangle keeps its own
-- picture coordinates, so textures still fit.
local function simplify(tris, cell)
  local clusters, out, counted = {}, {}, {}
  local function pick(v)
    local key = math.floor(v[1] / cell) .. "," .. math.floor(v[2] / cell) .. "," .. math.floor(v[3] / cell)
    local c = clusters[key]
    if not c then
      c = { 0, 0, 0, n = 0 }
      clusters[key] = c
    end
    if not counted[v] then
      counted[v] = true
      c[1], c[2], c[3], c.n = c[1] + v[1], c[2] + v[2], c[3] + v[3], c.n + 1
    end
    return c
  end
  for _, t in ipairs(tris) do
    local a, b, c = pick(t[1]), pick(t[2]), pick(t[3])
    if a ~= b and b ~= c and a ~= c then
      out[#out + 1] = { a, b, c, t[4], t[5], t[6], t[7], t[8], t[9] }
    end
  end
  -- each cluster: one corner in the middle of the ones it took
  for _, c in pairs(clusters) do
    c[1], c[2], c[3] = c[1] / c.n, c[2] / c.n, c[3] / c.n
    c.n = nil
  end
  return out
end

-- every corner once through f (corners are shared between triangles)
local function moveCorners(tris, f)
  local done = {}
  for _, t in ipairs(tris) do
    for k = 1, 3 do
      local v = t[k]
      if not done[v] then
        done[v] = true
        local x, y, z = f(v[1], v[2], v[3])
        v[1], v[2], v[3] = x, y, z
      end
    end
  end
end

-- ---------------------------------------------------------------- revolver
-- loadGLB(path, label, applyNodeTransforms): main.lua's GLB loader
function H.revolver(loadGLB, path)
  local mesh, _, textures = loadGLB(path, "revolver", true)
  if not mesh or #mesh == 0 then return nil end
  -- glTF meshes: 0 cylinder, 3 hammer; 7 rod1 and 8-10 the screws are tiny
  -- (hardly seen, many triangles) and are left out
  local leaveOut = { [7] = true, [8] = true, [9] = true, [10] = true }
  local parts = { body = {}, cylinder = {}, hammer = {} }
  for _, t in ipairs(mesh) do
    local m = t[8]
    if not leaveOut[m] then
      local list = m == 0 and parts.cylinder or m == 3 and parts.hammer or parts.body
      list[#list + 1] = t
    end
  end
  -- the muzzle points to -z in the file: flip z (the game is left handed).
  -- The barrel's line (y 0.1145) goes to y 0.012, the cylinder's middle
  -- (z 0.057) to z 0.035 - where the shape revolver had them.
  local function place(x, y, z) return x + 0.002, y - 0.1145 + 0.012, -z + 0.092 end
  local total = 0
  for name, list in pairs(parts) do
    list = simplify(list, 0.0022)
    moveCorners(list, place)
    parts[name] = list
    total = total + #list
  end
  return {
    textures = textures,
    parts = parts,
    cylinderAxis = { 0, 0.0975 - 0.1145 + 0.012 }, -- (x, y) of the cylinder's middle line
    hammerPivot = { 0.085 - 0.1145 + 0.012, -0.095 + 0.092 }, -- (y, z) it tips back round
    cull = -1,
  }
end

-- ---------------------------------------------------------------- shotgun
local WOOD, METAL, BARREL = { 0.55, 0.32, 0.19, 1 }, { 0.24, 0.25, 0.27, 1 }, { 0.19, 0.2, 0.22, 1 }
local COLORS = { Part4Mtl = WOOD, Barrel1Mtl = BARREL }

function H.shotgun(path)
  local file = io.open(path, "r")
  if not file then return nil end
  local V, groups, cur = {}, {}, nil
  for line in file:lines() do
    local kind, rest = line:match("^(%S+)%s+(.*)$")
    if kind == "v" then
      local x, y, z = rest:match("(%S+)%s+(%S+)%s+(%S+)")
      V[#V + 1] = { tonumber(x), tonumber(y), tonumber(z) }
    elseif kind == "g" then
      cur = { name = rest:match("^(%S+)"), faces = {} }
      groups[#groups + 1] = cur
    elseif kind == "usemtl" and cur then
      cur.material = rest:match("^(%S+)")
    elseif kind == "f" and cur then
      local face = {}
      for token in rest:gmatch("%S+") do face[#face + 1] = tonumber(token:match("^(%d+)")) end
      cur.faces[#cur.faces + 1] = face
    end
  end
  file:close()
  if #V == 0 then return nil end
  -- Roblox studs to metres (5 studs long -> about 0.95 m), z flipped so the
  -- muzzle points forward (z 0.70), the barrel's line at y 0.014, the
  -- stock's end at z -0.25
  local S = 0.19
  local function place(v) return { (v[1] - 14.005) * S, (v[2] - 3.72) * S + 0.014, (16.93 - v[3]) * S - 0.25 } end
  local corners = {}
  local function corner(i)
    local c = corners[i]
    if not c then c = place(V[i]) corners[i] = c end
    return c
  end
  local parts = { body = {}, pump = {} }
  local NOUV = { 0, 0 }
  local tubeTris = {}
  -- Part22: the small round piece in the hole on the left, at the top near
  -- the back (the ejection port). It is where the shell in the chamber shows:
  -- weapon/gadgets.lua draws a real shell there instead, so only its place
  -- and size are kept.
  local spot
  for _, g in ipairs(groups) do
    if g.name == "Part22" then
      local lo, hi = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
      for _, f in ipairs(g.faces) do
        for _, i in ipairs(f) do
          local c = corner(i)
          for k = 1, 3 do lo[k], hi[k] = math.min(lo[k], c[k]), math.max(hi[k], c[k]) end
        end
      end
      spot = { x = (lo[1] + hi[1]) * 0.5, y = (lo[2] + hi[2]) * 0.5, z = (lo[3] + hi[3]) * 0.5,
        length = hi[3] - lo[3], radius = (hi[1] - lo[1] + hi[2] - lo[2]) * 0.25 }
    end
  end
  for _, g in ipairs(groups) do
    local list = g.name == "Pump1" and parts.pump or g.name == "Part22" and {} or parts.body
    local color = COLORS[g.material or ""] or METAL
    for _, f in ipairs(g.faces) do
      for k = 2, #f - 1 do
        local t = { corner(f[1]), corner(f[k]), corner(f[k + 1]), 1, NOUV, NOUV, NOUV, 0, color }
        list[#list + 1] = t
        if g.name == "Part28" then tubeTris[#tubeTris + 1] = t end
      end
    end
  end
  -- Surfaces that lie exactly on each other fight in the depth buffer
  -- (stripes): the pump's top touches the barrel's bottom (both at 3.555
  -- studs) and the tube inside the pump (Part28) is almost as big as the
  -- pump. So the pump goes down a hair and the hidden tube gets a bit thinner.
  local function cornersOf(list)
    local seen = {}
    for _, t in ipairs(list) do for k = 1, 3 do seen[t[k]] = true end end
    return seen
  end
  for v in pairs(cornersOf(parts.pump)) do v[2] = v[2] - 0.02 * S end
  local tube = cornersOf(tubeTris)
  local sx, sy, n = 0, 0, 0
  for v in pairs(tube) do sx, sy, n = sx + v[1], sy + v[2], n + 1 end
  if n > 0 then
    local cx, cy = sx / n, sy / n
    for v in pairs(tube) do v[1], v[2] = cx + (v[1] - cx) * 0.85, cy + (v[2] - cy) * 0.85 end
  end
  print("Shotgun model ready: " .. (#parts.body + #parts.pump) .. " triangles")
  return { parts = parts, cull = -1, muzzle = 0.70, pump = (16.93 - 13.29) * S - 0.25,
    grip = (16.93 - 16.0) * S - 0.25, shellSpot = spot }
end

return H
