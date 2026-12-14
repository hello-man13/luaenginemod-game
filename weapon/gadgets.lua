-- Four extra weapons (taken out with the weapon picker, weapon/weapon_menu.lua):
--
--   6 FLAMETHROWER    hold LEFT: a stream of fire (about 9 m). Burns the
--                     enemy, sets props alight (they burn away), cooks
--                     barrels, pops balloons. Uses fuel; it refills.
--   7 ROCKET LAUNCHER LEFT: fires the rocket loaded INSIDE the tube (only its
--                     long nose sticks out of the front). It speeds up, leaves
--                     smoke and blows up what it hits. Reloads by itself.
--   8 PAINT GUN       LEFT: paintballs (hold for more). They paint the ground,
--                     props, blocks and physics cubes. RIGHT: next colour.
--   9 SPIKE SHIELD    RIGHT: hold it up (you take a quarter of the damage).
--                     LEFT: bash - hurts and shoves the enemy, knocks props.
--   REVOLVER (slot 3) LEFT: a strong shot (6 in the cylinder, it turns after
--                     each one). R: reload (it also reloads by itself):
--                     the cylinder swings out to the left, the empty cases
--                     fall out, a speedloader pushes all six rounds in, then
--                     it swings back and spins.
--   SHOTGUN (slot 3)  LEFT: 8 pellets in a cone, then you pump it. RIGHT: both
--                     shells at once (16 pellets, 100 damage when all hit),
--                     then a slow 1.3 s pump.
--                     It holds 8. R: load shells one by one from your spare
--                     ones (a click stops loading and fires). Spare shells:
--                     up to 125, 25 from each SHOTGUN SHELLS box (Q menu:
--                     walk over it). Each pump throws the spent shell(s) out
--                     of the port.
--
-- No sounds here: put your own files at the paths in G.SOUND.
--
-- The first-person models are built from boxes and cylinders in front of
-- the camera (x right, y up, z forward, metres), sorted far to near.

local G = {}
local env
-- Controller gun mode (env.gunMode): reloads and the shotgun's pump are done
-- by hand. The pump waits after a shot: pulled back (the shell flies out),
-- then pushed forward (G.pump).
local function handMode() return env.gunMode ~= nil and env.gunMode() end
-- What you hold (and your arms holding it) gets its own layer: depths
-- squeezed to this fraction, so it is always in front of the world (it never
-- sinks into a wall) and the depth buffer still sorts its parts and your
-- hands among themselves. (0.8 m away -> 0.04, nearer than any world surface,
-- which starts at 0.05.)
G.VIEW_DEPTH = 0.05
local clock = 0
G.active = nil -- "flamethrower", "rocket", "paint", "shield", "revolver", "shotgun" or nil

G.SOUND = {
  flame = "assets/weapon(sound)/flamethrower-start.wav",    -- the flamethrower lights (2.43 s)
  flameLoop = "assets/weapon(sound)/flamethrower-loop.wav", -- then the flame loops while you hold
  rocket = "assets/weapon(sound)/rpg-launch.wav",            -- the launch (start of rpgshoot.wav)
  rocketFlight = "assets/weapon(sound)/rpg-flight-loop.wav", -- loops while a rocket flies (rest of it)
  reload = "assets/weapon(sound)/close ammo.wav",
  paint = "assets/sound/paint/shot.wav", -- (no file yet)
  splat = "assets/weapon(sound)/grass step.wav",       -- a paintball hits
  bash = "assets/weapon(sound)/metal clang.mp3",
  revolver = "assets/weapon(sound)/revolver/revolver shoot.mp3",
  revolverReload = "assets/weapon(sound)/revolver/revolver reload.mp3",
  shotgun = "assets/weapon(sound)/shotgun/shotgun shoot.mp3",
  pump = "assets/weapon(sound)/shotgun/pump.mp3",
  shell = "assets/weapon(sound)/shotgun/shotgun shell reload.mp3",
  dryFire = "assets/weapon(sound)/shotgun/dry fire.wav", -- (click: fired, but nothing to fire - pump it!)
}

local SLOTS = {
  { id = "flamethrower", key = 35, label = "FLAMETHROWER" },
  { id = "rocket", key = 36, label = "ROCKET LAUNCHER" },
  { id = "paint", key = 37, label = "PAINT GUN" },
  { id = "shield", key = 38, label = "SPIKE SHIELD" },
  { id = "revolver", label = "REVOLVER" },
  { id = "shotgun", label = "SHOTGUN" },
}
-- revolver and shotgun numbers
-- (timed to the sounds: revolver reload 3.4 s, pump 0.9 s, one shell 0.6 s)
local REV = { ammo = 6, damage = 25, range = 60, cool = 0.42, reload = 3.3,
  -- the reload, in seconds: the cylinder swings out to the left, the empty
  -- cases drop, a speedloader pushes all six rounds in, it swings back and spins
  out = 0.4, drop = 0.5, comeIn = 0.8, line = 1.4, loaded = 1.75, away = 2.2, shut = 2.55, spun = 3.3 }
local SG = { ammo = 8, reserveMax = 125, boxShells = 25, pellets = 8, damage = 6, range = 30, spread = 0.065, pumpAt = 0.12, pump = 0.6, shell = 0.58,
  doublePump = 1.3, doubleDamage = 100 / 16, -- right click: two shells at once (all 16 pellets: 100), then a slow 1.3 s pump
  ejectAt = 0.5 } -- (part of the pump: pulled all the way back, the fired shell flies out)
local PAINT = { { 230, 40, 50 }, { 40, 120, 235 }, { 250, 200, 40 }, { 60, 195, 90 }, { 230, 90, 200 },
  { 250, 130, 30 }, { 245, 245, 245 }, { 30, 30, 34 } }

local st = {
  fuel = 100, firing = false, heat = 0, -- flamethrower
  loaded = true, reload = 0, nose = 1, kick = 0, -- rocket launcher
  color = 1, cooldown = 0, -- paint gun
  raise = 0, bash = -1, bashDone = false, bashCool = 0, -- spike shield
  keyWas = {}, leftWas = false, rightWas = false, enemyBurn = 0, sway = 0,
  rv = { ammo = 6, cool = 0, spin = 0, spinGoal = 0, reload = -1, flash = 0, auto = -1, spent = 0 }, -- revolver
  sg = { ammo = 8, reserve = 0, pump = -1, load = -1, loadEmpty = false, flash = 0, pumpLen = 0.6, spentCount = 0 }, -- shotgun (reserve: spare shells, from shell boxes)
  rWas = false,
}
local splats = {} -- paint on the ground: { x, z, y, pts, r, g, b }
local MAX_SPLATS = 260
local rnd = math.random

local function play(name) if env.playFile and G.SOUND[name] then env.playFile(G.SOUND[name]) end end
local function say(text, t) if env.say then env.say(text, t) end end
-- (shotgun shells: a message in the middle of the screen, see main.lua)
local function notice(text) if env.notice then env.notice(text) end end
-- a hint ("LEFT: FIRE"): with a controller its buttons instead (main.lua)
local function hint(text, x, y, scale, r, g, b)
  if not (env.hint and env.hint(text, x, y, scale, r, g, b)) then env.text(text, x, y, scale, r, g, b) end
end

-- ---------------------------------------------------------------- the camera
local function basis()
  local cam = env.camera
  local cy, sy = math.cos(cam.yaw), math.sin(cam.yaw)
  local cp, sp = math.cos(cam.pitch or 0), math.sin(cam.pitch or 0)
  return { sy * cp, sp, cy * cp }, { cy, 0, -sy }, { -sy * sp, cp, -cy * sp }
end
-- a point in front of the camera (view space) in the world
local function toWorld(x, y, z)
  local cam = env.camera
  local f, r, u = basis()
  return cam.x + r[1] * x + u[1] * y + f[1] * z, cam.y + r[2] * x + u[2] * y + f[2] * z,
    cam.z + r[3] * x + u[3] * y + f[3] * z
end

-- ---------------------------------------------------------------- building a view model
-- polygons are collected in view space, then drawn far to near
local polys, npoly = {}, 0
local R = { 1, 0, 0, 0, 1, 0, 0, 0, 1 } -- the model's turn (row by row)
local O = { 0, 0, 0 }                   -- and where it is
local LIGHT = { -0.35, 0.75, -0.56 }

local iconTurn -- drawing a picture for the weapon picker: { pitch, yaw, roll }
local function setFrame(ox, oy, oz, pitch, yaw, roll)
  if iconTurn then -- (a picture: the same turn every time, a little way in front)
    ox, oy, oz, pitch, yaw, roll = 0, 0, 3, iconTurn[1], iconTurn[2], iconTurn[3]
  end
  local cp, sp = math.cos(pitch), math.sin(pitch)
  local cy, sy = math.cos(yaw), math.sin(yaw)
  local cr, sr = math.cos(roll), math.sin(roll)
  -- yaw (round y) * pitch (round x, nose up when positive) * roll (round z)
  local Ry = { cy, 0, sy, 0, 1, 0, -sy, 0, cy }
  local Rx = { 1, 0, 0, 0, cp, sp, 0, -sp, cp }
  local Rz = { cr, -sr, 0, sr, cr, 0, 0, 0, 1 }
  local function mul(a, b)
    local o = {}
    for i = 0, 2 do
      for j = 1, 3 do o[i * 3 + j] = a[i * 3 + 1] * b[j] + a[i * 3 + 2] * b[3 + j] + a[i * 3 + 3] * b[6 + j] end
    end
    return o
  end
  R = mul(mul(Ry, Rx), Rz)
  O[1], O[2], O[3] = ox, oy, oz
end
local function tp(x, y, z)
  return O[1] + R[1] * x + R[2] * y + R[3] * z, O[2] + R[4] * x + R[5] * y + R[6] * z,
    O[3] + R[7] * x + R[8] * y + R[9] * z
end
local function tn(x, y, z)
  return R[1] * x + R[2] * y + R[3] * z, R[4] * x + R[5] * y + R[6] * z, R[7] * x + R[8] * y + R[9] * z
end

-- a face (model space points), seen only from the side its normal points to
local vrMap, vrTurn -- (Desk VR: a gadget held by a hand, see G.vrDraw)
local function face(pts, nx, ny, nz, r, g, b, a, glow)
  local vx, vy, vz = tn(nx, ny, nz)
  if vrTurn then vx, vy, vz = vrTurn(vx, vy, vz) end
  local v = {}
  local cx, cy, cz = 0, 0, 0
  for i, p in ipairs(pts) do
    local x, y, z = tp(p[1], p[2], p[3])
    if vrMap then x, y, z = vrMap(x, y, z) end
    v[i] = { x, y, z }
    cx, cy, cz = cx + x, cy + y, cz + z
  end
  local n = #pts
  cx, cy, cz = cx / n, cy / n, cz / n
  local inside = 1
  if nx ~= 0 or ny ~= 0 or nz ~= 0 then
    if vx * cx + vy * cy + vz * cz >= 0 then
      -- its back. In Desk VR you can look into an open tube from behind
      -- (the rocket launcher): its inside is drawn, darker
      if not vrMap then return end
      vx, vy, vz, inside = -vx, -vy, -vz, 0.5
    end
  end
  local sh = inside * (glow and 1 or (0.5 + 0.5 * math.max(0, vx * LIGHT[1] + vy * LIGHT[2] + vz * LIGHT[3])))
  npoly = npoly + 1
  local p = polys[npoly]
  if not p then p = {} polys[npoly] = p end
  p.v, p.d = v, cx * cx + cy * cy + cz * cz
  p.r, p.g, p.b, p.a = math.min(255, r * sh), math.min(255, g * sh), math.min(255, b * sh), a
end

local function box(cx, cy, cz, hx, hy, hz, c, a, glow)
  local r, g, b = c[1], c[2], c[3]
  local x0, x1, y0, y1, z0, z1 = cx - hx, cx + hx, cy - hy, cy + hy, cz - hz, cz + hz
  face({ { x1, y0, z0 }, { x1, y1, z0 }, { x1, y1, z1 }, { x1, y0, z1 } }, 1, 0, 0, r, g, b, a, glow)
  face({ { x0, y0, z0 }, { x0, y0, z1 }, { x0, y1, z1 }, { x0, y1, z0 } }, -1, 0, 0, r, g, b, a, glow)
  face({ { x0, y1, z0 }, { x0, y1, z1 }, { x1, y1, z1 }, { x1, y1, z0 } }, 0, 1, 0, r, g, b, a, glow)
  face({ { x0, y0, z0 }, { x1, y0, z0 }, { x1, y0, z1 }, { x0, y0, z1 } }, 0, -1, 0, r, g, b, a, glow)
  face({ { x0, y0, z1 }, { x1, y0, z1 }, { x1, y1, z1 }, { x0, y1, z1 } }, 0, 0, 1, r, g, b, a, glow)
  face({ { x0, y0, z0 }, { x0, y1, z0 }, { x1, y1, z0 }, { x1, y0, z0 } }, 0, 0, -1, r, g, b, a, glow)
end

