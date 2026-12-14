-- Spent shells on the ground: the shotgun throws one out of its port each
-- time it is pumped, and the revolver drops its empty cases when it reloads.
-- They fly, bounce, roll and stay lying on the ground.
--
--   shotgun   assets/model/shotgun_shells.glb - "Shotgun shells" by Fainclaw
--             (sketchfab.com/Fainclaw), CC-BY-4.0: its fired shell
--   revolver  assets/model/revolver_speedloader.glb - "Revolver Speedloader"
--             by BanditDragon (sketchfab.com/BanditDragon), CC-BY-4.0: one of
--             its six cartridges without the bullet (an empty case, open at
--             the front); the whole speedloader is also held in the
--             revolver's reload (weapon/gadgets.lua)
--
-- Physics (simple, cheap): gravity, bounces on the ground and on block tops,
-- side walls of blocks stop them, they tumble in the air and end up lying on
-- their side, rolling a little. At most MAX are kept: the oldest goes.
-- Near ones are drawn with more detail than far ones; past FAR none.

local C = { list = {} }
local env

local MAX, FAR, NEAR = 40, 18, 3
local GRAVITY = 11

local BRASS = { 0.86, 0.66, 0.32, 1 }
local LEAD = { 0.52, 0.52, 0.55, 1 } -- (the speedloader's bullets)

-- kind -> { near = triangles, far = triangles, half = half length, radius, textures }
local models = {}

-- Fewer triangles: corners closer than `cell` become one (keeps the
-- texture coordinates of each triangle).
local function simplify(tris, cell)
  local clusters, out, counted = {}, {}, {}
  local function pick(v)
    local key = math.floor(v[1] / cell) .. "," .. math.floor(v[2] / cell) .. "," .. math.floor(v[3] / cell)
    local c = clusters[key]
    if not c then c = { 0, 0, 0, n = 0 } clusters[key] = c end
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
  for _, c in pairs(clusters) do
    c[1], c[2], c[3] = c[1] / c.n, c[2] / c.n, c[3] / c.n
    c.n = nil
  end
  return out
end

-- Put a shell's triangles in its own space: its long line on z through the
-- middle, `length` metres long. axis: which file axis is the long one.
local function shape(tris, axis, length)
  local lo, hi = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
  for _, t in ipairs(tris) do
    for k = 1, 3 do
      local v = t[k]
      for i = 1, 3 do
        if v[i] < lo[i] then lo[i] = v[i] end
        if v[i] > hi[i] then hi[i] = v[i] end
      end
    end
  end
  local mid = { (lo[1] + hi[1]) * 0.5, (lo[2] + hi[2]) * 0.5, (lo[3] + hi[3]) * 0.5 }
  local s = length / (hi[axis] - lo[axis])
  local a, b = axis % 3 + 1, (axis + 1) % 3 + 1 -- the other two axes
  local made, out = {}, {}
  local function corner(v)
    local c = made[v]
    if not c then
      c = { (v[a] - mid[a]) * s, (v[b] - mid[b]) * s, (v[axis] - mid[axis]) * s }
      made[v] = c
    end
    return c
  end
  for _, t in ipairs(tris) do
    out[#out + 1] = { corner(t[1]), corner(t[2]), corner(t[3]), t[4], t[5], t[6], t[7], t[8], t[9] }
  end
  local radius = math.max(hi[a] - lo[a], hi[b] - lo[b]) * 0.5 * s
  return out, radius
end

-- as few triangles as `most` (or the nearest above): bigger cells until it fits
local function fewer(tris, length, most)
  local out = tris
  for parts = 40, 3, -1 do
    out = simplify(tris, length / parts)
    if #out <= most then break end
  end
  return out
end

-- (shells are only a few centimetres: little detail is needed, and many
-- can lie around at once)
local function makeModel(tris, axis, length, textures, near, far)
  if #tris == 0 then return nil end
  local shaped, radius = shape(tris, axis, length)
  return {
    near = fewer(shaped, length, near),
    far = fewer(shaped, length, far),
    half = length * 0.5, radius = radius, textures = textures,
  }
end

-- options: loadGLB(path, label, applyNodeTransforms), shotgunPath, revolverPath,
-- project(x, y, z) -> screen x, y, depth, drawTriangle(points, triangle, textures),
-- floor(x, z, y) -> ground height under (x, y, z), blocked(x, y, z) -> true
-- inside a wall, visible(x, y, z, radius), camera {x, y, z}
function C.init(options)
  env = options
  local loadGLB = options.loadGLB
  -- the fired shell is the file's first mesh; it is 7.6 units long on y
  local mesh, _, textures = loadGLB(options.shotgunPath, "shotgun shell", false)
  if mesh and #mesh > 0 then
    local fired, live = {}, {}
    for _, t in ipairs(mesh) do
      if t[8] == 0 then fired[#fired + 1] = t elseif t[8] == 1 then live[#live + 1] = t end
    end
    models.shotgun = makeModel(fired, 2, 0.075, textures, 120, 30)
    -- the unfired shell (mesh 1, closed at the front: 6.34 units long against
    -- the fired one's 7.58) - only shown in the shotgun's port, not dropped
    models.shotgunLive = makeModel(live, 2, 0.075 * 6.34 / 7.58, textures, 120, 30)
  end
  -- the speedloader: the cartridge at x -3.5..3.5, y 7..14 (it points to -z,
  -- the rim at z 19.4). The bullet's nose (z under -1.8) and the loader's
  -- ring round it (wider than the case) are left out.
  mesh, _, textures = loadGLB(options.revolverPath, "revolver case", false)
  if mesh and #mesh > 0 then
    local case = {}
    for _, t in ipairs(mesh) do
      local keep = true
      for k = 1, 3 do
        local v = t[k]
        local dx, dy = v[1] + 0.01, v[2] - 10.585
        if v[3] < -1.8 or dx * dx + dy * dy > 3.6 * 3.6 then keep = false break end
      end
      -- plain brass: in the speedloader the back half of each cartridge is
      -- hidden inside the loader and painted black there
      if keep then case[#case + 1] = { t[1], t[2], t[3], -1, t[5], t[6], t[7], t[8], BRASS } end
    end
    models.revolver = makeModel(case, 3, 0.038, nil, 80, 24)
    -- the whole speedloader for the revolver's reload (held, not dropped):
    -- the loader itself and its six rounds apart (the rounds stay in the
    -- cylinder). Its middle line on z, the rounds' rims at z 0 and their
    -- noses forward (+z), sized so the rounds sit in the revolver's cylinder.
    local SC = 0.0145 / 10.585
    local made = {}
    local function corner(v)
      local c = made[v]
      if not c then c = { v[1] * SC, v[2] * SC, (19.4 - v[3]) * SC } made[v] = c end
      return c
    end
    local body, rounds = {}, {}
    for _, t in ipairs(mesh) do
      local inRound = true
      for k = 1, 3 do
        local v = t[k]
        local a = math.atan2(v[2], v[1])
        local n = math.floor((a - math.pi / 2) / (math.pi / 3) + 0.5)
        local ca = math.pi / 2 + n * math.pi / 3
        local dx, dy = v[1] - math.cos(ca) * 10.585, v[2] - math.sin(ca) * 10.585
        if v[3] > 19.5 or dx * dx + dy * dy > 3.6 * 3.6 then inRound = false break end
      end
      local c1, c2, c3 = corner(t[1]), corner(t[2]), corner(t[3])
      if inRound then
        -- brass case, a grey lead nose
        local nose = math.min(t[1][3], t[2][3], t[3][3]) < -1.8
        rounds[#rounds + 1] = { c1, c2, c3, -1, t[5], t[6], t[7], t[8], nose and LEAD or BRASS }
      else
        body[#body + 1] = { c1, c2, c3, t[4], t[5], t[6], t[7], t[8], t[9] }
      end
    end
    local size = 30 * SC
    models.speedloader = { body = fewer(body, size, 420), rounds = fewer(rounds, size, 360),
      textures = textures, cull = 0 }
    print("Speedloader ready: " .. #models.speedloader.body .. " + " .. #models.speedloader.rounds .. " triangles")
  end
  for name, m in pairs(models) do -- (shotgunLive is the loaded shell seen in the port)
    if m.near then
    print("Casing model ready: " .. name .. " " .. #m.near .. " / " .. #m.far .. " triangles")
    end
  end
end

local rnd = math.random

-- A new spent shell at (x, y, z) flying with (vx, vy, vz).
function C.spawn(kind, x, y, z, vx, vy, vz, yaw)
  if not models[kind] then return end
  local list = C.list
  if #list >= MAX then table.remove(list, 1) end
  list[#list + 1] = {
    kind = kind, x = x, y = y, z = z, vx = vx, vy = vy, vz = vz,
    yaw = yaw or rnd() * 6.28, pitch = (rnd() - 0.5) * 0.6, roll = rnd() * 6.28,
    wy = (rnd() - 0.5) * 14, wp = (rnd() - 0.5) * 30, wr = (rnd() - 0.5) * 20,
    resting = false,
  }
end

function C.clear() C.list = {} end

-- a shell's model (near detail): { near = triangles in its own space - its
-- line on z, the brass end at -z - , half = half length, radius, textures }
function C.model(kind) return models[kind] end

-- the nearest lying-down angle (a shell is the same turned half round)
local function flatPitch(p) return math.floor(p / math.pi + 0.5) * math.pi end

function C.update(dt)
  if dt <= 0 then return end
  dt = math.min(dt, 0.05)
  for _, c in ipairs(C.list) do
    if not c.resting then
      local m = models[c.kind]
      c.vy = c.vy - GRAVITY * dt
      local nx, nz = c.x + c.vx * dt, c.z + c.vz * dt
      if env.blocked(nx, c.y, c.z) then c.vx = -c.vx * 0.3 c.wy = -c.wy else c.x = nx end
      if env.blocked(c.x, c.y, nz) then c.vz = -c.vz * 0.3 c.wy = -c.wy else c.z = nz end
      local oldY = c.y
      c.y = c.y + c.vy * dt
      c.yaw, c.pitch, c.roll = c.yaw + c.wy * dt, c.pitch + c.wp * dt, c.roll + c.wr * dt
      -- the lowest point of the tipped shell on the ground
      local low = c.y - (m.half * math.abs(math.sin(c.pitch)) + m.radius * math.abs(math.cos(c.pitch)))
      local floor = env.floor(c.x, c.z, oldY) -- (from where it was: a fast fall can't pass a block top)
      if low <= floor then
        c.y = c.y + (floor - low)
        if c.vy < 0 then
          local hit = -c.vy
          c.vy = hit > 0.8 and hit * 0.3 or 0
          c.vx, c.vz = c.vx * 0.65, c.vz * 0.65
          -- each bounce flips it about a little
          c.wp = c.wp * 0.4 + (rnd() - 0.5) * hit * 6
          c.wy = c.wy * 0.6 + (rnd() - 0.5) * hit * 4
        end
        if c.vy == 0 then
          -- lying: settles on its side, rolls along the ground and slows down
          local goal = flatPitch(c.pitch)
          c.pitch = c.pitch + (goal - c.pitch) * math.min(1, dt * 12)
          c.wp = c.wp * math.max(0, 1 - dt * 10)
          local fr = math.max(0, 1 - dt * 3.5)
          c.vx, c.vz = c.vx * fr, c.vz * fr
          c.wy = c.wy * math.max(0, 1 - dt * 5)
          -- rolling: sideways speed turns it round its own line
          local side = c.vx * math.cos(c.yaw) - c.vz * math.sin(c.yaw)
          c.wr = side / math.max(0.004, m.radius)
          if c.vx * c.vx + c.vz * c.vz < 0.0009 and math.abs(c.wy) < 0.2 then
            c.resting, c.pitch = true, goal
          end
        end
      end
      if c.y < -20 then c.resting = true end -- (fell off the world)
    end
  end
end

-- One draw-list entry per shell worth drawing: add(shell, depth along the view)
function C.collect(add)
  local cam = env.camera
  for _, c in ipairs(C.list) do
    local dx, dy, dz = c.x - cam.x, c.y - cam.y, c.z - cam.z
    if dx * dx + dy * dy + dz * dz < FAR * FAR and env.visible(c.x, c.y, c.z, 0.06) then
      local _, _, depth = env.project(c.x, c.y, c.z)
      if depth then add(c, depth) end
    end
  end
end

local placed = {}
function C.draw(c)
  local m = models[c.kind]
  if not m then return end
  local cam = env.camera
  local dx, dy, dz = c.x - cam.x, c.y - cam.y, c.z - cam.z
  local tris = (dx * dx + dy * dy + dz * dz < NEAR * NEAR) and m.near or m.far
  local cr, sr = math.cos(c.roll), math.sin(c.roll)
  local cp, sp = math.cos(c.pitch), math.sin(c.pitch)
  local cy, sy = math.cos(c.yaw), math.sin(c.yaw)
  local project, draw = env.project, env.drawTriangle
  -- each corner once: turn round its own line (roll), tip (pitch), turn (yaw)
  local function at(v)
    local p = placed[v]
    if p == nil then
      local x1, y1 = v[1] * cr - v[2] * sr, v[1] * sr + v[2] * cr
      local y2, z2 = y1 * cp - v[3] * sp, y1 * sp + v[3] * cp
      local sx, sy2, d = project(c.x + x1 * cy + z2 * sy, c.y + y2, c.z - x1 * sy + z2 * cy)
      p = sx and { sx, sy2, d } or false
      placed[v] = p
    end
    return p
  end
  for _, t in ipairs(tris) do
    local a, b, d = at(t[1]), at(t[2]), at(t[3])
    if a and b and d then draw({ a, b, d }, t, m.textures) end
  end
  for k in pairs(placed) do placed[k] = nil end
end

return C
