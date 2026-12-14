-- Maps you can pick in the pause menu (MAPS):
--   SNOW FIELD     the first map (snow, the hall, the cube wall, the ramp)
--   NIGHT CITY     streets of lit towers at night: windows, neon signs,
--                  street lights, traffic lights, a plaza with trees
--   VOLCANO ISLAND a smoking volcano that throws lava bombs, rivers and
--                  lakes of lava (they burn you, props and cubes), boulders
--   FROZEN LAKE    slippery ice, open water and a fishing hut
--   GUN TRAINING   a grass field with targets to shoot (weapon/training.lua)
--
-- Buildings and boulders are real blocks (main.lua's cubes): you, the car,
-- the plane, bullets, props and physics cubes all bump into them. The
-- buildings' blocks are hidden and drawn here with windows and details.

local M = {}
local env
local clock = 0
local rnd = math.random

-- ---------------------------------------------------------------- the maps
M.list = {
  {
    id = "snow", label = "SNOW FIELD", info = "SNOW, THE HALL, THE CUBE WALL AND THE RAMP",
    swatch = { 214, 221, 232 }, snow = true, hill = true,
    skyTop = { 90, 106, 138 }, skyBottom = { 152, 166, 186 }, horizon = { 206, 213, 225 },
    near = { { 222, 228, 238 }, { 208, 216, 228 } }, far = { { 220, 226, 236 }, { 210, 217, 229 } },
    base = { 214, 221, 232 }, sun = { 255, 224, 153 }, sunSize = 4,
  },
  {
    id = "city", label = "NIGHT CITY", info = "LIT TOWERS, NEON, STREET LIGHTS, TRAFFIC LIGHTS",
    swatch = { 40, 50, 90 }, night = true,
    skyTop = { 6, 8, 22 }, skyBottom = { 34, 30, 62 }, horizon = { 30, 32, 40 },
    near = { { 46, 48, 54 }, { 42, 44, 50 } }, far = { { 40, 42, 48 }, { 36, 38, 44 } },
    base = { 44, 46, 52 }, sun = { 232, 236, 255 }, sunSize = 3, stars = true,
    tint = { 10, 12, 36, 92 },
  },
  {
    id = "volcano", label = "VOLCANO ISLAND", info = "A SMOKING VOLCANO, LAVA RIVERS AND LAVA BOMBS",
    swatch = { 200, 70, 30 }, lava = true,
    skyTop = { 40, 18, 22 }, skyBottom = { 150, 70, 46 }, horizon = { 58, 46, 44 },
    near = { { 70, 60, 58 }, { 62, 53, 52 } }, far = { { 66, 56, 54 }, { 58, 50, 49 } },
    base = { 66, 57, 55 }, sun = { 255, 120, 60 }, sunSize = 7,
    tint = { 70, 20, 0, 34 },
  },
  {
    id = "lake", label = "FROZEN LAKE", info = "SLIPPERY ICE, OPEN WATER AND A FISHING HUT",
    swatch = { 150, 196, 222 }, snow = true, ice = true,
    skyTop = { 96, 120, 156 }, skyBottom = { 170, 190, 210 }, horizon = { 214, 222, 232 },
    near = { { 230, 234, 242 }, { 218, 224, 234 } }, far = { { 226, 231, 240 }, { 214, 220, 231 } },
    base = { 222, 228, 238 }, sun = { 255, 236, 190 }, sunSize = 4,
  },
  {
    -- (the targets: weapon/training.lua)
    id = "training", label = "GUN TRAINING", info = "AIM AND SHOOT: STILL, MOVING, ALL-AROUND TARGETS",
    swatch = { 120, 150, 96 },
    skyTop = { 70, 120, 190 }, skyBottom = { 160, 196, 230 }, horizon = { 196, 214, 200 },
    near = { { 124, 152, 98 }, { 116, 144, 92 } }, far = { { 120, 148, 96 }, { 112, 140, 90 } },
    base = { 118, 146, 94 }, sun = { 255, 240, 200 }, sunSize = 4,
  },
}
M.current = M.list[1]
function M.byId(id)
  for _, m in ipairs(M.list) do if m.id == id then return m end end
end

-- a small repeatable random (the same city every time)
local function makeRandom(seed)
  local s = seed
  return function(a, b)
    s = (s * 1103515245 + 12345) % 2147483648
    local f = s / 2147483648
    if a then return a + (b - a) * f end
    return f
  end
end

-- places that must stay clear (spawn, car, enemy, fuel pump, plane run)
local CLEAR = {
  { -16, -16, 16, 16 },     -- the start (you, the car, the enemy, the buttons)
  { -38, -45, -12, 70 },    -- the plane's take-off run
  { -20, -24, -8, -12 },    -- the fuel pump
}
local function clearOf(x0, z0, x1, z1)
  for _, c in ipairs(CLEAR) do
    if x1 > c[1] and x0 < c[3] and z1 > c[2] and z0 < c[4] then return false end
  end
  return true
end

-- ---------------------------------------------------------------- city
local BLOCK = 30      -- one city block plus its road
local INNER = 10      -- half the block (inside the roads)
local CITY = 4        -- blocks each way from the middle
local city            -- { buildings, lights, signals, trees }

local STYLES = {
  { wall = { 70, 76, 88 }, glass = false, lit = 0.5 },     -- grey office
  { wall = { 40, 66, 104 }, glass = true, lit = 0.6 },     -- blue glass tower
  { wall = { 104, 62, 48 }, glass = false, lit = 0.4 },    -- brick
  { wall = { 46, 48, 56 }, glass = true, lit = 0.55 },     -- black glass
  { wall = { 120, 116, 104 }, glass = false, lit = 0.45 }, -- sandstone
}
local NEON = { { 255, 60, 200 }, { 60, 230, 255 }, { 150, 255, 80 }, { 255, 170, 40 }, { 190, 90, 255 } }

local function buildCity()
  local R = makeRandom(9137)
  local C = { buildings = {}, lights = {}, signals = {}, trees = {}, blocks = {} }
  local function addBuilding(x, z, s, floors)
    local b = { x = x, z = z, s = s, h = s * floors, style = STYLES[math.floor(R(1, #STYLES + 0.999))],
      seed = math.floor(R(1, 100000)), cubes = floors }
    b.neon = R() < 0.45 and NEON[math.floor(R(1, #NEON + 0.999))] or nil
    b.neonSide = math.floor(R(1, 4.999))
    b.shop = R() < 0.6
    b.tank = R() < 0.4
    b.antenna = b.h > 34
    C.buildings[#C.buildings + 1] = b
  end
  for i = -CITY, CITY do
    for j = -CITY, CITY do
      local cx, cz = i * BLOCK, j * BLOCK
      local x0, z0, x1, z1 = cx - INNER, cz - INNER, cx + INNER, cz + INNER
      local plaza = i == 0 and j == 0
      local free = clearOf(x0, z0, x1, z1)
      C.blocks[#C.blocks + 1] = { x = cx, z = cz, plaza = plaza, park = not plaza and not free }
      if free then
        -- taller in the middle of town
        local d = math.sqrt(i * i + j * j)
        local tall = d < 2.5 and 4 or (d < 4 and 3 or 2)
        local pattern = R()
        if pattern < 0.35 then
          local s = R() < 0.5 and 14 or 16
          addBuilding(cx, cz, s, math.floor(R(1, tall + 0.999)))
        elseif pattern < 0.7 then
          for _, q in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
            if R() < 0.85 then addBuilding(cx + q[1] * 4.5, cz + q[2] * 4.5, 7, math.floor(R(1, tall + 2.999))) end
          end
        else
          addBuilding(cx - 4, cz - 4, 8, math.floor(R(1, tall + 1.999)))
          addBuilding(cx + 4, cz + 4, 8, math.floor(R(1, tall + 1.999)))
          if R() < 0.5 then addBuilding(cx + 4.5, cz - 4.5, 6, math.floor(R(1, 3.999))) end
        end
      end
      -- street lights round the block (on the pavement, facing the road)
      for _, p in ipairs({ { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 } }) do
        local lx, lz = cx + p[1] * (INNER - 0.6), cz + p[2] * (INNER - 0.6)
        if clearOf(lx - 0.5, lz - 0.5, lx + 0.5, lz + 0.5) or plaza then
          C.lights[#C.lights + 1] = { x = lx, z = lz, dx = p[1], dz = p[2] }
        end
      end
      -- trees in the plaza and in parks
      if plaza or not free then
        for _, q in ipairs({ { -8, -8 }, { 8, -8 }, { -8, 8 }, { 8, 8 }, { 0, -8.5 }, { -8.5, 0 } }) do
          local tx, tz = cx + q[1], cz + q[2]
          if not plaza or clearOf(tx - 1, tz - 1, tx + 1, tz + 1) or (math.abs(q[1]) == 8 and math.abs(q[2]) == 8) then
            if clearOf(tx - 1, tz - 1, tx + 1, tz + 1) or plaza then
              C.trees[#C.trees + 1] = { x = tx, z = tz, h = R(3.5, 5.5), seed = R() }
            end
          end
        end
      end
    end
  end
  -- traffic lights at the crossings
  for i = -CITY, CITY - 1 do
    for j = -CITY, CITY - 1 do
      local x, z = (i + 0.5) * BLOCK, (j + 0.5) * BLOCK
      C.signals[#C.signals + 1] = { x = x + 5.6, z = z + 5.6, phase = R(0, 12) }
    end
  end
  return C
end

-- ---------------------------------------------------------------- volcano
local VOLCANO = { x = 0, z = 120, R = 62, H = 38, crater = 11, depth = 8 }
local volcano -- { rivers, lakes, rocks }

-- ---------------------------------------------------------------- the frozen lake
local LAKE = { x = 0, z = 75, rx = 62, rz = 42 }
local WATER = { x = 26, z = 100, r = 15 }  -- the open water (by the far shore)
local DOCK = { x0 = 24.2, x1 = 27.2, z0 = 92, z1 = 124, y = 0.35 }
local HUT = { x = 8, z = 62 }
local lake -- { holes, trees, floes, cracks, patches, rocks, sign }
local WATER_Y = -0.12     -- the water's surface
local BOTTOM = -1.15      -- where you stand in it (chest deep)

local function shoreScale(a, k1, k2)
  return 1 + 0.07 * math.sin(3 * a + k1) + 0.04 * math.sin(7 * a + k2)
end
local function inLake(x, z)
  local dx, dz = (x - LAKE.x) / LAKE.rx, (z - LAKE.z) / LAKE.rz
  local d = math.sqrt(dx * dx + dz * dz)
  return d < shoreScale(math.atan2(dz, dx), 0.4, 1.3), d
end
local function inOpenWater(x, z)
  local dx, dz = x - WATER.x, z - WATER.z
  local d = math.sqrt(dx * dx + dz * dz)
  if d < WATER.r * shoreScale(math.atan2(dz, dx), 2.1, 0.2) then return true end
  if lake then
    for _, h in ipairs(lake.holes) do
      if (x - h[1]) ^ 2 + (z - h[2]) ^ 2 < h[3] * h[3] then return true end
    end
  end
  return false
end
local function onDock(x, z)
  return x > DOCK.x0 and x < DOCK.x1 and z > DOCK.z0 and z < DOCK.z1
end

local function buildLake()
  local R = makeRandom(4417)
  local L = { holes = { { HUT.x - 2.6, HUT.z - 1.5, 1.1 }, { -4, 52, 1.2 }, { 14, 80, 1.3 }, { -6, 92, 1.0 } },
    trees = {}, floes = {}, cracks = {}, patches = {}, rocks = {} }
  -- pines round the shore (not on the start or the plane's run)
  local tries = 0
  while #L.trees < 46 and tries < 2000 do
    tries = tries + 1
    local a = R() * math.pi * 2
    local out = 1.08 + R() * 0.45
    local x = LAKE.x + math.cos(a) * LAKE.rx * out
    local z = LAKE.z + math.sin(a) * LAKE.rz * out
    local ok = clearOf(x - 2, z - 2, x + 2, z + 2) and not inLake(x, z) and not onDock(x, z) and
      not (x > DOCK.x0 - 4 and x < DOCK.x1 + 4 and z > DOCK.z0)
    for _, t in ipairs(L.trees) do if (t.x - x) ^ 2 + (t.z - z) ^ 2 < 16 then ok = false end end
    if ok then L.trees[#L.trees + 1] = { x = x, z = z, h = 5 + R() * 4, seed = R() } end
  end
  -- ice floes drifting in the open water
  for _ = 1, 9 do
    local a, d = R() * math.pi * 2, R() * WATER.r * 0.75
    local pts = {}
    local n = 5 + math.floor(R() * 3)
    local size = 0.8 + R() * 1.6
    for i = 1, n do
      local b = i / n * math.pi * 2
      pts[i] = { math.cos(b) * size * (0.7 + R() * 0.5), math.sin(b) * size * (0.7 + R() * 0.5) }
    end
    L.floes[#L.floes + 1] = { x = WATER.x + math.cos(a) * d, z = WATER.z + math.sin(a) * d, pts = pts, phase = R() * 6 }
  end
  -- cracks (zig-zag lines), clear dark patches and snow drifts on the ice
  for _ = 1, 40 do
    local x = LAKE.x + (R() - 0.5) * LAKE.rx * 1.6
    local z = LAKE.z + (R() - 0.5) * LAKE.rz * 1.6
    if inLake(x, z) and not inOpenWater(x, z) then
      local pts = { { x, z } }
      local a = R() * math.pi * 2
      for _ = 1, 3 + math.floor(R() * 4) do
        a = a + (R() - 0.5) * 1.4
        x, z = x + math.cos(a) * (1 + R() * 2.5), z + math.sin(a) * (1 + R() * 2.5)
        pts[#pts + 1] = { x, z }
      end
      L.cracks[#L.cracks + 1] = pts
    end
  end
  for _ = 1, 26 do
    local x = LAKE.x + (R() - 0.5) * LAKE.rx * 1.7
    local z = LAKE.z + (R() - 0.5) * LAKE.rz * 1.7
    if inLake(x, z) and not inOpenWater(x, z) then
      L.patches[#L.patches + 1] = { x = x, z = z, r = 2 + R() * 6, snow = R() < 0.5, stretch = 0.5 + R() * 0.8,
        turn = R() * 3 }
    end
  end
  -- rocks frozen in by the shore
  for _ = 1, 14 do
    local a = R() * math.pi * 2
    local x = LAKE.x + math.cos(a) * LAKE.rx * (0.97 + R() * 0.12)
    local z = LAKE.z + math.sin(a) * LAKE.rz * (0.97 + R() * 0.12)
    if clearOf(x - 2, z - 2, x + 2, z + 2) and not (x > DOCK.x0 - 4 and x < DOCK.x1 + 4 and z > DOCK.z0) then
      local s = 0.7 + R() * 1.3
      local g = 92 + math.floor(R() * 30)
      L.rocks[#L.rocks + 1] = { x, s * 0.5 - 0.15, z, s, color = { g, g + 4, g + 10 } }
    end
  end
  L.sign = { x = WATER.x - WATER.r - 3, z = WATER.z - 4 }
  return L
end

local function coneHeight(x, z)
  local V = VOLCANO
  local dx, dz = x - V.x, z - V.z
  local r = math.sqrt(dx * dx + dz * dz)
  if r >= V.R then return 0 end
  if r <= V.crater then
    local k = r / V.crater
    return V.H - V.depth * (1 - k * k)
  end
  local k = (r - V.crater) / (V.R - V.crater)
  return V.H * (1 - k) ^ 1.6
end

local function buildVolcano()
  local R = makeRandom(4242)
  local V = VOLCANO
  local Vo = { rivers = {}, lakes = {}, rocks = {} }
  -- rivers of lava from the crater rim down the slope and out over the plain
  local paths = {
    { { 0, 0 }, { 6, -4 }, { 10, -16 }, { 16, -32 }, { 22, -48 }, { 26, -64 }, { 26, -74 } },
    { { 0, 0 }, { -8, -2 }, { -22, -10 }, { -36, -16 }, { -48, -26 }, { -60, -40 } },
    { { 0, 0 }, { 10, 4 }, { 26, 12 }, { 42, 14 }, { 58, 10 }, { 72, 2 } },
  }
  for k, path in ipairs(paths) do
    local pts = {}
    for _, p in ipairs(path) do
      -- start at the crater rim
      local x, z = V.x + p[1], V.z + p[2]
      if p[1] == 0 and p[2] == 0 then
        local next = path[2]
        local l = math.sqrt(next[1] ^ 2 + next[2] ^ 2)
        x, z = V.x + next[1] / l * (V.crater + 0.5), V.z + next[2] / l * (V.crater + 0.5)
      end
      pts[#pts + 1] = { x, z }
    end
    Vo.rivers[k] = { pts = pts, width = 3.2 + k * 0.4 }
  end
  -- lakes of lava where the rivers end, and one near the start
  Vo.lakes[1] = { x = 26, z = 40, r = 8 }
  Vo.lakes[2] = { x = -60, z = 80, r = 7 }
  Vo.lakes[3] = { x = 72, z = 122, r = 6 }
  Vo.lakes[4] = { x = 30, z = -34, r = 5 }
  -- boulders
  for _ = 1, 90 do
    local a, d = R(0, math.pi * 2), R(20, 200)
    local x, z = math.cos(a) * d, math.sin(a) * d
    local s = R(0.8, 3.2)
    if clearOf(x - s, z - s, x + s, z + s) and not M.lavaAt(x, z, s + 1, Vo) then
      local dx, dz = x - V.x, z - V.z
      if dx * dx + dz * dz > (V.R + 2) ^ 2 then
        local shade = R(0.75, 1.1)
        local glow = R() < 0.15
        Vo.rocks[#Vo.rocks + 1] = { x, s * 0.5 - 0.15, z, s,
          color = glow and { 110, 40, 26 } or { math.floor(56 * shade), math.floor(50 * shade), math.floor(50 * shade) } }
      end
    end
  end
  return Vo
end

local function segDist(px, pz, ax, az, bx, bz)
  local vx, vz = bx - ax, bz - az
  local l2 = vx * vx + vz * vz
  local t = l2 > 0 and math.max(0, math.min(1, ((px - ax) * vx + (pz - az) * vz) / l2)) or 0
  local qx, qz = ax + vx * t - px, az + vz * t - pz
  return math.sqrt(qx * qx + qz * qz)
end

-- Is (x, z) in lava? (pad: how close counts)
function M.lavaAt(x, z, pad, Vo)
  Vo = Vo or volcano
  if not Vo then return false end
  pad = pad or 0
  for _, L in ipairs(Vo.lakes) do
    local dx, dz = x - L.x, z - L.z
    if dx * dx + dz * dz < (L.r + pad) ^ 2 then return true end
  end
  for _, river in ipairs(Vo.rivers) do
    local p = river.pts
    for i = 1, #p - 1 do
      if segDist(x, z, p[i][1], p[i][2], p[i + 1][1], p[i + 1][2]) < river.width * 0.5 + pad then return true end
    end
  end
  -- the crater's lava lake
  local dx, dz = x - VOLCANO.x, z - VOLCANO.z
  if dx * dx + dz * dz < (VOLCANO.crater * 0.7 + pad) ^ 2 then return true end
  return false
end

-- ---------------------------------------------------------------- ground height
-- nil: the snow map's own ramp
function M.height(x, z)
  local m = M.current
  if m.hill then return nil end
  if m.lava then return coneHeight(x, z) end
  if m.ice then
    if onDock(x, z) then return DOCK.y end
    if inOpenWater(x, z) then return BOTTOM end
  end
  return 0
end

-- what you walk on: "ice" (you slide), "water" (you wade) or nil
function M.surfaceAt(x, z)
  if not M.current.ice then return nil end
  if onDock(x, z) then return nil end
  if inOpenWater(x, z) then return "water" end
  if inLake(x, z) then return "ice" end
  return nil
end

-- the water's surface height there (nil: no water)
function M.waterAt(x, z)
  if not M.current.ice or onDock(x, z) then return nil end
  if inOpenWater(x, z) then return WATER_Y end
  return nil
end

-- The blocks for main.lua's cubes list
function M.blocks(id)
  local list = {}
  if id == "city" then
    city = city or buildCity()
    for _, b in ipairs(city.buildings) do
      for j = 0, b.cubes - 1 do
        list[#list + 1] = { b.x, b.s * 0.5 + j * b.s, b.z, b.s, hidden = true, mapBlock = true }
      end
    end
  elseif id == "volcano" then
    volcano = volcano or buildVolcano()
    for _, r in ipairs(volcano.rocks) do
      list[#list + 1] = { r[1], r[2], r[3], r[4], color = r.color, mapBlock = true }
    end
  elseif id == "lake" then
    lake = lake or buildLake()
    for _, r in ipairs(lake.rocks) do
      list[#list + 1] = { r[1], r[2], r[3], r[4], color = r.color, mapBlock = true }
    end
    -- the hut (solid, drawn as a hut) and the tree trunks
    list[#list + 1] = { HUT.x, 1.5, HUT.z, 3, hidden = true, mapBlock = true }
    for _, t in ipairs(lake.trees) do
      list[#list + 1] = { t.x, 0.35, t.z, 0.7, hidden = true, mapBlock = true }
    end
  end
  return list
end

function M.setCurrent(id)
  M.current = M.byId(id) or M.list[1]
  if M.current.id == "city" then city = city or buildCity() end
  if M.current.id == "volcano" then volcano = volcano or buildVolcano() end
  if M.current.id == "lake" then lake = lake or buildLake() end
  M.eruptIn = 6
end

-- ---------------------------------------------------------------- drawing helpers
local SUN = { 0.36, 0.72, 0.6 }
local function shade(nx, ny, nz) return 0.5 + 0.5 * math.max(0, nx * SUN[1] + ny * SUN[2] + nz * SUN[3]) end
local function poly(pts, r, g, b, a)
  env.fillPolygon(pts, math.max(0, math.min(255, math.floor(r))), math.max(0, math.min(255, math.floor(g))),
    math.max(0, math.min(255, math.floor(b))), a and math.floor(a) or nil)
end
local function faces(cam, x, y, z, nx, ny, nz)
  return nx * (cam.x - x) + ny * (cam.y - y) + nz * (cam.z - z) > 0
end
-- a plain box (x0..x1, y0..y1, z0..z1), only the sides you see
local function box(x0, y0, z0, x1, y1, z1, r, g, b)
  local cam = env.camera
  if faces(cam, x0, y0, z0, 0, 0, -1) then poly({ { x0, y0, z0 }, { x1, y0, z0 }, { x1, y1, z0 }, { x0, y1, z0 } }, r * shade(0, 0, -1), g * shade(0, 0, -1), b * shade(0, 0, -1)) end
  if faces(cam, x0, y0, z1, 0, 0, 1) then poly({ { x0, y0, z1 }, { x1, y0, z1 }, { x1, y1, z1 }, { x0, y1, z1 } }, r * shade(0, 0, 1), g * shade(0, 0, 1), b * shade(0, 0, 1)) end
  if faces(cam, x0, y0, z0, -1, 0, 0) then poly({ { x0, y0, z0 }, { x0, y0, z1 }, { x0, y1, z1 }, { x0, y1, z0 } }, r * shade(-1, 0, 0), g * shade(-1, 0, 0), b * shade(-1, 0, 0)) end
  if faces(cam, x1, y0, z0, 1, 0, 0) then poly({ { x1, y0, z0 }, { x1, y0, z1 }, { x1, y1, z1 }, { x1, y1, z0 } }, r * shade(1, 0, 0), g * shade(1, 0, 0), b * shade(1, 0, 0)) end
  if faces(cam, x0, y1, z0, 0, 1, 0) then poly({ { x0, y1, z0 }, { x1, y1, z0 }, { x1, y1, z1 }, { x0, y1, z1 } }, r * shade(0, 1, 0), g * shade(0, 1, 0), b * shade(0, 1, 0)) end
end
local function cameraAxes()
  local cam = env.camera
  local cy, sy, cp, sp = math.cos(cam.yaw), math.sin(cam.yaw), math.cos(cam.pitch or 0), math.sin(cam.pitch or 0)
  return { cy, 0, -sy }, { -sy * sp, cp, -cy * sp }
end
local function glow(x, y, z, radius, r, g, b, a)
  local R, U = cameraAxes()
  for layer = 1, 3 do
    local rad = radius * (1.6 - layer * 0.4)
    local pts = {}
    for i = 1, 12 do
      local ang = i / 12 * math.pi * 2
      local c, s = math.cos(ang) * rad, math.sin(ang) * rad
      pts[i] = { x + R[1] * c + U[1] * s, y + R[2] * c + U[2] * s, z + R[3] * c + U[3] * s }
    end
    poly(pts, r + (255 - r) * (layer - 1) * 0.3, g + (255 - g) * (layer - 1) * 0.3, b + (255 - b) * (layer - 1) * 0.3,
      a * (0.35 + layer * 0.22))
  end
end
local function hash(a, b, c)
  local h = (a * 73856093 + b * 19349663 + c * 83492791) % 1000003
  return h / 1000003
end
local function dist2(x, z)
  local cam = env.camera
  return (x - cam.x) ^ 2 + (z - cam.z) ^ 2
end

-- ---------------------------------------------------------------- the sky
-- (called at the end of the sky: stars, the moon, far skyline, the plume)
function M.drawSky()
  local m = M.current
  local cam = env.camera
  if m.stars then
    local R = makeRandom(77)
    for _ = 1, 140 do
      local a, e = R(0, math.pi * 2), R(0.12, 1.45)
      local d = 112
      local x, y, z = cam.x + math.cos(a) * math.cos(e) * d, cam.y + math.sin(e) * d, cam.z + math.sin(a) * math.cos(e) * d
      local s = R(0.18, 0.45)
      local tw = 0.7 + 0.3 * math.sin(clock * R(1, 4) + a * 10)
      poly({ { x - s, y, z }, { x, y + s, z }, { x + s, y, z }, { x, y - s, z } }, 255 * tw, 250 * tw, 230 * tw)
    end
  end
  if m.id == "city" then
    -- far skyline all round (dark towers with a few lit windows)
    local R = makeRandom(31)
    local d = 108
    local n = 72
    for i = 0, n - 1 do
      local a0, a1 = i / n * math.pi * 2, (i + 0.8) / n * math.pi * 2
      local h = R(4, 22)
      local p0 = { cam.x + math.cos(a0) * d, cam.y - 3, cam.z + math.sin(a0) * d }
      local p1 = { cam.x + math.cos(a1) * d, cam.y - 3, cam.z + math.sin(a1) * d }
      local y1 = 0 + h - 2
      poly({ p0, p1, { p1[1], y1, p1[3] }, { p0[1], y1, p0[3] } }, 16, 18, 30)
      for w = 1, 3 do
        local t, hh = R(0.15, 0.85), R(1, h - 3)
        if R() < 0.7 then
          local x, z = p0[1] + (p1[1] - p0[1]) * t, p0[3] + (p1[3] - p0[3]) * t
          poly({ { x, hh, z }, { x + 0.5, hh, z + 0.5 }, { x + 0.5, hh + 0.5, z + 0.5 }, { x, hh + 0.5, z } }, 255, 210, 120)
        end
        local _ = w
      end
    end
  end
end

-- ---------------------------------------------------------------- the ground layer
local function ribbon(pts, width, y, colorAt, a, lift)
  for i = 1, #pts - 1 do
    local ax, az, bx, bz = pts[i][1], pts[i][2], pts[i + 1][1], pts[i + 1][2]
    local dx, dz = bx - ax, bz - az
    local l = math.sqrt(dx * dx + dz * dz)
    local steps = math.max(1, math.floor(l / 2.5))
    local nx, nz = -dz / l * width * 0.5, dx / l * width * 0.5
    for s = 0, steps - 1 do
      local t0, t1 = s / steps, (s + 1) / steps
      local x0, z0, x1, z1 = ax + dx * t0, az + dz * t0, ax + dx * t1, az + dz * t1
      local cx, cz = (x0 + x1) * 0.5, (z0 + z1) * 0.5
      if dist2(cx, cz) < 150 * 150 then
        local y0 = y(x0, z0) + (lift or 0.06)
        local y1 = y(x1, z1) + (lift or 0.06)
        local r, g, b = colorAt(i, s / steps, cx, cz)
        poly({ { x0 + nx, y0, z0 + nz }, { x1 + nx, y1, z1 + nz }, { x1 - nx, y1, z1 - nz }, { x0 - nx, y0, z0 - nz } }, r, g, b, a)
      end
    end
  end
end

local function lavaColor(t, cx, cz)
  local w = 0.5 + 0.5 * math.sin((cx * 0.7 + cz * 0.5) * 0.6 - clock * 2.2)
  local w2 = 0.5 + 0.5 * math.sin((cx * 0.3 - cz * 0.9) * 0.9 + clock * 1.3)
  local k = w * 0.7 + w2 * 0.3
  return 255, 70 + 140 * k, 10 + 50 * k * k
end

local function disc(x, z, r, y, n, cr, cg, cb, a)
  local pts = {}
  for i = 1, n do
    local ang = i / n * math.pi * 2
    pts[i] = { x + math.cos(ang) * r, y, z + math.sin(ang) * r }
  end
  poly(pts, cr, cg, cb, a)
end

-- the frozen lake on the ground: the snow bank, the ice (clear patches,
-- drifts, cracks), the open water with ripples and floes, fishing holes
local function outline(cx, cz, rx, rz, k1, k2, n, scale)
  local pts = {}
  for i = 1, n do
    local a = i / n * math.pi * 2
    local sc = shoreScale(a, k1, k2) * scale
    pts[i] = { cx + math.cos(a) * rx * sc, cz + math.sin(a) * rz * sc }
  end
  return pts
end
local function fan(cx, cz, pts, y, r, g, b, a)
  for i = 1, #pts do
    local p, q = pts[i], pts[i % #pts + 1]
    poly({ { cx, y, cz }, { p[1], y, p[2] }, { q[1], y, q[2] } }, r, g, b, a)
  end
end
local function band(inner, outer, y, r, g, b, a)
  for i = 1, #inner do
    local j = i % #inner + 1
    poly({ { inner[i][1], y, inner[i][2] }, { outer[i][1], y, outer[i][2] }, { outer[j][1], y, outer[j][2] },
      { inner[j][1], y, inner[j][2] } }, r, g, b, a)
  end
end
local function drawLakeGround()
  local L = lake
  local ice = outline(LAKE.x, LAKE.z, LAKE.rx, LAKE.rz, 0.4, 1.3, 56, 1)
  band(ice, outline(LAKE.x, LAKE.z, LAKE.rx, LAKE.rz, 0.4, 1.3, 56, 1.035), 0.008, 200, 208, 222)
  fan(LAKE.x, LAKE.z, ice, 0.012, 176, 210, 228)
  for _, pt in ipairs(L.patches) do
    if dist2(pt.x, pt.z) < 95 * 95 then
      local pts = {}
      local c, sn = math.cos(pt.turn), math.sin(pt.turn)
      for i = 1, 10 do
        local a = i / 10 * math.pi * 2
        local ex, ez = math.cos(a) * pt.r, math.sin(a) * pt.r * pt.stretch
        pts[i] = { pt.x + ex * c - ez * sn, 0.015, pt.z + ex * sn + ez * c }
      end
      if pt.snow then poly(pts, 234, 238, 246) else poly(pts, 132, 172, 200) end
    end
  end
  for _, cr in ipairs(L.cracks) do
    if dist2(cr[1][1], cr[1][2]) < 60 * 60 then
      for i = 1, #cr - 1 do
        local a, b = cr[i], cr[i + 1]
        local dx, dz = b[1] - a[1], b[2] - a[2]
        local l = math.sqrt(dx * dx + dz * dz)
        local nx, nz = -dz / l * 0.04, dx / l * 0.04
        poly({ { a[1] + nx, 0.018, a[2] + nz }, { b[1] + nx, 0.018, b[2] + nz }, { b[1] - nx, 0.018, b[2] - nz },
          { a[1] - nx, 0.018, a[2] - nz } }, 236, 246, 252)
      end
    end
  end
  -- the open water: a thick white ice edge, the blue-green ice inside it,
  -- dark water, moving ripples
  local w = outline(WATER.x, WATER.z, WATER.r, WATER.r, 2.1, 0.2, 40, 1)
  band(w, outline(WATER.x, WATER.z, WATER.r, WATER.r, 2.1, 0.2, 40, 1.12), 0.02, 240, 246, 252)
  band(outline(WATER.x, WATER.z, WATER.r, WATER.r, 2.1, 0.2, 40, 0.97), w, 0.021, 120, 168, 186)
  fan(WATER.x, WATER.z, outline(WATER.x, WATER.z, WATER.r, WATER.r, 2.1, 0.2, 40, 0.97), 0.022, 30, 60, 88)
  for k = 0, 3 do
    local sc = ((clock * 0.05 + k * 0.25) % 1) * 0.9 + 0.05
    local a = math.floor(70 * math.sin(sc * math.pi))
    local inner = outline(WATER.x, WATER.z, WATER.r, WATER.r, 2.1, 0.2, 40, sc)
    local outer = outline(WATER.x, WATER.z, WATER.r, WATER.r, 2.1, 0.2, 40, sc + 0.025)
    band(inner, outer, 0.024, 90, 140, 170, a)
  end
  -- the dock's shadow on the water
  poly({ { DOCK.x0 + 0.3, 0.026, DOCK.z0 }, { DOCK.x1 + 0.3, 0.026, DOCK.z0 }, { DOCK.x1 + 0.3, 0.026, WATER.z + WATER.r },
    { DOCK.x0 + 0.3, 0.026, WATER.z + WATER.r } }, 14, 30, 46, 120)
  -- ice floes bobbing
  for _, f in ipairs(L.floes) do
    local dx = math.sin(clock * 0.1 + f.phase) * 0.6
    local pts, under = {}, {}
    for i, p in ipairs(f.pts) do
      pts[i] = { f.x + dx + p[1], 0.04 + 0.01 * math.sin(clock * 1.3 + f.phase), f.z + p[2] }
      under[i] = { f.x + dx + p[1] * 1.12 + 0.12, 0.03, f.z + p[2] * 1.12 + 0.12 }
    end
    poly(under, 110, 150, 172)
    poly(pts, 236, 242, 250)
  end
  -- fishing holes
  for _, h in ipairs(L.holes) do
    disc(h[1], h[2], h[3] * 1.45, 0.02, 12, 244, 248, 252)
    disc(h[1], h[2], h[3] * 1.1, 0.021, 12, 120, 168, 186)
    disc(h[1], h[2], h[3], 0.022, 12, 26, 52, 76)
    disc(h[1], h[2], h[3] * (0.3 + 0.6 * ((clock * 0.4) % 1)), 0.023, 12, 70, 110, 140,
      math.floor(90 * (1 - (clock * 0.4) % 1)))
  end
end

function M.drawGround()
  local m = M.current
  local cam = env.camera
  if m.id == "lake" and lake then drawLakeGround() return end
  if m.id == "city" and city then
    -- pavements (blocks), the plaza and the parks
    for _, b in ipairs(city.blocks) do
      if dist2(b.x, b.z) < 130 * 130 then
        local x0, z0, x1, z1 = b.x - INNER, b.z - INNER, b.x + INNER, b.z + INNER
        poly({ { x0, 0.02, z0 }, { x1, 0.02, z0 }, { x1, 0.02, z1 }, { x0, 0.02, z1 } }, 92, 92, 98)
        -- the kerb
        poly({ { x0 + 0.3, 0.025, z0 + 0.3 }, { x1 - 0.3, 0.025, z0 + 0.3 }, { x1 - 0.3, 0.025, z1 - 0.3 }, { x0 + 0.3, 0.025, z1 - 0.3 } }, 78, 78, 84)
        if b.plaza then
          -- paving rings
          disc(b.x, b.z, 7.5, 0.03, 24, 104, 98, 92)
          disc(b.x, b.z, 5.5, 0.032, 24, 88, 84, 80)
        elseif b.park then
          poly({ { x0 + 1.2, 0.03, z0 + 1.2 }, { x1 - 1.2, 0.03, z0 + 1.2 }, { x1 - 1.2, 0.03, z1 - 1.2 }, { x0 + 1.2, 0.03, z1 - 1.2 } }, 30, 62, 36)
        end
      end
    end
    -- road markings near you: dashed yellow middle lines, crossings
    local reach = 55
    for i = -CITY, CITY - 1 do
      local line = (i + 0.5) * BLOCK
      for _, along in ipairs({ "x", "z" }) do
        for t = -CITY * BLOCK - 15, CITY * BLOCK + 15, 6 do
          local mx, mz
          if along == "x" then mx, mz = t, line else mx, mz = line, t end
          local inCross = math.abs(((t + 15) % BLOCK) - 15) < 5.5
          if not inCross and dist2(mx, mz) < reach * reach then
            if along == "x" then
              poly({ { mx - 1.5, 0.03, mz - 0.1 }, { mx + 1.5, 0.03, mz - 0.1 }, { mx + 1.5, 0.03, mz + 0.1 }, { mx - 1.5, 0.03, mz + 0.1 } }, 220, 180, 40)
            else
              poly({ { mx - 0.1, 0.03, mz - 1.5 }, { mx + 0.1, 0.03, mz - 1.5 }, { mx + 0.1, 0.03, mz + 1.5 }, { mx - 0.1, 0.03, mz + 1.5 } }, 220, 180, 40)
            end
          end
        end
      end
    end
    for _, s in ipairs(city.signals) do
      local x, z = s.x - 5.6, s.z - 5.6
      if dist2(x, z) < 40 * 40 then
        for k = -3, 3 do
          local o = k * 1.2
          for _, side in ipairs({ -6.3, 6.3 }) do
            poly({ { x + o - 0.35, 0.031, z + side - 0.9 }, { x + o + 0.35, 0.031, z + side - 0.9 },
              { x + o + 0.35, 0.031, z + side + 0.9 }, { x + o - 0.35, 0.031, z + side + 0.9 } }, 215, 215, 210)
            poly({ { x + side - 0.9, 0.031, z + o - 0.35 }, { x + side + 0.9, 0.031, z + o - 0.35 },
              { x + side + 0.9, 0.031, z + o + 0.35 }, { x + side - 0.9, 0.031, z + o + 0.35 } }, 215, 215, 210)
          end
        end
      end
    end
    -- pools of light under the street lights
    for _, l in ipairs(city.lights) do
      if dist2(l.x, l.z) < 45 * 45 then
        local px, pz = l.x - l.dx * 1.6, l.z - l.dz * 1.6
        disc(px, pz, 4.2, 0.035, 14, 255, 200, 110, 34)
        disc(px, pz, 2.4, 0.036, 12, 255, 214, 140, 40)
      end
    end
    -- building shadows (soft, to the side away from the moon)
    for _, b in ipairs(city.buildings) do
      if dist2(b.x, b.z) < 60 * 60 then
        local h = b.s * 0.5 + 1.5
        poly({ { b.x - h, 0.034, b.z - h }, { b.x + h, 0.034, b.z - h }, { b.x + h, 0.034, b.z + h }, { b.x - h, 0.034, b.z + h } }, 0, 0, 10, 70)
      end
    end
  elseif m.lava and volcano then
    -- lava rivers: a glow on the rock, crust edges, then the flowing lava
    local function h(x, z) return coneHeight(x, z) end
    for _, river in ipairs(volcano.rivers) do
      ribbon(river.pts, river.width * 2.2, h, function() return 255, 90, 20 end, 40, 0.04)
      ribbon(river.pts, river.width * 1.15, h, function() return 40, 22, 18 end, nil, 0.05)
      ribbon(river.pts, river.width, h, function(_, t, cx, cz) return lavaColor(t, cx, cz) end, nil, 0.07)
    end
    for _, L in ipairs(volcano.lakes) do
      if dist2(L.x, L.z) < 160 * 160 then
        disc(L.x, L.z, L.r * 1.5, 0.04, 20, 255, 90, 20, 40)
        disc(L.x, L.z, L.r * 1.08, 0.05, 20, 40, 22, 18)
        -- rings of flowing lava, brighter in the middle
        for ring = 3, 1, -1 do
          local r, g, b = lavaColor(ring * 0.3, L.x + ring * 3, L.z - ring * 2)
          disc(L.x, L.z, L.r * ring / 3, 0.06 + ring * 0.001, 20, r, g * (0.7 + 0.1 * ring), b)
        end
        -- dark crust floating on it
        for k = 1, 5 do
          local a = k * 1.3 + clock * 0.08 * (k % 2 == 0 and 1 or -1)
          local d = L.r * (0.3 + 0.12 * k)
          disc(L.x + math.cos(a) * d, L.z + math.sin(a) * d, 0.6 + 0.2 * k, 0.075, 6, 50, 26, 20)
        end
      end
    end
    -- the island ends in the sea far away (a ring of water)
    -- boulder shadows
    for _, r in ipairs(volcano.rocks) do
      if dist2(r[1], r[3]) < 80 * 80 then
        local s = r[4] * 0.75
        poly({ { r[1] - s, 0.03, r[3] - s }, { r[1] + s, 0.03, r[3] - s }, { r[1] + s, 0.03, r[3] + s }, { r[1] - s, 0.03, r[3] + s } }, 0, 0, 0, 60)
      end
    end
  end
  local _ = cam
end

-- ---------------------------------------------------------------- things in the world
-- Into the game's sorted list: { thing, depth }
function M.visible(list)
  local m = M.current
  if m.id == "lake" and lake then
    local function add(o, x, y, z, r)
      if env.sphereVisible(x, y, z, r) then
        local _, _, depth = env.rotatePoint(x, y, z)
        list[#list + 1] = { o, depth }
      end
    end
    add({ kind = "hut" }, HUT.x, 1.6, HUT.z, 3.5)
    add({ kind = "dock" }, (DOCK.x0 + DOCK.x1) * 0.5, 0, (DOCK.z0 + DOCK.z1) * 0.5, 17)
    add({ kind = "sign" }, lake.sign.x, 1.2, lake.sign.z, 1.6)
    for _, t in ipairs(lake.trees) do
      if dist2(t.x, t.z) < 170 * 170 then add({ kind = "pine", t = t }, t.x, t.h * 0.5, t.z, t.h * 0.6) end
    end
    return
  end
  if m.id == "city" and city then
    for _, b in ipairs(city.buildings) do
      if env.sphereVisible(b.x, b.h * 0.5, b.z, math.max(b.s, b.h) * 0.8) and dist2(b.x, b.z) < 250 * 250 then
        local _, _, depth = env.rotatePoint(b.x, math.min(b.h * 0.5, env.camera.y), b.z)
        list[#list + 1] = { { kind = "building", b = b }, depth + b.s * 0.3 }
      end
    end
    for _, l in ipairs(city.lights) do
      if dist2(l.x, l.z) < 80 * 80 and env.sphereVisible(l.x, 3, l.z, 3) then
        local _, _, depth = env.rotatePoint(l.x, 3, l.z)
        list[#list + 1] = { { kind = "lamp", l = l }, depth }
      end
    end
    for _, s in ipairs(city.signals) do
      if dist2(s.x, s.z) < 65 * 65 and env.sphereVisible(s.x, 3, s.z, 3) then
        local _, _, depth = env.rotatePoint(s.x, 3, s.z)
        list[#list + 1] = { { kind = "signal", s = s }, depth }
      end
    end
    for _, t in ipairs(city.trees) do
      if dist2(t.x, t.z) < 100 * 100 and env.sphereVisible(t.x, t.h * 0.6, t.z, 3) then
        local _, _, depth = env.rotatePoint(t.x, 2, t.z)
        list[#list + 1] = { { kind = "tree", t = t }, depth }
      end
    end
  elseif m.lava and volcano then
    -- the volcano in pieces (so things on it sort right)
    local V = VOLCANO
    local sectors, bands = 24, 4
    for s = 0, sectors - 1 do
      for band = 0, bands - 1 do
        local a = (s + 0.5) / sectors * math.pi * 2
        local r0 = V.crater + (V.R - V.crater) * band / bands
        local r1 = V.crater + (V.R - V.crater) * (band + 1) / bands
        local rm = (r0 + r1) * 0.5
        local x, z = V.x + math.cos(a) * rm, V.z + math.sin(a) * rm
        local y = coneHeight(x, z)
        if env.sphereVisible(x, y, z, (r1 - r0) + rm * 0.3) then
          local _, _, depth = env.rotatePoint(x, y, z)
          list[#list + 1] = { { kind = "cone", s = s, band = band, sectors = sectors, bands = bands }, depth }
        end
      end
    end
    if env.sphereVisible(V.x, V.H, V.z, V.crater + 2) then
      local _, _, depth = env.rotatePoint(V.x, V.H - 2, V.z)
      list[#list + 1] = { { kind = "crater" }, depth }
    end
    -- the lava running down the slope (drawn over the mountain)
    for _, river in ipairs(volcano.rivers) do
      local p = river.pts
      for i = 1, #p - 1 do
        local mx, mz = (p[i][1] + p[i + 1][1]) * 0.5, (p[i][2] + p[i + 1][2]) * 0.5
        local my = coneHeight(mx, mz)
        if my > 0.05 and env.sphereVisible(mx, my, mz, 12) then
          local _, _, depth = env.rotatePoint(mx, my, mz)
          list[#list + 1] = { { kind = "slopeLava", river = river, i = i }, depth - 3 }
        end
      end
    end
  end
end

local function drawBuilding(b)
  local cam = env.camera
  local st = b.style
  local hs = b.s * 0.5
  local x0, x1, z0, z1, top = b.x - hs, b.x + hs, b.z - hs, b.z + hs, b.h
  local d2 = dist2(b.x, b.z)
  local near = d2 < 55 * 55
  local mid = not near and d2 < 170 * 170
  local wr, wg, wb = st.wall[1], st.wall[2], st.wall[3]
  local sides = {
    { nx = 0, nz = -1, p = function(u, y) return x0 + u * b.s, y, z0 - 0.02 end, id = 1 },
    { nx = 0, nz = 1, p = function(u, y) return x1 - u * b.s, y, z1 + 0.02 end, id = 2 },
    { nx = -1, nz = 0, p = function(u, y) return x0 - 0.02, y, z1 - u * b.s end, id = 3 },
    { nx = 1, nz = 0, p = function(u, y) return x1 + 0.02, y, z0 + u * b.s end, id = 4 },
  }
  local floors = math.max(1, math.floor(top / 3.5))
  local cols = math.max(2, math.floor(b.s / 2.6))
  for _, f in ipairs(sides) do
    local fx, fz = b.x + f.nx * hs, b.z + f.nz * hs
    if faces(cam, fx, top * 0.5, fz, f.nx, 0, f.nz) then
      local sh = shade(f.nx, 0, f.nz)
      local ax, _, az = f.p(0, 0)
      local bx, _, bz = f.p(1, 0)
      poly({ { ax, 0, az }, { bx, 0, bz }, { bx, top, bz }, { ax, top, az } }, wr * sh, wg * sh, wb * sh)
      if mid then
        -- further away: one lit band per floor (cheaper than every window)
        for fl = 1, floors - 1, 1 do
          local y0, y1 = fl * 3.5 + 1.1, fl * 3.5 + 2.5
          if y1 < top - 0.5 then
            local lit = hash(b.seed, f.id, fl) < st.lit
            local p1x, _, p1z = f.p(0.06, 0)
            local p2x, _, p2z = f.p(0.94, 0)
            if lit then
              poly({ { p1x, y0, p1z }, { p2x, y0, p2z }, { p2x, y1, p2z }, { p1x, y1, p1z } }, 210, 176, 112)
            else
              poly({ { p1x, y0, p1z }, { p2x, y0, p2z }, { p2x, y1, p2z }, { p1x, y1, p1z } }, 30, 34, 46)
            end
          end
        end
      end
      if near then
        -- windows (lit at random; glass towers have bands)
        for fl = (b.shop and 1 or 0), floors - 1 do
          local y0, y1 = fl * 3.5 + 0.9, fl * 3.5 + 2.7
          if y1 < top - 0.5 then
            for c = 0, cols - 1 do
              local u0, u1 = (c + 0.18) / cols, (c + 0.82) / cols
              if st.glass then u0, u1 = c / cols + 0.02, (c + 1) / cols - 0.02 end
              local hv = hash(b.seed, f.id * 100 + c, fl)
              local r, g, bl
              if hv < st.lit then
                local kind = hash(b.seed + 7, c, fl)
                if kind < 0.6 then r, g, bl = 255, 214, 130
                elseif kind < 0.85 then r, g, bl = 215, 232, 255
                else
                  local tv = 0.6 + 0.4 * math.sin(clock * 9 + hv * 50)
                  r, g, bl = 110 * tv, 170 * tv, 255 * tv
                end
              else
                r, g, bl = st.glass and 26 or 22, st.glass and 36 or 26, st.glass and 58 or 34
              end
              local p1x, _, p1z = f.p(u0, 0)
              local p2x, _, p2z = f.p(u1, 0)
              poly({ { p1x, y0, p1z }, { p2x, y0, p2z }, { p2x, y1, p2z }, { p1x, y1, p1z } }, r, g, bl)
            end
          end
        end
        -- a lit shop front along the street
        if b.shop then
          local p1x, _, p1z = f.p(0.08, 0)
          local p2x, _, p2z = f.p(0.92, 0)
          poly({ { p1x, 0.3, p1z }, { p2x, 0.3, p2z }, { p2x, 2.9, p2z }, { p1x, 2.9, p1z } }, 255, 226, 170)
          local q1x, _, q1z = f.p(0.05, 0)
          local q2x, _, q2z = f.p(0.95, 0)
          poly({ { q1x, 3.0, q1z }, { q2x, 3.0, q2z }, { q2x, 3.4, q2z }, { q1x, 3.4, q1z } }, 30, 30, 36)
        end
      end
      -- a neon sign (vertical, sticking out of the wall)
      if b.neon and f.id == b.neonSide and near and top > 8 then
        local n = b.neon
        local px, _, pz = f.p(0.15, 0)
        local ox, oz = f.nx * 0.9, f.nz * 0.9
        local blink = (math.floor(clock * 2 + b.seed) % 7 == 0) and 0.35 or 1
        local x, z = px + ox, pz + oz
        local tx, tz = -f.nz * 0.5, f.nx * 0.5 -- across (along the wall)
        local _ = tx + tz
        box(math.min(x, x - ox * 0.9) - 0.15, 4, math.min(z, z - oz * 0.9) - 0.15,
          math.max(x, x - ox * 0.9) + 0.15, 9, math.max(z, z - oz * 0.9) + 0.15, 30, 30, 36)
        local cx, cz = x - ox * 0.45, z - oz * 0.45
        -- the glowing letters (a bright strip on each side of the sign)
        for _, sgn in ipairs({ -1, 1 }) do
          local sx, sz = cx + f.nz * 0.2 * sgn, cz - f.nx * 0.2 * sgn
          poly({ { sx - ox * 0.4, 4.4, sz - oz * 0.4 }, { sx + ox * 0.4, 4.4, sz + oz * 0.4 },
            { sx + ox * 0.4, 8.6, sz + oz * 0.4 }, { sx - ox * 0.4, 8.6, sz - oz * 0.4 } }, n[1] * blink, n[2] * blink, n[3] * blink)
          for k = 0, 3 do
            local y = 4.9 + k * 0.95
            poly({ { sx - ox * 0.25, y, sz - oz * 0.25 }, { sx + ox * 0.25, y, sz + oz * 0.25 },
              { sx + ox * 0.25, y + 0.55, sz + oz * 0.25 }, { sx - ox * 0.25, y + 0.55, sz - oz * 0.25 } }, 255, 255, 255, 220 * blink)
          end
        end
      end
    end
  end
  -- the roof: top, a low wall round it, machines, a water tank, an antenna
  if cam.y > top then
    poly({ { x0, top, z0 }, { x1, top, z0 }, { x1, top, z1 }, { x0, top, z1 } }, wr * 0.55, wg * 0.55, wb * 0.55)
  end
  if near then
    local e = 0.35
    box(x0 - 0.1, top, z0 - 0.1, x1 + 0.1, top + 0.8, z0 + e, wr * 0.8, wg * 0.8, wb * 0.8)
    box(x0 - 0.1, top, z1 - e, x1 + 0.1, top + 0.8, z1 + 0.1, wr * 0.8, wg * 0.8, wb * 0.8)
    box(x0 - 0.1, top, z0 + e, x0 + e, top + 0.8, z1 - e, wr * 0.8, wg * 0.8, wb * 0.8)
    box(x1 - e, top, z0 + e, x1 + 0.1, top + 0.8, z1 - e, wr * 0.8, wg * 0.8, wb * 0.8)
    if cam.y > top - 6 then
      box(b.x - 2, top, b.z - 1.5, b.x - 0.4, top + 1.2, b.z + 0.2, 120, 124, 130)
      box(b.x + 0.6, top, b.z + 0.4, b.x + 2.2, top + 1.0, b.z + 1.8, 110, 114, 120)
    end
    if b.tank then
      box(b.x + hs - 3, top + 1.6, b.z - hs + 1.2, b.x + hs - 1.2, top + 4, b.z - hs + 3, 90, 64, 44)
      for _, q in ipairs({ { -2.9, 1.3 }, { -1.3, 1.3 }, { -2.9, 2.9 }, { -1.3, 2.9 } }) do
        box(b.x + hs + q[1] - 0.1, top, b.z - hs + q[2] - 0.1, b.x + hs + q[1] + 0.1, top + 1.6, b.z - hs + q[2] + 0.1, 40, 40, 44)
      end
    end
  end
  if b.antenna then
    box(b.x - 0.12, top, b.z - 0.12, b.x + 0.12, top + 9, b.z + 0.12, 150, 150, 156)
    box(b.x - 0.5, top + 3, b.z - 0.05, b.x + 0.5, top + 3.1, b.z + 0.05, 150, 150, 156)
  end
end

local function drawLamp(l)
  local x, z = l.x, l.z
  box(x - 0.08, 0, z - 0.08, x + 0.08, 5.2, z + 0.08, 60, 64, 70)
  local hx, hz = x - l.dx * 1.6, z - l.dz * 1.6
  box(math.min(x, hx) - 0.05, 5.1, math.min(z, hz) - 0.05, math.max(x, hx) + 0.05, 5.2, math.max(z, hz) + 0.05, 60, 64, 70)
  box(hx - 0.3, 4.95, hz - 0.3, hx + 0.3, 5.15, hz + 0.3, 50, 52, 58)
  poly({ { hx - 0.26, 4.94, hz - 0.26 }, { hx + 0.26, 4.94, hz - 0.26 }, { hx + 0.26, 4.94, hz + 0.26 }, { hx - 0.26, 4.94, hz + 0.26 } }, 255, 236, 190)
end

local function signalState(s)
  local t = (clock + s.phase) % 12
  -- one way green, then yellow, then red (and the other way the opposite)
  if t < 5 then return "green", "red" elseif t < 6 then return "yellow", "red"
  elseif t < 11 then return "red", "green" else return "red", "yellow" end
end
local LAMP = { red = { 255, 40, 30 }, yellow = { 255, 190, 30 }, green = { 40, 255, 110 } }
local function drawSignal(s)
  local x, z = s.x, s.z
  box(x - 0.1, 0, z - 0.1, x + 0.1, 5.4, z + 0.1, 40, 44, 50)
  local a, b2 = signalState(s)
  for k, dir in ipairs({ { 0, -1 }, { -1, 0 } }) do
    local state = k == 1 and a or b2
    local cx, cz = x + dir[1] * 0.3, z + dir[2] * 0.3
    box(cx - 0.25, 3.4, cz - 0.25, cx + 0.25, 5.2, cz + 0.25, 24, 26, 30)
    for i, name in ipairs({ "red", "yellow", "green" }) do
      local y = 5.2 - i * 0.55
      local on = name == state
      local c = LAMP[name]
      local k2 = on and 1 or 0.18
      local fx, fz = cx + dir[1] * 0.27, cz + dir[2] * 0.27
      local ax, az = -dir[2] * 0.17, dir[1] * 0.17
      poly({ { fx - ax, y - 0.17, fz - az }, { fx + ax, y - 0.17, fz + az }, { fx + ax, y + 0.17, fz + az }, { fx - ax, y + 0.17, fz - az } },
        c[1] * k2, c[2] * k2, c[3] * k2)
    end
  end
end

-- a pyramid round (x, z): base radius rb at y0 up to a point at y1
local function pyramid(x, z, y0, y1, rb, n, r, g, b, turn)
  local cam = env.camera
  for i = 0, n - 1 do
    local a0, a1 = turn + i / n * math.pi * 2, turn + (i + 1) / n * math.pi * 2
    local am = (a0 + a1) * 0.5
    local nx, ny, nz = math.cos(am) * (y1 - y0), rb, math.sin(am) * (y1 - y0)
    local l = math.sqrt(nx * nx + ny * ny + nz * nz)
    nx, ny, nz = nx / l, ny / l, nz / l
    local px, pz = x + math.cos(am) * rb * 0.5, z + math.sin(am) * rb * 0.5
    if faces(cam, px, (y0 + y1) * 0.5, pz, nx, ny, nz) then
      local sh = shade(nx, ny, nz)
      poly({ { x + math.cos(a0) * rb, y0, z + math.sin(a0) * rb }, { x + math.cos(a1) * rb, y0, z + math.sin(a1) * rb },
        { x, y1, z } }, r * sh, g * sh, b * sh)
    end
  end
end

-- a snowy pine: trunk, three tiers of needles, snow on each tier's top
local function drawPine(t)
  local x, z, h = t.x, t.z, t.h
  box(x - 0.18, 0, z - 0.18, x + 0.18, h * 0.3, z + 0.18, 76, 52, 36)
  for k = 0, 2 do
    local y0 = h * (0.18 + k * 0.24)
    local y1 = y0 + h * (0.5 - k * 0.08)
    local rb = h * (0.34 - k * 0.08)
    local turn = t.seed * 3 + k
    pyramid(x, z, y0, y1, rb, 7, 34, 72 + t.seed * 20, 50, turn)
    pyramid(x, z, y0 + (y1 - y0) * 0.45, y1 + 0.05, rb * 0.55, 7, 236, 240, 248, turn)
  end
end

-- the fishing hut: red plank walls, a snowy gable roof, a door, a glowing
-- window, a stone chimney; a bucket and a stool by its fishing hole
local function drawHut()
  local x, z = HUT.x, HUT.z
  local cam = env.camera
  box(x - 1.5, 0, z - 1.5, x + 1.5, 2.3, z + 1.5, 150, 44, 36)
  for i = 1, 6 do
    local y = i * 0.36
    box(x - 1.515, y, z - 1.515, x + 1.515, y + 0.03, z + 1.515, 112, 30, 26)
  end
  -- door (front, -z) and window (+x), with white frames
  box(x - 0.48, 0, z - 1.56, x + 0.48, 1.98, z - 1.5, 240, 240, 236)
  box(x - 0.4, 0, z - 1.58, x + 0.4, 1.9, z - 1.52, 86, 52, 34)
  box(x + 0.22, 0.9, z - 1.6, x + 0.3, 1.0, z - 1.57, 220, 190, 80)
  box(x + 1.5, 1.05, z - 0.62, x + 1.56, 1.85, z + 0.62, 240, 240, 236)
  box(x + 1.52, 1.12, z - 0.54, x + 1.58, 1.78, z + 0.54, 255, 206, 120)
  -- the gable ends (triangles) and the roof
  for _, side in ipairs({ -1, 1 }) do
    local zz = z + side * 1.5
    if faces(cam, x, 2.6, zz, 0, 0, side) then
      poly({ { x - 1.5, 2.3, zz }, { x + 1.5, 2.3, zz }, { x, 3.3, zz } }, 150 * shade(0, 0, side), 44 * shade(0, 0, side), 36 * shade(0, 0, side))
    end
  end
  for _, side in ipairs({ -1, 1 }) do
    local nx, ny = side * 1.0, 1.7
    local l = math.sqrt(nx * nx + ny * ny)
    nx, ny = nx / l, ny / l
    local ex = x + side * 1.85
    if faces(cam, x + side * 0.9, 2.8, z, nx, ny, 0) then
      local sh = shade(nx, ny, 0)
      poly({ { ex, 2.12, z - 1.8 }, { x, 3.36, z - 1.8 }, { x, 3.36, z + 1.8 }, { ex, 2.12, z + 1.8 } }, 64 * sh, 44 * sh, 36 * sh)
      poly({ { x + side * 1.6, 2.32, z - 1.72 }, { x, 3.44, z - 1.72 }, { x, 3.44, z + 1.72 }, { x + side * 1.6, 2.32, z + 1.72 } },
        238 * sh, 242 * sh, 250 * sh)
    end
  end
  box(x + 0.6, 2.6, z + 0.3, x + 1.0, 3.9, z + 0.7, 120, 120, 126)
  box(x + 0.55, 3.9, z + 0.25, x + 1.05, 4.0, z + 0.75, 90, 90, 96)
  -- bucket and stool by the hole
  local hx, hz = x - 2.6, z - 1.5
  box(hx + 1.3, 0, hz - 0.2, hx + 1.6, 0.35, hz + 0.1, 40, 100, 180)
  box(hx - 1.6, 0.35, hz - 0.2, hx - 1.2, 0.42, hz + 0.2, 120, 84, 50)
  box(hx - 1.45, 0, hz - 0.05, hx - 1.35, 0.35, hz + 0.05, 90, 64, 40)
end

-- the wooden dock out over the open water: posts, planks, bollards
local function drawDock()
  local D = DOCK
  local near = dist2((D.x0 + D.x1) * 0.5, (D.z0 + D.z1) * 0.5) < 60 * 60
  for z = D.z0, D.z1, 3 do
    for _, x in ipairs({ D.x0 + 0.12, D.x1 - 0.12 }) do
      box(x - 0.13, BOTTOM - 0.3, z - 0.13, x + 0.13, D.y + 0.25, z + 0.13, 92, 66, 44)
    end
  end
  if near then
    local i = 0
    for z = D.z0, D.z1 - 0.3, 0.42 do
      i = i + 1
      local c = i % 2 == 0 and 136 or 124
      box(D.x0, D.y - 0.07, z, D.x1, D.y, z + 0.36, c, c * 0.72, c * 0.48)
    end
  else
    box(D.x0, D.y - 0.07, D.z0, D.x1, D.y, D.z1, 130, 94, 62)
  end
  for _, x in ipairs({ D.x0 + 0.2, D.x1 - 0.2 }) do
    box(x - 0.12, D.y, D.z0 + 0.1, x + 0.12, D.y + 0.45, D.z0 + 0.34, 40, 40, 44)
  end
end

-- a THIN ICE sign: a post with a yellow board and black and red stripes
local function drawSign()
  local x, z = lake.sign.x, lake.sign.z
  box(x - 0.06, 0, z - 0.06, x + 0.06, 1.4, z + 0.06, 90, 66, 44)
  box(x - 0.05, 1.3, z - 0.75, x + 0.05, 2.05, z + 0.75, 244, 204, 40)
  for i = -2, 2 do
    local zz = z + i * 0.28
    box(x - 0.06, 1.42, zz - 0.05, x + 0.06, 1.93, zz + 0.05, i == 0 and 200 or 24, i == 0 and 30 or 22, 20)
  end
end

local function drawTree(t)
  local x, z, h = t.x, t.z, t.h
  box(x - 0.18, 0, z - 0.18, x + 0.18, h * 0.45, z + 0.18, 70, 48, 34)
  for k = 0, 2 do
    local s = 1.6 - k * 0.45
    local y = h * 0.4 + k * h * 0.2
    box(x - s, y, z - s, x + s, y + h * 0.25, z + s, 26 + k * 6, 70 + k * 12 + t.seed * 20, 40 + k * 4)
  end
  -- a ring round the trunk
  box(x - 0.9, 0, z - 0.9, x + 0.9, 0.25, z + 0.9, 80, 80, 86)
end

local function drawCone(o)
  local V = VOLCANO
  local cam = env.camera
  local steps = 3
  for k = 0, steps - 1 do
    local r0 = V.crater + (V.R - V.crater) * (o.band + k / steps) / o.bands
    local r1 = V.crater + (V.R - V.crater) * (o.band + (k + 1) / steps) / o.bands
    for sub = 0, 1 do
      local a0 = (o.s + sub * 0.5) / o.sectors * math.pi * 2
      local a1 = (o.s + (sub + 1) * 0.5) / o.sectors * math.pi * 2
      local function P(a, r)
        local x, z = V.x + math.cos(a) * r, V.z + math.sin(a) * r
        return { x, coneHeight(x, z), z }
      end
      local p1, p2, p3, p4 = P(a0, r0), P(a1, r0), P(a1, r1), P(a0, r1)
      -- the slope's normal
      local ux, uy, uz = p4[1] - p1[1], p4[2] - p1[2], p4[3] - p1[3]
      local vx, vy, vz = p2[1] - p1[1], p2[2] - p1[2], p2[3] - p1[3]
      local nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
      if ny < 0 then nx, ny, nz = -nx, -ny, -nz end
      local l = math.sqrt(nx * nx + ny * ny + nz * nz)
      nx, ny, nz = nx / l, ny / l, nz / l
      if faces(cam, p1[1], p1[2], p1[3], nx, ny, nz) then
        local sh = shade(nx, ny, nz)
        local up = (p1[2] / V.H)
        local streak = hash(o.s * 2 + sub, o.band * 3 + k, 1) < 0.25 and 0.85 or 1
        poly({ p1, p2, p3, p4 }, (64 + 30 * up) * sh * streak, (52 + 6 * up) * sh * streak, (50 + 2 * up) * sh * streak)
      end
    end
  end
end

local function drawCrater()
  local V = VOLCANO
  local n = 24
  -- the bowl's inside, then the glowing lava lake at the bottom
  for i = 0, n - 1 do
    local a0, a1 = i / n * math.pi * 2, (i + 1) / n * math.pi * 2
    local function P(a, r)
      local x, z = V.x + math.cos(a) * r, V.z + math.sin(a) * r
      return { x, coneHeight(x, z) + 0.02, z }
    end
    local q = { P(a0, V.crater), P(a1, V.crater), P(a1, V.crater * 0.7), P(a0, V.crater * 0.7) }
    poly(q, 70, 40, 34)
  end
  local pts = {}
  local y = coneHeight(V.x + V.crater * 0.72, V.z) + 0.05
  for i = 1, n do
    local a = i / n * math.pi * 2
    pts[i] = { V.x + math.cos(a) * V.crater * 0.72, y, V.z + math.sin(a) * V.crater * 0.72 }
  end
  local r, g, b = lavaColor(0.5, V.x, V.z)
  poly(pts, r, g, b)
  disc(V.x + math.sin(clock * 0.3) * 2, V.z + math.cos(clock * 0.4) * 2, V.crater * 0.35, y + 0.02, 16, 255, 230, 120)
end

function M.draw(o)
  local kind = o.kind
  if kind == "building" then drawBuilding(o.b)
  elseif kind == "lamp" then drawLamp(o.l)
  elseif kind == "signal" then drawSignal(o.s)
  elseif kind == "tree" then drawTree(o.t)
  elseif kind == "cone" then drawCone(o)
  elseif kind == "crater" then drawCrater()
  elseif kind == "pine" then drawPine(o.t)
  elseif kind == "hut" then drawHut()
  elseif kind == "dock" then drawDock()
  elseif kind == "sign" then drawSign()
  elseif kind == "slopeLava" then
    local p = o.river.pts
    local seg = { p[o.i], p[o.i + 1] }
    ribbon(seg, o.river.width * 1.2, coneHeight, function() return 40, 22, 18 end, nil, 0.12)
    ribbon(seg, o.river.width, coneHeight, function(_, t, cx, cz) return lavaColor(t, cx, cz) end, nil, 0.16)
  end
end

-- ---------------------------------------------------------------- after the world
-- (the normal view only): night / heat tint, then lights that glow
function M.drawPost(width, height)
  local m = M.current
  if m.tint then
    env.color(m.tint[1], m.tint[2], m.tint[3], m.tint[4])
    env.rect(0, 0, width, height)
  end
  local cam = env.camera
  if m.id == "city" and city then
    for _, l in ipairs(city.lights) do
      if dist2(l.x, l.z) < 90 * 90 then
        local hx, hz = l.x - l.dx * 1.6, l.z - l.dz * 1.6
        if env.sphereVisible(hx, 4.9, hz, 1) then glow(hx, 4.85, hz, 1.1, 255, 200, 110, 90) end
      end
    end
    for _, s in ipairs(city.signals) do
      if dist2(s.x, s.z) < 70 * 70 and env.sphereVisible(s.x, 4, s.z, 2) then
        local a, b2 = signalState(s)
        for k, dir in ipairs({ { 0, -1 }, { -1, 0 } }) do
          local state = k == 1 and a or b2
          local i = state == "red" and 1 or (state == "yellow" and 2 or 3)
          local c = LAMP[state]
          glow(s.x + dir[1] * 0.62, 5.2 - i * 0.55, s.z + dir[2] * 0.62, 0.45, c[1], c[2], c[3], 80)
        end
      end
    end
    for _, b in ipairs(city.buildings) do
      if b.antenna and math.floor(clock * 1.2 + b.seed) % 2 == 0 and env.sphereVisible(b.x, b.h + 9, b.z, 2) then
        glow(b.x, b.h + 9.2, b.z, 0.9, 255, 40, 30, 110)
      end
      if b.neon and dist2(b.x, b.z) < 120 * 120 and b.h > 8 then
        local hs = b.s * 0.5
        local side = ({ { 0, -1 }, { 0, 1 }, { -1, 0 }, { 1, 0 } })[b.neonSide]
        local u = 0.15
        local px, pz
        if b.neonSide == 1 then px, pz = b.x - hs + u * b.s, b.z - hs
        elseif b.neonSide == 2 then px, pz = b.x + hs - u * b.s, b.z + hs
        elseif b.neonSide == 3 then px, pz = b.x - hs, b.z + hs - u * b.s
        else px, pz = b.x + hs, b.z - hs + u * b.s end
        local x, z = px + side[1] * 0.45, pz + side[2] * 0.45
        if env.sphereVisible(x, 6.5, z, 3) then
          local n = b.neon
          local blink = (math.floor(clock * 2 + b.seed) % 7 == 0) and 0.3 or 1
          glow(x, 6.5, z, 2.6, n[1], n[2], n[3], 55 * blink)
        end
      end
    end
  elseif m.lava and volcano then
    -- the crater lights up the smoke above it
    local V = VOLCANO
    if env.sphereVisible(V.x, V.H + 4, V.z, 14) then
      glow(V.x, V.H + 3, V.z, 14 + 2 * math.sin(clock * 1.7), 255, 110, 30, 55)
    end
    for _, L in ipairs(volcano.lakes) do
      if dist2(L.x, L.z) < 120 * 120 and env.sphereVisible(L.x, 1, L.z, L.r) then
        glow(L.x, 1.2, L.z, L.r * 0.9, 255, 120, 30, 38)
      end
    end
  end
  local _ = cam
end

-- ---------------------------------------------------------------- every frame
-- hooks: { burnPlayer(amount), player = {x,y,z}, fx (the explosion effects),
--          damageAt(x, y, z, r, amount) }
function M.update(dt, hooks)
  clock = clock + dt
  local m = M.current
  if m.ice and hooks and hooks.fx then
    -- smoke from the hut's chimney
    M.smokeT = (M.smokeT or 0) - dt
    if M.smokeT <= 0 then
      M.smokeT = 0.3
      hooks.fx.puff(HUT.x + 0.8 + (rnd() - 0.5) * 0.2, 4.1, HUT.z + 0.5, 0.35, 5, 0.5, 1.0, 3)
    end
    return
  end
  if not (m.lava and volcano) then return end
  local fx = hooks and hooks.fx
  local V = VOLCANO
  -- smoke pouring out of the crater
  M.smokeT = (M.smokeT or 0) - dt
  if fx and M.smokeT <= 0 then
    M.smokeT = 0.1
    local a = rnd() * math.pi * 2
    fx.puff(V.x + math.cos(a) * 4, V.H + 1, V.z + math.sin(a) * 4, 4 + rnd() * 2.5, 12 + rnd() * 5, 0.55 + rnd() * 0.35,
      3.5 + rnd() * 2.5, 3.5)
  end
  -- embers drifting up off the lava near you
  M.emberT = (M.emberT or 0) - dt
  if fx and hooks.player and M.emberT <= 0 then
    M.emberT = 0.05
    local p = hooks.player
    for _ = 1, 3 do
      local x, z = p[1] + (rnd() - 0.5) * 60, p[3] + (rnd() - 0.5) * 60
      if M.lavaAt(x, z) then fx.ember(x, coneHeight(x, z) + 0.2, z) end
    end
  end
  -- now and then it erupts: lava bombs fly out
  M.eruptIn = (M.eruptIn or 8) - dt
  if fx and M.eruptIn <= 0 then
    M.eruptIn = 9 + rnd() * 9
    M.shakeT = 1.2
    for _ = 1, 10 do
      local a = rnd() * math.pi * 2
      local speed = 14 + rnd() * 16
      fx.bomb(V.x + math.cos(a) * 2, V.H + 1, V.z + math.sin(a) * 2, math.cos(a) * speed * 0.6, 18 + rnd() * 14,
        math.sin(a) * speed * 0.6, hooks.damageAt)
    end
    for _ = 1, 12 do
      fx.puff(V.x + (rnd() - 0.5) * 6, V.H + 2, V.z + (rnd() - 0.5) * 6, 3 + rnd() * 2, 6 + rnd() * 3, 0.75, 8 + rnd() * 5, 6)
    end
  end
  if M.shakeT then M.shakeT = M.shakeT - dt if M.shakeT <= 0 then M.shakeT = nil end end
end

function M.init(options)
  env = options
end

return M