-- a round part along z from z0 (radius r0) to z1 (r1) round (cx, cy);
-- colorOf(i) for each side face (-1: the end caps)
local function cyl(cx, cy, z0, r0, z1, r1, n, colorOf, caps, turn)
  turn = turn or 0
  local slope = (r0 - r1) / math.max(1e-4, z1 - z0)
  for i = 0, n - 1 do
    local a0, a1 = turn + i / n * math.pi * 2, turn + (i + 1) / n * math.pi * 2
    local am = (a0 + a1) * 0.5
    local c = colorOf(i)
    face({ { cx + math.cos(a0) * r0, cy + math.sin(a0) * r0, z0 }, { cx + math.cos(a1) * r0, cy + math.sin(a1) * r0, z0 },
      { cx + math.cos(a1) * r1, cy + math.sin(a1) * r1, z1 }, { cx + math.cos(a0) * r1, cy + math.sin(a0) * r1, z1 } },
      math.cos(am), math.sin(am), slope, c[1], c[2], c[3], c[4])
  end
  if caps then
    local c = colorOf(-1)
    for _, e in ipairs({ { z0, r0, -1 }, { z1, r1, 1 } }) do
      if e[2] > 0 then
        local pts = {}
        for i = 1, n do
          local a = turn + i / n * math.pi * 2
          pts[i] = { cx + math.cos(a) * e[2], cy + math.sin(a) * e[2], e[1] }
        end
        face(pts, 0, 0, e[3], c[1], c[2], c[3], c[4])
      end
    end
  end
end
local function solid(c) return function() return c end end

-- a spike: a 4-sided pyramid from a square (half size s) round (cx, cy, cz)
-- pointing along axis (1 = x, 2 = y, 3 = z) by len (sign: which way)
local function spike(cx, cy, cz, s, axis, len, c)
  local function P(u, v, w)
    if axis == 1 then return { cx + w, cy + u, cz + v } end
    if axis == 2 then return { cx + u, cy + w, cz + v } end
    return { cx + u, cy + v, cz + w }
  end
  local tip = P(0, 0, len)
  local base = { P(-s, -s, 0), P(s, -s, 0), P(s, s, 0), P(-s, s, 0) }
  for i = 1, 4 do
    local a, b = base[i], base[i % 4 + 1]
    local mx, my, mz = (a[1] + b[1]) * 0.5 - cx, (a[2] + b[2]) * 0.5 - cy, (a[3] + b[3]) * 0.5 - cz
    local ax = { 0, 0, 0 }
    ax[axis] = len > 0 and 0.4 or -0.4
    face({ a, b, tip }, mx + ax[1], my + ax[2], mz + ax[3], c[1], c[2], c[3])
  end
end

