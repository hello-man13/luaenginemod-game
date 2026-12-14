-- Explosions for the mod's explosive barrel (no sound here: see M.SOUND in
-- weapon/sandbox.lua).
--
--   a white-hot flash ball, a rolling fireball that turns into black smoke,
--   a shockwave ring along the ground, burning barrel shards that tumble and
--   bounce, sparks and embers, little fires left on the ground and a scorch
--   mark that fades away slowly.
--
-- Everything is a camera-facing polygon (or a small 3D plate for the
-- shards) handed to the game's depth sorting through FX.visible / FX.draw.

local FX = {}
local env
local parts = {}   -- fire, smoke, spark, shard, core, ring, ground fire
local scorches = {}
local flashes = {}
local MAX_PARTS = 420
local GRAVITY = 9.8
local rnd = math.random

function FX.init(options) env = options end

local function add(p)
  if #parts >= MAX_PARTS then table.remove(parts, 1) end
  p.age = 0
  parts[#parts + 1] = p
  return p
end

local function ground(x, z) return ((env.hillAt or env.groundAt) and (env.hillAt or env.groundAt)(x, z)) or 0 end

local function randomDir(upBias)
  local x, y, z
  repeat
    x, y, z = rnd() * 2 - 1, rnd() * 2 - 1, rnd() * 2 - 1
  until x * x + y * y + z * z <= 1 and x * x + y * y + z * z > 0.01
  y = y + (upBias or 0)
  local l = math.sqrt(x * x + y * y + z * z)
  return x / l, y / l, z / l
end

-- The big one. r = blast radius (m)
function FX.explode(x, y, z, r)
  r = r or 6
  flashes[#flashes + 1] = { x = x, y = y, z = z, age = 0, r = r }
  -- 1. the flash ball
  add({ kind = "core", x = x, y = y, z = z, life = 0.22, size = r * 0.42 })
  -- 2. the fireball: hot puffs rushing out, slowing, rising, darkening
  for _ = 1, 22 do
    local dx, dy, dz = randomDir(0.6)
    local speed = 3 + rnd() * 6
    add({ kind = "fire", x = x + dx * 0.2, y = y + dy * 0.2, z = z + dz * 0.2,
      vx = dx * speed, vy = dy * speed + 1.5, vz = dz * speed,
      life = 0.7 + rnd() * 0.7, size = 0.5 + rnd() * 0.5, grow = 1.6 + rnd() * 1.2, seed = rnd() * 10,
      smokeAfter = true })
  end
  -- 3. a column of black smoke that rises and spreads
  for i = 1, 16 do
    local dx, _, dz = randomDir(0)
    add({ kind = "smoke", x = x + dx * 0.8, y = y + 0.3 + i * 0.12, z = z + dz * 0.8,
      vx = dx * 0.8, vy = 1.6 + rnd() * 1.6, vz = dz * 0.8, delay = 0.12 + rnd() * 0.35,
      life = 4 + rnd() * 3, size = 0.8 + rnd() * 0.6, grow = 2.2 + rnd() * 1.6, dark = 0.25 + rnd() * 0.3,
      seed = rnd() * 10 })
  end
  -- 4. sparks and embers
  for _ = 1, 46 do
    local dx, dy, dz = randomDir(0.5)
    local speed = 6 + rnd() * 14
    add({ kind = "spark", x = x, y = y, z = z, vx = dx * speed, vy = dy * speed + 2, vz = dz * speed,
      life = 0.5 + rnd() * 1.4, size = 0.025 + rnd() * 0.03, drag = 1.2 })
  end
  -- 5. the shockwave along the ground
  add({ kind = "ring", x = x, y = ground(x, z) + 0.04, z = z, life = 0.45, size = r * 1.4 })
  -- 6. a few small fires left burning on the ground
  for _ = 1, 4 do
    local a, d = rnd() * math.pi * 2, 0.4 + rnd() * r * 0.35
    local fx, fz = x + math.cos(a) * d, z + math.sin(a) * d
    add({ kind = "groundfire", x = fx, y = ground(fx, fz), z = fz, life = 3 + rnd() * 4, size = 0.25 + rnd() * 0.2,
      seed = rnd() * 10, emit = 0 })
  end
  -- 7. the scorch mark
  local gy = ground(x, z)
  if y - gy < r * 0.5 then
    local pts = {}
    local size = r * (0.32 + 0.12 * rnd())
    for i = 1, 14 do
      local a = i / 14 * math.pi * 2
      local d = size * (0.7 + rnd() * 0.45)
      pts[i] = { math.cos(a) * d, math.sin(a) * d }
    end
    scorches[#scorches + 1] = { x = x, z = z, pts = pts, age = 0, life = 30 }
    if #scorches > 12 then table.remove(scorches, 1) end
  end
end

-- the torn barrel: curved red plates (some with the yellow hazard band)
function FX.shards(x, y, z, radius, height, n, vx, vy, vz)
  for i = 1, n or 12 do
    local dx, dy, dz = randomDir(0.9)
    local speed = 7 + rnd() * 9
    local w, h = radius * (0.5 + rnd() * 0.7), height * (0.15 + rnd() * 0.3)
    local yellow = i % 4 == 0
    add({ kind = "shard", x = x + dx * radius, y = y + dy * height * 0.4, z = z + dz * radius,
      vx = dx * speed + (vx or 0), vy = dy * speed + 3 + (vy or 0), vz = dz * speed + (vz or 0),
      ax = rnd() * 6, ay = rnd() * 6, wx = (rnd() - 0.5) * 22, wy = (rnd() - 0.5) * 22,
      w = w, h = h, bend = 0.25 + rnd() * 0.35, life = 7 + rnd() * 4,
      r = yellow and 230 or 170, g = yellow and 180 or 30, b = yellow and 30 or 24,
      burning = rnd() < 0.6 and (1.5 + rnd() * 2.5) or 0, emit = 0 })
  end
end

-- a burning leak (a shot barrel): a jet of fire out of the hole
function FX.leak(x, y, z, dx, dy, dz, heat)
  local speed = 3 + rnd() * 2.5
  add({ kind = "fire", x = x, y = y, z = z,
    vx = dx * speed + (rnd() - 0.5) * 0.8, vy = dy * speed + 0.8 + rnd() * 0.5, vz = dz * speed + (rnd() - 0.5) * 0.8,
    life = 0.25 + rnd() * 0.2, size = 0.07 + 0.05 * heat, grow = 2.5, seed = rnd() * 10 })
  if rnd() < 0.35 then
    add({ kind = "smoke", x = x, y = y + 0.1, z = z, vx = dx, vy = 1.2, vz = dz, delay = 0.2,
      life = 1.4, size = 0.12, grow = 4, dark = 0.3, seed = rnd() * 10 })
  end
end

-- one puff of smoke (dark 0..1: how black; vy: how fast it rises)
function FX.puff(x, y, z, size, life, dark, vy, grow)
  add({ kind = "smoke", x = x, y = y, z = z, vx = (rnd() - 0.5) * 1.2, vy = vy or 1.5, vz = (rnd() - 0.5) * 1.2,
    life = life or 4, size = size or 1, grow = grow or 2, dark = dark or 0.4, seed = rnd() * 10 })
end

-- a glowing ember drifting up off lava
function FX.ember(x, y, z)
  add({ kind = "ember", x = x, y = y, z = z, vx = (rnd() - 0.5) * 0.6, vy = 1 + rnd() * 1.5, vz = (rnd() - 0.5) * 0.6,
    life = 1.5 + rnd() * 1.5, size = 0.03 + rnd() * 0.03, seed = rnd() * 10 })
end

-- a lava bomb thrown out of the volcano (onLand(x, y, z) when it hits)
function FX.bomb(x, y, z, vx, vy, vz, onLand)
  add({ kind = "bomb", x = x, y = y, z = z, vx = vx, vy = vy, vz = vz, life = 12, size = 0.35 + rnd() * 0.3,
    emit = 0, onLand = onLand, seed = rnd() * 10 })
end

-- a jet thruster's exhaust (along a, the nozzle's way; level 0..1; size k;
-- v: how fast the thruster itself moves)
function FX.jet(x, y, z, ax, ay, az, level, k, vx, vy, vz)
  for _ = 1, 2 do
    local speed = (9 + rnd() * 5) * (0.4 + 0.6 * level)
    local sx, sy, sz = (rnd() - 0.5) * 1.2, (rnd() - 0.5) * 1.2, (rnd() - 0.5) * 1.2
    add({ kind = "fire", x = x + ax * 0.6 * k, y = y + ay * 0.6 * k, z = z + az * 0.6 * k,
      vx = ax * speed + sx + vx * 0.5, vy = ay * speed + sy + vy * 0.5, vz = az * speed + sz + vz * 0.5,
      life = 0.16 + rnd() * 0.12, size = 0.1 * k * (0.5 + level), grow = 2.2, seed = rnd() * 10 })
  end
  if rnd() < 0.5 then
    local speed = 5 + rnd() * 3
    add({ kind = "smoke", x = x + ax * 1.8 * k, y = y + ay * 1.8 * k, z = z + az * 1.8 * k,
      vx = ax * speed + vx * 0.3, vy = ay * speed + 0.6, vz = az * speed + vz * 0.3,
      life = 1.2 + rnd() * 0.8, size = 0.18 * k, grow = 5, dark = 0.05 + rnd() * 0.15, seed = rnd() * 10 })
  end
  if rnd() < 0.25 * level then
    local speed = 10 + rnd() * 8
    add({ kind = "spark", x = x, y = y, z = z, vx = ax * speed + (rnd() - 0.5) * 3, vy = ay * speed + (rnd() - 0.5) * 3,
      vz = az * speed + (rnd() - 0.5) * 3, life = 0.3 + rnd() * 0.4, size = 0.018, drag = 1 })
  end
end

-- a flamethrower's stream: fast fire that slows, grows and rises
function FX.flame(x, y, z, dx, dy, dz, vx, vy, vz)
  for _ = 1, 3 do
    local speed = 15 + rnd() * 5
    local sx, sy, sz = (rnd() - 0.5) * 1.6, (rnd() - 0.5) * 1.6, (rnd() - 0.5) * 1.6
    add({ kind = "fire", x = x + dx * 0.1, y = y + dy * 0.1, z = z + dz * 0.1,
      vx = dx * speed + sx + vx, vy = dy * speed + sy + vy, vz = dz * speed + sz + vz,
      life = 0.5 + rnd() * 0.25, size = 0.05 + rnd() * 0.04, grow = 4 + rnd() * 2, seed = rnd() * 10,
      drag = 1.4, smokeAfter = rnd() < 0.25 })
  end
end

-- a little fire left burning where the flame hits
function FX.burnSpot(x, y, z)
  add({ kind = "groundfire", x = x, y = y, z = z, life = 1.5 + rnd() * 2, size = 0.2 + rnd() * 0.2, seed = rnd() * 10,
    emit = 0 })
end

-- drops of paint flying off a paintball splat (colour r, g, b)
function FX.paint(x, y, z, r, g, b, nx, ny, nz)
  for _ = 1, 8 do
    local dx, dy, dz = randomDir(0.3)
    if dx * nx + dy * ny + dz * nz < 0 then dx, dy, dz = -dx, -dy, -dz end
    local speed = 2 + rnd() * 4
    add({ kind = "paint", x = x, y = y, z = z, vx = dx * speed, vy = dy * speed, vz = dz * speed,
      life = 0.4 + rnd() * 0.4, size = 0.025 + rnd() * 0.02, r = r, g = g, b = b })
  end
end

-- a lit fuse: sparks spitting out of its tip
function FX.fuseSparks(x, y, z)
  for _ = 1, 2 do
    local dx, dy, dz = randomDir(1.2)
    local speed = 1.5 + rnd() * 2
    add({ kind = "spark", x = x, y = y, z = z, vx = dx * speed, vy = dy * speed, vz = dz * speed,
      life = 0.2 + rnd() * 0.3, size = 0.012, drag = 2 })
  end
end

function FX.update(dt)
  for i = #flashes, 1, -1 do
    local f = flashes[i]
    f.age = f.age + dt
    if f.age > 0.5 then table.remove(flashes, i) end
  end
  for i = #scorches, 1, -1 do
    local s = scorches[i]
    s.age = s.age + dt
    if s.age > s.life then table.remove(scorches, i) end
  end
  local i = 1
  while i <= #parts do
    local p = parts[i]
    if p.delay and p.delay > 0 then
      p.delay = p.delay - dt
    else
      p.age = p.age + dt
    end
    local kind = p.kind
    if kind == "fire" or kind == "smoke" then
      local k = p.drag or (kind == "fire" and 3.2 or 1.1)
      local keep = math.max(0, 1 - k * dt)
      p.vx, p.vy, p.vz = p.vx * keep, p.vy * keep + (kind == "fire" and 2.4 or 0.4) * dt, p.vz * keep
      p.x, p.y, p.z = p.x + p.vx * dt, p.y + p.vy * dt, p.z + p.vz * dt
      local g = ground(p.x, p.z)
      if p.y < g + 0.1 then p.y = g + 0.1 p.vy = math.abs(p.vy) * 0.3 end
      if kind == "fire" and p.smokeAfter and p.age > p.life * 0.75 and not p.smoked then
        p.smoked = true
        add({ kind = "smoke", x = p.x, y = p.y, z = p.z, vx = p.vx * 0.5, vy = 1.2 + rnd(), vz = p.vz * 0.5,
          life = 2.5 + rnd() * 2.5, size = p.size * (1 + p.grow) * 0.7, grow = 1.4, dark = 0.15 + rnd() * 0.2,
          seed = rnd() * 10 })
      end
    elseif kind == "spark" or kind == "paint" then
      local keep = math.max(0, 1 - (p.drag or 1) * dt)
      p.px, p.py, p.pz = p.x, p.y, p.z
      p.vx, p.vy, p.vz = p.vx * keep, p.vy * keep - GRAVITY * dt, p.vz * keep
      p.x, p.y, p.z = p.x + p.vx * dt, p.y + p.vy * dt, p.z + p.vz * dt
      local g = ground(p.x, p.z)
      if p.y < g then p.y = g p.vy = -p.vy * 0.35 p.vx, p.vz = p.vx * 0.5, p.vz * 0.5 end
    elseif kind == "shard" then
      p.vy = p.vy - GRAVITY * dt
      local keep = math.max(0, 1 - 0.25 * dt)
      p.vx, p.vz = p.vx * keep, p.vz * keep
      p.x, p.y, p.z = p.x + p.vx * dt, p.y + p.vy * dt, p.z + p.vz * dt
      p.ax, p.ay = p.ax + p.wx * dt, p.ay + p.wy * dt
      local g = ground(p.x, p.z) + 0.03
      if p.y < g then
        p.y = g
        if p.vy < -1.5 then
          p.vy = -p.vy * 0.3
          p.wx, p.wy = p.wx * 0.5 + (rnd() - 0.5) * 4, p.wy * 0.5
        else
          p.vy = 0
          p.wx, p.wy = p.wx * 0.85, p.wy * 0.85
          -- settles flat
          p.ax = p.ax + (math.floor(p.ax / math.pi + 0.5) * math.pi - p.ax) * math.min(1, 6 * dt)
        end
        p.vx, p.vz = p.vx * 0.9, p.vz * 0.9
      end
      if p.burning > 0 then
        p.burning = p.burning - dt
        p.emit = p.emit - dt
        if p.emit <= 0 then
          p.emit = 0.05
          add({ kind = "fire", x = p.x, y = p.y + 0.03, z = p.z, vx = (rnd() - 0.5) * 0.4, vy = 0.8, vz = (rnd() - 0.5) * 0.4,
            life = 0.35, size = 0.07, grow = 2, seed = rnd() * 10 })
          if rnd() < 0.3 then
            add({ kind = "smoke", x = p.x, y = p.y + 0.1, z = p.z, vx = 0, vy = 1, vz = 0, life = 1.5, size = 0.1,
              grow = 4, dark = 0.2, seed = rnd() * 10 })
          end
        end
      end
    elseif kind == "ember" then
      p.x = p.x + (p.vx + math.sin(p.age * 3 + p.seed) * 0.4) * dt
      p.y, p.z = p.y + p.vy * dt, p.z + p.vz * dt
    elseif kind == "bomb" then
      p.vy = p.vy - GRAVITY * dt
      p.x, p.y, p.z = p.x + p.vx * dt, p.y + p.vy * dt, p.z + p.vz * dt
      p.emit = p.emit - dt
      if p.emit <= 0 then
        p.emit = 0.035
        add({ kind = "fire", x = p.x, y = p.y, z = p.z, vx = 0, vy = 0.5, vz = 0, life = 0.4, size = p.size * 0.8,
          grow = 1.2, seed = rnd() * 10 })
        add({ kind = "smoke", x = p.x, y = p.y, z = p.z, vx = 0, vy = 0.6, vz = 0, life = 2.2, size = p.size * 0.8,
          grow = 2.5, dark = 0.55, seed = rnd() * 10 })
      end
      local g = ground(p.x, p.z)
      if p.y < g + p.size and p.vy < 0 then
        -- it lands: a splash of fire, a small scorch, a little fire left burning
        for _ = 1, 8 do
          local dx, dy, dz = randomDir(0.8)
          add({ kind = "fire", x = p.x, y = g + 0.2, z = p.z, vx = dx * 3, vy = dy * 3 + 1, vz = dz * 3, life = 0.5 + rnd() * 0.4,
            size = 0.25, grow = 2, seed = rnd() * 10 })
        end
        for _ = 1, 14 do
          local dx, dy, dz = randomDir(1)
          local sp = 4 + rnd() * 6
          add({ kind = "spark", x = p.x, y = g + 0.2, z = p.z, vx = dx * sp, vy = dy * sp, vz = dz * sp, life = 0.4 + rnd() * 0.6,
            size = 0.025, drag = 1.5 })
        end
        add({ kind = "groundfire", x = p.x, y = g, z = p.z, life = 4 + rnd() * 3, size = 0.35, seed = rnd() * 10, emit = 0 })
        local pts = {}
        for i = 1, 10 do
          local a = i / 10 * math.pi * 2
          local d = 1.2 * (0.7 + rnd() * 0.5)
          pts[i] = { math.cos(a) * d, math.sin(a) * d }
        end
        scorches[#scorches + 1] = { x = p.x, z = p.z, pts = pts, age = 0, life = 20 }
        if #scorches > 24 then table.remove(scorches, 1) end
        if p.onLand then p.onLand(p.x, g, p.z, 2.5, 30) end
        p.age = p.life + 1
      end
    elseif kind == "groundfire" then
      p.emit = p.emit - dt
      if p.emit <= 0 and p.age < p.life - 0.3 then
        p.emit = 0.07
        add({ kind = "fire", x = p.x + (rnd() - 0.5) * p.size, y = p.y + 0.05, z = p.z + (rnd() - 0.5) * p.size,
          vx = (rnd() - 0.5) * 0.3, vy = 1 + rnd() * 0.6, vz = (rnd() - 0.5) * 0.3, life = 0.45, size = p.size * 0.5,
          grow = 1.2, seed = rnd() * 10 })
        if rnd() < 0.25 then
          add({ kind = "smoke", x = p.x, y = p.y + 0.4, z = p.z, vx = 0, vy = 1.2, vz = 0, life = 2, size = 0.2,
            grow = 3, dark = 0.25, seed = rnd() * 10 })
        end
      end
    end
    if p.age > p.life then table.remove(parts, i) else i = i + 1 end
  end
end

-- How bright the screen flashes for the camera (0..1)
function FX.flash()
  local cam = env.camera
  local best = 0
  for _, f in ipairs(flashes) do
    local dx, dy, dz = f.x - cam.x, f.y - cam.y, f.z - cam.z
    local d = math.sqrt(dx * dx + dy * dy + dz * dz)
    local near = math.max(0, 1 - d / (f.r * 6))
    best = math.max(best, near * math.max(0, 1 - f.age / 0.45))
  end
  return best
end

-- How hard the camera shakes (m)
function FX.shake()
  local cam = env.camera
  local best = 0
  for _, f in ipairs(flashes) do
    local dx, dy, dz = f.x - cam.x, f.y - cam.y, f.z - cam.z
    local d = math.sqrt(dx * dx + dy * dy + dz * dz)
    best = math.max(best, math.max(0, 1 - d / (f.r * 5)) * math.max(0, 1 - f.age / 0.5))
  end
  return best
end

function FX.count() return #parts end

-- Into the game's sorted list (far to near): { part, depth }
function FX.visible(list)
  for _, p in ipairs(parts) do
    if not (p.delay and p.delay > 0) and p.kind ~= "groundfire" then
      local r = (p.size or 0.5) * 4 + 1
      if env.sphereVisible(p.x, p.y, p.z, r) then
        local _, _, depth = env.rotatePoint(p.x, p.y, p.z)
        list[#list + 1] = { p, depth }
      end
    end
  end
end

-- camera right / up (for polygons that face the camera)
local function cameraAxes()
  local cam = env.camera
  local cy, sy, cp, sp = math.cos(cam.yaw), math.sin(cam.yaw), math.cos(cam.pitch or 0), math.sin(cam.pitch or 0)
  return { cy, 0, -sy }, { -sy * sp, cp, -cy * sp }
end

local function blob(p, radius, sides, r, g, b, a, wobble)
  local R, U = cameraAxes()
  local pts = {}
  for i = 1, sides do
    local ang = i / sides * math.pi * 2
    local w = 1 + (wobble or 0) * math.sin(ang * 3 + (p.seed or 0) + p.age * 4)
    local c, s = math.cos(ang) * radius * w, math.sin(ang) * radius * w
    pts[i] = { p.x + R[1] * c + U[1] * s, p.y + R[2] * c + U[2] * s, p.z + R[3] * c + U[3] * s }
  end
  env.fillPolygon(pts, math.floor(r), math.floor(g), math.floor(b), math.floor(a))
end

local function clamp255(v) return math.max(0, math.min(255, v)) end

function FX.draw(p)
  local t = p.age / p.life
  local kind = p.kind
  if kind == "core" then
    local s = p.size * (0.4 + 1.6 * math.sqrt(t))
    blob(p, s * 1.25, 14, 255, 180, 60, 120 * (1 - t))
    blob(p, s, 14, 255, 240, 200, 255 * (1 - t))
    blob(p, s * 0.55, 12, 255, 255, 255, 255 * (1 - t))
  elseif kind == "fire" then
    local s = p.size * (1 + p.grow * math.sqrt(t))
    -- white-yellow -> orange -> deep red -> dark
    local r, g, b
    if t < 0.2 then
      local k = t / 0.2
      r, g, b = 255, 245 - 70 * k, 190 - 150 * k
    elseif t < 0.6 then
      local k = (t - 0.2) / 0.4
      r, g, b = 255 - 30 * k, 175 - 110 * k, 40 - 20 * k
    else
      local k = (t - 0.6) / 0.4
      r, g, b = 225 - 160 * k, 65 - 35 * k, 20
    end
    local a = 255 * (t < 0.7 and 1 or (1 - (t - 0.7) / 0.3))
    blob(p, s * 1.18, 10, r * 0.8, g * 0.5, b * 0.4, a * 0.45, 0.12)
    blob(p, s, 10, r, g, b, a, 0.15)
    if t < 0.45 then blob(p, s * 0.5, 8, 255, clamp255(g + 60), clamp255(b + 80), a * (1 - t / 0.45), 0.1) end
  elseif kind == "smoke" then
    local s = p.size * (1 + p.grow * math.sqrt(t))
    local v = 40 + 90 * (1 - p.dark) + 30 * t
    local a = 190 * math.min(1, p.age * 4) * (1 - t)
    blob(p, s, 10, v, v, v * 1.03, a, 0.1)
  elseif kind == "paint" then
    local tail = 0.03
    local tx, ty, tz = p.x - p.vx * tail, p.y - p.vy * tail, p.z - p.vz * tail
    local R, U = cameraAxes()
    local w = p.size
    for _, o in ipairs({ R, U }) do
      local ox, oy, oz = o[1] * w, o[2] * w, o[3] * w
      env.fillPolygon({ { tx + ox, ty + oy, tz + oz }, { tx - ox, ty - oy, tz - oz },
        { p.x - ox, p.y - oy, p.z - oz }, { p.x + ox, p.y + oy, p.z + oz } }, p.r, p.g, p.b, 255)
    end
  elseif kind == "spark" then
    -- a short glowing streak along its flight (two crossed strips)
    local tail = 0.035
    local tx, ty, tz = p.x - p.vx * tail, p.y - p.vy * tail, p.z - p.vz * tail
    local R, U = cameraAxes()
    local w = p.size
    local hot = 1 - t
    local r, g, b, a = 255, math.floor(150 + 100 * hot), math.floor(60 + 140 * hot * hot), math.floor(255 * math.min(1, hot * 1.5))
    for _, o in ipairs({ R, U }) do
      local ox, oy, oz = o[1] * w, o[2] * w, o[3] * w
      env.fillPolygon({ { tx + ox, ty + oy, tz + oz }, { tx - ox, ty - oy, tz - oz },
        { p.x - ox, p.y - oy, p.z - oz }, { p.x + ox, p.y + oy, p.z + oz } }, r, g, b, a)
    end
  elseif kind == "shard" then
    -- a bent plate turning in the air
    local ca, sa, cb, sb = math.cos(p.ax), math.sin(p.ax), math.cos(p.ay), math.sin(p.ay)
    local ux, uy, uz = cb, 0, -sb                     -- along its width
    local vx, vy, vz = sb * sa, ca, cb * sa             -- along its height
    local nx, ny, nz = uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx
    local fade = t > 0.85 and (1 - (t - 0.85) / 0.15) or 1
    local heat = p.burning > 0 and 0.35 or 0
    for side = -1, 1, 2 do
      local bend = p.bend * side
      local x0, y0, z0 = p.x + nx * bend * p.w * 0.5, p.y + ny * bend * p.w * 0.5, p.z + nz * bend * p.w * 0.5
      local ex, ey, ez = ux * p.w * 0.5 * side, uy * p.w * 0.5 * side, uz * p.w * 0.5 * side
      local hx, hy, hz = vx * p.h * 0.5, vy * p.h * 0.5, vz * p.h * 0.5
      local shade = 0.55 + 0.45 * math.abs(ny * 0.8 + nx * 0.45)
      env.fillPolygon({ { p.x + hx, p.y + hy, p.z + hz }, { p.x - hx, p.y - hy, p.z - hz },
        { x0 + ex - hx, y0 + ey - hy, z0 + ez - hz }, { x0 + ex + hx, y0 + ey + hy, z0 + ez + hz } },
        clamp255(math.floor(p.r * shade * (1 - heat) + 255 * heat)), clamp255(math.floor(p.g * shade * (1 - heat) + 120 * heat)),
        clamp255(math.floor(p.b * shade)), math.floor(255 * fade))
    end
  elseif kind == "ember" then
    local fade = 1 - t
    local flick = 0.7 + 0.3 * math.sin(p.age * 20 + p.seed)
    blob(p, p.size, 5, 255, 150 * flick, 40, 255 * fade)
  elseif kind == "bomb" then
    blob(p, p.size * 1.6, 10, 255, 110, 30, 90)
    blob(p, p.size, 8, 70, 30, 22, 255, 0.2)
    blob(p, p.size * 0.6, 8, 255, 170, 60, 255, 0.25)
  elseif kind == "ring" then
    local radius = p.size * math.sqrt(t)
    local width = 0.25 + 0.6 * t
    local a = 200 * (1 - t)
    local n = 28
    for i = 0, n - 1 do
      local a1, a2 = i / n * math.pi * 2, (i + 1) / n * math.pi * 2
      local c1, s1, c2, s2 = math.cos(a1), math.sin(a1), math.cos(a2), math.sin(a2)
      local r1, r2 = radius, radius + width
      env.fillPolygon({ { p.x + c1 * r1, p.y, p.z + s1 * r1 }, { p.x + c2 * r1, p.y, p.z + s2 * r1 },
        { p.x + c2 * r2, p.y + 0.02, p.z + s2 * r2 }, { p.x + c1 * r2, p.y + 0.02, p.z + s1 * r2 } },
        255, 235, 200, math.floor(a))
    end
  end
end

-- scorch marks (with the shadows: on the ground, under everything)
function FX.drawGround()
  for _, s in ipairs(scorches) do
    local fade = math.min(1, (s.life - s.age) / 6)
    local gy = ground(s.x, s.z) + 0.015
    local outer, inner = {}, {}
    for i, q in ipairs(s.pts) do
      outer[i] = { s.x + q[1], gy, s.z + q[2] }
      inner[i] = { s.x + q[1] * 0.55, gy + 0.003, s.z + q[2] * 0.55 }
    end
    env.fillPolygon(outer, 30, 26, 24, math.floor(150 * fade))
    env.fillPolygon(inner, 14, 12, 12, math.floor(200 * fade))
    -- embers glowing in it for a while
    if s.age < 6 then
      local glow = (1 - s.age / 6) * (0.6 + 0.4 * math.sin(s.age * 7))
      local ember = {}
      for i, q in ipairs(s.pts) do ember[i] = { s.x + q[1] * 0.18, gy + 0.006, s.z + q[2] * 0.18 } end
      env.fillPolygon(ember, 255, 110, 30, math.floor(200 * glow))
    end
  end
end

function FX.clear()
  for k = #parts, 1, -1 do parts[k] = nil end
  for k = #scorches, 1, -1 do scorches[k] = nil end
  for k = #flashes, 1, -1 do flashes[k] = nil end
end

return FX
