-- DESK VR: play "VR" with two mice, no headset.
--
--   LEFT MOUSE   moves your left hand      RIGHT MOUSE   moves your right hand
--   move it      hand up / down / left / right (anywhere in front of you)
--   scroll       hand forward / back
--
--   LEFT HAND    left click  grab / let go     right click  fire
--   RIGHT HAND   right click grab / let go     left click   fire
--   (the outer button grabs, the inner button fires)
--   MIDDLE CLICK (either mouse)  call the guns back in front of you
--   GRAB setting: TOGGLE (click to grab, click again to let go) or
--                 HOLD (keep the button down to keep holding)
--
-- GUNS (lying in front of you; everything is worked by hand):
--   PISTOL    17 in the magazine + 1 in the chamber. Empty: the slide stays
--             back. FLICK the gun hand LEFT (fast): the magazine drops out.
--             The OTHER hand presses GRAB (away from the table): it takes a
--             full magazine - put it UNDER THE GRIP: it clicks in. Then the
--             other hand on the SLIDE (top, at the back) and GRAB: it racks a
--             round in. (A magazine swapped before it is empty: no rack.)
--   REVOLVER  6 chambers, single action: FIRE once cocks the hammer, FIRE
--             again shoots the chamber at the top. FAN IT: hold it in one
--             hand, press FIRE on the other hand (near the gun).
--             SPIN IT: the other hand on the cylinder, SCROLL - any time,
--             open or shut, full or not. It slows down and clicks onto a
--             chamber (maybe an empty one!).
--             Reload: FLICK the gun hand LEFT (fast) - the cylinder swings
--             out and the empty cases fall out. Put the other hand on the
--             cylinder and press its GRAB once per round. FLICK RIGHT to
--             close, then SPIN it (one full turn) - it won't fire before.
--             The rounds and cases show in the cylinder.
--   SHOTGUN   7 in the tube + 1 in the chamber. After each shot: PUMP IT.
--             Put the other hand on the pump (under the barrel, at the front)
--             and press its GRAB: that hand now holds the pump. SCROLL BACK
--             (toward you) to pull it, SCROLL FORWARD to push it: the shell
--             flies out, the next one goes in. With both hands on it you aim
--             ALONG the gun (from the back hand to the front hand).
--             Load: the other hand at the loading port (under it, near the
--             back) and press GRAB once per shell.
--
-- EVERY OTHER WEAPON: press 1 - 7 (the weapon picker) and pick one - it goes
-- into a free hand (the right one first; both full: the right hand's goes
-- back on the table). The first-person arms and gun are not drawn in Desk VR.
--   CROWBAR, FORK AND KNIFE   SWING THE HAND (fast) - the end hits what it
--             goes through: the enemy, players (deathmatch), props, walls.
--   SPIKE SHIELD   swing it to hit, FIRE: bash.
--   CROSSBOW  one bolt. FIRE, then it is empty: the OTHER hand presses GRAB
--             - it takes a bolt - and lays it ON TOP of the crossbow: it
--             goes on and the string is drawn.
--   PORTAL GUN  FIRE: blue, FIRE again: orange (they take turns).
--   PAINT GUN  hold FIRE.   FLAMETHROWER  hold FIRE.
--   ROCKET LAUNCHER  FIRE. Then it is empty: the OTHER hand presses GRAB -
--             it takes a rocket - and puts it in the launcher's FRONT (the
--             mouth): it snaps in. (GRAB again: drop the rocket.)
--   (PHYSGUN and TOOLGUN stay in the normal view.)
--
-- Walking and looking stay on the game controller: two Joy-Cons (SDL joins
-- them into one controller) - the left stick walks, the right stick looks.
--
-- Which mouse is which hand: main menu > DESK VR (saved in player_settings.txt).
-- Each mouse is read on its own by weapon/dual_mice.lua.

local here = (debug.getinfo(1, "S").source:sub(2):match("^(.*[/\\])") or "./")
local mice = dofile(here .. "dual_mice.lua")

local V = { on = false, grabHold = false, leftKey = nil, rightKey = nil, mice = mice }
local env -- see V.init

local SENSITIVITY = 0.0009 -- metres of hand movement per mouse step
local WHEEL_STEP = 0.05    -- metres per wheel click
local REACH = 0.3          -- how close a hand must be to pick a gun up
local PART_REACH = 0.17    -- how close the other hand must be to a part (pump, cylinder, port)
local PISTOL_SIZE = 0.2    -- metres, the pistol's longest side
local FLICK = 3.0          -- metres a second sideways: a flick (the revolver's cylinder)
local REVOLVER = { rounds = 6, damage = 25, range = 60, force = 6, gap = 0.12,
  spinKick = 7,     -- radians a second per wheel click
  spinFriction = 1.6, -- how fast a spin slows down
  spinNeeded = math.pi * 2 } -- (after a reload: one full turn)
local STEP = math.pi * 2 / REVOLVER.rounds
-- the game's other weapons, from their own model files (weapon picker
-- pictures turn: env.weaponModel): long side forward, this long
local MESH_WEAPONS = {
  crowbar = { size = 0.62, melee = true, label = "CROWBAR" },
  forkknife = { size = 0.26, melee = true, label = "FORK AND KNIFE" },
  crossbow = { size = 0.62, label = "CROSSBOW", axes = { 1, 2, 3 } }, -- (along x; up y - the bow lies flat)
  portalgun = { size = 0.48, label = "PORTAL GUN" },
}
-- what a swing does: the game's damage setting (enemy), deathmatch damage,
-- the push on props and cubes
local MELEE = {
  crowbar = { damage = "crowbar", player = 25, force = 7, hit = "clang", miss = "swing" },
  forkknife = { damage = "forkknife", player = 15, force = 3, hit = "knifeCut", miss = "knifeSlice" },
  shield = { fixed = 20, player = 20, force = 12, hit = "clang", miss = "swing" },
}
local SWING_SPEED = 2.6 -- metres a second at the end: a swing
local CROSSBOW = { range = 60, force = 8 }
local PISTOL = { mag = 17, magSize = 0.125 } -- (rounds; the magazine's height, metres)
local BOLT_SIZE = 0.42  -- metres, a crossbow bolt
local LOAD_REACH = 0.12 -- how close a magazine / bolt must get to where it goes
local MOUTH_REACH = 0.25 -- how close the rocket hand must get to the launcher's mouth
local SHOTGUN = { tube = 7, pellets = 8, damage = 6, range = 30, spread = 0.065, force = 3,
  travel = 0.1, wheel = 0.035 } -- (the pump slides 10 cm; one wheel click moves it 3.5 cm)

local function newHand(side)
  return { side = side, x = 0.22 * side, y = -0.22, z = 0.5, holding = nil, onPump = nil,
    grabWas = false, fireWas = false, cool = 0, kick = 0, flash = 0, flickCool = 0 }
end
local hands = { left = newHand(-1), right = newHand(1) }
V.hands = hands
local function otherHand(hand) return hand == hands.left and hands.right or hands.left end
-- left hand: left click grabs, right click fires; right hand: the other way
-- round (each hand's outer button grabs)
local GRAB_BUTTON = { left = 1, right = 2 }
local FIRE_BUTTON = { left = 2, right = 1 }
local MIDDLE = 3

-- the guns in the world: { kind = "pistol" / "revolver" / "shotgun", x, y, z
-- (where its grip is), yaw, heldBy, ... its own state }
local items = {}
V.items = items
local nextScan = 0
local middleWas = false

-- ---------- vectors and the camera ----------
local function cross(a, b) return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] } end
local function unit(v)
  local l = math.sqrt(v[1] * v[1] + v[2] * v[2] + v[3] * v[3])
  if l < 1e-6 then return nil end
  return { v[1] / l, v[2] / l, v[3] / l }
end

local function basis()
  local cam = env.camera
  local cy, sy = math.cos(cam.yaw), math.sin(cam.yaw)
  local cp, sp = math.cos(cam.pitch), math.sin(cam.pitch)
  return { sy * cp, sp, cy * cp },  -- forward
         { cy, 0, -sy },            -- right
         { -sy * sp, cp, -cy * sp } -- up
end

-- camera space (right, up, forward) -> world
local function toWorld(x, y, z)
  local cam = env.camera
  local f, r, u = basis()
  return cam.x + r[1] * x + u[1] * y + f[1] * z,
         cam.y + r[2] * x + u[2] * y + f[2] * z,
         cam.z + r[3] * x + u[3] * y + f[3] * z
end

-- world -> camera space
local function toCamera(wx, wy, wz)
  local cam = env.camera
  local f, r, u = basis()
  local dx, dy, dz = wx - cam.x, wy - cam.y, wz - cam.z
  return dx * r[1] + dy * r[2] + dz * r[3],
         dx * u[1] + dy * u[2] + dz * u[3],
         dx * f[1] + dy * f[2] + dz * f[3]
end

local function distance(ax, ay, az, bx, by, bz) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2 + (az - bz) ^ 2) end

-- where the hand is in the world: where the rig's hand really got to
-- (hand.actual, from the last frame drawn), else the mouse's spot
local function handWorld(hand)
  local a = hand.actual
  if a then return toWorld(a[1], a[2], a[3]) end
  return toWorld(hand.x, hand.y, hand.z)
end