local NEAR = 0.03
local function clipNear(v)
  local out, n = {}, #v
  for i = 1, n do
    local a, b = v[i], v[i % n + 1]
    local ain, bin = a[3] > NEAR, b[3] > NEAR
    if ain then out[#out + 1] = a end
    if ain ~= bin then
      local t = (NEAR + 0.001 - a[3]) / (b[3] - a[3])
      out[#out + 1] = { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, NEAR + 0.001 }
    end
  end
  return out
end
local function flush(depth)
  depth = depth or G.VIEW_DEPTH -- (Desk VR: a gadget lying in the world has real depth, 1)
  table.sort(polys, function(a, b)
    if not a.d then return false end
    if not b.d then return true end
    return a.d > b.d
  end)
  local w, h, focal
  if env.fillProjected and env.screen then w, h, focal = env.screen() end
  for i = 1, npoly do
    local p = polys[i]
    if w then
      -- straight onto the screen from view space, in the held layer. A face
      -- reaching past your eye is cut there (not dropped: holes otherwise)
      local verts = p.v
      for _, v in ipairs(verts) do
        if v[3] <= NEAR then verts = clipNear(verts) break end
      end
      local pts = {}
      for k, v in ipairs(verts) do
        local z = v[3]
        pts[k] = { w * 0.5 + v[1] / z * focal, h * 0.5 - v[2] / z * focal, z * depth }
      end
      if #pts >= 3 then env.fillProjected(pts, math.floor(p.r), math.floor(p.g), math.floor(p.b), p.a) end
    else
      local wp = {}
      for k, v in ipairs(p.v) do wp[k] = { toWorld(v[1], v[2], v[3]) } end
      env.fillPolygon(wp, math.floor(p.r), math.floor(p.g), math.floor(p.b), p.a)
    end
  end
  for i = 1, #polys do polys[i].d = nil end
  npoly = 0
end

-- ---------------------------------------------------------------- hands
local GLOVE, SLEEVE = { 44, 44, 48 }, { 52, 62, 78 }
-- The game's own first-person arms hold the gadgets: a model only says
-- where each hand goes (view space) and the arms reach there (main.lua).
-- Without them (no character model): small box hands.
local function hand(side, x, y, z, turnUp)
  if st.realArms then
    local hx, hy, hz = tp(x, y, z)
    st.hands[side] = { hx, hy, hz }
    return
  end
  box(x, y, z, 0.035, 0.03, 0.05, GLOVE)
  box(x, y - 0.01 - (turnUp or 0), z - 0.09, 0.045, 0.04, 0.06, SLEEVE)
end

-- ---------------------------------------------------------------- the models
local RED, DARK, STEEL, BLACK = { 186, 38, 30 }, { 58, 60, 66 }, { 150, 154, 162 }, { 26, 26, 28 }

local function modelFlamethrower(bob)
  local k = st.kick
  setFrame(0.2, -0.2 + bob, 0.34 - k * 0.03, 0.04 + k * 0.02, -0.06, 0)
  -- two fuel tanks under it, with bands and a valve
  for _, x in ipairs({ -0.055, 0.055 }) do
    cyl(x, -0.11, -0.02, 0.045, 0.3, 0.045, 10, function(i)
      if i < 0 then return { 150, 30, 26 } end
      return RED
    end, true)
    cyl(x, -0.11, 0.06, 0.047, 0.075, 0.047, 10, solid(BLACK), false)
    cyl(x, -0.11, 0.22, 0.047, 0.235, 0.047, 10, solid(BLACK), false)
    -- (hazard stripe)
    cyl(x, -0.11, 0.13, 0.0465, 0.16, 0.0465, 10, function(i) return i % 2 == 0 and { 236, 180, 30 } or BLACK end, false)
  end
  box(0, -0.065, 0.1, 0.02, 0.012, 0.05, BLACK) -- hose
  -- the body, a gauge
  box(0, 0, 0.12, 0.034, 0.045, 0.16, DARK)
  box(0, 0.05, 0.06, 0.02, 0.01, 0.02, { 230, 230, 224 })
  box(0.006, 0.061, 0.06, 0.012, 0.002, 0.002, { 200, 30, 20 })
  -- the barrel with a ribbed heat shield, the nozzle and the pilot light
  cyl(0, 0.01, 0.28, 0.02, 0.62, 0.02, 8, solid(STEEL), true)
  cyl(0, 0.01, 0.3, 0.034, 0.56, 0.032, 10, function(i)
    if i < 0 then return DARK end
    return i % 2 == 0 and { 92, 94, 100 } or { 70, 72, 78 }
  end, true)
  for z = 0.32, 0.54, 0.04 do cyl(0, 0.01, z, 0.036, z + 0.008, 0.036, 10, solid({ 110, 112, 120 }), false) end
  cyl(0, 0.01, 0.62, 0.026, 0.66, 0.03, 8, function(i) if i < 0 then return BLACK end return { 40, 40, 44 } end, true)
  local f = 0.6 + 0.4 * math.sin(clock * 30)
  box(0, -0.018, 0.66, 0.006, 0.008 * f, 0.008, { 90, 150, 255 }, 230)
  -- grips and hands
  box(0, -0.075, 0.03, 0.018, 0.05, 0.022, BLACK)
  box(0, -0.06, 0.4, 0.016, 0.045, 0.02, BLACK)
  hand("right", 0.0, -0.1, 0.03)
  hand("left", -0.01, -0.085, 0.4, 0.01)
end

local OLIVE, OLIVE_D = { 86, 100, 62 }, { 62, 74, 46 }

-- a rocket along the frame's z axis, its warhead's back at z0 (motor: the
-- part behind it, drawn while it is out of the tube)
local function rocketParts(z0, motor)
  if motor then
    local back = math.max(1.04, z0 - 0.42)
    if back < z0 - 0.04 then
      cyl(0, 0, back, 0.045, z0 - 0.04, 0.045, 10, function(i) return i % 2 == 0 and { 72, 74, 70 } or { 60, 62, 58 } end, false)
      if z0 - 0.42 >= 1.04 then
        -- (fins at the back)
        box(0, 0, z0 - 0.4, 0.075, 0.006, 0.03, { 50, 52, 50 })
        box(0, 0, z0 - 0.4, 0.006, 0.075, 0.03, { 50, 52, 50 })
      end
    end
  end
  cyl(0, 0, z0 - 0.04, 0.05, z0, 0.05, 10, solid({ 58, 76, 50 }), false)
  cyl(0, 0, z0, 0.05, z0 + 0.06, 0.07, 10, solid({ 66, 84, 54 }), false)
  cyl(0, 0, z0 + 0.06, 0.07, z0 + 0.12, 0.07, 10, function(i) return i % 2 == 0 and { 236, 180, 30 } or { 40, 40, 40 } end, false)
  cyl(0, 0, z0 + 0.12, 0.07, z0 + 0.4, 0.014, 10, function(i) return i % 2 == 0 and { 78, 96, 62 } or { 64, 82, 52 } end, false)
  cyl(0, 0, z0 + 0.4, 0.014, z0 + 0.45, 0.0, 10, solid({ 40, 40, 40 }), false)
end

-- 0 before a, 1 after b, smooth in between
local function ease(t, a, b)
  local x = math.max(0, math.min(1, (t - a) / (b - a)))
  return x * x * (3 - 2 * x)
end
local function mix(a, b, f) return a + (b - a) * f end

-- The reload (2.2 s; the "close ammo" sound starts 0.2 s in, its snap 0.87 s
-- later): the launcher comes off the shoulder and flips round, the mouth
-- toward you; the left hand lets go of the front grip, goes down for a
-- rocket, brings it up to the mouth and pushes it in - SNAP (1.07 s) - then
-- goes back to the grip and the launcher back onto the shoulder.
local RELOAD = { flipOut = { 0, 0.35 }, handOff = { 0.12, 0.42 }, bring = { 0.42, 0.8 },
  push = { 0.8, 1.07 }, handBack = { 1.17, 1.55 }, flipBack = { 1.45, 2.05 } }
local GRIP_L = { -0.01, -0.12, 0.62 } -- the left hand on the front grip
local READY = 1.54                    -- where the warhead's back is, ready to push

local function modelRocket(bob)
  local k = st.kick
  local t = st.loaded and -1 or (2.2 - st.reload)
  local f = t < 0 and 0 or ease(t, RELOAD.flipOut[1], RELOAD.flipOut[2]) * (1 - ease(t, RELOAD.flipBack[1], RELOAD.flipBack[2]))
  -- on the shoulder (f = 0) / off it, flipped round with the mouth to the
  -- left (f = 1; no roll: the sight stays on top)
  setFrame(mix(0.27, 0.34, f), mix(-0.25, -0.4, f) + bob, mix(0.06 - k * 0.08, 0.3, f) - (t >= 0 and k * 0.05 or 0),
    mix(k * 0.12, 0.3, f), mix(0.05, -0.8, f), 0) -- (turned, not rolled)
  local OL = { O[1], O[2], O[3] }
  -- the tube (flared at both ends), its bands and a warning stripe
  cyl(0, 0, 0.04, 0.072, 0.1, 0.056, 12, solid(OLIVE_D), false)
  cyl(0, 0, 0.1, 0.056, 0.98, 0.056, 12, function(i) return i % 2 == 0 and OLIVE or { 80, 94, 58 } end, false)
  cyl(0, 0, 0.98, 0.056, 1.04, 0.074, 12, solid(OLIVE_D), false)
  cyl(0, 0, 1.035, 0.074, 1.04, 0.05, 12, solid(BLACK), false) -- (the mouth's inside edge)
  for _, z in ipairs({ 0.3, 0.6, 0.85 }) do cyl(0, 0, z, 0.059, z + 0.02, 0.059, 12, solid(OLIVE_D), false) end
  cyl(0, 0, 0.92, 0.0575, 0.95, 0.0575, 12, function(i) return i % 2 == 0 and { 236, 180, 30 } or BLACK end, false)
  -- the sight on the left, the shoulder pad, grips
  box(-0.075, 0.03, 0.5, 0.018, 0.03, 0.06, BLACK)
  box(-0.075, 0.03, 0.565, 0.012, 0.018, 0.004, { 70, 140, 200 }, 230)
  box(0, -0.075, 0.22, 0.03, 0.02, 0.08, BLACK)
  box(0, -0.09, 0.42, 0.016, 0.05, 0.022, BLACK)
  box(0, -0.085, 0.62, 0.015, 0.045, 0.02, BLACK)
  hand("right", 0, -0.13, 0.42) -- (the right hand stays on the trigger grip)
  st.mouth = { tp(0, 0, 1.04) } -- (Desk VR: where a rocket goes in, and the front
  st.front = { tp(0, 0, 0.62) }  -- grip: a hand anywhere between them loads it)
  -- a loaded rocket: only its long nose sticks out of the front
  if st.nose > 0.01 then rocketParts(1.04, false) end
  -- the left hand (and the new rocket)
  if t < 0 or t >= RELOAD.handBack[2] then
    hand("left", GRIP_L[1], GRIP_L[2], GRIP_L[3], 0.01)
    return
  end
  -- (down out of sight, in view space: where hand and rocket come from)
  local OFF = { -0.15, -1.2, -0.35 }
  local hold = function(z0) return -0.085, -0.02, z0 + 0.09 end -- the hand on the warhead
  local function at(ox, oy, oz) O[1], O[2], O[3] = ox, oy, oz end
  if t < RELOAD.handOff[2] then
    -- letting go of the grip, down out of sight
    local s = ease(t, RELOAD.handOff[1], RELOAD.handOff[2])
    at(OL[1] + OFF[1] * s, OL[2] + OFF[2] * s, OL[3] + OFF[3] * s)
    local hx, hy, hz = hold(READY)
    hand("left", mix(GRIP_L[1], hx, s), mix(GRIP_L[2], hy, s), mix(GRIP_L[3], hz, s), 0.01)
  elseif t < RELOAD.bring[2] then
    -- up again with a rocket, lined up behind the mouth
    local s = ease(t, RELOAD.bring[1], RELOAD.bring[2])
    at(OL[1] + OFF[1] * (1 - s), OL[2] + OFF[2] * (1 - s), OL[3] + OFF[3] * (1 - s))
    rocketParts(READY, true)
    hand("left", hold(READY))
  elseif t < RELOAD.push[2] then
    -- pushed in, faster and faster (it snaps in at the end)
    local s = (t - RELOAD.push[1]) / (RELOAD.push[2] - RELOAD.push[1])
    local z0 = mix(READY, 1.04, s * s)
    rocketParts(z0, true)
    hand("left", hold(z0))
  else
    -- (snapped in) the hand goes back to the grip
    local s = ease(t, RELOAD.handBack[1], RELOAD.handBack[2])
    local hx, hy, hz = hold(1.04)
    hand("left", mix(hx, GRIP_L[1], s), mix(hy, GRIP_L[2], s), mix(hz, GRIP_L[3], s), 0.01)
  end
  at(OL[1], OL[2], OL[3])
end

local function modelPaint(bob)
  local k = st.kick
  local c = PAINT[st.color]
  setFrame(0.18, -0.18 + bob, 0.32 - k * 0.02, 0.02 + k * 0.03, -0.05, 0)
  -- CO2 tank under the back, the body (in the paint colour's trim), barrel
  cyl(0, -0.1, -0.02, 0.03, 0.22, 0.03, 10, function(i) if i < 0 then return { 120, 124, 130 } end return { 196, 200, 208 } end, true)
  box(0, 0, 0.12, 0.026, 0.04, 0.15, { 46, 50, 60 })
  box(0.027, 0.0, 0.12, 0.002, 0.012, 0.12, c)
  box(-0.027, 0.0, 0.12, 0.002, 0.012, 0.12, c)
  cyl(0, 0.012, 0.27, 0.014, 0.6, 0.014, 8, function(i) if i < 0 then return BLACK end return { 36, 36, 40 } end, true)
  cyl(0, 0.012, 0.56, 0.017, 0.6, 0.017, 8, function(i) if i < 0 then return BLACK end return c end, true)
  -- the hopper on top (see-through, full of paintballs)
  box(0, 0.075, 0.1, 0.035, 0.008, 0.04, BLACK)
  for i = 0, 5 do
    local bx, by = ((i % 3) - 1) * 0.02, 0.1 + math.floor(i / 3) * 0.025
    box(bx, by, 0.1 + ((i % 2) - 0.5) * 0.02, 0.009, 0.009, 0.009, c)
  end
  box(0, 0.115, 0.1, 0.04, 0.035, 0.045, { 200, 220, 235 }, 90)
  -- the colour light, the grip and hand
  box(0.028, 0.03, 0.2, 0.004, 0.006, 0.006, c, 255)
  box(0, -0.065, 0.06, 0.016, 0.045, 0.02, BLACK)
  box(0, -0.06, 0.32, 0.014, 0.035, 0.03, BLACK)
  hand("right", 0, -0.09, 0.06)
  hand("left", -0.005, -0.085, 0.32, 0.01)
end



-- ---------------------------------------------------------------- real models
-- The revolver and shotgun models (weapon/held_guns.lua, env.guns) drawn in
-- the gadget's frame. A part can turn round a line or slide:
--   { kind = "z", a, x, y }  turn by a round the line along z through (x, y)
--   { kind = "x", a, y, z }  turn by a round the line along x through (y, z)
--   { kind = "move", dx, dy, dz }
-- and after that (any kind): moved by dx, dy, dz (not "move": done already),
-- then b: turned round the line along z through (bx, by) (the revolver's
-- cylinder swinging out)
local meshQueue = {}
local function queueMesh(model, list, how)
  if not list or #list == 0 then return end
  meshQueue[#meshQueue + 1] = { model = model, list = list, how = how,
    R = { R[1], R[2], R[3], R[4], R[5], R[6], R[7], R[8], R[9] }, O = { O[1], O[2], O[3] } }
end
-- each queued part's corners in view space (x right, y up, z forward)
local function eachMeshCorner(q)
  local R, O, how = q.R, q.O, q.how
  local c, s = 1, 0
  if how and how.a then c, s = math.cos(how.a), math.sin(how.a) end
  local bc, bs = 1, 0
  if how and how.b then bc, bs = math.cos(how.b), math.sin(how.b) end
  return function(v)
    local x, y, z = v[1], v[2], v[3]
    if how then
      if how.kind == "z" then
        local dx, dy = x - how.x, y - how.y
        x, y = how.x + dx * c - dy * s, how.y + dx * s + dy * c
      elseif how.kind == "x" then
        local dy, dz = y - how.y, z - how.z
        y, z = how.y + dy * c - dz * s, how.z + dy * s + dz * c
      else
        x, y, z = x + how.dx, y + how.dy, z + how.dz
      end
      if how.kind ~= "move" and how.dx then x, y, z = x + how.dx, y + how.dy, z + how.dz end
      if how.b then
        local dx, dy = x - how.bx, y - how.by
        x, y = how.bx + dx * bc - dy * bs, how.by + dx * bs + dy * bc
      end
    end
    return O[1] + R[1] * x + R[2] * y + R[3] * z, O[2] + R[4] * x + R[5] * y + R[6] * z,
      O[3] + R[7] * x + R[8] * y + R[9] * z
  end
end
-- draw what was queued, far triangles first, only the sides facing you
local function drawMeshes()
  if #meshQueue == 0 then return end
  local w, h, focal = env.screen()
  local list = {}
  for _, q in ipairs(meshQueue) do
    local toView = eachMeshCorner(q)
    local cache = {}
    local function screen(v)
      local p = cache[v]
      if p ~= nil then return p end
      local x, y, z = toView(v)
      if z <= 0.03 then p = false else p = { w * 0.5 + x / z * focal, h * 0.5 - y / z * focal, z } end
      cache[v] = p
      return p
    end
    local cull = q.model.cull or 0
    for _, t in ipairs(q.list) do
      local a, b, c = screen(t[1]), screen(t[2]), screen(t[3])
      if a and b and c then
        local area = (b[1] - a[1]) * (c[2] - a[2]) - (b[2] - a[2]) * (c[1] - a[1])
        if cull == 0 or area * cull > 0 then
          local k = G.VIEW_DEPTH
          list[#list + 1] = { { a[1], a[2], a[3] * k }, { b[1], b[2], b[3] * k }, { c[1], c[2], c[3] * k },
            t = t, d = a[3] + b[3] + c[3], tex = q.model.textures }
        end
      end
    end
  end
  for i = #meshQueue, 1, -1 do meshQueue[i] = nil end
  table.sort(list, function(x, y) return x.d > y.d end)
  for _, e in ipairs(list) do env.drawTriangle({ e[1], e[2], e[3] }, e.t, e.tex) end
  if env.flushModels then env.flushModels() end
end

-- ---------------------------------------------------------------- revolver
local GUNMETAL, BLUED, WOOD, WOOD_DARK, BRASS = { 92, 96, 104 }, { 54, 58, 66 }, { 128, 78, 44 }, { 96, 56, 30 }, { 196, 160, 70 }
local FLASH = { 255, 214, 110 }

-- a muzzle flash: a glowing cross at the barrel's end
local function flashAt(x, y, z, size)
  box(x, y, z + size * 0.6, size * 0.35, size * 0.35, size * 0.9, FLASH, 230, true)
  box(x, y, z + size * 0.3, size, size * 0.18, size * 0.18, FLASH, 200, true)
  box(x, y, z + size * 0.3, size * 0.18, size, size * 0.18, FLASH, 200, true)
end

-- how far into a pose: 0 -> 1 between a and b
local function ramp(t, a, b) return math.max(0, math.min(1, (t - a) / (b - a))) end
local function smooth(f) return f * f * (3 - 2 * f) end

local function modelRevolver(bob)
  local rv = st.rv
  local k = st.kick
  local rest = iconTurn ~= nil
  -- reloading: the gun turns over on its side, the cylinder swings out to the
  -- left, a speedloader pushes all six rounds in, then it swings back and spins
  local open = 0
  local rt = (not rest and rv.reload >= 0) and rv.reload or -1
  if rt >= 0 then open = smooth(ramp(rt, 0, 0.3)) * (1 - smooth(ramp(rt, REV.shut, REV.shut + 0.4))) end
  setFrame(0.17 - open * 0.06, -0.17 + bob + open * 0.04, 0.3 - k * 0.04,
    0.02 + k * 0.22 + open * 0.35, -0.05 + open * 0.25, -open * 0.85) -- (its left side up, toward you)
  local M = env.guns and env.guns.revolver
  if M then
    -- the real model: the cylinder turns one step per shot (and per round
    -- while reloading, through the loading gate), the hammer tips back
    local turn = rest and 0 or rv.spin
    local cock = rest and 0 or math.min(1, rv.cool / REV.cool)
    -- the cylinder's size (once): its back face and radius
    if not M.cylBox then
      local lo, hi, rad = math.huge, -math.huge, 0
      local ax, ay = M.cylinderAxis[1], M.cylinderAxis[2]
      for _, t in ipairs(M.parts.cylinder) do
        for k = 1, 3 do
          local v = t[k]
          lo, hi = math.min(lo, v[3]), math.max(hi, v[3])
          rad = math.max(rad, math.sqrt((v[1] - ax) ^ 2 + (v[2] - ay) ^ 2))
        end
      end
      M.cylBox = { back = lo, front = hi, radius = rad }
    end
    local CB = M.cylBox
    local ax, ay = M.cylinderAxis[1], M.cylinderAxis[2]
    -- swung out round a line just under it, over to the left
    local swing, spinOn = 0, 0
    if rt >= 0 then
      swing = 1.45 * smooth(ramp(rt, 0.05, REV.out)) * (1 - smooth(ramp(rt, REV.away, REV.shut)))
      -- shut again: a flick of the hand spins it two turns (it ends where it started)
      local u = ramp(rt, REV.shut, REV.spun)
      if u > 0 then spinOn = math.pi * 4 * (1 - (1 - u) ^ 3) end
    end
    local px, py = ax, ay - CB.radius - 0.004
    local cylTurn = turn + spinOn
    queueMesh(M, M.parts.body)
    queueMesh(M, M.parts.cylinder, { kind = "z", a = cylTurn, x = ax, y = ay, b = swing, bx = px, by = py })
    queueMesh(M, M.parts.hammer, { kind = "x", a = -cock * 0.6, y = M.hammerPivot[1], z = M.hammerPivot[2] })
    if rv.flash > 0 and not rest then flashAt(0, 0.012, 0.29, 0.035) end
    hand("right", 0, -0.09, -0.06)
    -- (where the swung-out cylinder's back is in the world: the empty cases
    -- fall from there)
    if rt >= 0 then
      local bc, bs = math.cos(swing), math.sin(swing)
      local wx, wy = px + (ax - px) * bc - (ay - py) * bs, py + (ax - px) * bs + (ay - py) * bc
      st.cylAt = { toWorld(tp(wx, wy, CB.back)) }
    end
    local L = env.speedloader
    if L and rt >= REV.comeIn and rt < REV.shut then
      -- the speedloader: in from behind and below, lined up behind the
      -- cylinder, pushed in (the rounds go in), then pulled away empty
      local gap = 0.042 -- (the rounds' length and a little)
      local come = smooth(ramp(rt, REV.comeIn, REV.line))
      local push = smooth(ramp(rt, REV.line, REV.loaded))
      local leave = smooth(ramp(rt, REV.loaded + 0.05, REV.away))
      local ox, oy, oz = 0, 0, -gap * (1 - push)
      local how = { kind = "z", a = turn + math.pi / 6, x = 0, y = 0, -- (its rounds 30 degrees round: on the chambers) dx = ax + ox, dy = ay + oy, dz = CB.back + oz,
        b = swing, bx = px, by = py }
      -- (coming and going on the screen itself: up from below, away down-left)
      local downV, leftV = (1 - come) * 0.2 + leave * 0.25, (1 - come) * 0.05 + leave * 0.08
      local o1, o2 = O[1], O[2]
      O[1], O[2] = o1 - leftV, o2 - downV
      queueMesh(L, L.body, how)
      if rt < REV.loaded then queueMesh(L, L.rounds, how) end
      O[1], O[2] = o1, o2
      -- the left hand holds it from underneath (the arm comes up from below)
      local bc, bs = math.cos(swing), math.sin(swing)
      local hx, hy = ax + ox - px, ay + oy - py
      local lx, ly, lz = px + hx * bc - hy * bs, py + hx * bs + hy * bc, CB.back + oz - 0.005
      if st.realArms then
        -- (placed on the screen: just under the loader, so the arm comes up from below)
        local vx, vy, vz = tp(lx, ly, lz)
        st.hands.left = { vx - 0.012 - leftV, vy - 0.27 - downV, vz + 0.05 } -- (the arm's reach puts the hand just left of it)
      else
        hand("left", lx - 0.02, ly - 0.06, lz, 0.01)
      end
    end
    -- loaded: the six rounds stay in the cylinder (their rims show at the back)
    if L and rt >= REV.loaded then
      queueMesh(L, L.rounds, { kind = "z", a = cylTurn + math.pi / 6, x = 0, y = 0, dx = ax, dy = ay, dz = CB.back,
        b = swing, bx = px, by = py })
    end
    return
  end
  -- the frame round the cylinder, the top strap, the barrel and its rib
  box(0, -0.005, 0.035, 0.015, 0.032, 0.05, GUNMETAL)
  box(0, 0.03, 0.06, 0.012, 0.006, 0.05, GUNMETAL)
  cyl(0, 0.012, 0.085, 0.011, 0.32, 0.011, 8, function(i) if i < 0 then return BLACK end return BLUED end, true)
  box(0, 0.026, 0.2, 0.004, 0.006, 0.12, GUNMETAL)
  box(0, 0.036, 0.31, 0.002, 0.006, 0.006, BLACK) -- front sight
  box(0, -0.004, 0.2, 0.006, 0.006, 0.1, BLUED)   -- the ejector rod under the barrel
  -- the cylinder: six fluted sides that turn one step after every shot
  local cx = -open * 0.05
  local turn = rest and 0 or rv.spin
  cyl(cx, 0.0, -0.005, 0.03, 0.075, 0.03, 12, function(i)
    if i < 0 then return BLUED end
    return i % 2 == 0 and GUNMETAL or BLUED
  end, true, turn)
  -- open: the rounds' brass ends show at the back of the cylinder
  if open > 0.5 then
    local loaded = rv.ammo
    if rt > REV.drop then loaded = rt >= REV.loaded and REV.ammo or 0 end
    for n = 0, REV.ammo - 1 do
      local a = turn + n / REV.ammo * math.pi * 2
      local c = n < loaded and BRASS or BLACK
      box(cx + math.cos(a) * 0.017, math.sin(a) * 0.017, -0.008, 0.005, 0.005, 0.003, c)
    end
  end
  -- the hammer (back after a shot, forward again as the next one is ready)
  local cock = rest and 0 or math.min(1, rv.cool / REV.cool)
  box(0, 0.03 + cock * 0.004, -0.02 - cock * 0.012, 0.005, 0.012, 0.01, BLUED)
  -- trigger and its guard, the wooden grip
  box(0, -0.042, 0.03, 0.003, 0.012, 0.004, BLACK)
  box(0, -0.058, 0.03, 0.004, 0.003, 0.024, GUNMETAL)
  box(0, -0.066, -0.012, 0.015, 0.042, 0.02, WOOD)
  box(0, -0.105, -0.022, 0.016, 0.012, 0.022, WOOD_DARK)
  if rv.flash > 0 and not rest then flashAt(0, 0.012, 0.33, 0.035) end
  -- held in one hand; the left one only comes in to load the open cylinder
  hand("right", 0, -0.08, -0.015)
  if open > 0.5 then
    local push = (rt > REV.line and rt < REV.loaded + 0.2) and 0.03 or 0
    hand("left", cx - 0.03, -0.02 - push, 0.12, 0.01)
  end
end

-- ---------------------------------------------------------------- shotgun
-- The shell in the chamber, seen through the port on the left (where your
-- model's Part22 is): the real shell model in that spot. "live": not fired
-- yet (closed at the front, it fills the spot); "fired": the opened one, its
-- brass end in the same place (so it reaches a little farther forward).
local function portShell(M, which)
  M.portShells = M.portShells or {}
  if M.portShells[which] ~= nil then return M.portShells[which] end
  local live, spot = env.liveShellModel or env.shellModel, M.shellSpot
  local shell = which == "live" and live or env.shellModel
  M.portShells[which] = false
  if not shell or not live or not spot then return false end
  local sz, sr = spot.length / (2 * live.half), spot.radius / live.radius
  local back = spot.z - spot.length * 0.5
  local made, tris = {}, {}
  local function at(v)
    local c = made[v]
    if not c then
      c = { spot.x + v[1] * sr, spot.y + v[2] * sr, back + (v[3] + shell.half) * sz } -- (brass end toward you)
      made[v] = c
    end
    return c
  end
  for _, t in ipairs(shell.near) do
    tris[#tris + 1] = { at(t[1]), at(t[2]), at(t[3]), t[4], t[5], t[6], t[7], t[8], t[9] }
  end
  M.portShells[which] = { list = tris, textures = shell.textures, cull = 0 }
  return M.portShells[which]
end

local function modelShotgun(bob)
  local sg = st.sg
  local k = st.kick
  local rest = iconTurn ~= nil
  -- the pump: back and forward again after a shot
  local slide = 0
  if not rest and sg.pump >= 0 then slide = math.sin(ramp(sg.pump, SG.pumpAt, SG.pumpAt + sg.pumpLen) * math.pi) end
  -- loading shells: the gun rolls over to show the loading port underneath
  local loading = (not rest and sg.load >= 0) and 1 or 0
  st.sgRoll = (st.sgRoll or 0) + (loading - (st.sgRoll or 0)) * 0.2
  local roll = rest and 0 or st.sgRoll
  setFrame(0.19, -0.2 + bob + roll * 0.03, 0.27 - k * 0.07, 0.02 + k * 0.12 + roll * 0.1, -0.05, -roll * 0.55)
  local M = env.guns and env.guns.shotgun
  if M then
    -- your model: the pump (Pump1) slides back toward you and forward again.
    -- (a little farther out and to the right, so the stock shows)
    setFrame(0.22, -0.215 + bob + roll * 0.03, 0.34 - k * 0.07, 0.02 + k * 0.12 + roll * 0.1, -0.07, -roll * 0.55)
    queueMesh(M, M.parts.body)
    queueMesh(M, M.parts.pump, { kind = "move", dx = 0, dy = 0, dz = -slide * 0.09 })
    -- the shell in the port: while the pump goes back the fired one slides
    -- back with it; pulled all the way back it is thrown out and the new one
    -- (if any are left) is there instead, sliding forward to the middle as
    -- the pump goes forward (it never moves back then).
    local show -- nil, "fired" or "live"
    local out = SG.pumpAt + sg.pumpLen * SG.ejectAt
    if rest then show = "live"
    elseif sg.pump >= 0 and sg.pump < out then show = sg.spent and "fired" or nil
    elseif sg.pump >= 0 then show = sg.ammo > 0 and "live" or nil
    elseif sg.ammo > 0 and not (sg.load >= 0 and sg.loadEmpty) then show = "live" end -- (loading an empty gun: the chamber stays empty)
    -- (where the shell in the port is in the world: the spent one flies out
    -- from exactly there)
    if M.shellSpot and not rest then
      local sp = M.shellSpot
      st.portAt = { toWorld(tp(sp.x, sp.y, sp.z - slide * 0.035)) } -- (gun space -> view -> world)
    end
    local PS = show and portShell(M, show)
    if PS then queueMesh(PS, PS.list, { kind = "move", dx = 0, dy = 0, dz = -slide * 0.035 }) end -- (the back: the rear half of the port, still inside the gun)
    if sg.flash > 0 and not rest then flashAt(0, 0.014, M.muzzle + 0.01, 0.05) end
    hand("right", 0, -0.08, M.grip)
    if loading > 0 then
      local push = math.abs(math.sin((sg.load % SG.shell) / SG.shell * math.pi))
      hand("left", 0, -0.07 - (1 - push) * 0.03, 0.14, 0.01)
      box(0, -0.06 - (1 - push) * 0.03, 0.16 - push * 0.03, 0.007, 0.007, 0.018, { 190, 36, 30 })
    else
      hand("left", 0, -0.07, M.pump - slide * 0.09, 0.01)
    end
    return
  end
  -- receiver, barrel, the magazine tube under it, the bead at the front
  box(0, 0.0, 0.04, 0.022, 0.03, 0.09, BLUED)
  box(0.0225, 0.008, 0.06, 0.001, 0.01, 0.03, BLACK) -- the ejection port
  cyl(0, 0.014, 0.13, 0.013, 0.74, 0.013, 8, function(i) if i < 0 then return BLACK end return BLUED end, true)
  cyl(0, -0.016, 0.13, 0.011, 0.66, 0.011, 8, function(i) if i < 0 then return GUNMETAL end return GUNMETAL end, true)
  box(0, 0.029, 0.73, 0.003, 0.003, 0.003, { 230, 230, 220 })
  -- the wooden pump (it slides back toward you)
  local pz = 0.38 - slide * 0.09
  box(0, -0.018, pz, 0.02, 0.02, 0.08, WOOD)
  for g = -2, 2 do box(0, -0.039, pz + g * 0.028, 0.017, 0.002, 0.004, WOOD_DARK) end
  -- trigger guard, grip and the stock (stepping down toward the back)
  box(0, -0.04, 0.0, 0.004, 0.012, 0.025, BLACK)
  box(0, -0.05, -0.07, 0.016, 0.03, 0.035, WOOD)
  box(0, -0.06, -0.17, 0.018, 0.04, 0.07, WOOD)
  box(0, -0.072, -0.27, 0.019, 0.05, 0.04, WOOD_DARK)
  if sg.flash > 0 and not rest then flashAt(0, 0.014, 0.75, 0.05) end
  hand("right", 0, -0.075, -0.06)
  if loading > 0 then
    -- thumbing a shell into the port under the receiver
    local push = math.abs(math.sin((sg.load % SG.shell) / SG.shell * math.pi))
    hand("left", 0, -0.06 - (1 - push) * 0.03, 0.06, 0.01)
    box(0, -0.05 - (1 - push) * 0.03, 0.08 - push * 0.03, 0.007, 0.007, 0.018, { 190, 36, 30 })
  else
    hand("left", 0, -0.045, pz, 0.01)
  end
end

local SHIELD_BACK, SHIELD_RIM, SPIKE = { 70, 72, 80 }, { 110, 114, 122 }, { 196, 200, 210 }
local function modelShield(bob)
  local up = st.raise
  local b = st.bash >= 0 and math.sin(math.min(1, st.bash / 0.35) * math.pi) or 0
  local x = -0.3 + 0.24 * up
  local y = -0.32 + 0.16 * up + bob
  local z = 0.55 + 0.25 * up + b * 0.25
  setFrame(x, y, z, -0.05, 0.38 * (1 - up) - 0.1 * b, 0.12 * (1 - up))
  local W, H, B = 0.3, 0.42, -0.36 -- half width, top, bottom
  local slit0, slit1 = 0.12, 0.2  -- the view slit
  local t = 0.015
  -- the plate, in pieces round the view slit (back face towards you)
  local function plate(x0, y0, x1, y1)
    face({ { x0, y0, -t }, { x0, y1, -t }, { x1, y1, -t }, { x1, y0, -t } }, 0, 0, -1, SHIELD_BACK[1], SHIELD_BACK[2], SHIELD_BACK[3])
    face({ { x0, y0, t }, { x1, y0, t }, { x1, y1, t }, { x0, y1, t } }, 0, 0, 1, 96, 98, 106)
  end
  plate(-W, B, W, slit0)
  plate(-W, slit1, W, H)
  plate(-W, slit0, -0.13, slit1)
  plate(0.13, slit0, W, slit1)
  face({ { -0.13, slit0, -0.004 }, { -0.13, slit1, -0.004 }, { 0.13, slit1, -0.004 }, { 0.13, slit0, -0.004 } }, 0, 0, -1, 70, 110, 140, 90, true)
  -- the rim round it
  box(0, H, 0, W + 0.015, 0.015, t + 0.008, SHIELD_RIM)
  box(0, B, 0, W + 0.015, 0.015, t + 0.008, SHIELD_RIM)
  box(-W, (H + B) * 0.5, 0, 0.015, (H - B) * 0.5, t + 0.008, SHIELD_RIM)
  box(W, (H + B) * 0.5, 0, 0.015, (H - B) * 0.5, t + 0.008, SHIELD_RIM)
  -- yellow / black stripes on the back near the bottom
  for i = -5, 5 do
    local c = i % 2 == 0 and { 236, 180, 30 } or BLACK
    face({ { i * 0.05 - 0.025, B + 0.02, -t - 0.002 }, { i * 0.05 - 0.025, B + 0.07, -t - 0.002 },
      { i * 0.05 + 0.025, B + 0.07, -t - 0.002 }, { i * 0.05 + 0.025, B + 0.02, -t - 0.002 } }, 0, 0, -1, c[1], c[2], c[3])
  end
  -- rivets
  for _, p in ipairs({ { -0.26, 0.38 }, { 0.26, 0.38 }, { -0.26, -0.24 }, { 0.26, -0.24 }, { 0, 0.38 }, { -0.26, 0.07 }, { 0.26, 0.07 } }) do
    box(p[1], p[2], -t - 0.004, 0.008, 0.008, 0.004, { 150, 154, 160 })
  end
  -- spikes: out of the edges and the front
  for _, sx in ipairs({ -0.2, 0, 0.2 }) do spike(sx, H + 0.015, 0, 0.018, 2, 0.09, SPIKE) end
  for _, sy in ipairs({ -0.2, 0.05, 0.3 }) do
    spike(-W - 0.015, sy, 0, 0.018, 1, -0.08, SPIKE)
    spike(W + 0.015, sy, 0, 0.018, 1, 0.08, SPIKE)
  end
  for _, p in ipairs({ { -0.18, 0.3 }, { 0.18, 0.3 }, { -0.18, -0.15 }, { 0.18, -0.15 }, { 0, -0.05 } }) do
    spike(p[1], p[2], t, 0.025, 3, 0.11, SPIKE)
  end
  -- the handle and your hand on it
  box(0, 0.02, -0.04, 0.012, 0.09, 0.012, BLACK)
  box(0, 0.11, -0.025, 0.012, 0.012, 0.02, BLACK)
  box(0, -0.07, -0.025, 0.012, 0.012, 0.02, BLACK)
  hand("left", 0, 0.02, -0.06)
end

-- ---------------------------------------------------------------- the rocket in flight
local function drawRocket(rk)
  local cam = env.camera
  local dx, dy, dz = rk.dx, rk.dy, rk.dz
  -- two sides across the rocket
  local ax, ay, az = dy * 0 - dz * 1, dz * 0 - dx * 0, dx * 1 - dy * 0
  local al = math.sqrt(ax * ax + ay * ay + az * az)
  if al < 1e-3 then ax, ay, az, al = 1, 0, 0, 1 end
  ax, ay, az = ax / al, ay / al, az / al
  local bx, by, bz = dy * az - dz * ay, dz * ax - dx * az, dx * ay - dy * ax
  local function P(along, u, v)
    return { rk.x + dx * along + ax * u + bx * v, rk.y + dy * along + ay * u + by * v, rk.z + dz * along + az * u + bz * v }
  end
  local function seen(along, u, v, nx, ny, nz)
    local p = P(along, u, v)
    return nx * (cam.x - p[1]) + ny * (cam.y - p[2]) + nz * (cam.z - p[3]) > 0
  end
  local N = 6
  local r = 0.055
  for i = 0, N - 1 do
    local a0, a1 = i / N * math.pi * 2, (i + 1) / N * math.pi * 2
    local am = (a0 + a1) * 0.5
    local c0, s0, c1, s1 = math.cos(a0) * r, math.sin(a0) * r, math.cos(a1) * r, math.sin(a1) * r
    local nx, ny, nz = ax * math.cos(am) + bx * math.sin(am), ay * math.cos(am) + by * math.sin(am), az * math.cos(am) + bz * math.sin(am)
    if seen(-0.2, math.cos(am) * r, math.sin(am) * r, nx, ny, nz) then
      env.fillPolygon({ P(-0.55, c0, s0), P(-0.55, c1, s1), P(0.1, c1, s1), P(0.1, c0, s0) }, 78, 92, 58)
    end
    if seen(0.25, math.cos(am) * r * 0.5, math.sin(am) * r * 0.5, nx + dx * 0.3, ny + dy * 0.3, nz + dz * 0.3) then
      env.fillPolygon({ P(0.1, c0, s0), P(0.1, c1, s1), P(0.5, 0, 0) }, i % 2 == 0 and 70 or 62, i % 2 == 0 and 88 or 80, 54)
    end
  end
  -- fins
  for i = 0, 3 do
    local a = i * math.pi * 0.5
    local cu, sv = math.cos(a), math.sin(a)
    env.fillPolygon({ P(-0.55, cu * r, sv * r), P(-0.35, cu * r, sv * r), P(-0.58, cu * 0.15, sv * 0.15) }, 50, 56, 40)
  end
  -- the motor's flame
  local f = 0.8 + 0.2 * math.sin(clock * 60)
  env.fillPolygon({ P(-0.56, ax * 0 + 0.05, 0), P(-0.56, -0.05, 0), P(-0.95 * f, 0, 0) }, 255, 170, 60, 220)
  env.fillPolygon({ P(-0.56, 0, 0.05), P(-0.56, 0, -0.05), P(-0.95 * f, 0, 0) }, 255, 170, 60, 220)
  env.fillPolygon({ P(-0.56, 0.025, 0), P(-0.56, -0.025, 0), P(-0.75, 0, 0) }, 255, 245, 210, 255)
end

-- a paintball in flight: a little coloured ball
local function drawBall(b)
  local cam = env.camera
  local ux, uy, uz = cam.x - b.x, cam.y - b.y, cam.z - b.z
  local l = math.sqrt(ux * ux + uy * uy + uz * uz)
  if l < 1e-3 then return end
  local rx, rz = uz / l, -ux / l
  local rl = math.sqrt(rx * rx + rz * rz)
  if rl < 1e-3 then rx, rz, rl = 1, 0, 1 end
  rx, rz = rx / rl, rz / rl
  local s = 0.045
  local pts = {}
  for i = 1, 8 do
    local a = i / 8 * math.pi * 2
    local cu, sv = math.cos(a) * s, math.sin(a) * s
    pts[i] = { b.x + rx * cu, b.y + sv, b.z + rz * cu }
  end
  env.fillPolygon(pts, b.c[1], b.c[2], b.c[3])
end

-- ---------------------------------------------------------------- hitting things
local function hurtEnemy(amount)
  local e = env.enemy
  if not e or not e.active then return end
  e.health = math.max(0, e.health - amount)
  e.flashTime = 0.15
  if e.health <= 0 and env.killEnemy then env.killEnemy() end
end
local function enemyHit(x, y, z, r)
  local e = env.enemy
  if not e or not e.active then return false end
  return (e.x - x) ^ 2 + ((e.y or 0.9) - y) ^ 2 + (e.z - z) ^ 2 < r * r
end

local function splatGround(x, y, z, c)
  local pts = {}
  local n = 12
  local size = 0.35 + rnd() * 0.3
  for i = 1, n do
    local a = i / n * math.pi * 2
    local k = size * (i % 2 == 0 and (0.7 + rnd() * 0.3) or (1 + rnd() * 0.6))
    pts[i] = { math.cos(a) * k, math.sin(a) * k }
  end
  if #splats >= MAX_SPLATS then table.remove(splats, 1) end
  splats[#splats + 1] = { x = x, y = y, z = z, pts = pts, c = c }
end

local function paintHit(b, t, what, thing, nx, ny, nz, d)
  local x, y, z = b.x + d[1] * t, b.y + d[2] * t, b.z + d[3] * t
  local c = b.c
  local SB = env.sandbox
  if what == "prop" then
    if thing.item and not thing.item.model then thing.paint = { c[1], c[2], c[3] } end
    SB.shoot(thing, { b.x, b.y, b.z }, d, t, 0.6)
  elseif what == "block" then
    if not thing.hidden then thing.color = { c[1], c[2], c[3] } end
  elseif what == "cube" then
    local P = env.phys
    local cube = P and P.bodies[thing]
    if cube then cube.r, cube.g, cube.b = c[1], c[2], c[3] end
  elseif what == "ground" then
    if not (env.waterAt and env.waterAt(x, z)) then splatGround(x, y, z, c) end
  end
  local FX = SB.fx
  if FX then FX.paint(x, y, z, c[1], c[2], c[3], nx, ny, nz) end
  play("splat")
end

-- ---------------------------------------------------------------- firing
local function muzzle(vx, vy, vz)
  return toWorld(vx, vy, vz)
end

local function fireRocket()
  local f = basis()
  local x, y, z = muzzle(0.0, -0.1, 1.4)
  local SB = env.sandbox
  SB.shells[#SB.shells + 1] = { shell = true, custom = true, draw = drawRocket, rocket = true,
    x = x, y = y, z = z, dx = f[1], dy = f[2], dz = f[3], speed = 26, life = 7, vx = 0, vy = 0, vz = 0 }
  st.loaded, st.reload, st.nose, st.kick, st.reloadSaid = false, 2.2, 0, 1, false
  local FX = SB.fx
  if FX then
    for _ = 1, 6 do FX.puff(x + f[1] * rnd(), y + f[2] * rnd(), z + f[3] * rnd(), 0.4, 1.4, 0.3, 0.6, 3) end
    FX.jet(x, y, z, f[1], f[2], f[3], 1, 1.5, 0, 0, 0)
  end
  play("rocket")
  if env.shake then env.shake(0.25) end
end

local function firePaint()
  local f = basis()
  local x, y, z = muzzle(0.18, -0.165, 0.95)
  local SB = env.sandbox
  local c = PAINT[st.color]
  local sp = 48
  SB.shells[#SB.shells + 1] = { shell = true, custom = true, draw = drawBall, paint = true, c = c,
    x = x, y = y, z = z, vx = f[1] * sp, vy = f[2] * sp + 0.6, vz = f[3] * sp, life = 3 }
  st.cooldown, st.kick = 0.14, 1
  play("paint")
end


-- one bullet or pellet along d: the game's own hits (enemy, props, cars,
-- walls: env.shootRay, like the pistol), stopped by the ground, blocks and
-- physics cubes (they get a push). Dust where it lands.
local function fireRay(d, damage, range, force)
  local cam = env.camera
  local o = { cam.x, cam.y, cam.z }
  if env.trainShot then env.trainShot(o, d) end -- (GUN TRAINING's targets)
  local SB = env.sandbox
  local t, what, thing, nx, ny, nz = SB.rayWorld(o, d, range)
  local limit = (t and what ~= "prop") and t or range
  local hit = env.shootRay and env.shootRay(o, d, damage, limit, force)
  if hit then return hit end
  if not t then return nil end
  local x, y, z = o[1] + d[1] * t, o[2] + d[2] * t, o[3] + d[3] * t
  if what == "cube" and env.phys then
    local b = env.phys.bodies[thing]
    if b then
      env.phys.wake(b)
      b.vx, b.vy, b.vz = b.vx + d[1] * force, b.vy + d[2] * force + 0.4, b.vz + d[3] * force
    end
  elseif what == "prop" then
    SB.shoot(thing, o, d, t, force)
  end
  if SB.fx and what ~= "prop" then
    SB.fx.puff(x + (nx or 0) * 0.06, y + (ny or 0) * 0.06, z + (nz or 0) * 0.06, 0.1, 0.7, 0.15, 0.5, 1.6)
  end
  return t
end

-- A spent shell out of the gun into the world (weapon/casings.lua):
-- `fwd, right, up` metres from your eye, thrown with `side, lift` m/s.
-- at: a world point to start from instead (the shotgun's port).
local function eject(kind, fwd, right, up, side, lift, at)
  if not env.casing then return end
  local cam = env.camera
  local f, r, u = basis()
  local x = cam.x + f[1] * fwd + r[1] * right + u[1] * up
  local y = cam.y + f[2] * fwd + r[2] * right + u[2] * up
  local z = cam.z + f[3] * fwd + r[3] * right + u[3] * up
  if at then x, y, z = at[1], at[2], at[3] end
  side, lift = side * (0.8 + rnd() * 0.4), lift * (0.8 + rnd() * 0.4)
  local back = -0.3 - rnd() * 0.3
  env.casing(kind, x, y, z,
    r[1] * side + u[1] * lift + f[1] * back, r[2] * side + u[2] * lift + f[2] * back + 0.3,
    r[3] * side + u[3] * lift + f[3] * back, math.atan2(f[1], f[3]) + math.pi * 0.5 + (rnd() - 0.5) * 0.8)
end

local function revolverReload()
  local rv = st.rv
  if rv.reload >= 0 or rv.ammo >= REV.ammo then return end
  rv.reload, rv.auto = 0, -1
  play("revolverReload")
end

local function fireRevolver()
  local rv = st.rv
  if rv.reload >= 0 or rv.cool > 0 then return end
  if rv.ammo <= 0 then revolverReload() return end
  rv.ammo = rv.ammo - 1
  rv.spent = math.min(REV.ammo, rv.spent + 1) -- (an empty case stays in the cylinder until the reload)
  rv.cool, rv.flash, st.kick = REV.cool, 0.06, 1
  rv.spinGoal = rv.spinGoal + math.pi * 2 / REV.ammo
  fireRay((basis()), REV.damage, REV.range, 6)
  play("revolver")
  local FX = env.sandbox.fx
  if FX then
    local x, y, z = toWorld(0.17, -0.15, 0.62)
    FX.puff(x, y, z, 0.08, 0.8, 0.1, 0.4, 1.5)
  end
  if env.shake then env.shake(0.08) end
  if rv.ammo == 0 and not handMode() then rv.auto = 0.4 end -- (empty: it reloads by itself)
end

local function shotgunLoad()
  local sg = st.sg
  if sg.load >= 0 or sg.pump >= 0 or sg.ammo >= SG.ammo then return end
  if sg.reserve <= 0 then notice("NO SPARE SHELLS - GET A SHOTGUN SHELL BOX (Q MENU)") return end
  sg.load, sg.loadEmpty = 0, sg.ammo == 0
end

local function fireShotgun(double)
  local sg = st.sg
  if sg.pump >= 0 then
    if sg.wait ~= 0 then play("dryFire") end -- (pumping by hand and you forgot: click)
    return
  end
  if sg.load >= 0 then
    -- a click while loading: stop loading (it fires on the next click)
    sg.load = -1
    if sg.loadEmpty then sg.pump, sg.spent, sg.pumpLen = 0, false, SG.pump sg.wait = handMode() and 1 or 0 end
    return
  end
  if sg.ammo <= 0 then shotgunLoad() return end
  -- right click: both of the next two shells at once (only one left: one)
  local shells = (double and sg.ammo >= 2) and 2 or 1
  sg.ammo = sg.ammo - shells
  sg.flash, st.kick = shells == 2 and 0.1 or 0.07, 1
  local f, r, u = basis()
  local spread = shells == 2 and SG.spread * 1.35 or SG.spread
  for _ = 1, SG.pellets * shells do
    local a, m = rnd() * math.pi * 2, math.sqrt(rnd()) * spread
    local ox, oy = math.cos(a) * m, math.sin(a) * m
    local d = { f[1] + r[1] * ox + u[1] * oy, f[2] + r[2] * ox + u[2] * oy, f[3] + r[3] * ox + u[3] * oy }
    local l = math.sqrt(d[1] * d[1] + d[2] * d[2] + d[3] * d[3])
    d[1], d[2], d[3] = d[1] / l, d[2] / l, d[3] / l
    fireRay(d, shells == 2 and SG.doubleDamage or SG.damage, SG.range, 3)
  end
  play("shotgun")
  if shells == 2 then play("shotgun") end -- (louder: two shells)
  local FX = env.sandbox.fx
  if FX then
    local x, y, z = toWorld(0.19, -0.18, 1.0)
    for _ = 1, 3 do FX.puff(x + f[1] * rnd() * 0.3, y, z + f[3] * rnd() * 0.3, 0.12, 0.9, 0.15, 0.4, 1.8) end
  end
  if env.shake then env.shake(shells == 2 and 0.28 or 0.15) end
  sg.pump, sg.spent = 0, true
  sg.wait = handMode() and 1 or 0 -- (by hand: 1 waits to be pulled back, 2 to be pushed)
  sg.pumpLen = shells == 2 and SG.doublePump or SG.pump
  sg.spentCount = shells
end

local function bash()
  local f = basis()
  local cam = env.camera
  local SB = env.sandbox
  local hit = false
  -- the enemy in front of you: hurt and shoved
  local e = env.enemy
  if e and e.active then
    local dx, dz = e.x - cam.x, e.z - cam.z
    local d = math.sqrt(dx * dx + dz * dz)
    local fl = math.sqrt(f[1] * f[1] + f[3] * f[3])
    if d < 2.7 and d > 0.01 and (dx * f[1] + dz * f[3]) / (d * fl) > 0.55 then
      hurtEnemy(35)
      if env.shoveEnemy then env.shoveEnemy(dx / d * 1.6, dz / d * 1.6) end
      hit = true
    end
  end
  -- props and cubes: three rays across the shield
  for _, a in ipairs({ -0.35, 0, 0.35 }) do
    local c, s = math.cos(a), math.sin(a)
    local d = { f[1] * c + f[3] * s, f[2], -f[1] * s + f[3] * c }
    local t, what, thing = SB.rayWorld({ cam.x, cam.y - 0.3, cam.z }, d, 2.8)
    if t and what == "prop" then
      SB.shoot(thing, { cam.x, cam.y - 0.3, cam.z }, d, t, 30)
      hit = true
    elseif t and what == "cube" and env.phys then
      local b = env.phys.bodies[thing]
      env.phys.wake(b)
      b.vx, b.vy, b.vz = b.vx + d[1] * 9, b.vy + 2, b.vz + d[3] * 9
      hit = true
    end
  end
  if hit then
    local x, y, z = toWorld(0, -0.1, 0.9)
    if SB.fx then
      for _ = 1, 3 do SB.fx.jet(x, y, z, f[1], f[2] + 0.4, f[3], 0.3, 0.5, 0, 0, 0) end
    end
    if env.shake then env.shake(0.15) end
  end
  play("bash")
end

-- the flamethrower's flame this frame: fire, what it hits, what burns
local function flame(dt)
  local f = basis()
  local x, y, z = muzzle(0.2, -0.19, 1.0)
  local SB = env.sandbox
  local FX = SB.fx
  if FX then FX.flame(x, y, z, f[1], f[2], f[3], 0, 0, 0) end
  local cam = env.camera
  local reach = 9
  local t, what = SB.rayWorld({ x, y, z }, f, reach)
  local stop = t or reach
  if t and FX and rnd() < 0.25 then
    local hx, hy, hz = x + f[1] * t, y + f[2] * t, z + f[3] * t
    if what == "ground" and not (env.waterAt and env.waterAt(hx, hz)) then FX.burnSpot(hx, hy, hz) end
  end
  -- the enemy in the flame
  local e = env.enemy
  if e and e.active then
    local dx, dy, dz = e.x - x, (e.y or 0.9) - y, e.z - z
    local d = math.sqrt(dx * dx + dy * dy + dz * dz)
    if d < stop + 0.6 and d > 0.01 and (dx * f[1] + dy * f[2] + dz * f[3]) / d > 0.9 then
      st.enemyBurn = st.enemyBurn + 55 * dt
      if st.enemyBurn >= 1 then
        local n = math.floor(st.enemyBurn)
        st.enemyBurn = st.enemyBurn - n
        hurtEnemy(n)
      end
    end
  end
  -- props in the flame: balloons pop, barrels cook, the rest catch fire
  for _, o in ipairs(SB.entities) do
    if not o.gone then
      local dx, dy, dz = o.x - x, o.y - y, o.z - z
      local along = dx * f[1] + dy * f[2] + dz * f[3]
      if along > 0 and along < stop + 0.5 then
        local px, py, pz = dx - f[1] * along, dy - f[2] * along, dz - f[3] * along
        local width = 0.25 + along * 0.14 + math.max(o.hx, o.hy, o.hz)
        if px * px + py * py + pz * pz < width * width then
          if o.kind == "balloon" then
            SB.pop(o)
          elseif o.kind == "barrel" then
            if not o.fuse and not o.leak then o.fuse, o.fuseMax = 1.0, 1.0 end
          elseif not o.item.vehicle and not o.item.seat and o.kind ~= "engine" then
            o.heat = (o.heat or 0) + dt
            if o.heat > 1.6 and not o.burning then o.burning = 2.4 end
          end
        end
      end
    end
  end
  local _ = cam
end

-- ---------------------------------------------------------------- every frame
-- rockets in flight: each has a roar (4 at most) that follows it, so it
-- gets quieter as it flies away. A rocket that is gone: its roar stops.
local rocketSlots = {} -- slot (1-4) -> the rocket
local function rocketSound(p)
  if not env.rocketSound then return end
  p.soundSeen = st.soundFrame
  local start = false
  p.age = (p.age or 0) + (st.dt or 0)
  if not p.soundSlot and p.age < 0.25 then return end -- (the launch sound plays first)
  if not p.soundSlot then
    local pick, oldest
    for s = 1, 4 do
      if not rocketSlots[s] then pick = s break end
      if not oldest or rocketSlots[s].life < rocketSlots[oldest].life then oldest = s end
    end
    pick = pick or oldest
    if rocketSlots[pick] then rocketSlots[pick].soundSlot = nil end -- (that one goes quiet)
    rocketSlots[pick], p.soundSlot, start = p, pick, true
  end
  env.rocketSound(p.soundSlot, G.SOUND.rocketFlight, p.x, p.y, p.z, start, p.life)
end
local function rocketSoundsDone()
  for s = 1, 4 do
    local p = rocketSlots[s]
    if p and (p.soundSeen ~= st.soundFrame or p.soundSlot ~= s) then
      rocketSlots[s] = nil
      if p.soundSlot == s then p.soundSlot = nil env.rocketSound(s) end
    end
  end
end

-- take a gadget out (the weapon picker): puts away the weapon / tool
-- the shotgun's pump by hand (controller gun mode): "back", then "forward"
-- (true: it moved)
function G.pump(how)
  local sg = st.sg
  if how == "back" and sg.wait == 1 then sg.wait = 2 return true end
  if how == "forward" and sg.wait == 2 then sg.wait = 0 return true end
  return false
end

function G.equip(id)
  for _, s in ipairs(SLOTS) do
    if s.id == id then
      if G.active ~= id then
        G.active = id
        if env.unequip then env.unequip() end
        env.sandbox.tool = nil
        say(s.label, 1.2)
      end
      return
    end
  end
end

function G.update(dt, keys, blocked)
  clock = clock + dt
  local SB = env.sandbox
  -- (choosing one: the weapon picker, weapon/weapon_menu.lua, calls G.equip)
  if SB.tool or (env.weaponEquipped and env.weaponEquipped()) then G.active = nil end
  local buttons = tonumber(env.SDL.SDL_GetMouseState(nil, nil)) or 0
  local left, right = buttons % 2 == 1, math.floor(buttons / 4) % 2 == 1
  local usable = G.active and not blocked and not SB.menuOpen and not SB.seat
  local id = G.active
  local press = left and not st.leftWas
  local rpress = right and not st.rightWas
  st.leftWas, st.rightWas = left, right
  st.kick = math.max(0, st.kick - dt * 6)
  st.cooldown = math.max(0, st.cooldown - dt)
  -- flamethrower: fuel burns while you hold the trigger, refills after
  local wasFiring = st.firing
  st.firing = usable and id == "flamethrower" and left and st.fuel > 0
  if st.firing then
    st.fuel = math.max(0, st.fuel - 11 * dt)
    st.kick = math.min(1, st.kick + dt * 10) * 0.3
    -- each new click starts the sound again from the beginning; held, the
    -- steady flame takes over just before the start ends and loops
    if env.flameSound then
      if not wasFiring then
        env.flameSound("start", G.SOUND.flame)
        st.flameTime, st.flameLooping = 0, false
      end
      st.flameTime = st.flameTime + dt
      if not st.flameLooping and st.flameTime >= 2.43 - 0.12 then
        st.flameLooping = true
        env.flameSound("loop", G.SOUND.flameLoop)
      end
    end
    flame(dt)
  elseif wasFiring and env.flameSound then
    env.flameSound("stop") -- (let go: the sound stops)
  end
  if not st.firing and not st.vrFiring then
    st.fuel = math.min(100, st.fuel + (left and id == "flamethrower" and 0 or 9) * dt)
  end
  -- props slowly cool down out of the flame
  for _, o in ipairs(SB.entities) do
    if o.heat and not st.firing then o.heat = math.max(0, o.heat - dt * 0.5) end
  end
  -- rocket launcher: fire, then the next rocket slides in
  if usable and id == "rocket" and press then
    if st.loaded then fireRocket() else say("RELOADING...", 0.6) end
  end
  if not st.loaded and not G.vrManual then -- (Desk VR: loaded by hand, G.vrLoad)
    st.reload = st.reload - dt
    if st.reload <= 2.0 and not st.reloadSaid then st.reloadSaid = true play("reload") end
    -- the rocket snaps in (see modelRocket): a small kick
    if st.nose < 1 and st.reload <= 2.2 - 1.07 then st.nose, st.kick = 1, math.max(st.kick, 0.35) end
    if st.reload <= 0 then st.loaded, st.nose = true, 1 end
  end
  -- paint gun: hold to keep shooting, right click: the next colour
  if usable and id == "paint" then
    if left and st.cooldown <= 0 then firePaint() end
    if rpress then st.color = st.color % #PAINT + 1 end
  end
  -- shotgun shell boxes (Q menu): walk over one to take its shells
  local sgs = st.sg
  if SB and SB.take and sgs.reserve < SG.reserveMax then
    local cam = env.camera
    for _, e in ipairs(SB.entities) do
      if e.kind == "shellbox" and not e.gone then
        local dx, dz = e.x - cam.x, e.z - cam.z
        if dx * dx + dz * dz < 1.1 * 1.1 and e.y < cam.y and e.y > cam.y - 2.4 and SB.take(e) then
          sgs.reserve = math.min(SG.reserveMax, sgs.reserve + SG.boxShells)
          notice("+" .. SG.boxShells .. " SHOTGUN SHELLS  (" .. sgs.reserve .. " / " .. SG.reserveMax .. ")")
          play("shell")
          break
        end
      end
    end
  end
  -- revolver: click to fire, R (or empty) to reload
  local rv = st.rv
  local rDown = keys and keys[21] ~= nil and keys[21] ~= 0
  local rPress = rDown and not st.rWas
  st.rWas = rDown
  rv.cool = math.max(0, rv.cool - dt)
  rv.flash = math.max(0, rv.flash - dt)
  rv.spin = rv.spin + (rv.spinGoal - rv.spin) * math.min(1, dt * 18)
  if id ~= "revolver" then rv.reload, rv.auto = -1, -1 end
  if usable and id == "revolver" then
    if press then fireRevolver() end
    if rPress then revolverReload() end
  end
  if rv.auto >= 0 then
    rv.auto = rv.auto - dt
    if rv.auto < 0 then revolverReload() end
  end
  if rv.reload >= 0 then
    local before = rv.reload
    rv.reload = rv.reload + dt
    -- swung out: the empty cases all drop out of the cylinder's back at once
    if before < REV.drop and rv.reload >= REV.drop then
      for n = 1, rv.spent do
        local at = st.cylAt and { st.cylAt[1] + (rnd() - 0.5) * 0.02, st.cylAt[2] - n * 0.004,
          st.cylAt[3] + (rnd() - 0.5) * 0.02 }
        eject("revolver", 0.38, 0.17, -0.2, -0.3 - rnd() * 0.3, -0.6, at)
      end
      rv.spent = 0
    end
    if rv.reload >= REV.reload then rv.reload, rv.ammo = -1, REV.ammo end
  end
  -- shotgun: click to fire (then it pumps), R to load shells one by one
  local sg = st.sg
  sg.flash = math.max(0, sg.flash - dt)
  if id ~= "shotgun" then
    sg.load = -1
    if sg.pump >= 0 then sg.pump, sg.wait = -1, 0 end
  end
  if usable and id == "shotgun" then
    if press then fireShotgun() elseif rpress then fireShotgun(true) end
    if rPress then shotgunLoad() end
  end
  if sg.pump >= 0 then
    local before = sg.pump
    local out = SG.pumpAt + sg.pumpLen * SG.ejectAt
    sg.pump = sg.pump + dt
    -- (by hand: it stops before the pull, and pulled back)
    if sg.wait == 1 then sg.pump = math.min(sg.pump, SG.pumpAt * 0.99)
    elseif sg.wait == 2 then sg.pump = math.min(sg.pump, out) end
    if before < SG.pumpAt and sg.pump >= SG.pumpAt then play("pump") end
    -- pulled back: the spent shell(s) fly out of the port on the gun's left
    -- side (the hole in your model), off to the left
    if sg.spent and before < out and sg.pump >= out then
      -- out of the port itself, up and off to the left
      for n = 1, sg.spentCount do
        local at = st.portAt and { st.portAt[1], st.portAt[2] + (n - 1) * 0.02, st.portAt[3] }
        eject("shotgun", 0.42, 0.17, -0.17 + n * 0.02, -(1.5 + n * 0.3), 2.2, at)
      end
    end
    if sg.pump >= SG.pumpAt + sg.pumpLen then
      sg.pump = -1
      if sg.ammo == 0 and not handMode() then shotgunLoad() end -- (empty: start loading)
    end
  end
  if sg.load >= 0 then
    local before = math.floor(sg.load / SG.shell)
    sg.load = sg.load + dt
    if math.floor(sg.load / SG.shell) > before then
      sg.ammo = math.min(SG.ammo, sg.ammo + 1)
      sg.reserve = math.max(0, sg.reserve - 1)
      play("shell")
      if sg.ammo >= SG.ammo or sg.reserve <= 0 then
        sg.load = -1
        if sg.loadEmpty then -- (a shell into the chamber)
          sg.pump, sg.spent, sg.pumpLen = 0, false, SG.pump
          sg.wait = handMode() and 1 or 0
        end
      end
    end
  end
  -- spike shield: right holds it up, left bashes
  local want = (usable and id == "shield" and right) and 1 or 0
  st.raise = st.raise + (want - st.raise) * math.min(1, dt * 10)
  st.bashCool = math.max(0, st.bashCool - dt)
  if usable and id == "shield" and press and st.bashCool <= 0 then
    st.bash, st.bashDone, st.bashCool = 0, false, 0.7
  end
  if st.bash >= 0 then
    st.bash = st.bash + dt
    if st.bash > 0.15 and not st.bashDone then st.bashDone = true bash() end
    if st.bash > 0.35 then st.bash = -1 end
  end
  -- things in flight (in the mod's shell list, drawn there)
  local list = SB.shells
  st.soundFrame = (st.soundFrame or 0) + 1
  st.dt = dt
  for i = #list, 1, -1 do
    local p = list[i]
    if p.custom and p.rocket then rocketSound(p) end
    if p.custom then
      p.life = p.life - dt
      local d, dist
      if p.rocket then
        p.speed = math.min(72, p.speed + 70 * dt)
        -- (a slight wobble)
        p.dy = p.dy - 0.02 * dt
        local l = math.sqrt(p.dx * p.dx + p.dy * p.dy + p.dz * p.dz)
        p.dx, p.dy, p.dz = p.dx / l, p.dy / l, p.dz / l
        d = { p.dx, p.dy, p.dz }
        dist = p.speed * dt
      else
        p.vy = p.vy - 7 * dt
        local sp = math.sqrt(p.vx * p.vx + p.vy * p.vy + p.vz * p.vz)
        d = { p.vx / sp, p.vy / sp, p.vz / sp }
        dist = sp * dt
      end
      local t, what, thing, nx, ny, nz = SB.rayWorld({ p.x, p.y, p.z }, d, dist)
      -- the enemy along the way
      if not t then
        for k = 1, 4 do
          local s = dist * k / 4
          if enemyHit(p.x + d[1] * s, p.y + d[2] * s, p.z + d[3] * s, p.rocket and 1.0 or 0.6) then
            t, what = s, "enemy"
            break
          end
        end
      end
      if t then
        table.remove(list, i)
        if p.rocket then
          local x, y, z = p.x + d[1] * t, p.y + d[2] * t, p.z + d[3] * t
          if what == "prop" and thing.kind == "barrel" then SB.explode(thing) end
          if SB.fx then SB.fx.explode(x, y + 0.2, z, 6) end
          SB.playSound("explode", x, y, z)
          SB.blastAt(x, y, z, 6.5, 1.6)
        else
          if what == "enemy" then hurtEnemy(6) end
          paintHit(p, t, what, thing, nx or 0, ny or 1, nz or 0, d)
        end
      elseif p.life <= 0 then
        table.remove(list, i)
      else
        if p.rocket then
          p.x, p.y, p.z = p.x + d[1] * dist, p.y + d[2] * dist, p.z + d[3] * dist
          if SB.fx then
            SB.fx.puff(p.x - p.dx * 0.6, p.y - p.dy * 0.6, p.z - p.dz * 0.6, 0.15, 1.6, 0.25, 0.3, 4)
          end
        else
          p.x, p.y, p.z = p.x + p.vx * dt, p.y + p.vy * dt, p.z + p.vz * dt
        end
      end
    end
  end
  rocketSoundsDone()
end

-- you take less damage behind a raised shield
function G.damageScale()
  if G.active == "shield" and st.raise > 0.6 then return 0.25 end
  return 1
end

-- ---------------------------------------------------------------- drawing
-- arms (from main.lua): given where the hands go, it returns the arms'
-- drawing (draw("right") / draw("left")), or nil
local iconPhysgun, iconToolgun -- (the two sandbox tools' models, further down)
function G.drawView(arms)
  local tool = env.sandbox.tool
  if tool ~= "physgun" and tool ~= "toolgun" then tool = nil end
  if not G.active and not tool then return end
  st.realArms, st.hands = arms ~= nil, {}
  local cam = env.camera
  local moving = env.moving and env.moving() or 0
  st.sway = st.sway + (moving > 0 and 1 or 0) * 0.016 * 9
  local bob = -math.abs(math.sin(st.sway)) * 0.012 * moving + math.sin(clock * 1.7) * 0.003
  local id = G.active or tool
  if id == "flamethrower" then modelFlamethrower(bob)
  elseif id == "physgun" then iconPhysgun(bob)
  elseif id == "toolgun" then iconToolgun(bob)
  elseif id == "rocket" then modelRocket(bob)
  elseif id == "paint" then modelPaint(bob)
  elseif id == "shield" then modelShield(bob)
  elseif id == "revolver" then modelRevolver(bob)
  elseif id == "shotgun" then modelShotgun(bob) end
  -- the right arm behind the gadget, the left one in front of it
  local draw = arms and arms(st.hands)
  if env.flushModels then env.flushModels() end -- (start a fresh batch: everything here has a depth)
  if draw and st.hands.right then draw("right") end
  drawMeshes()
  flush()
  if draw and st.hands.left then draw("left") end
  local _ = cam
end

-- ---------------------------------------------------------------- Desk VR
-- A gadget in a Desk VR hand (weapon/vr_desk.lua). Its model is built the
-- same as in first person (in the view space of a pretend camera), then
-- G.vrDraw moves every point with map (pretend view -> real view) and turns
-- every normal with turn. vr_desk puts the pretend camera where the model's
-- grip (G.vrGrip) lands on the hand, pointing where the hand aims, and moves
-- the real camera there for G.vrFire: the gadget's own shots then leave its
-- own muzzle, as in first person.
-- a rocket in your other hand (Desk VR reload): held round its middle
local function modelRound()
  setFrame(0, 0, 0, 0, 0, 0)
  rocketParts(1.5, true)
  hand("right", 0, -0.02, 1.36)
end
local VR_MODELS = { flamethrower = modelFlamethrower, rocket = modelRocket, paint = modelPaint, shield = modelShield,
  round = modelRound }
-- the shell seen in the shotgun's port (Desk VR draws it in its own
-- shotgun): "live" or "fired" -> { list = triangles, textures }, or nil
function G.portShell(which)
  local M = env.guns and env.guns.shotgun
  if not M then return nil end
  return portShell(M, which) or nil
end
-- Desk VR is on: the rocket launcher is loaded by hand
G.vrManual = false
function G.vrLoaded() return st.loaded end
-- where the rocket launcher's mouth is (the pretend view, after G.vrGrip("rocket"))
function G.vrMouth() return st.mouth, st.front end
-- a rocket pushed in by hand
function G.vrLoad()
  if st.loaded then return false end
  st.loaded, st.nose, st.reload, st.reloadSaid = true, 1, 0, true
  st.kick = math.max(st.kick, 0.35)
  play("reload")
  return true
end
function G.vrHas(id) return VR_MODELS[id] ~= nil end
local function vrBuild(id)
  st.realArms, st.hands = true, {} -- (hand() only says where the hands go)
  VR_MODELS[id](0)
end
-- where the hand holds it (the pretend view space): the right hand, the
-- shield's left
function G.vrGrip(id)
  vrBuild(id)
  for i = 1, npoly do polys[i].d = nil end
  npoly = 0
  return st.hands.right or st.hands.left
end
function G.vrDraw(id, map, turn, depth)
  vrMap, vrTurn = map, turn
  local ok, problem = pcall(vrBuild, id)
  vrMap, vrTurn = nil, nil
  if ok then flush(depth) else
    for i = 1, npoly do polys[i].d = nil end
    npoly = 0
    error(problem)
  end
end
-- the trigger of a gadget in a Desk VR hand (the camera is at the pretend
-- one): held = FIRE is down, pressed = just pressed
function G.vrFire(id, held, pressed, dt)
  if id == "paint" then
    if held and st.cooldown <= 0 then firePaint() end
  elseif id == "rocket" then
    if pressed then
      if st.loaded then fireRocket()
      elseif G.vrManual then say("EMPTY - OTHER HAND: GRAB A ROCKET, PUT IT IN THE FRONT", 1.5)
      else say("RELOADING...", 0.6) end
    end
  elseif id == "shield" then
    if pressed and st.bashCool <= 0 then st.bashCool = 0.7 bash() end
  elseif id == "flamethrower" then
    local was = st.vrFiring
    st.vrFiring = held and st.fuel > 0
    if st.vrFiring then
      st.fuel = math.max(0, st.fuel - 11 * dt)
      st.kick = math.min(1, st.kick + dt * 10) * 0.3
      if env.flameSound then
        if not was then
          env.flameSound("start", G.SOUND.flame)
          st.flameTime, st.flameLooping = 0, false
        end
        st.flameTime = st.flameTime + dt
        if not st.flameLooping and st.flameTime >= 2.43 - 0.12 then
          st.flameLooping = true
          env.flameSound("loop", G.SOUND.flameLoop)
        end
      end
      flame(dt)
    elseif was and env.flameSound then
      env.flameSound("stop")
    end
    if held and st.fuel <= 0 then say("NO FUEL - LET GO, IT REFILLS", 0.6) end
  end
end
-- (let go of the flamethrower: its flame and sound stop)
function G.vrStop()
  if st.vrFiring and env.flameSound then env.flameSound("stop") end
  st.vrFiring = false
end
-- what the HUD says about it
function G.vrStatus(id)
  if id == "flamethrower" then return string.format("FLAMETHROWER  FUEL %d%%", math.floor(st.fuel)) end
  if id == "rocket" then
    if st.loaded then return "ROCKET LAUNCHER  LOADED" end
    if G.vrManual then return "ROCKET LAUNCHER  EMPTY", "OTHER HAND: GRAB = TAKE A ROCKET, PUT IT IN THE FRONT" end
    return "ROCKET LAUNCHER  RELOADING..."
  end
  if id == "paint" then return "PAINT GUN" end
  if id == "shield" then return "SPIKE SHIELD  FIRE: BASH" end
  return id
end

-- ---------------------------------------------------------------- pictures
-- The two sandbox tools: held in first person like the paint gun, and the
-- same models make their pictures in the weapon picker.
function iconPhysgun(bob)
  setFrame(0.18, -0.19 + (bob or 0), 0.3, 0.03, -0.05, 0)
  local BLUE, GLOW = { 60, 150, 255 }, { 150, 220, 255 }
  box(0, 0, 0.1, 0.04, 0.045, 0.16, { 52, 56, 66 })            -- body
  box(0, 0.05, 0.1, 0.03, 0.008, 0.12, BLUE)                    -- glowing strip on top
  cyl(0, 0.005, 0.26, 0.05, 0.36, 0.04, 10, function(i) return i % 2 == 0 and { 70, 76, 90 } or { 90, 96, 110 } end, true)
  cyl(0, 0.005, 0.36, 0.03, 0.5, 0.022, 8, solid(GLOW), true)   -- the glowing tip
  for k = 0, 2 do                                               -- three prongs round it
    local a = k / 3 * math.pi * 2
    box(math.cos(a) * 0.045, 0.005 + math.sin(a) * 0.045, 0.43, 0.008, 0.008, 0.06, { 150, 156, 168 })
  end
  box(0, -0.075, 0.03, 0.018, 0.05, 0.022, { 30, 30, 34 })     -- grip
  hand("right", 0, -0.1, 0.03)
  hand("left", -0.005, -0.045, 0.3, 0.01)
end
function iconToolgun(bob)
  setFrame(0.18, -0.18 + (bob or 0), 0.3, 0.03, -0.05, 0)
  box(0, 0, 0.1, 0.035, 0.04, 0.15, { 150, 154, 162 })          -- body
  box(0.036, 0.0, 0.08, 0.002, 0.03, 0.07, { 40, 44, 52 })     -- the little screen
  box(0.039, 0.0, 0.08, 0.001, 0.022, 0.06, { 80, 200, 120 })
  cyl(0, 0.01, 0.25, 0.018, 0.42, 0.014, 8, solid({ 70, 72, 80 }), true)  -- barrel
  box(0, 0.05, 0.12, 0.012, 0.01, 0.06, { 230, 150, 40 })      -- orange top
  box(0, -0.07, 0.03, 0.017, 0.05, 0.022, { 36, 36, 40 })      -- grip
  hand("right", 0, -0.095, 0.03)
  hand("left", -0.005, -0.03, 0.27, 0.01)
end

-- each picture's turn (pitch, yaw, roll): seen from the side, a little from above
local ICON_TURN = {
  flamethrower = { 0.35, 1.25, 0 }, rocket = { 0.3, 1.25, 0 }, paint = { 0.35, 1.25, 0 },
  shield = { 0.15, math.pi - 0.45, 0 }, physgun = { 0.35, 1.25, 0 }, toolgun = { 0.35, 1.25, 0 },
  revolver = { 0.25, 1.35, 0 }, shotgun = { 0.25, 1.35, 0 },
}

-- A picture of a gadget (or a sandbox tool) in a box on the screen.
-- fill(points {x, y}, r, g, b, a) paints a flat polygon. Returns false if
-- there is no picture for that id.
function G.drawIcon(id, x, y, w, h, fill)
  local model = ({ flamethrower = modelFlamethrower, rocket = modelRocket, paint = modelPaint,
    shield = modelShield, physgun = iconPhysgun, toolgun = iconToolgun,
    revolver = modelRevolver, shotgun = modelShotgun })[id]
  if not model then return false end
  -- (as it looks resting: no kick, loaded, shield down)
  -- (and no hands in the picture)
  local saved = { st.kick, st.loaded, st.reload, st.raise, st.bash, st.hands, st.realArms }
  st.kick, st.loaded, st.reload, st.raise, st.bash, st.hands, st.realArms = 0, true, 0, 0, -1, {}, true
  iconTurn = ICON_TURN[id]
  npoly = 0
  local ok = pcall(model, 0)
  iconTurn = nil
  st.kick, st.loaded, st.reload, st.raise, st.bash, st.hands, st.realArms = saved[1], saved[2], saved[3], saved[4], saved[5], saved[6], saved[7]
  -- a real model (revolver, shotgun): its triangles in view space too
  local tris = {}
  for _, q in ipairs(meshQueue) do
    local toView = eachMeshCorner(q)
    local cache = {}
    local function at(v)
      local p = cache[v]
      if not p then p = { toView(v) } cache[v] = p end
      return p
    end
    for _, t in ipairs(q.list) do
      local a, b, c = at(t[1]), at(t[2]), at(t[3])
      tris[#tris + 1] = { a, b, c, t = t, d = a[3] + b[3] + c[3], tex = q.model.textures }
    end
  end
  for i = #meshQueue, 1, -1 do meshQueue[i] = nil end
  if not ok or (npoly == 0 and #tris == 0) then npoly = 0 return false end
  -- fit it in the box
  local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
  local function grow(v)
    if v[1] < minX then minX = v[1] end
    if v[1] > maxX then maxX = v[1] end
    if v[2] < minY then minY = v[2] end
    if v[2] > maxY then maxY = v[2] end
  end
  for i = 1, npoly do
    for _, v in ipairs(polys[i].v) do grow(v) end
  end
  for _, t in ipairs(tris) do grow(t[1]) grow(t[2]) grow(t[3]) end
  local k = math.min(w / math.max(1e-6, maxX - minX), h / math.max(1e-6, maxY - minY))
  local cx, cy = (minX + maxX) * 0.5, (minY + maxY) * 0.5
  if #tris > 0 then
    table.sort(tris, function(a, b) return a.d > b.d end)
    local function pt(v) return { x + w * 0.5 + (v[1] - cx) * k, y + h * 0.5 - (v[2] - cy) * k } end
    for _, e in ipairs(tris) do env.drawTriangle({ pt(e[1]), pt(e[2]), pt(e[3]) }, e.t, e.tex) end
    if env.flushModels then env.flushModels() end
  end
  local list = {}
  for i = 1, npoly do list[i] = polys[i] end
  table.sort(list, function(a, b) return a.d > b.d end) -- far first
  for _, p in ipairs(list) do
    local pts = {}
    for j, v in ipairs(p.v) do pts[j] = { x + w * 0.5 + (v[1] - cx) * k, y + h * 0.5 - (v[2] - cy) * k } end
    fill(pts, math.floor(p.r), math.floor(p.g), math.floor(p.b), p.a or 255)
  end
  for i = 1, #polys do polys[i].d = nil end
  npoly = 0
  return true
end

-- paint on the ground
function G.drawGround()
  local cam = env.camera
  for i, s in ipairs(splats) do
    if (s.x - cam.x) ^ 2 + (s.z - cam.z) ^ 2 < 70 * 70 then
      local pts = {}
      local y = s.y + 0.03 + i * 0.00002
      for k, p in ipairs(s.pts) do pts[k] = { s.x + p[1], y, s.z + p[2] } end
      env.fillPolygon(pts, s.c[1], s.c[2], s.c[3])
    end
  end
end

function G.clear()
  for i = #splats, 1, -1 do splats[i] = nil end
end

function G.drawHud(width, height)
  if not G.active then return end
  local x, y = width - 250, height - 96
  env.color(14, 16, 20, 200)
  env.rect(x - 10, y - 10, 240, 82)
  local label
  for _, s in ipairs(SLOTS) do if s.id == G.active then label = s.label end end
  env.text(label, x, y, 2, 255, 225, 120)
  local id = G.active
  if id == "flamethrower" then
    env.text("FUEL", x, y + 24, 2, 220, 220, 220)
    env.color(40, 40, 44, 255) env.rect(x + 50, y + 24, 160, 14)
    local f = st.fuel / 100
    env.color(math.floor(255 - 60 * f), math.floor(80 + 120 * f), 40, 255) env.rect(x + 50, y + 24, math.floor(160 * f), 14)
    hint("HOLD LEFT: FIRE", x, y + 48, 2, 170, 180, 190)
  elseif id == "rocket" then
    if st.loaded then env.text("LOADED", x, y + 24, 2, 120, 230, 140)
    else env.text("RELOADING...", x, y + 24, 2, 240, 170, 80) end
    hint("LEFT: FIRE", x, y + 48, 2, 170, 180, 190)
  elseif id == "paint" then
    local c = PAINT[st.color]
    env.text("COLOUR", x, y + 24, 2, 220, 220, 220)
    env.color(c[1], c[2], c[3], 255) env.rect(x + 74, y + 22, 40, 16)
    hint("LEFT: SHOOT  RIGHT: COLOUR", x, y + 48, 2, 170, 180, 190)
  elseif id == "shield" then
    env.text(st.raise > 0.6 and "BLOCKING" or "LOWERED", x, y + 24, 2, st.raise > 0.6 and 120 or 200,
      st.raise > 0.6 and 230 or 200, st.raise > 0.6 and 140 or 200)
    hint("RIGHT: RAISE  LEFT: BASH", x, y + 48, 2, 170, 180, 190)
  elseif id == "revolver" or id == "shotgun" then
    local gun = id == "revolver" and st.rv or st.sg
    local max = id == "revolver" and REV.ammo or SG.ammo
    -- one mark per round: brass for the revolver, red shells for the shotgun
    local step = id == "shotgun" and 17 or 20
    for n = 1, max do
      local on = n <= gun.ammo
      if id == "revolver" then env.color(on and 214 or 50, on and 176 or 50, on and 80 or 54, 255)
      else env.color(on and 200 or 50, on and 44 or 50, on and 36 or 54, 255) end
      env.rect(x + (n - 1) * step, y + 24, step - 5, 14)
    end
    if id == "shotgun" then
      -- the spare shells (from shell boxes), red when there are none
      local none = st.sg.reserve <= 0
      env.text("+" .. st.sg.reserve, x + 142, y + 24, 2, none and 230 or 220, none and 90 or 220, none and 80 or 220)
      if st.sg.load >= 0 then env.text("LOADING...", x + 100, y, 2, 240, 170, 80) end
    elseif st.rv.reload >= 0 then
      env.text("RELOADING...", x + 128, y + 24, 2, 240, 170, 80)
    end
    if handMode() and env.padHint then
      -- controller gun mode: what to do by hand now
      local sg = st.sg
      local text = id == "revolver" and "SWING: FIRE  {RS} LEFT: RELOAD" or
        (sg.wait == 1 and "{TOUCH} SLIDE: PULL PUMP") or (sg.wait == 2 and "{TOUCH} SLIDE: PUSH PUMP") or
        "SWING: FIRE  {RS} LEFT+RIGHT: LOAD"
      env.padHint(text, x, y + 48, 2, (sg.wait or 0) > 0 and id == "shotgun" and 255 or 170, 200, 120)
    else
      hint(id == "shotgun" and "LEFT: 1  RIGHT: 2  R: LOAD" or "LEFT: FIRE  R: RELOAD", x, y + 48, 2, 170, 180, 190)
    end
  end
end

function G.init(options) env = options end
-- (for tests: fire without the mouse)
G.test = { rocket = function() fireRocket() end, paint = function() firePaint() end, bash = function() bash() end,
  flame = function(dt) flame(dt) end, revolver = function() fireRevolver() end,
  shotgun = function() fireShotgun() end, shotgun2 = function() fireShotgun(true) end,
  load = function() shotgunLoad() end, state = st }

return G