-- ---------- the models (gun model space: x right, y up, z forward, metres) ----------
local function box(list, x0, y0, z0, x1, y1, z1, colour)
  local c = {
    { x0, y0, z0 }, { x1, y0, z0 }, { x1, y1, z0 }, { x0, y1, z0 },
    { x0, y0, z1 }, { x1, y0, z1 }, { x1, y1, z1 }, { x0, y1, z1 },
  }
  local faces = { { 1, 2, 3, 4 }, { 6, 5, 8, 7 }, { 5, 1, 4, 8 }, { 2, 6, 7, 3 }, { 4, 3, 7, 8 }, { 5, 6, 2, 1 } }
  for _, q in ipairs(faces) do
    list[#list + 1] = { c[q[1]], c[q[2]], c[q[3]], [9] = colour }
    list[#list + 1] = { c[q[1]], c[q[3]], c[q[4]], [9] = colour }
  end
end
-- the muzzle flash: the same glowing cross the normal guns use
-- (weapon/gadgets.lua flashAt): a long glow along the barrel and two bars
-- across it, one size (metres) per gun
local FLASH_SIZE = { pistol = 0.035, revolver = 0.035, shotgun = 0.05 }
local flashMeshes = {}
local function flashMesh(size)
  local mesh = flashMeshes[size]
  if mesh then return mesh end
  mesh = {}
  local outer, bar = { 1, 214 / 255, 110 / 255, 230 / 255 }, { 1, 214 / 255, 110 / 255, 200 / 255 }
  local function cross(cx, cy, cz, hx, hy, hz, c) box(mesh, cx - hx, cy - hy, cz - hz, cx + hx, cy + hy, cz + hz, c) end
  cross(0, 0, size * 0.6, size * 0.35, size * 0.35, size * 0.9, outer)
  cross(0, 0, size * 0.3, size, size * 0.18, size * 0.18, bar)
  cross(0, 0, size * 0.3, size * 0.18, size, size * 0.18, bar)
  flashMeshes[size] = mesh
  return mesh
end

-- a short round rod along z (centre 0, 0), for the revolver's rounds
local function rod(list, r, z0, z1, colour, sides)
  sides = sides or 8
  for k = 0, sides - 1 do
    local a0, a1 = k / sides * math.pi * 2, (k + 1) / sides * math.pi * 2
    local p0 = { math.cos(a0) * r, math.sin(a0) * r }
    local p1 = { math.cos(a1) * r, math.sin(a1) * r }
    local b0, b1 = { p0[1], p0[2], z0 }, { p1[1], p1[2], z0 }
    local f0, f1 = { p0[1], p0[2], z1 }, { p1[1], p1[2], z1 }
    list[#list + 1] = { b0, b1, f1, [9] = colour }
    list[#list + 1] = { b0, f1, f0, [9] = colour }
    list[#list + 1] = { { 0, 0, z0 }, b1, b0, [9] = colour } -- back cap
    list[#list + 1] = { { 0, 0, z1 }, f0, f1, [9] = colour } -- front cap
  end
end
local BRASS = { 0.86, 0.66, 0.32, 1 }
local LEAD = { 0.55, 0.55, 0.58, 1 }
local PRIMER_DENT = { 0.25, 0.2, 0.15, 1 }
local roundMeshes -- live = rim + primer + bullet nose; spent = rim + dented primer
local function prepareRounds(drum)
  if roundMeshes then return roundMeshes end
  local r = drum.radius * 0.2
  local live, spent = {}, {}
  rod(live, r * 1.25, drum.back - 0.003, drum.back + 0.001, BRASS)       -- the rim, a little out the back
  rod(live, r, drum.back + 0.001, drum.front - 0.004, BRASS)            -- the case
  rod(live, r * 0.8, drum.front - 0.004, drum.front + 0.0005, LEAD)     -- the bullet's nose at the front
  rod(spent, r * 1.25, drum.back - 0.003, drum.back + 0.001, BRASS)
  rod(spent, r, drum.back + 0.001, drum.front - 0.004, BRASS)
  rod(spent, r * 0.35, drum.back - 0.0035, drum.back - 0.002, PRIMER_DENT, 6) -- the struck primer
  roundMeshes = { live = live, spent = spent }
  return roundMeshes
end

-- Each kind: parts (lists of triangles), textures, and its points: grip
-- (where the hand holds it), muzzle, and the parts the other hand works.
local models = {}

local function copyTriangles(mesh, f)
  local list, done = {}, {}
  for _, t in ipairs(mesh) do
    local copy = {}
    for k, v in pairs(t) do copy[k] = v end
    for i = 1, 3 do
      local v = t[i]
      local moved = done[v]
      if not moved then moved = { f(v[1], v[2], v[3]) } done[v] = moved end
      copy[i] = moved
    end
    list[#list + 1] = copy
  end
  return list
end

-- (the lowest corners near z: where a hand goes round a grip)
local function lowAround(list, z, width)
  local low = math.huge
  for _, t in ipairs(list) do
    for i = 1, 3 do
      local v = t[i]
      if math.abs(v[3] - z) < width and v[2] < low then low = v[2] end
    end
  end
  return low
end

-- one of the game's weapons (crowbar, crossbow...): turned like its picture
-- in the weapon picker (long side along, pointing the same way), then the
-- long side made the model's forward (+z)
local function meshWeapon(id)
  local how = MESH_WEAPONS[id]
  local mesh, textures, preserve, turn = env.weaponModel(id)
  if not mesh or #mesh == 0 then return nil end
  local lo, hi = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
  for _, t in ipairs(mesh) do
    for k = 1, 3 do
      local v = t[k]
      for a = 1, 3 do
        if v[a] < lo[a] then lo[a] = v[a] end
        if v[a] > hi[a] then hi[a] = v[a] end
      end
    end
  end
  turn = turn or {}
  local axes = { 1, 2, 3 }
  if how.axes then axes = how.axes
  elseif turn.axes then axes = turn.axes
  else table.sort(axes, function(a, b) return hi[a] - lo[a] > hi[b] - lo[b] end) end
  local sx, sy = turn.flipX and -1 or 1, turn.flipY and -1 or 1
  if how.axes then sx, sy = how.flipX and -1 or 1, how.flipY and -1 or 1 end
  local mid = { (lo[1] + hi[1]) * 0.5, (lo[2] + hi[2]) * 0.5, (lo[3] + hi[3]) * 0.5 }
  local scale = how.size / math.max(hi[1] - lo[1], hi[2] - lo[2], hi[3] - lo[3])
  local function place(...)
    local v = { ... }
    local ix = (v[axes[1]] - mid[axes[1]]) * sx * scale -- (the picture's across: forward)
    local iy = (v[axes[2]] - mid[axes[2]]) * sy * scale -- (up)
    local iz = (v[axes[3]] - mid[axes[3]]) * scale
    return -iz, iy, ix
  end
  local body = copyTriangles(mesh, place)
  local back, front, low, top = math.huge, -math.huge, math.huge, -math.huge
  for _, t in ipairs(body) do
    for k = 1, 3 do
      local v = t[k]
      back, front = math.min(back, v[3]), math.max(front, v[3])
      low, top = math.min(low, v[2]), math.max(top, v[2])
    end
  end
  local length = front - back
  local m = { parts = { body = body }, textures = textures, preserve = preserve }
  if how.melee then
    -- held at the back end (the handle), the far end hits
    m.grip = { 0, (low + top) * 0.5, back + length * 0.1 }
    m.muzzle = { 0, (low + top) * 0.5, front }
  else
    -- held a third of the way along, under; it shoots from the front
    m.grip = { 0, low + (top - low) * 0.3, back + length * 0.32 }
    m.muzzle = { 0, (low + top) * 0.5 + (top - low) * 0.1, front }
  end
  return m
end

local function prepareModels()
  if not models.meshTried and env.weaponModel then
    models.meshTried = true
    for id in pairs(MESH_WEAPONS) do
      local ok, m = pcall(meshWeapon, id)
      if ok then models[id] = m else io.stderr:write("Desk VR: no ", id, " model: ", tostring(m), "\n") end
    end
  end
  if not models.loadTried then
    models.loadTried = true
    -- a loose model: its sides sorted longest first and laid along
    -- `along` (model axes), this long, centred on 0
    local function loose(get, size, along)
      local mesh, b, textures = get()
      if not mesh or not b or #mesh == 0 then return nil end
      local lo, hi = { b.minX, b.minY, b.minZ }, { b.maxX, b.maxY, b.maxZ }
      local order = { 1, 2, 3 }
      table.sort(order, function(a, c) return hi[a] - lo[a] > hi[c] - lo[c] end)
      local s = size / (hi[order[1]] - lo[order[1]])
      local list = copyTriangles(mesh, function(...)
        local v, out = { ... }, { 0, 0, 0 }
        for rank, a in ipairs(order) do out[along[rank]] = (v[a] - (lo[a] + hi[a]) * 0.5) * s end
        return out[1], out[2], out[3]
      end)
      return { parts = { body = list }, textures = textures, grip = { 0, 0, 0 }, muzzle = { 0, 0, 0 } }
    end
    -- the magazine stands up (tall side y, front-back z); the bolt lies along z
    if env.magazineModel then models.mag = loose(env.magazineModel, PISTOL.magSize, { 2, 3, 1 }) end
    if env.boltModel then models.bolt = loose(env.boltModel, BOLT_SIZE, { 3, 1, 2 }) end
  end
  if models.ready then return end
  -- pistol: the game's own first-person pistol, its long side PISTOL_SIZE.
  -- Its file points the barrel to -z: turned half round (x and z flipped).
  if not models.pistol then
    local mesh, bounds, textures = env.pistolModel()
    if mesh and bounds then
      local cx, cy, cz = (bounds.minX + bounds.maxX) * 0.5, (bounds.minY + bounds.maxY) * 0.5, (bounds.minZ + bounds.maxZ) * 0.5
      local s = PISTOL_SIZE / math.max(bounds.maxX - bounds.minX, bounds.maxY - bounds.minY, bounds.maxZ - bounds.minZ)
      models.pistol = {
        parts = { body = copyTriangles(mesh, function(x, y, z) return -(x - cx) * s, (y - cy) * s, -(z - cz) * s end) },
        textures = textures, grip = { 0, -0.04, -0.03 }, muzzle = { 0, 0.01, 0.1 },
      }
      local p = models.pistol
      local low, top, back = math.huge, -math.huge, math.huge
      for _, t in ipairs(p.parts.body) do
        for i = 1, 3 do
          local v = t[i]
          low, top, back = math.min(low, v[2]), math.max(top, v[2]), math.min(back, v[3])
        end
      end
      -- the magazine: up inside the grip, its floor plate just under it;
      -- a new one goes in from below; the slide is racked at its back
      p.magAt = { 0, low + PISTOL.magSize * 0.5 - 0.006, p.grip[3] - 0.005 }
      p.well = { 0, low - 0.04, p.grip[3] }
      p.slide = { 0, top, back + 0.025 }
    end
  end
  local guns = env.guns and env.guns()
  if guns and not models.revolver and guns.revolver then
    local g = guns.revolver
    local low = math.huge
    local lowZ, count = 0, 0
    for _, t in ipairs(g.parts.body) do for i = 1, 3 do if t[i][2] < low then low = t[i][2] end end end
    for _, t in ipairs(g.parts.body) do
      for i = 1, 3 do if t[i][2] < low + 0.03 then lowZ, count = lowZ + t[i][3], count + 1 end end
    end
    local maxZ = -math.huge
    for _, t in ipairs(g.parts.body) do for i = 1, 3 do if t[i][3] > maxZ then maxZ = t[i][3] end end end
    -- the cylinder: its front and back, its radius round the axis
    local ax, ay = g.cylinderAxis[1], g.cylinderAxis[2]
    local z0, z1, radius = math.huge, -math.huge, 0
    for _, t in ipairs(g.parts.cylinder or {}) do
      for i = 1, 3 do
        local v = t[i]
        z0, z1 = math.min(z0, v[3]), math.max(z1, v[3])
        radius = math.max(radius, math.sqrt((v[1] - ax) ^ 2 + (v[2] - ay) ^ 2))
      end
    end
    if z0 > z1 then z0, z1, radius = 0.01, 0.05, 0.018 end
    models.revolver = {
      parts = g.parts, textures = g.textures,
      drum = { back = z0, front = z1, radius = radius },
      grip = { 0, low + 0.045, count > 0 and lowZ / count + 0.015 or -0.03 },
      muzzle = { 0, 0.012, maxZ },
      cylinder = { g.cylinderAxis[1], g.cylinderAxis[2], 0.035 },
      hammer = g.hammerPivot, -- (y, z)
    }
  end
  if guns and not models.shotgun and guns.shotgun then
    local g = guns.shotgun
    local low = lowAround(g.parts.body, g.grip, 0.05)
    local pumpY, n = 0, 0
    for _, t in ipairs(g.parts.pump) do for i = 1, 3 do pumpY, n = pumpY + t[i][2], n + 1 end end
    models.shotgun = {
      parts = g.parts, textures = nil,
      grip = { 0, (low + 0.014) * 0.5, g.grip },
      muzzle = { 0, 0.014, g.muzzle },
      pump = { 0, n > 0 and pumpY / n or -0.02, g.pump },
      port = { 0, lowAround(g.parts.body, 0.12, 0.05) + 0.01, 0.12 },
      -- the ejection port: the hole on the gun's left, where the shell in the
      -- chamber shows (weapon/held_guns.lua shellSpot, the same as first person)
      shellSpot = g.shellSpot and { g.shellSpot.x, g.shellSpot.y, g.shellSpot.z } or nil,
    }
  end
  models.ready = models.pistol and (not guns or (models.revolver ~= nil or not guns.revolver) and
    (models.shotgun ~= nil or not guns.shotgun))
end

-- ---------- where a gun is and which way it points ----------
-- A frame: origin (the grip, in the world) and forward / right / up.
local function frameFrom(origin, forward)
  local f = unit(forward) or { 0, 0, 1 }
  local r = unit(cross({ 0, 1, 0 }, f))
  if not r then local _, cr = basis() r = cr end -- (pointing straight up or down)
  return { o = origin, f = f, r = r, u = cross(f, r) }
end

-- the aim of a gun held in one hand: from your eye through the hand's spot
local function eyeAim(hand)
  local cam = env.camera
  local tx, ty, tz = toWorld(hand.x, hand.y + hand.kick * 0.5, hand.z)
  return { tx - cam.x, ty - cam.y, tz - cam.z }
end

local function pumpHandOf(item)
  for _, hand in pairs(hands) do if hand.onPump == item then return hand end end
  return nil
end

local function isGadget(kind) return env.gadgets ~= nil and env.gadgets.vrHas(kind) end
local function isMelee(kind) return MELEE[kind] ~= nil end

local function itemFrame(item)
  local hand = item.heldBy
  if not hand then
    return frameFrom({ item.x, item.y, item.z }, { math.sin(item.yaw), 0, math.cos(item.yaw) })
  end
  local o = { handWorld(hand) }
  local aim = eyeAim(hand)
  if isMelee(item.kind) and item.kind ~= "shield" then
    -- a crowbar or a knife: held up, like a bat (about 45 degrees)
    local l = math.sqrt(aim[1] ^ 2 + aim[2] ^ 2 + aim[3] ^ 2)
    aim = { aim[1], aim[2] + l * 0.9, aim[3] }
  end
  local support = item.kind == "shotgun" and pumpHandOf(item)
  if support then
    -- both hands on the shotgun: it points from the back hand to the front hand's spot
    local sx, sy, sz = toWorld(support.x, support.y, support.z)
    local along = { sx - o[1], sy - o[2], sz - o[3] }
    local f = basis()
    -- (only when the front hand is ahead of the back one)
    if unit(along) and (along[1] * f[1] + along[2] * f[2] + along[3] * f[3]) > 0.05 then
      aim = { along[1], along[2] + hand.kick * 0.3, along[3] }
    end
  end
  return frameFrom(o, aim)
end

-- A gadget (flamethrower, rocket launcher, paint gun, spike shield): its
-- first-person model and shots, seen from a pretend camera that points
-- along the frame and sits where the model's grip lands on the hand
-- (weapon/gadgets.lua G.vrDraw / G.vrFire).
local function gadgetEye(item, frame)
  local g = env.gadgets.vrGrip(item.kind) or { 0, 0, 0 }
  local o, f, r, u = frame.o, frame.f, frame.r, frame.u
  return { o[1] - r[1] * g[1] - u[1] * g[2] - f[1] * g[3],
           o[2] - r[2] * g[1] - u[2] * g[2] - f[2] * g[3],
           o[3] - r[3] * g[1] - u[3] * g[2] - f[3] * g[3] }
end
-- the camera at `eye`, looking along f, while fn runs (the game's own shots
-- all start from the camera)
local function asCamera(eye, f, fn)
  local cam = env.camera
  local x, y, z, yaw, pitch = cam.x, cam.y, cam.z, cam.yaw, cam.pitch
  cam.x, cam.y, cam.z = eye[1], eye[2], eye[3]
  cam.yaw = math.atan2(f[1], f[3])
  cam.pitch = math.asin(math.max(-1, math.min(1, f[2])))
  local ok, problem = pcall(fn)
  cam.x, cam.y, cam.z, cam.yaw, cam.pitch = x, y, z, yaw, pitch
  if not ok then io.stderr:write("Desk VR: ", tostring(problem), "\n") end
end

-- a point of a model (model space) in the world, for a gun in `frame`
local function pointOf(item, frame, p)
  local m = models[item.kind]
  local g = m and m.grip or { 0, 0, 0 }
  local x, y, z = p[1] - g[1], p[2] - g[2], p[3] - g[3]
  local o, f, r, u = frame.o, frame.f, frame.r, frame.u
  return o[1] + r[1] * x + u[1] * y + f[1] * z,
         o[2] + r[2] * x + u[2] * y + f[2] * z,
         o[3] + r[3] * x + u[3] * y + f[3] * z
end

-- ---------- new guns, picking up, letting go ----------
local function newItem(kind)
  local item = { kind = kind, x = 0, y = 0, z = 0, yaw = 0 }
  if kind == "revolver" then
    -- chambers: "live" / "spent" / "empty"; spin: the cylinder's turn
    -- (chamber i is at the top when spin = -(i - 1) * STEP)
    item.chambers = {}
    for i = 1, REVOLVER.rounds do item.chambers[i] = "live" end
    item.cocked, item.open, item.spin, item.spinSpeed = false, false, 0, 0
    item.needSpin, item.spun = false, 0
  elseif kind == "shotgun" then
    item.tube, item.chamber, item.pump, item.back = SHOTGUN.tube, "loaded", 0, false
  elseif kind == "crossbow" then
    item.bolt = true
  elseif kind == "pistol" then
    -- the magazine (nil: none in), the round in the chamber, the slide held back
    item.mag, item.chamber, item.locked = { rounds = PISTOL.mag }, true, false
  end
  return item
end

-- the revolver's chambers
local function topChamber(item)
  return (-math.floor(item.spin / STEP + 0.5)) % REVOLVER.rounds + 1
end
local function countChambers(item, what)
  local n = 0
  for _, c in ipairs(item.chambers) do if c == what then n = n + 1 end end
  return n
end
-- the chamber's middle (model space) for chamber i, as the cylinder is now
local function chamberSpot(item, i)
  local m = models.revolver
  local a = math.pi * 0.5 + (i - 1) * STEP + item.spin
  local r = m.drum.radius * 0.58
  return m.cylinder[1] + math.cos(a) * r + (item.open and -0.04 or 0), m.cylinder[2] + math.sin(a) * r
end
V.topChamber = topChamber

-- the guns not in a hand go back on the "table" in front of you
local SPOTS = {
  pistol = { { -0.34, -0.3, 0.5 }, { 0.34, -0.3, 0.5 } },
  revolver = { { -0.13, -0.33, 0.47 } },
  shotgun = { { 0.12, -0.4, 0.38 } },
  -- (the picker's weapons, a row further away, then another)
  crowbar = { { -0.55, -0.45, 0.8 } }, forkknife = { { -0.3, -0.45, 0.8 } },
  crossbow = { { 0, -0.47, 0.85 } }, portalgun = { { 0.3, -0.45, 0.8 } }, paint = { { 0.55, -0.45, 0.8 } },
  flamethrower = { { -0.45, -0.55, 1.15 } }, rocket = { { 0, -0.55, 1.2 } }, shield = { { 0.45, -0.5, 1.1 } },
}
local function placeInFront()
  local used = {}
  for _, item in ipairs(items) do
    if not item.heldBy then
      local spots = SPOTS[item.kind] or { { 0, -0.5, 0.9 } }
      used[item.kind] = (used[item.kind] or 0) % #spots + 1
      local s = spots[used[item.kind]]
      item.x, item.y, item.z = toWorld(s[1], s[2], s[3])
      item.yaw = env.camera.yaw
    end
  end
end

local function tryGrab(hand)
  local hx, hy, hz = handWorld(hand)
  local best, bestDistance = nil, REACH
  for _, item in ipairs(items) do
    if not item.heldBy then
      local d = distance(item.x, item.y, item.z, hx, hy, hz)
      if d < bestDistance then best, bestDistance = item, d end
    end
  end
  if best then
    best.heldBy = hand
    hand.holding = best
    env.sound("reloadFinish")
    return true
  end
  return false
end

local function letGo(hand)
  local item = hand.holding
  if not item then return end
  if item.kind == "flamethrower" and env.gadgets then env.gadgets.vrStop() end
  local frame = itemFrame(item)
  item.x, item.y, item.z = frame.o[1], frame.o[2], frame.o[3]
  item.yaw = math.atan2(frame.f[1], frame.f[3])
  item.heldBy = nil
  hand.holding = nil
  local support = pumpHandOf(item)
  if support then support.onPump = nil end
end

-- ---------- the other hand working a part ----------
-- Grab pressed by a hand that holds nothing: work a part of the gun in the
-- other hand if it is right there, otherwise pick a gun up.
local function interact(hand)
  local other = otherHand(hand)
  local item = other.holding
  if item and item.kind == "rocket" and env.gadgets and not env.gadgets.vrLoaded() then
    -- the launcher in the other hand is empty: take a rocket
    hand.round = { kind = "round", heldBy = hand }
    env.sound("reloadStart")
    return
  end
  if item then
    prepareModels()
    local m = models[item.kind]
    local frame = itemFrame(item)
    local hx, hy, hz = handWorld(hand)
    local function near(p, reach)
      local x, y, z = pointOf(item, frame, p)
      return distance(x, y, z, hx, hy, hz) < (reach or PART_REACH)
    end
    if item.kind == "pistol" and m and m.slide and near(m.slide, PART_REACH * 0.8) then
      -- rack the slide: the round in the chamber (if any) flies out, the
      -- next one from the magazine goes in
      if item.mag and item.mag.rounds > 0 then
        item.mag.rounds = item.mag.rounds - 1
        item.chamber = true
      else
        item.chamber = false
      end
      item.locked = false
      env.playFile("reload")
      return
    end
    if item.kind == "shotgun" and m then
      if not pumpHandOf(item) and near(m.pump) then
        hand.onPump = item
        -- the hand's spot goes to the pump (from there it steers the barrel)
        local x, y, z = pointOf(item, frame, m.pump)
        hand.x, hand.y, hand.z = toCamera(x, y, z)
        env.sound("reloadStart")
        return
      end
      if near(m.port) then
        if item.tube < SHOTGUN.tube then
          item.tube = item.tube + 1
          env.playFile("shell")
        else
          env.say("SHOTGUN TUBE FULL")
        end
        return
      end
    elseif item.kind == "revolver" and m and item.open and
      near({ m.cylinder[1] - 0.04, m.cylinder[2], m.cylinder[3] }, PART_REACH * 1.3) then -- (swung out)
      -- one round into the first empty chamber, from the top round
      local top = topChamber(item)
      for k = 0, REVOLVER.rounds - 1 do
        local i = (top - 1 + k) % REVOLVER.rounds + 1
        if item.chambers[i] == "empty" then
          item.chambers[i] = "live"
          item.needSpin, item.spun = true, 0
          env.playFile("shell")
          return
        end
      end
      env.say(countChambers(item, "spent") > 0 and "SHAKE THE CASES OUT: FLICK RIGHT, THEN LEFT AGAIN" or
        "CYLINDER FULL - FLICK RIGHT TO CLOSE, THEN SPIN IT")
      return
    end
  end
  if tryGrab(hand) then return end
  -- nothing to pick up here: a new magazine / bolt for the gun in the other hand
  if item and item.kind == "pistol" and not item.mag then
    hand.round = { kind = "mag", heldBy = hand }
    env.sound("reloadStart")
  elseif item and item.kind == "crossbow" and not item.bolt then
    hand.round = { kind = "bolt", heldBy = hand }
    env.sound("reloadStart")
  end
end

-- ---------- shooting ----------
local function muzzle(item, frame)
  prepareModels()
  if not models[item.kind] then return frame.o end
  return { pointOf(item, frame, models[item.kind].muzzle) }
end

local function shootPistol(hand, item)
  if hand.cool > 0 then return end
  if not item.chamber then
    env.playFile("dryFire") -- (click: nothing in the chamber)
    hand.cool = 0.18
    if not item.mag then env.say("NO MAGAZINE - OTHER HAND: GRAB ONE, PUT IT UNDER THE GRIP")
    elseif item.mag.rounds > 0 then env.say("RACK THE SLIDE: OTHER HAND ON THE BACK OF THE SLIDE, GRAB")
    else env.say("PISTOL EMPTY - FLICK LEFT TO DROP THE MAGAZINE") end
    return
  end
  local frame = itemFrame(item)
  env.fire(muzzle(item, frame), frame.f)
  hand.cool, hand.kick, hand.flash = 0.18, 0.12, 0.06
  -- the next round comes up from the magazine; the last one leaves the slide back
  if item.mag and item.mag.rounds > 0 then
    item.mag.rounds = item.mag.rounds - 1
  else
    item.chamber, item.locked = false, true
  end
end

local function shootRevolver(hand, item)
  local frame = itemFrame(item)
  item.cocked = false
  local top = topChamber(item)
  -- the hammer falls on the chamber at the top, then the next one comes round
  item.spin, item.spinSpeed = -(top - 1) * STEP - STEP, 0
  if item.chambers[top] ~= "live" then
    env.playFile("dryFire") -- (click: nothing to fire)
    if countChambers(item, "live") == 0 then env.say("REVOLVER EMPTY - FLICK LEFT TO OPEN") end
    return
  end
  item.chambers[top] = "spent"
  env.gunRay(muzzle(item, frame), frame.f, REVOLVER.damage, REVOLVER.range, REVOLVER.force)
  env.playFile("revolver")
  hand.cool, hand.kick, hand.flash = REVOLVER.gap, 0.2, 0.06
end

local function shootShotgun(hand, item)
  if item.chamber ~= "loaded" or item.pump > SHOTGUN.travel * 0.2 then
    env.playFile("dryFire") -- (click: nothing in the chamber - you forgot to pump)
    env.say(item.tube > 0 and "PUMP IT: OTHER HAND ON THE PUMP, SCROLL BACK AND FORWARD" or
      "SHOTGUN EMPTY - LOAD SHELLS AT THE PORT")
    return
  end
  local frame = itemFrame(item)
  local from = muzzle(item, frame)
  local f, r, u = frame.f, frame.r, frame.u
  for _ = 1, SHOTGUN.pellets do
    local a, m = math.random() * math.pi * 2, math.sqrt(math.random()) * SHOTGUN.spread
    local ox, oy = math.cos(a) * m, math.sin(a) * m
    local d = unit({ f[1] + r[1] * ox + u[1] * oy, f[2] + r[2] * ox + u[2] * oy, f[3] + r[3] * ox + u[3] * oy })
    env.gunRay(from, d, SHOTGUN.damage, SHOTGUN.range, SHOTGUN.force)
  end
  env.playFile("shotgun")
  item.chamber = "spent"
  hand.kick, hand.flash = 0.3, 0.08
end

local function shootCrossbow(hand, item)
  if not item.bolt then
    env.playFile("dryFire")
    env.say("NO BOLT - OTHER HAND: GRAB ONE, LAY IT ON TOP OF THE CROSSBOW")
    return
  end
  item.bolt = false
  local frame = itemFrame(item)
  env.gunRay(muzzle(item, frame), frame.f, env.damage and env.damage("crossbow") or 34, CROSSBOW.range, CROSSBOW.force)
  env.sound("crossbowFire")
  hand.kick = 0.25
end

local function shootPortal(hand, item)
  if hand.cool > 0 then return end
  local frame = itemFrame(item)
  local colour = item.orange and "orange" or "blue"
  asCamera(muzzle(item, frame), frame.f, function() env.portal(colour) end)
  item.orange = not item.orange
  hand.cool, hand.kick = 0.25, 0.1
end

-- FIRE pressed by a hand
local function pressFire(hand)
  local item = hand.holding
  if item then
    if item.kind == "pistol" then shootPistol(hand, item)
    elseif item.kind == "crossbow" then shootCrossbow(hand, item)
    elseif item.kind == "portalgun" then shootPortal(hand, item)
    elseif item.kind == "revolver" then
      if item.open then env.say("CLOSE THE CYLINDER: FLICK RIGHT")
      elseif item.needSpin then env.say("SPIN IT FIRST: OTHER HAND ON THE CYLINDER, SCROLL")
      elseif math.abs(item.spinSpeed) > 0 then env.say("WAIT - IT IS STILL SPINNING")
      elseif not item.cocked then item.cocked = true env.sound("reloadStart") -- (the hammer clicks back)
      elseif hand.cool <= 0 then shootRevolver(hand, item) end
    elseif item.kind == "shotgun" then shootShotgun(hand, item) end
    return
  end
  -- an empty hand next to the revolver in the other hand: fan the hammer
  local other = otherHand(hand)
  local gun = other.holding
  if gun and gun.kind == "revolver" and not gun.open and other.cool <= 0 and not gun.needSpin and gun.spinSpeed == 0 then
    prepareModels()
    local frame = itemFrame(gun)
    local x, y, z = pointOf(gun, frame, models.revolver.grip)
    local hx, hy, hz = handWorld(hand)
    if distance(x, y, z, hx, hy, hz) < REACH then
      gun.cocked = true
      shootRevolver(other, gun)
    end
  end
end

-- the shotgun's pump: pulled all the way back, the shell in the chamber flies
-- out; pushed all the way forward, the next shell from the tube goes in
local function updatePump(item)
  if item.pump >= SHOTGUN.travel * 0.85 and not item.back then
    item.back = true
    if item.chamber ~= "empty" then
      -- the shell in the chamber flies out of the ejection port on the gun's
      -- LEFT, up and off to the left - just like first person without VR
      -- (weapon/gadgets.lua: eject("shotgun", ..., side -1.5, lift 2.2))
      local m = models.shotgun
      if env.casing and m and item.heldBy then
        local frame = itemFrame(item)
        local sp = m.shellSpot or { -0.03, 0.02, 0.1 }
        -- (the shell goes back with the pump: 3.5 cm at the end of its pull)
        local x, y, z = pointOf(item, frame, { sp[1], sp[2], sp[3] - item.pump / SHOTGUN.travel * 0.035 })
        local f, r, u = frame.f, frame.r, frame.u
        local side = -1.5 * (0.8 + math.random() * 0.4)
        local lift = 2.2 * (0.8 + math.random() * 0.4)
        local back = -0.3 - math.random() * 0.3
        env.casing(item.chamber == "loaded" and "shotgunLive" or "shotgun", x, y, z, -- (a live one stays closed)
          r[1] * side + u[1] * lift + f[1] * back, r[2] * side + u[2] * lift + f[2] * back + 0.3,
          r[3] * side + u[3] * lift + f[3] * back, math.atan2(f[1], f[3]) + math.pi * 0.5 + (math.random() - 0.5) * 0.8)
      end
      item.chamber = "empty"
    end
    env.playFile("pump")
  elseif item.pump <= SHOTGUN.travel * 0.15 and item.back then
    item.back = false
    if item.chamber == "empty" and item.tube > 0 then
      item.tube = item.tube - 1
      item.chamber = "loaded"
    end
  end
end

-- the revolver's cylinder: flicked out to the left (the empty cases fall
-- out) or back in to the right
local drops = {} -- magazines falling out of a pistol: { frame, vy, t }
local function flick(hand, speed)
  local item = hand.holding
  if item and item.kind == "pistol" and item.mag and speed < -FLICK and hand.flickCool <= 0 then
    local m = models.pistol
    local frame = itemFrame(item)
    if m and m.magAt then
      local x, y, z = pointOf(item, frame, m.magAt)
      drops[#drops + 1] = { frame = { o = { x, y, z }, f = frame.f, r = frame.r, u = frame.u }, vy = -0.5, t = 0 }
    end
    item.mag = nil
    env.playFile("reload")
    hand.flickCool = 0.35
    return
  end
  if not item or item.kind ~= "revolver" or hand.flickCool > 0 then return end
  if speed < -FLICK and not item.open then
    item.open, item.cocked = true, false
    -- the empty cases fall out (onto the ground)
    local frame = itemFrame(item)
    for i, c in ipairs(item.chambers) do
      if c == "spent" then
        item.chambers[i] = "empty"
        if env.casing and models.revolver then
          local cx, cy = chamberSpot(item, i)
          local x, y, z = pointOf(item, frame, { cx, cy, models.revolver.drum.back })
          env.casing("revolver", x, y, z, (math.random() - 0.5) * 0.6, -0.5, (math.random() - 0.5) * 0.6,
            math.random() * math.pi * 2)
        end
      end
    end
    env.playFile("reload")
    hand.flickCool = 0.35
  elseif speed > FLICK and item.open then
    item.open = false
    env.playFile("reload")
    hand.flickCool = 0.35
  end
end

-- ---------- settings ----------
function V.load(settings)
  settings = settings or {}
  V.on = settings.vr == "1"
  V.grabHold = settings.vrGrab == "hold"
  V.leftKey = settings.vrLeft ~= "" and settings.vrLeft or nil
  V.rightKey = settings.vrRight ~= "" and settings.vrRight or nil
end
local function save()
  local s = env.settings()
  if not s then return end
  s.vr = V.on and "1" or "0"
  s.vrGrab = V.grabHold and "hold" or "toggle"
  s.vrLeft = V.leftKey or ""
  s.vrRight = V.rightKey or ""
  env.saveSettings()
end
function V.setOn(on)
  V.on = on and true or false
  if V.on then
    if mice.access() == "unknown" then mice.requestAccess() end
    V.rescan()
  end
  save()
end
function V.setGrabHold(hold) V.grabHold = hold and true or false save() end
-- side: "left" / "right". The same mouse can't be both hands: taking the
-- other hand's mouse gives that hand this one's old mouse (they trade).
function V.assign(side, key)
  if side == "left" then
    if V.rightKey == key then V.rightKey = V.leftKey end
    V.leftKey = key
  else
    if V.leftKey == key then V.leftKey = V.rightKey end
    V.rightKey = key
  end
  save()
end
function V.keyFor(side) return side == "left" and V.leftKey or V.rightKey end

function V.rescan()
  mice.scan()
  if #mice.mice == 0 then mice.scan() end -- (macOS sometimes lists nothing the first time)
  -- nothing chosen yet: give each hand a mouse (not a keyboard), in the order found
  local free, trackpads = {}, {}
  for _, m in ipairs(mice.mice) do
    local name = m.name:lower()
    if name:find("trackpad", 1, true) then trackpads[#trackpads + 1] = m.key
    elseif not name:find("keyboard", 1, true) then free[#free + 1] = m.key end
  end
  table.sort(free) -- (the same order every time)
  for _, key in ipairs(trackpads) do free[#free + 1] = key end -- (real mice first)
  local changed = false
  if not V.rightKey and free[1] and free[1] ~= V.leftKey then V.rightKey = free[1] changed = true end
  if not V.leftKey then
    for _, key in ipairs(free) do
      if key ~= V.rightKey then V.leftKey = key changed = true break end
    end
  end
  if changed and env then save() end
end

-- a free hand on the cylinder of the revolver in the other hand: that
-- revolver (its wheel spins the cylinder), else nil
local function spinTarget(hand)
  if hand.holding or hand.onPump then return nil end
  local gun = otherHand(hand).holding
  if not gun or gun.kind ~= "revolver" then return nil end
  prepareModels()
  local m = models.revolver
  if not m then return nil end
  local frame = itemFrame(gun)
  local x, y, z = pointOf(gun, frame, { m.cylinder[1] + (gun.open and -0.04 or 0), m.cylinder[2], m.cylinder[3] })
  local hx, hy, hz = handWorld(hand)
  if distance(x, y, z, hx, hy, hz) < PART_REACH * 1.3 then return gun end
  return nil
end

-- the cylinder turning by itself after a spin: slows down, then clicks
-- onto the nearest chamber
local function updateSpin(item, dt)
  if item.spinSpeed == 0 then return end
  local turn = item.spinSpeed * dt
  item.spin = item.spin + turn
  item.spun = item.spun + math.abs(turn)
  if item.spun >= REVOLVER.spinNeeded then item.needSpin = false end
  item.spinSpeed = item.spinSpeed * math.max(0, 1 - (item.spinFriction or REVOLVER.spinFriction) * dt)
  if math.abs(item.spinSpeed) < 1.2 then
    item.spin = math.floor(item.spin / STEP + 0.5) * STEP
    item.spinSpeed = 0
    env.sound("reloadStart") -- (click: it stops on a chamber)
  end
end

-- ---------- every frame ----------
-- playing: in the game (not a menu), alive, Desk VR on
-- A melee weapon in a hand: its end, frame to frame. Fast enough is a
-- swing; what the end goes through this frame is hit (once a swing).
local function meleeEnd(item, frame)
  if isGadget(item.kind) then -- (the shield: in front of the hand)
    local o, f = frame.o, frame.f
    return { o[1] + f[1] * 0.3, o[2] + f[2] * 0.3, o[3] + f[3] * 0.3 }
  end
  return { pointOf(item, frame, models[item.kind].muzzle) }
end
local function updateMelee(hand, item, dt)
  if not isGadget(item.kind) and not models[item.kind] then return end
  -- (measured in front of you, so walking or turning is not a swing)
  local w = meleeEnd(item, itemFrame(item))
  local tip = { toCamera(w[1], w[2], w[3]) }
  local wasHere = item.tipWas
  item.tipWas = tip
  item.swingCool = math.max(0, (item.swingCool or 0) - dt)
  if not wasHere or dt <= 0 then return end
  local was = { toWorld(wasHere[1], wasHere[2], wasHere[3]) }
  local d = { w[1] - was[1], w[2] - was[2], w[3] - was[3] }
  local length = math.sqrt(d[1] ^ 2 + d[2] ^ 2 + d[3] ^ 2)
  local speed = length / dt
  local how = MELEE[item.kind]
  if speed > SWING_SPEED then
    if not item.swinging then
      item.swinging, item.swingHit = true, false
      env.sound(how.miss) -- (the whoosh)
    end
    if not item.swingHit and item.swingCool <= 0 and length > 0.001 then
      local dir = { d[1] / length, d[2] / length, d[3] / length }
      local damage = how.fixed or (env.damage and env.damage(how.damage)) or 10
      local what = env.melee(was, dir, length + 0.1, damage, how.player, how.force)
      if what then
        item.swingHit, item.swingCool = true, 0.3
        hand.kick = 0.12
        env.sound(how.hit == "clang" and math.random(1, 5) == 1 and "clang2" or how.hit)
      end
    end
  elseif speed < 1.0 then
    item.swinging = false
  end
end

-- The weapon picker (1 - 7) in Desk VR: that weapon into a free hand.
local TABLE_GUNS = { pistol = true, revolver = true, shotgun = true }
function V.give(id)
  if id == "physgun" or id == "toolgun" then
    env.say("PHYSGUN AND TOOLGUN: NOT IN DESK VR")
    return false
  end
  if not (TABLE_GUNS[id] or MESH_WEAPONS[id] or isGadget(id)) then return false end
  prepareModels()
  if MESH_WEAPONS[id] and not models[id] then env.say("NO MODEL FOR THAT ONE") return false end
  for _, h in pairs(hands) do if h.holding and h.holding.kind == id then return true end end
  -- a free hand that has a mouse (the right first), else the right one
  local hand
  for _, side in ipairs({ "right", "left" }) do
    local h = hands[side]
    if not hand and not h.holding and not h.onPump and V.keyFor(side) then hand = h end
  end
  hand = hand or (V.keyFor("right") and hands.right) or hands.left
  local item
  for _, it in ipairs(items) do if it.kind == id and not it.heldBy then item = it break end end
  if not item then
    item = newItem(id)
    items[#items + 1] = item
  end
  if hand.holding then
    letGo(hand)
    placeInFront() -- (what it held goes back on the table)
  end
  hand.onPump = nil
  item.heldBy, hand.holding = hand, item
  item.tipWas = nil
  env.sound("reloadFinish")
  return true
end
-- what the hands hold (the right first), for the weapon picker
function V.heldId()
  local item = hands.right.holding or hands.left.holding
  return item and item.kind
end

function V.update(dt, playing, now)
  mice.poll(now)
  if env.gadgets then env.gadgets.vrManual = V.on end -- (Desk VR: the rocket launcher is loaded by hand)
  -- waiting for "move the mouse for this hand" (the mouse icons panel)
  local listen = V.listen
  if listen then
    if now - listen.since > 12 then V.listen = nil
    else
      for _, m in ipairs(mice.mice) do
        if m.travel - (listen.start[m.key] or m.travel) > 250 then -- (a real push, not a bump)
          V.assign(listen.side, m.key)
          V.listen = nil
          break
        end
      end
    end
  end
  local missing = (V.leftKey and not mice.find(V.leftKey)) or (V.rightKey and not mice.find(V.rightKey))
  if (V.on or V.menuOpen) and (#mice.mice == 0 or missing) and now >= nextScan then
    nextScan = now + 3
    V.rescan()
  end
  for side, hand in pairs(hands) do
    local key = V.keyFor(side)
    local dx, dy, wheel = 0, 0, 0
    if key then dx, dy, wheel = mice.take(key) end
    hand.cool = math.max(0, hand.cool - dt)
    hand.kick = hand.kick * math.max(0, 1 - dt * 12)
    hand.flash = math.max(0, hand.flash - dt)
    hand.flickCool = math.max(0, hand.flickCool - dt)
    if V.on and playing and key then
      hand.x = math.max(-0.75, math.min(0.75, hand.x + dx * SENSITIVITY))
      hand.y = math.max(-0.7, math.min(0.45, hand.y - dy * SENSITIVITY))
      if hand.onPump then
        -- on the shotgun's pump: the wheel slides it (back toward you, forward away)
        local item = hand.onPump
        item.pump = math.max(0, math.min(SHOTGUN.travel, item.pump - wheel * SHOTGUN.wheel))
        updatePump(item)
      elseif wheel ~= 0 and spinTarget(hand) then
        -- on the revolver's cylinder: the wheel spins it (any time)
        local gun = spinTarget(hand)
        if gun.spinSpeed == 0 then env.playFile("reload") end
        gun.spinSpeed = math.max(-40, math.min(40, gun.spinSpeed + wheel * REVOLVER.spinKick))
        if gun.spinSpeed == 0 then gun.spinSpeed = 0.001 end
        -- where it stops must be luck, not how many clicks: it coasts a random
        -- extra 0 to 1 full turn (a little less friction), so every chamber
        -- is as likely as any other to end up at the top
        local speed = math.abs(gun.spinSpeed)
        if speed > 1.2 then
          local coast = (speed - 1.2) / REVOLVER.spinFriction -- (radians it would turn by itself)
          gun.spinFriction = (speed - 1.2) / (coast + math.random() * math.pi * 2)
        end
        gun.cocked = false -- (the hammer goes down to let it turn)
      else
        hand.z = math.max(0.2, math.min(0.9, hand.z + wheel * WHEEL_STEP))
      end
      -- a fast sideways move: a flick (the revolver's cylinder)
      if dt > 0 then flick(hand, dx * SENSITIVITY / dt) end
      local grab = mice.button(key, GRAB_BUTTON[side])
      local shoot = mice.button(key, FIRE_BUTTON[side])
      local pressed, released = grab and not hand.grabWas, hand.grabWas and not grab
      if V.grabHold then
        if pressed and not hand.holding and not hand.onPump and not hand.round then interact(hand) end
        if released then
          if hand.holding then letGo(hand) end
          hand.onPump, hand.round = nil, nil
        end
      elseif pressed then
        if hand.holding then letGo(hand)
        elseif hand.onPump then hand.onPump = nil
        elseif hand.round then hand.round = nil -- (drop the rocket)
        else interact(hand) end
      end
      local item = hand.holding
      if item and isGadget(item.kind) then
        -- flamethrower, rocket launcher, paint gun, shield: their own trigger,
        -- shot from where the gadget is
        local frame = itemFrame(item)
        local pressed = shoot and not hand.fireWas
        asCamera(gadgetEye(item, frame), frame.f, function()
          env.gadgets.vrFire(item.kind, shoot, pressed, dt)
        end)
      elseif shoot and not hand.fireWas then
        pressFire(hand)
      end
      if hand.holding and isMelee(hand.holding.kind) then updateMelee(hand, hand.holding, dt) end
      local gun = otherHand(hand).holding
      if hand.round and hand.round.kind ~= "round" then
        -- a magazine under the pistol's grip / a bolt on top of the crossbow: it goes in
        local want = hand.round.kind == "mag" and "pistol" or "crossbow"
        prepareModels()
        local m = gun and gun.kind == want and models[want]
        if m then
          local frame = itemFrame(gun)
          local spot = want == "pistol" and m.well or { m.muzzle[1], m.muzzle[2] + 0.03, (m.grip[3] + m.muzzle[3]) * 0.5 }
          local x, y, z = pointOf(gun, frame, spot)
          local hx, hy, hz = handWorld(hand)
          if distance(x, y, z, hx, hy, hz) < LOAD_REACH * (want == "crossbow" and 1.6 or 1) then
            hand.round = nil
            if want == "pistol" then
              gun.mag = { rounds = PISTOL.mag }
              env.playFile("shell")
              -- (the slide held back after the last shot: it does not go home by itself)
            else
              gun.bolt = true
              env.sound("crossbowReload")
            end
          end
        end
      elseif hand.round then
        -- a rocket in this hand: at the launcher's mouth it snaps in
        local launcher = gun
        if launcher and launcher.kind == "rocket" then
          local frame = itemFrame(launcher)
          local eye = gadgetEye(launcher, frame)
          local m, g = env.gadgets.vrMouth()
          if m and g then
            -- (the front part of the tube: from the front grip to the mouth -
            -- your arm does not reach much further)
            local f, r, u = frame.f, frame.r, frame.u
            local function world(p)
              return { eye[1] + r[1] * p[1] + u[1] * p[2] + f[1] * p[3], eye[2] + r[2] * p[1] + u[2] * p[2] + f[2] * p[3],
                eye[3] + r[3] * p[1] + u[3] * p[2] + f[3] * p[3] }
            end
            local a, b = world(g), world(m)
            local h = { handWorld(hand) }
            local ab = { b[1] - a[1], b[2] - a[2], b[3] - a[3] }
            local ah = { h[1] - a[1], h[2] - a[2], h[3] - a[3] }
            local t = (ab[1] * ah[1] + ab[2] * ah[2] + ab[3] * ah[3]) / math.max(1e-6, ab[1] ^ 2 + ab[2] ^ 2 + ab[3] ^ 2)
            t = math.max(0, math.min(1, t))
            local near = distance(a[1] + ab[1] * t, a[2] + ab[2] * t, a[3] + ab[3] * t, h[1], h[2], h[3])
            if near < MOUTH_REACH and env.gadgets.vrLoad() then hand.round = nil end
          end
        end
      end
      hand.grabWas, hand.fireWas = grab, shoot
    else
      if hand.holding and hand.holding.kind == "flamethrower" and env.gadgets then env.gadgets.vrStop() end
      hand.grabWas, hand.fireWas = false, false
    end
  end
  for _, item in ipairs(items) do
    if item.kind == "revolver" then updateSpin(item, dt) end
  end
  for i = #drops, 1, -1 do -- (a dropped magazine falls, then is gone)
    local d = drops[i]
    d.t, d.vy = d.t + dt, d.vy - 9.8 * dt
    d.frame.o[2] = d.frame.o[2] + d.vy * dt
    if d.t > 0.9 then table.remove(drops, i) end
  end
  if not (V.on and playing) then return end
  if #items == 0 then
    for _, kind in ipairs({ "pistol", "pistol", "revolver", "shotgun" }) do items[#items + 1] = newItem(kind) end
    placeInFront()
  end
  local middle = (V.leftKey and mice.button(V.leftKey, MIDDLE)) or (V.rightKey and mice.button(V.rightKey, MIDDLE))
  if middle and not middleWas then placeInFront() env.say("GUNS CALLED BACK") end
  middleWas = middle
end

-- Let go of everything (Desk VR turned off, you died, a new map...).
function V.dropAll()
  for _, hand in pairs(hands) do letGo(hand) hand.onPump, hand.round = nil, nil end
end
function V.reset()
  V.dropAll()
  for i = #items, 1, -1 do items[i] = nil end
end

-- ---------- drawing (between the world and the C# depth picture's end) ----------
-- one gun: its parts (the revolver's cylinder swings out and turns, its hammer
-- tips back; the shotgun's pump slides) placed by its frame
local function drawItem(item, frame, depthScale)
  local cam = env.camera
  local cf, cr, cu = basis()
  if isGadget(item.kind) then
    -- the gadget's own model, moved from its pretend view to the hand
    local eye = gadgetEye(item, frame)
    local f, r, u = frame.f, frame.r, frame.u
    local function map(x, y, z)
      local wx = eye[1] + r[1] * x + u[1] * y + f[1] * z - cam.x
      local wy = eye[2] + r[2] * x + u[2] * y + f[2] * z - cam.y
      local wz = eye[3] + r[3] * x + u[3] * y + f[3] * z - cam.z
      return wx * cr[1] + wy * cr[2] + wz * cr[3], wx * cu[1] + wy * cu[2] + wz * cu[3], wx * cf[1] + wy * cf[2] + wz * cf[3]
    end
    local function turn(x, y, z)
      local wx = r[1] * x + u[1] * y + f[1] * z
      local wy = r[2] * x + u[2] * y + f[2] * z
      local wz = r[3] * x + u[3] * y + f[3] * z
      return wx * cr[1] + wy * cr[2] + wz * cr[3], wx * cu[1] + wy * cu[2] + wz * cu[3], wx * cf[1] + wy * cf[2] + wz * cf[3]
    end
    env.flushModels()
    env.gadgets.vrDraw(item.kind, map, turn, depthScale)
    return
  end
  local m = models[item.kind]
  if not m then return end
  local g = m.grip
  local o, f, r, u = frame.o, frame.f, frame.r, frame.u
  local function place(x, y, z)
    x, y, z = x - g[1], y - g[2], z - g[3]
    local wx = o[1] + r[1] * x + u[1] * y + f[1] * z - cam.x
    local wy = o[2] + r[2] * x + u[2] * y + f[2] * z - cam.y
    local wz = o[3] + r[3] * x + u[3] * y + f[3] * z - cam.z
    return wx * cr[1] + wy * cr[2] + wz * cr[3], wx * cu[1] + wy * cu[2] + wz * cu[3], wx * cf[1] + wy * cf[2] + wz * cf[3]
  end
  for name, part in pairs(m.parts) do
    local move = place
    if item.kind == "revolver" and name == "cylinder" then
      local axis = m.cylinder
      local c, s = math.cos(item.spin), math.sin(item.spin)
      local out = item.open and -0.04 or 0
      move = function(x, y, z)
        local px, py = x - axis[1], y - axis[2]
        return place(axis[1] + px * c - py * s + out, axis[2] + px * s + py * c, z)
      end
    elseif item.kind == "revolver" and name == "hammer" and item.cocked then
      local py, pz = m.hammer[1], m.hammer[2]
      local c, s = math.cos(-0.6), math.sin(-0.6)
      move = function(x, y, z)
        local dy, dz = y - py, z - pz
        return place(x, py + dy * c - dz * s, pz + dy * s + dz * c)
      end
    elseif item.kind == "shotgun" and name == "pump" then
      local back = item.pump
      move = function(x, y, z) return place(x, y, z - back) end
    end
    env.drawMesh(part, m.textures, move, depthScale, m.preserve)
  end
  -- the shotgun's shell in the chamber, seen through the port on the left
  -- (as in first person): a live one, or the fired one until you pump; it
  -- goes back with the pump, and out at the end of the pull
  if item.kind == "shotgun" and item.chamber ~= "empty" and env.gadgets then
    local ps = env.gadgets.portShell(item.chamber == "loaded" and "live" or "fired")
    if ps then
      local back = item.pump / SHOTGUN.travel * 0.035
      env.drawMesh(ps.list, ps.textures, function(x, y, z) return place(x, y, z - back) end, depthScale)
    end
  end
  -- the pistol's magazine (in the grip) and the crossbow's bolt (on top)
  if item.kind == "pistol" and item.mag and m.magAt and models.mag then
    local a = m.magAt
    env.drawMesh(models.mag.parts.body, models.mag.textures, function(x, y, z) return place(a[1] + x, a[2] + y, a[3] + z) end, depthScale)
  end
  if item.kind == "crossbow" and item.bolt and models.bolt then
    local mz, gz = m.muzzle, m.grip
    local y, z = mz[2] + 0.012, mz[3] - BOLT_SIZE * 0.5 + 0.02
    env.drawMesh(models.bolt.parts.body, models.bolt.textures, function(x2, y2, z2) return place(x2, y + y2, z + z2) end, depthScale)
  end
  -- the revolver's rounds and empty cases, each in its chamber
  if item.kind == "revolver" and m.drum then
    local meshes = prepareRounds(m.drum)
    for i, c in ipairs(item.chambers) do
      local mesh = meshes[c]
      if mesh then
        local cx, cy = chamberSpot(item, i)
        env.drawMesh(mesh, nil, function(x, y, z) return place(cx + x, cy + y, z) end, depthScale)
      end
    end
  end
end

function V.draw()
  if not V.on then return end
  prepareModels()
  -- guns lying in the world: real depth, so walls hide them
  env.setLayer(2)
  for _, item in ipairs(items) do
    if not item.heldBy then drawItem(item, itemFrame(item), 1) end
  end
  for _, d in ipairs(drops) do drawItem({ kind = "mag" }, d.frame, 1) end
  -- your arms (the character rig) reach for the mice's spots - or, for a
  -- hand on the shotgun's pump, for the pump. Always in front of the world.
  local viewDepth = env.viewDepth()
  local reach = {}
  for side, hand in pairs(hands) do
    if V.keyFor(side) then
      local item = hand.onPump
      if item and item.heldBy and models.shotgun then
        local frame = itemFrame(item)
        local p = models.shotgun.pump
        reach[side] = { toCamera(pointOf(item, frame, { p[1], p[2] - 0.03, p[3] - item.pump })) }
      else
        reach[side] = { hand.x, hand.y + hand.kick * 0.3, hand.z }
      end
    end
  end
  local drawArm = env.arms(reach)
  for _, side in pairs({ "left", "right" }) do
    hands[side].actual = reach[side] and reach[side].actual or nil
  end
  for _, side in ipairs({ "right", "left" }) do -- (right arm first, like the gadgets)
    local hand = hands[side]
    if reach[side] then
      if drawArm then drawArm(side) end
      if hand.round then drawItem(hand.round, itemFrame(hand.round), viewDepth) end
      local item = hand.holding
      if item then
        local frame = itemFrame(item)
        drawItem(item, frame, viewDepth)
        if hand.flash > 0 and models[item.kind] then -- (the muzzle flash, shrinking as it fades)
          local mz = models[item.kind].muzzle
          local size = (FLASH_SIZE[item.kind] or 0.035) * (0.5 + 0.5 * math.min(1, hand.flash / 0.06))
          size = math.floor(size * 1000 + 0.5) / 1000 -- (a few sizes, each made once)
          env.drawMesh(flashMesh(size), nil, function(x, y, z)
            return toCamera(pointOf(item, frame, { mz[1] + x, mz[2] + y, mz[3] + z }))
          end, viewDepth)
        end
      end
    end
  end
end

local function shortName(name)
  return (name:upper():gsub("[^A-Z0-9 /%-_.]", " "):sub(1, 30))
end
V.shortName = shortName

-- ---------- the two mouse icons (DESK VR page and the pause menu) ----------
-- Each hand's mouse as a picture: its name under it, a light while it moves,
-- its buttons lit while pressed (yellow = grab, red = fire). Click an icon,
-- then move the mouse you want for that hand. SWAP trades the two.
local panel = {} -- clickable boxes from the last draw

local function startListening(side)
  local start = {}
  for _, m in ipairs(mice.mice) do start[m.key] = m.travel end
  V.listen = { side = side, since = V.clock or 0, start = start }
end

local function drawMouseIcon(side, x, y, w, mx, my, now)
  local key = V.keyFor(side)
  local mouse = key and mice.find(key)
  local listening = V.listen and V.listen.side == side
  local blue = side == "left"
  local box = { x = x, y = y, w = w, h = 168 }
  panel[side] = box
  local hovered = mx and my and mx >= box.x and mx <= box.x + box.w and my >= box.y and my <= box.y + box.h
  -- card
  if listening and math.floor(now * 3) % 2 == 0 then env.color(70, 90, 60)
  elseif hovered then env.color(52, 82, 86) else env.color(30, 45, 49) end
  env.rect(box.x, box.y, box.w, box.h)
  local label = blue and "LEFT HAND" or "RIGHT HAND"
  env.text(label, x + (w - (#label * 8 - 2)) * 0.5, y + 8, 2, blue and 140 or 255, blue and 180 or 190, blue and 255 or 130)
  -- the mouse: a rounded body, two buttons and the wheel
  local bw, bh = 52, 78
  local bx, by = math.floor(x + (w - bw) * 0.5), y + 28
  local moving = mouse and mouse.moved and now - mouse.moved < 0.25
  local body = moving and { 90, 200, 120 } or (mouse and { 200, 205, 210 } or { 90, 95, 100 })
  env.color(body[1], body[2], body[3])
  env.rect(bx + 6, by, bw - 12, bh)
  env.rect(bx + 2, by + 4, bw - 4, bh - 8)
  env.rect(bx, by + 10, bw, bh - 20)
  -- buttons: this hand's grab button yellow, fire button red
  local grabLeft = GRAB_BUTTON[side] == 1 -- (the left hand grabs with the left button)
  local function mouseButton(bxx, which, isGrab)
    local down = key and mice.button(key, which)
    if isGrab then env.color(down and 255 or 190, down and 230 or 160, down and 90 or 40)
    else env.color(down and 255 or 180, down and 90 or 50, down and 80 or 45) end
    env.rect(bxx, by + 4, bw * 0.5 - 4, 26)
  end
  mouseButton(bx + 3, 1, grabLeft)
  mouseButton(bx + bw * 0.5 + 1, 2, not grabLeft)
  env.color(40, 44, 48)
  env.rect(bx + bw * 0.5 - 3, by + 6, 6, 16) -- wheel
  -- name / what to do
  local maxChars = math.max(4, math.floor((w - 12) / 8))
  local name, r, g, b
  if listening then name, r, g, b = "MOVE THAT MOUSE NOW", 255, 230, 120
  elseif mouse then name, r, g, b = shortName(mouse.name), 235, 240, 230
  elseif key then name, r, g, b = "UNPLUGGED", 255, 200, 110
  else name, r, g, b = "NOT SET - CLICK", 255, 200, 110 end
  name = name:sub(1, maxChars)
  env.text(name, x + (w - (#name * 8 - 2)) * 0.5, y + 118, 2, r, g, b)
  local hint = listening and "" or "CLICK TO CHANGE"
  hint = hint:sub(1, maxChars)
  env.text(hint, x + (w - (#hint * 8 - 2)) * 0.5, y + 142, 2, 150, 165, 165)
end

-- Draw both icons and SWAP inside x, y, w (about 230 tall). mx, my: the pointer.
function V.drawMicePanel(x, y, w, mx, my, now)
  V.clock = now
  local gap = 12
  local cardW = math.floor((w - gap) * 0.5)
  drawMouseIcon("left", x, y, cardW, mx, my, now)
  drawMouseIcon("right", x + cardW + gap, y, cardW, mx, my, now)
  local swap = { x = x, y = y + 178, w = w, h = 40 }
  panel.swap = swap
  local hovered = mx and my and mx >= swap.x and mx <= swap.x + swap.w and my >= swap.y and my <= swap.y + swap.h
  if hovered then env.color(66, 133, 117) else env.color(30, 45, 49) end
  env.rect(swap.x, swap.y, swap.w, swap.h)
  local label = "SWAP HANDS"
  env.text(label, swap.x + (swap.w - (#label * 8 - 2)) * 0.5, swap.y + 13, 2, 245, 245, 238)
  local legend = "YELLOW GRAB   RED FIRE"
  env.text(legend, x + (w - (#legend * 8 - 2)) * 0.5, y + 228, 2, 170, 213, 201)
end

-- A click on the panel: true when it used the click.
function V.panelClick(px, py)
  local function hit(b) return b and px >= b.x and px <= b.x + b.w and py >= b.y and py <= b.y + b.h end
  for _, side in ipairs({ "left", "right" }) do
    if hit(panel[side]) then
      if V.listen and V.listen.side == side then V.listen = nil else startListening(side) end
      return true
    end
  end
  if hit(panel.swap) then
    V.listen = nil
    V.leftKey, V.rightKey = V.rightKey, V.leftKey
    save()
    return true
  end
  return false
end

-- what a gun in a hand says on screen: its rounds and what to do next
local function status(item)
  if item.kind == "pistol" then
    local text = "PISTOL " .. (item.mag and item.mag.rounds or "-") .. "+" .. (item.chamber and 1 or 0)
    if not item.mag then
      return text .. "  NO MAGAZINE", "OTHER HAND: GRAB (TAKES A MAGAZINE), PUT IT UNDER THE GRIP"
    end
    if not item.chamber then
      if item.mag.rounds == 0 then return text .. "  EMPTY", "FLICK LEFT FAST: DROP THE MAGAZINE" end
      return text, "RACK IT: OTHER HAND ON THE BACK OF THE SLIDE, GRAB"
    end
    return text, nil
  end
  if isGadget(item.kind) then
    if item.kind == "shield" then return "SPIKE SHIELD", "SWING IT TO HIT   FIRE: BASH" end
    return env.gadgets.vrStatus(item.kind)
  end
  if item.kind == "crossbow" then
    if item.bolt then return "CROSSBOW  BOLT ON", nil end
    return "CROSSBOW  NO BOLT", "OTHER HAND: GRAB (TAKES A BOLT), LAY IT ON TOP OF THE CROSSBOW"
  end
  if item.kind == "portalgun" then return "PORTAL GUN  NEXT: " .. (item.orange and "ORANGE" or "BLUE"), nil end
  if MESH_WEAPONS[item.kind] and MESH_WEAPONS[item.kind].melee then
    return MESH_WEAPONS[item.kind].label, "SWING THE HAND FAST TO HIT"
  end
  if item.kind == "revolver" then
    -- the six chambers, the top one in [ ]: O round, X empty case, - nothing
    local marks, top = {}, topChamber(item)
    for i = 1, REVOLVER.rounds do
      local c = item.chambers[i]
      local mark = c == "live" and "O" or c == "spent" and "X" or "-"
      marks[#marks + 1] = i == top and ("[" .. mark .. "]") or mark
    end
    local text = "REVOLVER " .. table.concat(marks, " ")
    if item.open then return text .. "  OPEN", "OTHER HAND ON THE CYLINDER: GRAB = 1 ROUND, SCROLL = SPIN   FLICK RIGHT: CLOSE" end
    if math.abs(item.spinSpeed) > 0 then return text .. "  SPINNING", nil end
    if item.needSpin then
      return text, string.format("SPIN IT: OTHER HAND ON THE CYLINDER, SCROLL (%d%%)", math.floor(item.spun / REVOLVER.spinNeeded * 100))
    end
    if countChambers(item, "live") == 0 then return text, "FLICK LEFT FAST: OPEN THE CYLINDER" end
    if item.cocked then return text .. "  COCKED", nil end
    return text, "FIRE: COCK THE HAMMER   OR FAN IT WITH THE OTHER HAND'S FIRE"
  end
  if item.kind == "shotgun" then
    local text = "SHOTGUN " .. item.tube .. "+" .. (item.chamber == "loaded" and 1 or 0)
    if item.chamber ~= "loaded" then
      if item.tube == 0 and item.chamber == "empty" then
        return text, "LOAD: OTHER HAND AT THE PORT (UNDER, AT THE BACK) - GRAB = 1 SHELL"
      end
      return text .. "  PUMP IT", "OTHER HAND ON THE PUMP (GRAB), SCROLL BACK THEN FORWARD"
    end
    return text, nil
  end
  return "", nil
end

-- the on-screen help and aim dots (after the 3D picture)
function V.drawHud(width, height)
  if not V.on then return end
  local focal = env.focal()
  local lines = {}
  for _, side in ipairs({ "left", "right" }) do
    local hand = hands[side]
    local item = hand.holding
    if item and (models[item.kind] or isGadget(item.kind)) then
      -- the aim dot: where the gun points, far away (not for melee)
      local frame = itemFrame(item)
      local mx, my, mz
      if isGadget(item.kind) then
        local o = frame.o
        mx, my, mz = o[1], o[2], o[3]
      else
        mx, my, mz = pointOf(item, frame, models[item.kind].muzzle)
      end
      local x, y, z = toCamera(mx + frame.f[1] * 30, my + frame.f[2] * 30, mz + frame.f[3] * 30)
      if z > 0.1 and not isMelee(item.kind) then
        local sx, sy = width * 0.5 + x / z * focal, height * 0.5 - y / z * focal
        if side == "left" then env.color(120, 170, 255) else env.color(255, 170, 90) end
        env.rect(sx - 2, sy - 2, 4, 4)
      end
      local text, help = status(item)
      lines[#lines + 1] = { (side == "left" and "LEFT: " or "RIGHT: ") .. text,
        side == "left" and { 140, 180, 255 } or { 255, 190, 130 } }
      if help then lines[#lines + 1] = { "  " .. help, { 255, 230, 140 } } end
    elseif hand.round then
      local what = hand.round.kind == "mag" and "MAGAZINE - PUT IT UNDER THE PISTOL'S GRIP" or
        hand.round.kind == "bolt" and "BOLT - LAY IT ON TOP OF THE CROSSBOW" or "ROCKET - PUT IT IN THE LAUNCHER'S FRONT"
      lines[#lines + 1] = { (side == "left" and "LEFT" or "RIGHT") .. ": " .. what,
        side == "left" and { 140, 180, 255 } or { 255, 190, 130 } }
    elseif hand.onPump then
      lines[#lines + 1] = { (side == "left" and "LEFT" or "RIGHT") .. ": ON THE PUMP - SCROLL BACK / FORWARD",
        side == "left" and { 140, 180, 255 } or { 255, 190, 130 } }
    end
  end
  if not V.leftKey or not V.rightKey then
    lines[#lines + 1] = { "DESK VR: PICK A MOUSE FOR EACH HAND IN THE MAIN MENU", { 255, 200, 110 } }
  elseif mice.problem then
    lines[#lines + 1] = { "DESK VR: " .. mice.problem, { 255, 200, 110 } }
  end
  lines[#lines + 1] = { "GRAB " .. (V.grabHold and "HOLD" or "TOGGLE") .. "   MIDDLE CLICK: GUNS BACK", { 200, 210, 210 } }
  local y = height - 20 - #lines * 18
  for _, line in ipairs(lines) do
    env.text(line[1], 16, y, 2, line[2][1], line[2][2], line[2][3])
    y = y + 18
  end
end

-- e: camera, focal(), viewDepth(), setLayer(n), drawMesh(mesh, textures, place, depthScale, preserve),
-- weaponModel(id) (mesh, textures, preserve, picture turn), gadgets (weapon/gadgets.lua),
-- melee(from, dir, length, damage, playerDamage, force), portal(colour), damage(kind),
-- flushModels(),
-- arms(reach), pistolModel(), magazineModel(), boltModel(), guns(), gunRay(origin, dir, damage, range, force),
-- fire(origin, direction) (the pistol), sound(name), playFile(name), say(text),
-- color(r,g,b), rect(x,y,w,h), text(t,x,y,scale,r,g,b), settings(), saveSettings()
function V.init(e)
  env = e
  V.load(e.settings())
  if V.on then V.rescan() end
end

return V
