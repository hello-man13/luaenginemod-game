-- Lua 3D Engine Mod (sandbox, like Garry's Mod)
--
--   Q            open / close the spawn menu (click a prop to spawn it where
--                you look, click a tool to hold it)
--   Z            undo: remove the last thing you spawned
--   E            press a BUTTON (or switch an ENGINE with no wires on/off),
--                sit in a SEAT, and E again to get out
--   1 / 2 / 3    put the tool away (back to your weapons)
--
-- PHYSGUN  hold left click to carry a prop (welded props come along), let
--          go to drop or throw it. Right click: freeze / unfreeze it.
-- TOOLGUN  one gun, pick its mode in the Q menu:
--   WELD       click two props: they stick together and move as one
--   WIRE       click a BUTTON and an ENGINE: the button switches the engine.
--              Click an ENGINE and a PROPELLER: the engine turns the propeller
--   REMOVE     click a prop to delete it
--   WHEEL      click a prop: a wheel is stuck (welded) on that side
--              (click the ground: a loose wheel)
--   PROPELLER  click a prop: a plane propeller is stuck on that side. Left
--              click pushes the prop away from it, right click pulls (put
--              one on top and right click to lift). It needs an ENGINE wired
--              to it (WIRE mode): it spins while that engine runs
--   STRING     click two points (props or the ground): a rope between them
--   SIZE       left click: the prop gets bigger, right click: smaller
-- Props from the menu are not welded to anything; wheels and propellers
-- from the toolgun are welded to the prop you put them on.
--
-- A running ENGINE pushes forward (the way it faced when spawned) and drags
-- everything welded to it: weld planks and an engine together and wire a
-- button to it to build a simple car. Or weld a DRIVER SEAT to it and sit
-- in it: W / S drive forward / back (all the engines welded to it help),
-- A / D steer, SPACE brakes. A PASSENGER SEAT is just for riding along.
-- Props are solid bodies: they tip over, roll and tumble.
-- WHEELS roll (and slide hardly at all sideways): a build on wheels rolls,
-- and with a driver seat the wheels in front steer.

local M = { menuOpen = false, tool = nil, entities = {} }

local env
local FX -- explosions (weapon/explosion_fx.lua)
local wires = {}           -- { button = entity, engine = entity }
local shafts = {}          -- { engine = entity, propeller = entity }: the engine turns the propeller
local groups = {}          -- welded bodies
local spawnOrder = {}      -- for undo
local message, messageTime = nil, 0
local drive = { throttle = 0, steer = 0, brake = false, wheel = 0, -- driver seat input
  power = 0, pitch = 0, roll = 0 }                                   -- (flying)
local pick                 -- weld / wire: first prop clicked
local held                 -- physgun: { group, entity, dist, lx, ly, lz }
local remoteHolds = {}     -- multiplayer host: other players' physguns, player id -> hold (+ ray)
local ropes = {}           -- string: { a = entity or nil, la = {x,y,z} (its own space, or the world) , b, lb, length }
local zap, zapTime = nil, 0 -- toolgun beam to the point it hit
local mouseWas, rightWas, eWas, mWas = false, false, false, false
local clock = 0 -- seconds (for blinking lights)
local engineMesh, engineMid, engineHalf
local propMesh             -- the plane's propeller (blades and spinner)

local GRAVITY = 9.8
local ENGINE_FORCE = 70    -- newtons per engine
local PROPELLER_FORCE = 120 -- newtons per propeller (more when sized up)
local PROPELLER_TOP = 32   -- m/s: a propeller pushes less and less up to this speed
local AIR = 0.9            -- flat props push against the air (wings, fins)
local CAMBER = 0.4        -- and the wings of a build you fly lift going forward
                           -- (at most about its weight: pitch up to climb)
local FRICTION = 4.0       -- m/s^2 on the ground
local DRAG = 0.8

-- ---------- what can be spawned ----------
local ITEMS = {
  { id = "box", label = "SMALL BOX", size = { 0.5, 0.5, 0.5 }, color = { 196, 146, 84 }, mass = 1 },
  { id = "crate", label = "CRATE", size = { 1, 1, 1 }, color = { 150, 104, 60 }, mass = 3 },
  { id = "plank", label = "PLANK", size = { 0.6, 0.12, 2.4 }, color = { 176, 128, 78 }, mass = 1.5 },
  { id = "slab", label = "METAL SLAB", size = { 1.6, 0.12, 1.6 }, color = { 140, 146, 156 }, mass = 4 },
  { id = "pillar", label = "PILLAR", size = { 0.4, 1.6, 0.4 }, color = { 205, 205, 212 }, mass = 2 },
  { id = "wall", label = "WALL", size = { 2.4, 1.6, 0.15 }, color = { 120, 170, 210 }, mass = 5 },
  { id = "barrel", label = "EXPLOSIVE BARREL", size = { 0.62, 0.9, 0.62 }, color = { 196, 36, 28 }, mass = 12,
    barrel = true },
  { id = "balloon", label = "BALLOON", size = { 0.7, 0.85, 0.7 }, color = { 230, 40, 50 }, mass = 0.1, balloon = true },
  { id = "conveyor", label = "CONVEYOR BELT", size = { 1.2, 0.3, 3.0 }, color = { 60, 62, 68 }, mass = 25,
    conveyor = true },
  { id = "hovercraft", label = "HOVERCRAFT", size = { 2.2, 0.8, 3.6 }, color = { 236, 116, 28 }, mass = 40,
    seat = "driver", vehicle = "hover", hip = { 0, 0.3, 0.05 } },
  { id = "tank", label = "TANK", size = { 2.6, 1.2, 4.2 }, color = { 92, 108, 64 }, mass = 120,
    seat = "driver", vehicle = "tank", hip = { 0, 0.46, -0.12 } },
  { id = "engine", label = "ENGINE", model = "engine", mass = 6 },
  { id = "button", label = "BUTTON", size = { 0.4, 0.3, 0.4 }, color = { 60, 64, 70 }, mass = 0.5 },
  { id = "driverseat", label = "DRIVER SEAT", size = { 0.64, 1.0, 1.16 }, color = { 44, 58, 98 }, mass = 1.5,
    seat = "driver" },
  { id = "seat", label = "PASSENGER SEAT", size = { 0.64, 1.0, 1.16 }, color = { 44, 58, 98 }, mass = 1.2,
    seat = "passenger" },
  { id = "steak", label = "STEAK", model = "steak", length = 0.35, mass = 0.4 },
  { id = "plate", label = "PLATE", model = "plate", length = 0.45, mass = 0.5 },
  { id = "crowbar", label = "CROWBAR", model = "crowbar", length = 0.9, mass = 1 },
  { id = "pistol", label = "PISTOL", model = "pistol", length = 0.3, mass = 0.8 },
  { id = "crossbow", label = "CROSSBOW", model = "crossbow", length = 0.9, mass = 1.5 },
  { id = "pump", label = "PUMP", model = "pump", length = 0.6, mass = 1 },
  -- walk over it: 25 spare shotgun shells (weapon/gadgets.lua takes it)
  { id = "shellbox", label = "SHOTGUN SHELLS", size = { 0.34, 0.18, 0.22 }, color = { 176, 34, 28 }, mass = 0.9 },
}
-- made by the toolgun (not in the props list)
local WHEEL_ITEM = { id = "wheel", label = "WHEEL", wheel = true, radius = 0.4, width = 0.26, color = { 38, 38, 42 },
  mass = 1.5 }
local PROPELLER_ITEM = { id = "propeller", label = "PROPELLER", propeller = true, radius = 0.5,
  color = { 150, 155, 165 }, mass = 0.6 }
local THRUSTER_ITEM = { id = "thruster", label = "JET THRUSTER", thruster = true, radius = 0.27, length = 0.95,
  color = { 70, 74, 82 }, mass = 2.5 }
local HINGE_ITEM = { id = "hinge", label = "HINGE", pin = true, radius = 0.09, length = 0.5, color = { 176, 180, 188 },
  mass = 0.3 }
local LIGHT_ITEM = { id = "light", label = "LIGHT", size = { 0.36, 0.36, 0.3 }, color = { 38, 40, 46 }, mass = 0.6 }
local MOTOR_ITEM = { id = "motor", label = "MOTOR", pin = true, motor = true, radius = 0.2, length = 0.42,
  color = { 52, 56, 64 }, mass = 1.2 }
local BALLOON_LIFT = 17    -- newtons per balloon (each lifts about 1.6 kg)
local BALLOON_COLORS = { { 230, 40, 50 }, { 40, 120, 230 }, { 250, 200, 40 }, { 60, 190, 90 }, { 230, 90, 200 },
  { 250, 130, 30 } }
M.joints = {}              -- hinges and motors: { a = turning prop, pin = hinge / motor entity, la, lp }
local THRUSTER_FORCE = 150 -- newtons at full power (more when sized up)
local THRUSTER_TOP = 50     -- m/s: it pushes less and less up to this speed

local TOOLS = {
  { id = "physgun", label = "PHYSGUN", help = "HOLD LEFT CLICK: CARRY   RIGHT CLICK: FREEZE" },
  { id = "toolgun", label = "TOOLGUN", help = "" },
}
local MODES = {
  { id = "weld", label = "WELD", help = "CLICK TWO PROPS TO STICK THEM TOGETHER" },
  { id = "wire", label = "WIRE", help = "BUTTON + ENGINE, ENGINE + PROPELLER, LIGHT + BUTTON OR DRIVER SEAT" },
  { id = "remove", label = "REMOVE", help = "CLICK A PROP TO DELETE IT" },
  { id = "wheel", label = "WHEEL", help = "CLICK A PROP: A WHEEL IS WELDED ON THAT SIDE" },
  { id = "propeller", label = "PROPELLER", help = "LEFT: PUSH  RIGHT: PULL (ON TOP = LIFT)  WIRE AN ENGINE TO IT" },
  { id = "thruster", label = "THRUSTER", help = "CLICK A PROP: A JET, FLAME OUT THAT SIDE  (E, A BUTTON, OR W IN A SEAT)" },
  { id = "string", label = "STRING", help = "CLICK TWO POINTS: A ROPE BETWEEN THEM" },
  { id = "balloon", label = "BALLOON", help = "CLICK A PROP OR THE GROUND: A BALLOON ON A STRING LIFTS IT" },
  { id = "hinge", label = "HINGE", help = "CLICK THE PART THAT SWINGS, THEN WHAT IT HANGS ON: IT TURNS ROUND THE SIDE YOU CLICKED" },
  { id = "motor", label = "MOTOR", help = "LIKE HINGE BUT IT SPINS (RIGHT CLICK: OTHER WAY)  E, A BUTTON OR W/S IN A SEAT" },
  { id = "light", label = "LIGHT", help = "CLICK A PROP OR THE GROUND: A LIGHT SHINING OUT  (E, A BUTTON, OR WIRE TO A DRIVER SEAT: F)" },
  { id = "size", label = "SIZE", help = "LEFT CLICK: BIGGER   RIGHT CLICK: SMALLER" },
}
M.mode = "weld"

local function say(text, seconds) message, messageTime = text, seconds or 2.5 end

-- ---------- turning in 3D ----------
-- A turn is a 3x3 matrix m[1..9], row by row. Its columns are the prop's own
-- axes in the world: column 1 = right, 2 = up, 3 = forward.
local function yawMatrix(yaw)
  local c, s = math.cos(yaw), math.sin(yaw)
  return { c, 0, s, 0, 1, 0, -s, 0, c }
end

-- two turns one after the other (a then b, in a's own space)
local function frameMul(a, b)
  local r = {}
  for i = 0, 2 do
    for j = 1, 3 do r[i * 3 + j] = a[i * 3 + 1] * b[j] + a[i * 3 + 2] * b[3 + j] + a[i * 3 + 3] * b[6 + j] end
  end
  return r
end

local function apply(m, x, y, z)
  return m[1] * x + m[2] * y + m[3] * z, m[4] * x + m[5] * y + m[6] * z, m[7] * x + m[8] * y + m[9] * z
end

-- the other way round (world -> the prop's own space)
local function applyT(m, x, y, z)
  return m[1] * x + m[4] * y + m[7] * z, m[2] * x + m[5] * y + m[8] * z, m[3] * x + m[6] * y + m[9] * z
end

-- out = a * b
local function mulInto(out, a, b)
  local a1, a2, a3, a4, a5, a6, a7, a8, a9 = a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9]
  local b1, b2, b3, b4, b5, b6, b7, b8, b9 = b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9]
  out[1], out[2], out[3] = a1 * b1 + a2 * b4 + a3 * b7, a1 * b2 + a2 * b5 + a3 * b8, a1 * b3 + a2 * b6 + a3 * b9
  out[4], out[5], out[6] = a4 * b1 + a5 * b4 + a6 * b7, a4 * b2 + a5 * b5 + a6 * b8, a4 * b3 + a5 * b6 + a6 * b9
  out[7], out[8], out[9] = a7 * b1 + a8 * b4 + a9 * b7, a7 * b2 + a8 * b5 + a9 * b8, a7 * b3 + a8 * b6 + a9 * b9
  return out
end

-- out = a * b^T
local function mulTInto(out, a, b)
  local a1, a2, a3, a4, a5, a6, a7, a8, a9 = a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9]
  local b1, b2, b3, b4, b5, b6, b7, b8, b9 = b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9]
  out[1], out[2], out[3] = a1 * b1 + a2 * b2 + a3 * b3, a1 * b4 + a2 * b5 + a3 * b6, a1 * b7 + a2 * b8 + a3 * b9
  out[4], out[5], out[6] = a4 * b1 + a5 * b2 + a6 * b3, a4 * b4 + a5 * b5 + a6 * b6, a4 * b7 + a5 * b8 + a6 * b9
  out[7], out[8], out[9] = a7 * b1 + a8 * b2 + a9 * b3, a7 * b4 + a8 * b5 + a9 * b6, a7 * b7 + a8 * b8 + a9 * b9
  return out
end

local function inverse(m)
  local a, b, c, d, e, f, g, h, i = m[1], m[2], m[3], m[4], m[5], m[6], m[7], m[8], m[9]
  local A, B, C = e * i - f * h, f * g - d * i, d * h - e * g
  local det = a * A + b * B + c * C
  if math.abs(det) < 1e-12 then return { 0, 0, 0, 0, 0, 0, 0, 0, 0 } end
  local k = 1 / det
  return { A * k, (c * h - b * i) * k, (b * f - c * e) * k,
    B * k, (a * i - c * g) * k, (c * d - a * f) * k,
    C * k, (b * g - a * h) * k, (a * e - b * d) * k }
end

local function quatMatrixInto(m, w, x, y, z)
  m[1], m[2], m[3] = 1 - 2 * (y * y + z * z), 2 * (x * y - w * z), 2 * (x * z + w * y)
  m[4], m[5], m[6] = 2 * (x * y + w * z), 1 - 2 * (x * x + z * z), 2 * (y * z - w * x)
  m[7], m[8], m[9] = 2 * (x * z - w * y), 2 * (y * z + w * x), 1 - 2 * (x * x + y * y)
  return m
end

-- ---------- groups (welded bodies) ----------
-- Each group is one solid body: it has a middle (centre of mass), a speed,
-- a spin (angular velocity, any axis) and a turn (quaternion). Its props sit
-- at fixed places in it (lo = offset, lr = turn).
local function groupMass(g)
  local m = 0
  for _, e in ipairs(g.members) do m = m + e.mass end
  return m
end

local function removeGroup(g)
  for i, other in ipairs(groups) do if other == g then table.remove(groups, i) return end end
end

local function updateMembers(g)
  local R = g.R
  for _, e in ipairs(g.members) do
    mulInto(e.rot, R, e.lr)
    local x, y, z = apply(R, e.lo[1], e.lo[2], e.lo[3])
    e.x, e.y, e.z = g.px + x, g.py + y, g.pz + z
    e.yaw = math.atan2(e.rot[3], e.rot[9])
  end
  -- spin is easier one way than another: in the world it changes as it turns
  mulTInto(g.invI, mulInto(g.tmp, R, g.invIb), R)
end

-- middle, weight and how hard it is to spin, from where the props are now
local function rebuildBody(g)
  local mass, cx, cy, cz = 0, 0, 0, 0
  for _, e in ipairs(g.members) do
    mass = mass + e.mass
    cx, cy, cz = cx + e.x * e.mass, cy + e.y * e.mass, cz + e.z * e.mass
  end
  cx, cy, cz = cx / mass, cy / mass, cz / mass
  local I = { 0, 0, 0, 0, 0, 0, 0, 0, 0 }
  for _, e in ipairs(g.members) do
    local m, r = e.mass, e.rot
    local d = { m / 3 * (e.hy * e.hy + e.hz * e.hz), m / 3 * (e.hx * e.hx + e.hz * e.hz),
      m / 3 * (e.hx * e.hx + e.hy * e.hy) }
    for i = 0, 2 do
      for j = 0, 2 do
        I[i * 3 + j + 1] = I[i * 3 + j + 1] + r[i * 3 + 1] * d[1] * r[j * 3 + 1] +
          r[i * 3 + 2] * d[2] * r[j * 3 + 2] + r[i * 3 + 3] * d[3] * r[j * 3 + 3]
      end
    end
    local o = { e.x - cx, e.y - cy, e.z - cz }
    local o2 = o[1] * o[1] + o[2] * o[2] + o[3] * o[3]
    for i = 1, 3 do
      for j = 1, 3 do
        I[(i - 1) * 3 + j] = I[(i - 1) * 3 + j] + m * ((i == j and o2 or 0) - o[i] * o[j])
      end
    end
    e.lo = o
    e.lr = { r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9] }
  end
  -- a little harder to spin than a solid block: steadier
  for k = 1, 9 do I[k] = I[k] * 1.25 end
  g.mass, g.invMass = mass, 1 / mass
  g.float, g.vehicle = false, nil
  for _, e in ipairs(g.members) do
    if e.kind == "balloon" then g.float = true end
    if e.item.vehicle then g.vehicle = e end
  end
  g.px, g.py, g.pz = cx, cy, cz
  g.qw, g.qx, g.qy, g.qz = 1, 0, 0, 0
  g.R = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
  g.invIb = inverse(I)
  g.invI = g.invI or {}
  g.tmp = g.tmp or {}
  updateMembers(g)
end

local function wake(g)
  if g then g.asleep, g.still = false, 0 end
end

-- the physgun hold on this body: yours, or (host) another player's
local function holdOf(g)
  if held and held.group == g then return held end
  for _, h in pairs(remoteHolds) do
    if h.group == g and h.entity.group == g and not h.entity.gone then return h end
  end
end

local function newGroup(entity)
  local g = { members = { entity }, vx = 0, vy = 0, vz = 0, wx = 0, wy = 0, wz = 0, frozen = false, still = 0 }
  entity.group = g
  groups[#groups + 1] = g
  rebuildBody(g)
  return g
end

local function weld(a, b)
  local ga, gb = a.group, b.group
  if ga == gb then return false end
  local ma, mb = ga.mass, gb.mass
  local total = ma + mb
  local vx, vy, vz = (ga.vx * ma + gb.vx * mb) / total, (ga.vy * ma + gb.vy * mb) / total, (ga.vz * ma + gb.vz * mb) / total
  local wx, wy, wz = (ga.wx * ma + gb.wx * mb) / total, (ga.wy * ma + gb.wy * mb) / total, (ga.wz * ma + gb.wz * mb) / total
  ga.frozen = ga.frozen or gb.frozen
  for _, e in ipairs(gb.members) do
    e.group = ga
    ga.members[#ga.members + 1] = e
  end
  removeGroup(gb)
  rebuildBody(ga)
  ga.vx, ga.vy, ga.vz, ga.wx, ga.wy, ga.wz = vx, vy, vz, wx, wy, wz
  wake(ga)
  return true
end

-- how far the turned box reaches from its middle along x, y and z
local function reach(e)
  local m = e.rot
  return math.abs(m[1]) * e.hx + math.abs(m[2]) * e.hy + math.abs(m[3]) * e.hz,
    math.abs(m[4]) * e.hx + math.abs(m[5]) * e.hy + math.abs(m[6]) * e.hz,
    math.abs(m[7]) * e.hx + math.abs(m[8]) * e.hy + math.abs(m[9]) * e.hz
end

-- Points on a box's corners and edges (a little inside), in its own space:
-- these touch the ground and the other props.
local function samplePoints(e)
  if e.radius then
    e.inset = 0.01
    local pts = {}
    for i = 0, 15 do
      local a = i / 16 * math.pi * 2
      local y, z = math.cos(a) * (e.radius - 0.01), math.sin(a) * (e.radius - 0.01)
      pts[#pts + 1] = { -(e.hx - 0.01), y, z }
      pts[#pts + 1] = { e.hx - 0.01, y, z }
    end
    return pts
  end
  local h = { e.hx, e.hy, e.hz }
  local inset = {}
  e.inset = math.min(0.012, e.hx * 0.1, e.hy * 0.1, e.hz * 0.1)
  for k = 1, 3 do inset[k] = h[k] - math.min(0.012, h[k] * 0.1) end
  local pts = {}
  for _, sx in ipairs({ -1, 1 }) do
    for _, sy in ipairs({ -1, 1 }) do
      for _, sz in ipairs({ -1, 1 }) do pts[#pts + 1] = { sx * inset[1], sy * inset[2], sz * inset[3] } end
    end
  end
  -- along each edge, a point every 0.35 m or less
  local step = e.sampleStep or 0.35
  for axis = 1, 3 do
    local u, v = axis % 3 + 1, (axis + 1) % 3 + 1
    local n = math.ceil(2 * h[axis] / step)
    for i = 1, n - 1 do
      local t = -inset[axis] + 2 * inset[axis] * i / n
      for _, su in ipairs({ -1, 1 }) do
        for _, sv in ipairs({ -1, 1 }) do
          local p = {}
          p[axis], p[u], p[v] = t, su * inset[u], sv * inset[v]
          pts[#pts + 1] = p
        end
      end
    end
  end
  return pts
end

-- ---------- spawning ----------
local function modelOf(item)
  local m = env.models[item.model]
  if not m or not m.mesh or not m.bounds or #m.mesh == 0 then return nil end
  return m
end

local function makeEntity(item, x, y, z, yaw)
  local e = { item = item, kind = item.id, x = x, y = y, z = z, yaw = yaw, rot = yawMatrix(yaw), mass = item.mass,
    on = false, spin = 0, size = 1 }
  if item.propeller then
    e.hx, e.hy, e.hz = 0.07, item.radius, item.radius
    if propMesh then e.hx = math.max(0.04, propMesh.halfDepth * item.radius / propMesh.radius) end
    e.span, e.spinRate, e.thrust = item.radius, 0, -1
  elseif item.pin then
    -- its own x axis: the axis it turns round
    e.hx, e.hy, e.hz = item.length * 0.5, item.radius, item.radius
    e.spin, e.dir, e.drive = 0, 1, 0
  elseif item.thruster then
    -- its own x axis: from the intake (-x) to the nozzle (+x)
    e.hx, e.hy, e.hz = item.length * 0.5, item.radius, item.radius
    e.spin, e.spinRate, e.level = 0, 0, 0
  elseif item.vehicle then
    e.hx, e.hy, e.hz = item.size[1] * 0.5, item.size[2] * 0.5, item.size[3] * 0.5
    e.lift, e.fan, e.fanRate, e.track, e.trackL, e.trackR = 0, 0, 0, 0, 0, 0
    e.turret, e.gun, e.reload, e.recoil = 0, 0, 0, 0
  elseif item.conveyor then
    e.hx, e.hy, e.hz = item.size[1] * 0.5, item.size[2] * 0.5, item.size[3] * 0.5
    e.on, e.belt = true, 0
  elseif item.balloon then
    e.hx, e.hy, e.hz = item.size[1] * 0.5, item.size[2] * 0.5, item.size[3] * 0.5
    M.balloonCount = (M.balloonCount or 0) + 1
    e.tintIndex = (M.balloonCount - 1) % #BALLOON_COLORS + 1
    e.tint = BALLOON_COLORS[e.tintIndex]
  elseif item.wheel then
    e.hx, e.hy, e.hz = item.width * 0.5, item.radius, item.radius
    e.radius, e.spin, e.spinRate, e.steer = item.radius, 0, 0, 0
  elseif item.model == "engine" then
    e.hx, e.hy, e.hz = engineHalf[1], engineHalf[2], engineHalf[3]
  elseif item.model then
    local m = modelOf(item)
    if not m then return nil end
    local b = m.bounds
    local sizes = { b.maxX - b.minX, b.maxY - b.minY, b.maxZ - b.minZ }
    -- lie it down: the thinnest side of the model is its height
    local up = 1
    for axis = 2, 3 do if sizes[axis] < sizes[up] then up = axis end end
    local across = up == 1 and 2 or 1
    local along = 6 - up - across
    e.axes = { across, up, along }
    e.scale = item.length / math.max(sizes[1], sizes[2], sizes[3], 0.001)
    e.mid = { (b.minX + b.maxX) * 0.5, (b.minY + b.maxY) * 0.5, (b.minZ + b.maxZ) * 0.5 }
    e.hx = math.max(0.03, sizes[across] * e.scale * 0.5)
    e.hy = math.max(0.03, sizes[up] * e.scale * 0.5)
    e.hz = math.max(0.03, sizes[along] * e.scale * 0.5)
    e.model = m
  else
    e.hx, e.hy, e.hz = item.size[1] * 0.5, item.size[2] * 0.5, item.size[3] * 0.5
  end
  e.samples = samplePoints(e)
  return e
end

-- ray against one prop (its turned box): distance or nil
local function rayHit(e, ox, oy, oz, dx, dy, dz)
  -- into the prop's own space (undo its turn)
  local lo = { applyT(e.rot, ox - e.x, oy - e.y, oz - e.z) }
  local ld = { applyT(e.rot, dx, dy, dz) }
  local half = { e.hx, e.hy, e.hz }
  local t0, t1 = 0, math.huge
  for k = 1, 3 do
    if math.abs(ld[k]) < 1e-9 then
      if math.abs(lo[k]) > half[k] then return nil end
    else
      local a = (-half[k] - lo[k]) / ld[k]
      local b = (half[k] - lo[k]) / ld[k]
      if a > b then a, b = b, a end
      t0, t1 = math.max(t0, a), math.min(t1, b)
      if t0 > t1 then return nil end
    end
  end
  return t0
end

local PHYS_DENSITY = 24 -- kg per cubic metre for a physics cube touching props (0.5 m: 3 kg)
-- a physics cube's turn (its matrix columns are its axes) in the props' way
local function physRot(m) return { m[0], m[3], m[6], m[1], m[4], m[7], m[2], m[5], m[8] } end

-- ray against a world block (a box that is not turned): distance and the
-- side it goes in through
local function rayBlock(c, ox, oy, oz, dx, dy, dz, maxDist)
  local h = c[4] * 0.5
  local o, d, mid = { ox, oy, oz }, { dx, dy, dz }, { c[1], c[2], c[3] }
  local t0, t1, axis, side = 0, maxDist, 0, 0
  for k = 1, 3 do
    if math.abs(d[k]) < 1e-9 then
      if math.abs(o[k] - mid[k]) > h then return nil end
    else
      local a, b = (mid[k] - h - o[k]) / d[k], (mid[k] + h - o[k]) / d[k]
      local s = -1
      if a > b then a, b, s = b, a, 1 end
      if a > t0 then t0, axis, side = a, k, s end
      t1 = math.min(t1, b)
      if t0 > t1 then return nil end
    end
  end
  if axis == 0 then return nil end -- (starts inside it)
  return t0, axis, side
end

-- A physics cube becomes a prop (so every tool works on it)
local function cubeToProp(j)
  local P = env.phys
  local b = P.bodies[j]
  local size = b.h * 2
  local item = { id = "cube", label = "CUBE", size = { size, size, size }, color = { b.r, b.g, b.b },
    mass = size * size * size * PHYS_DENSITY }
  local e = makeEntity(item, b.x, b.y, b.z, 0)
  e.rot = physRot(b.m)
  e.yaw = math.atan2(e.rot[3], e.rot[9])
  local vx, vy, vz, wx, wy, wz = b.vx, b.vy, b.vz, b.wx, b.wy, b.wz
  P.remove(j)
  M.entities[#M.entities + 1] = e
  local g = newGroup(e)
  g.vx, g.vy, g.vz, g.wx, g.wy, g.wz = vx, vy, vz, wx, wy, wz
  return e
end

-- What you aim at: a prop (distance, ray) - and when a world block or a
-- physics cube is in front of it: world = { t, x, y, z, nx, ny, nz }.
-- grab: a physics cube in front becomes a prop and is the answer.
local function aimed(maxDist, grab)
  local o, d = env.ray()
  local best, bestT
  for _, e in ipairs(M.entities) do
    local t = rayHit(e, o[1], o[2], o[3], d[1], d[2], d[3])
    if t and t <= maxDist and (not bestT or t < bestT) then best, bestT = e, t end
  end
  local near = bestT or maxDist
  local world
  if env.blocks then
    for _, c in ipairs(env.blocks()) do
      local t, axis, side = rayBlock(c, o[1], o[2], o[3], d[1], d[2], d[3], near)
      if t and t < near then
        near = t
        local n = { 0, 0, 0 }
        n[axis] = side
        world = { t, o[1] + d[1] * t, o[2] + d[2] * t, o[3] + d[3] * t, n[1], n[2], n[3] }
      end
    end
  end
  local P = env.phys
  if P and P.count > 0 and P.rayHit then
    local j, t = P.rayHit(o[1], o[2], o[3], d[1], d[2], d[3], near)
    if j and t < near then
      if grab then return cubeToProp(j), t, o, d end
      world = { t, o[1] + d[1] * t, o[2] + d[2] * t, o[3] + d[3] * t, -d[1], -d[2], -d[3] }
    end
  end
  if world then return nil, nil, o, d, world end
  return best, bestT, o, d
end

function M.spawn(item)
  if M.netClient then M.netSend("spawn", item.id) say("SPAWNING " .. item.label, 1) return end
  local cam = env.camera
  local yaw = cam.yaw
  local e = makeEntity(item, 0, 0, 0, yaw)
  if not e then say("CANNOT LOAD " .. item.label) return end
  local hit, t, o, d = aimed(10)
  local x, y, z
  if hit then
    -- on top of the prop you look at
    x, z = o[1] + d[1] * t, o[3] + d[3] * t
    local _, ry = reach(hit)
    y = hit.y + ry + e.hy + 0.02
  else
    local dist = 4
    if d[2] < -0.05 then
      dist = math.min(8, math.max(1.5, (o[2] - 0) / -d[2]))
    end
    x, z = o[1] + d[1] * dist, o[3] + d[3] * dist
    y = (env.groundAt(x, z) or 0) + e.hy + 0.02
  end
  e.x, e.y, e.z = x, y, z
  M.entities[#M.entities + 1] = e
  newGroup(e)
  if hit then wake(hit.group) end
  spawnOrder[#spawnOrder + 1] = e
  if env.sound then env.sound() end
  say("SPAWNED " .. item.label, 1.2)
end

local function removeEntity(e)
  e.gone = true
  for k, h in pairs(remoteHolds) do if h.entity == e then remoteHolds[k] = nil end end
  if M.mirror and e.netId then M.mirror[e.netId] = nil end
  for i, other in ipairs(M.entities) do if other == e then table.remove(M.entities, i) break end end
  for i = #wires, 1, -1 do
    if wires[i].button == e or wires[i].engine == e then table.remove(wires, i) end
  end
  for i = #shafts, 1, -1 do
    if shafts[i].engine == e or shafts[i].propeller == e then table.remove(shafts, i) end
  end
  for i = #spawnOrder, 1, -1 do if spawnOrder[i] == e then table.remove(spawnOrder, i) end end
  for i = #ropes, 1, -1 do
    if ropes[i].a == e or ropes[i].b == e then table.remove(ropes, i) end
  end
  for i = #M.joints, 1, -1 do
    if M.joints[i].a == e or M.joints[i].pin == e then table.remove(M.joints, i) end
  end
  local g = e.group
  for i, m in ipairs(g.members) do if m == e then table.remove(g.members, i) break end end
  if #g.members == 0 then removeGroup(g) else rebuildBody(g) end
  -- what was lying on it may fall now
  for _, other in ipairs(groups) do wake(other) end
  if pick == e then pick = nil end
  if held and held.entity == e then held = nil end
  if M.seat and M.seat.entity == e then M.leaveSeat() end
end

-- Takes a prop out of the world (a shell box picked up). false: not here
-- (a multiplayer guest: the host owns the props).
function M.take(e)
  if M.netClient or e.gone then return false end
  removeEntity(e)
  return true
end

function M.undo()
  if M.netClient then M.netSend("undo") return end
  local e = spawnOrder[#spawnOrder]
  if not e then say("NOTHING TO UNDO") return end
  removeEntity(e)
  say("UNDONE: " .. e.item.label, 1.5)
end

-- ---------- power: buttons switch the engines / propellers wired to them ----------
local function powered(e)
  return e.kind == "engine" or e.kind == "propeller" or e.kind == "thruster" or e.kind == "motor" or
    e.kind == "conveyor" or e.kind == "light"
end

local function updatePower()
  for _, e in ipairs(M.entities) do
    if powered(e) then e.wired = false end
  end
  for _, wire in ipairs(wires) do
    if wire.engine.wired then
      wire.engine.on = wire.engine.on or wire.button.on
    else
      wire.engine.wired = true
      wire.engine.on = wire.button.on
    end
  end
  -- propellers turn while an engine wired to them runs (that engine then
  -- turns the propeller instead of pushing by itself)
  for _, e in ipairs(M.entities) do
    if e.kind == "propeller" then e.on = false end
    if e.kind == "engine" then e.turnsPropeller = false end
  end
  for _, shaft in ipairs(shafts) do
    local engine, propeller = shaft.engine, shaft.propeller
    engine.turnsPropeller = true
    local seated = M.seat and M.seat.entity.item.seat == "driver" and propeller.group == M.seat.entity.group
    if seated and M.seat.aircraft then
      -- flying it: SHIFT / CTRL power
      if drive.power > 0.01 then propeller.on, propeller.power = true, drive.power end
    elseif seated then
      -- driving on the ground (AIRPLANE MODE CONTROL off): the propeller
      -- stays still; the engine drives the wheels instead
      engine.turnsPropeller = false
    elseif engine.on then
      propeller.on, propeller.power = true, 1
    end
  end
  -- motors: E / a button (its own way round), or W / S of a driver seat on
  -- either side of it
  for _, e in ipairs(M.entities) do
    if e.kind == "motor" then
      e.drive = e.on and e.dir or 0
      local s = M.seat and M.seat.entity.item.seat == "driver" and M.seat.entity.group
      if s and (s == e.group or (e.joint and e.joint.a.group == s)) and drive.throttle ~= 0 then
        e.drive = drive.throttle * e.dir
      end
    end
  end
  -- jet thrusters: E / a button, or the driver of their build (W on the
  -- ground, SHIFT / CTRL power when flying)
  for _, e in ipairs(M.entities) do
    if e.kind == "thruster" then
      local seated = M.seat and M.seat.entity.item.seat == "driver" and M.seat.entity.group == e.group
      e.firing, e.power = e.on, 1
      if seated and M.seat.aircraft then
        e.firing, e.power = drive.power > 0.01, drive.power
      elseif seated and drive.throttle > 0 then
        e.firing, e.power = true, drive.throttle
      end
    end
  end
end

-- ---------- physics ----------
-- Solid bodies that tip, roll and tumble. Every small step:
--   1. pushes (gravity, engines, the driver, the physgun) change the speeds
--   2. corner / edge points that touch the ground or sink into another prop
--      make contacts; the contacts are solved a few times (push apart, no
--      sinking, friction) by small kicks at the touching points, which also
--      makes the body spin
--   3. bodies move and turn by their speed and spin
-- A body that lies still for a moment falls asleep (costs nothing) until
-- something hits it or a tool touches it.
local ITERATIONS = 8
local SLOP, BETA, MAX_BIAS = 0.004, 0.25, 3
local MU, MU_ENGINE, MU_DRIVEN = 0.6, 0.25, 0.03
local SLEEP_AFTER = 0.6

local contacts, contactCount = {}, 0

local function velAt(g, rx, ry, rz)
  if not g or not g.dyn then return 0, 0, 0 end
  return g.vx + g.wy * rz - g.wz * ry, g.vy + g.wz * rx - g.wx * rz, g.vz + g.wx * ry - g.wy * rx
end

local function kick(g, rx, ry, rz, px, py, pz)
  if not g or not g.dyn then return end
  local im = g.invMass
  g.vx, g.vy, g.vz = g.vx + px * im, g.vy + py * im, g.vz + pz * im
  local tx, ty, tz = ry * pz - rz * py, rz * px - rx * pz, rx * py - ry * px
  local I = g.invI
  g.wx = g.wx + I[1] * tx + I[2] * ty + I[3] * tz
  g.wy = g.wy + I[4] * tx + I[5] * ty + I[6] * tz
  g.wz = g.wz + I[7] * tx + I[8] * ty + I[9] * tz
end

-- how much a kick along n at r speeds the point up (1 / effective mass)
local function softness(g, rx, ry, rz, nx, ny, nz)
  if not g or not g.dyn then return 0 end
  local cx, cy, cz = ry * nz - rz * ny, rz * nx - rx * nz, rx * ny - ry * nx
  local ix, iy, iz = apply(g.invI, cx, cy, cz)
  local kx, ky, kz = iy * rz - iz * ry, iz * rx - ix * rz, ix * ry - iy * rx
  return g.invMass + kx * nx + ky * ny + kz * nz
end

-- a contact: point p, normal n pushes a out (and b the other way), depth > 0
-- means sunk in
-- (rx, ry, rz given: friction mu along it and mu2 across it, like a wheel)
local function addContact(a, b, px, py, pz, nx, ny, nz, depth, mu, h, rx, ry, rz, mu2)
  contactCount = contactCount + 1
  local c = contacts[contactCount]
  if not c then c = {} contacts[contactCount] = c end
  c.a, c.b = a, b
  c.rax, c.ray, c.raz = px - a.px, py - a.py, pz - a.pz
  if b then c.rbx, c.rby, c.rbz = px - b.px, py - b.py, pz - b.pz
  else c.rbx, c.rby, c.rbz = 0, 0, 0 end
  c.nx, c.ny, c.nz = nx, ny, nz
  -- two directions along the surface (for friction)
  local tx, ty, tz
  if rx then
    local k = rx * nx + ry * ny + rz * nz
    tx, ty, tz = rx - nx * k, ry - ny * k, rz - nz * k
  elseif math.abs(nx) < 0.7 then tx, ty, tz = 0, nz, -ny else tx, ty, tz = -nz, 0, nx end
  local tl = math.sqrt(tx * tx + ty * ty + tz * tz)
  tx, ty, tz = tx / tl, ty / tl, tz / tl
  c.t1x, c.t1y, c.t1z = tx, ty, tz
  c.t2x, c.t2y, c.t2z = ny * tz - nz * ty, nz * tx - nx * tz, nx * ty - ny * tx
  local kn = softness(a, c.rax, c.ray, c.raz, nx, ny, nz) + softness(b, c.rbx, c.rby, c.rbz, nx, ny, nz)
  local k1 = softness(a, c.rax, c.ray, c.raz, c.t1x, c.t1y, c.t1z) + softness(b, c.rbx, c.rby, c.rbz, c.t1x, c.t1y, c.t1z)
  local k2 = softness(a, c.rax, c.ray, c.raz, c.t2x, c.t2y, c.t2z) + softness(b, c.rbx, c.rby, c.rbz, c.t2x, c.t2y, c.t2z)
  c.mn, c.m1, c.m2 = kn > 0 and 1 / kn or 0, k1 > 0 and 1 / k1 or 0, k2 > 0 and 1 / k2 or 0
  c.mu, c.mu2 = mu, mu2 or mu
  c.bi = false
  c.jn, c.j1, c.j2 = 0, 0, 0
  -- not touching yet: it may come this close in this step; sunk in: push out
  if depth < 0 then c.bias = depth / h
  else c.bias = math.min(MAX_BIAS, BETA / h * math.max(0, depth - SLOP)) end
  -- a hard hit bounces a little
  local ax, ay, az = velAt(a, c.rax, c.ray, c.raz)
  local bx, by, bz = velAt(b, c.rbx, c.rby, c.rbz)
  local vn = (ax - bx) * nx + (ay - by) * ny + (az - bz) * nz
  if vn < -2 then c.bias = math.max(c.bias, -0.15 * vn) end
end

local function solveContacts()
  for _ = 1, ITERATIONS do
    for i = 1, contactCount do
      local c = contacts[i]
      local a, b = c.a, c.b
      local ax, ay, az = velAt(a, c.rax, c.ray, c.raz)
      local bx, by, bz = velAt(b, c.rbx, c.rby, c.rbz)
      local dx, dy, dz = ax - bx, ay - by, az - bz
      -- no sinking in
      local vn = dx * c.nx + dy * c.ny + dz * c.nz
      local old = c.jn
      if c.bi then c.jn = old + c.mn * (c.bias - vn) else c.jn = math.max(0, old + c.mn * (c.bias - vn)) end
      local j = c.jn - old
      if j ~= 0 then
        kick(a, c.rax, c.ray, c.raz, c.nx * j, c.ny * j, c.nz * j)
        kick(b, c.rbx, c.rby, c.rbz, -c.nx * j, -c.ny * j, -c.nz * j)
        ax, ay, az = velAt(a, c.rax, c.ray, c.raz)
        bx, by, bz = velAt(b, c.rbx, c.rby, c.rbz)
        dx, dy, dz = ax - bx, ay - by, az - bz
      end
      -- friction (no more than mu times the push)
      local limit = c.mu * c.jn
      if c.jn > 0 then
        local v1 = dx * c.t1x + dy * c.t1y + dz * c.t1z
        old = c.j1
        c.j1 = math.max(-limit, math.min(limit, old - c.m1 * v1))
        j = c.j1 - old
        kick(a, c.rax, c.ray, c.raz, c.t1x * j, c.t1y * j, c.t1z * j)
        kick(b, c.rbx, c.rby, c.rbz, -c.t1x * j, -c.t1y * j, -c.t1z * j)
        ax, ay, az = velAt(a, c.rax, c.ray, c.raz)
        bx, by, bz = velAt(b, c.rbx, c.rby, c.rbz)
        dx, dy, dz = ax - bx, ay - by, az - bz
        local v2 = dx * c.t2x + dy * c.t2y + dz * c.t2z
        limit = c.mu2 * c.jn
        old = c.j2
        c.j2 = math.max(-limit, math.min(limit, old - c.m2 * v2))
        j = c.j2 - old
        kick(a, c.rax, c.ray, c.raz, c.t2x * j, c.t2y * j, c.t2z * j)
        kick(b, c.rbx, c.rby, c.rbz, -c.t2x * j, -c.t2y * j, -c.t2z * j)
      end
    end
  end
end

local function isDriven(g)
  return M.seat and M.seat.entity.group == g and M.seat.entity.item.seat == "driver"
end

local function hasRunningEngine(g)
  for _, e in ipairs(g.members) do
    if powered(e) and e.kind ~= "conveyor" and (e.on or e.firing or (e.level or 0) > 0.02) then return true end
  end
  return false
end

-- 1. pushes
local function applyForces(g, h)
  if not g.dyn then return end
  local carried = holdOf(g)
  local driven = isDriven(g)
  if carried then
    -- the physgun: the grabbed point follows your aim, the turn stays
    local o, d
    if carried.ray then o, d = carried.ray[1], carried.ray[2] else o, d = env.ray() end
    local tx, ty, tz = o[1] + d[1] * carried.dist, o[2] + d[2] * carried.dist, o[3] + d[3] * carried.dist
    local e = carried.entity
    local x, y, z = apply(e.rot, carried.lx, carried.ly, carried.lz)
    local px, py, pz = e.x + x, e.y + y, e.z + z
    g.vx, g.vy, g.vz = (tx - px) * 12, (ty - py) * 12, (tz - pz) * 12
    if carried.w then
      -- holding E: the mouse turns it (round the grabbed point)
      g.wx, g.wy, g.wz = carried.w[1], carried.w[2], carried.w[3]
    else
      local keep = math.max(0, 1 - 10 * h)
      g.wx, g.wy, g.wz = g.wx * keep, g.wy * keep, g.wz * keep
    end
    return
  end
  g.vy = g.vy - GRAVITY * h
  -- engines push the way they face (flat along the ground), from where
  -- they are: an engine off to one side turns the build
  local fx, fz, ty = 0, 0, 0
  for _, e in ipairs(g.members) do
    if e.kind == "engine" and e.on and not e.turnsPropeller then
      local ex, ez = e.rot[3] * ENGINE_FORCE, e.rot[9] * ENGINE_FORCE
      fx, fz = fx + ex, fz + ez
      ty = ty + (e.z - g.pz) * ex - (e.x - g.px) * ez
    end
  end
  -- propellers push along their axis from where they are (they can tip
  -- and spin the build)
  for _, e in ipairs(g.members) do
    if e.kind == "propeller" and e.on then
      local thrust = e.thrust
      if driven and M.seat.aircraft then
        -- flying: a propeller at the nose or the tail pulls / pushes forward
        local m = M.seat.entity.rot
        local along = e.rot[1] * m[3] + e.rot[4] * m[6] + e.rot[7] * m[9]
        if math.abs(along) > 0.7 then thrust = along > 0 and 1 or -1 end
      end
      local f = PROPELLER_FORCE * e.size * e.size * thrust * math.min(1, e.spinRate / 25)
      -- a propeller pushes less the faster it already goes its way
      local dx, dy, dz = e.rot[1] * thrust, e.rot[4] * thrust, e.rot[7] * thrust
      local vx, vy, vz = velAt(g, e.x - g.px, e.y - g.py, e.z - g.pz)
      f = f * math.max(0, math.min(1, 1 - (vx * dx + vy * dy + vz * dz) / PROPELLER_TOP))
      local px, py, pz = e.rot[1] * f, e.rot[4] * f, e.rot[7] * f
      if driven and M.seat.aircraft then
        -- (flying it: straight through its middle, so it doesn't tip it)
        kick(g, 0, 0, 0, px * h, py * h, pz * h)
      else
        kick(g, e.x - g.px, e.y - g.py, e.z - g.pz, px * h, py * h, pz * h)
      end
    end
  end
  -- water: props float (the tank sinks), and the water slows them down
  if env.waterAt then
    for _, e in ipairs(g.members) do
      local wy = env.waterAt(e.x, e.z)
      if wy then
        local _, ry = reach(e)
        local f = math.max(0, math.min(1, (wy - (e.y - ry)) / (2 * ry)))
        if f > 0 then
          local lift = e.mass * GRAVITY * f * 2.2
          if e.item.vehicle == "tank" then lift = lift * 0.25 end
          kick(g, e.x - g.px, e.y - g.py, e.z - g.pz, 0, lift * h, 0)
          local keep = math.max(0, 1 - 1.6 * f * h)
          g.vx, g.vy, g.vz = g.vx * keep, g.vy * keep, g.vz * keep
          g.wx, g.wy, g.wz = g.wx * keep, g.wy * keep, g.wz * keep
          g.wet = true
        end
      end
    end
  end
  -- balloons pull up (and the air slows them down)
  if g.float then
    for _, e in ipairs(g.members) do
      if e.kind == "balloon" then
        local rx, ry, rz = e.x - g.px, e.y - g.py, e.z - g.pz
        local k = e.size * e.size
        kick(g, rx, ry, rz, 0, BALLOON_LIFT * k * e.size * h, 0)
        local vx, vy, vz = velAt(g, rx, ry, rz)
        local c = math.min(2.2 * k, 0.4 / (h * g.invMass))
        kick(g, rx, ry, rz, -vx * c * h, -vy * c * h, -vz * c * h)
      end
    end
  end
  -- jet thrusters push away from their flame, as hard as they are spooled up
  for _, e in ipairs(g.members) do
    if e.kind == "thruster" and (e.level or 0) > 0.01 then
      local dx, dy, dz = -e.rot[1], -e.rot[4], -e.rot[7]
      if driven and M.seat.aircraft then
        -- flying: one at the tail (or the nose) pushes the plane forward
        local m = M.seat.entity.rot
        local along = dx * m[3] + dy * m[6] + dz * m[9]
        if math.abs(along) > 0.7 then dx, dy, dz = m[3], m[6], m[9] end
      end
      local f = THRUSTER_FORCE * e.size * e.size * e.level
      local vx, vy, vz = velAt(g, e.x - g.px, e.y - g.py, e.z - g.pz)
      f = f * math.max(0, math.min(1, 1 - (vx * dx + vy * dy + vz * dz) / THRUSTER_TOP))
      if driven and M.seat.aircraft then
        kick(g, 0, 0, 0, dx * f * h, dy * f * h, dz * f * h)
      else
        kick(g, e.x - g.px, e.y - g.py, e.z - g.pz, dx * f * h, dy * f * h, dz * f * h)
      end
    end
  end
  if fx ~= 0 or fz ~= 0 then
    g.vx, g.vz = g.vx + fx * g.invMass * h, g.vz + fz * g.invMass * h
    local I = g.invI
    g.wx, g.wy, g.wz = g.wx + I[2] * ty * h, g.wy + I[5] * ty * h, g.wz + I[8] * ty * h
    -- air and wheels slow it down
    local keep = math.max(0, 1 - DRAG * h)
    g.vx, g.vz = g.vx * keep, g.vz * keep
  end
  -- someone in a driver seat of this body: W / S push, A / D steer
  -- air: flat props (wings, fins, planks...) push against it, at their
  -- middle - a flat plate tilted into the wind lifts, a tail keeps the
  -- nose pointing forward, a falling slab floats down
  local wingArea = 0
  for _, e in ipairs(g.members) do
    if not e.radius and e.kind ~= "propeller" and e.kind ~= "thruster" then
      local hs = { e.hx, e.hy, e.hz }
      local k = 1
      for a = 2, 3 do if hs[a] < hs[k] then k = a end end
      local a1, a2 = k % 3 + 1, (k + 1) % 3 + 1
      if hs[k] < 0.35 * math.min(hs[a1], hs[a2]) then
        local area = 4 * hs[a1] * hs[a2]
        local m = e.rot
        local nx, ny, nz = m[k], m[3 + k], m[6 + k]
        if math.abs(ny) > 0.5 then wingArea = wingArea + area end
        local rx, ry, rz = e.x - g.px, e.y - g.py, e.z - g.pz
        local vx, vy, vz = velAt(g, rx, ry, rz)
        local speed = math.sqrt(vx * vx + vy * vy + vz * vz)
        if speed > 0.5 then
          local vn = vx * nx + vy * ny + vz * nz
          -- (never more than stops it moving through its flat side)
          local f = -math.min(AIR * area * speed, 0.5 / (h * g.invMass)) * vn
          -- (the build you fly: through its middle, so only you pitch it)
          if driven and M.seat.aircraft then rx, ry, rz = 0, 0, 0 end
          kick(g, rx, ry, rz, nx * f * h, ny * f * h, nz * f * h)
        end
      end
    end
  end
  local veh = g.vehicle
  if veh then
    M.vehicleForces(g, veh, h, driven)
  elseif driven and M.seat.aircraft then
    -- flying: W / S pitch, A / D roll; let go and it holds still
    local m = M.seat.entity.rot
    local k = math.min(1, 12 * h)
    if not g.grounded then
      -- the spin it should have: pitch round its right side, roll round
      -- its nose, and banked it turns that way (round the world's up)
      local p, r, t = -drive.pitch * 1.2, -drive.roll * 1.6, -m[4] * 1.1
      local tx = m[1] * p + m[3] * r
      local ty = m[4] * p + m[6] * r + t
      local tz = m[7] * p + m[9] * r
      g.wx, g.wy, g.wz = g.wx + (tx - g.wx) * k, g.wy + (ty - g.wy) * k, g.wz + (tz - g.wz) * k
    elseif drive.pitch ~= 0 then
      -- on the ground: lift the nose / tail
      local c = g.wx * m[1] + g.wy * m[4] + g.wz * m[7]
      local d = (-drive.pitch * 1.2 - c) * k
      g.wx, g.wy, g.wz = g.wx + m[1] * d, g.wy + m[4] * d, g.wz + m[7] * d
    end
    -- wings lift going forward (up to about its weight), air slows it
    local forward = g.vx * m[3] + g.vy * m[6] + g.vz * m[9]
    if forward > 0 and wingArea > 0 then
      local lift = math.min(CAMBER * wingArea * forward * forward, 1.05 * g.mass * GRAVITY)
      local up = m[5] >= 0 and 1 or -1
      kick(g, 0, 0, 0, m[2] * lift * up * h, m[5] * lift * up * h, m[8] * lift * up * h)
    end
    local speed = math.sqrt(g.vx * g.vx + g.vy * g.vy + g.vz * g.vz)
    local keep = math.max(0, 1 - 0.006 * speed * h)
    g.vx, g.vy, g.vz = g.vx * keep, g.vy * keep, g.vz * keep
  elseif driven then
    local engines, wheels = 0, 0
    for _, e in ipairs(g.members) do
      if e.kind == "engine" then engines = engines + 1 end
      if e.radius then wheels = wheels + 1 end
    end
    g.rolling = engines > 0
    local seat = M.seat.entity
    local sx, sz = seat.rot[3], seat.rot[9]
    local sl = math.sqrt(sx * sx + sz * sz)
    if sl > 0.2 and g.grounded then
      sx, sz = sx / sl, sz / sl
      -- each engine adds 5 m/s^2 of push (up to 12), whatever the build weighs
      local push = math.min(12, 5 * engines) * drive.throttle
      g.vx, g.vz = g.vx + sx * push * h, g.vz + sz * push * h
      local speed = math.sqrt(g.vx * g.vx + g.vz * g.vz)
      local slow
      if wheels > 0 then
        -- on wheels: the front wheels steer and the tyres grip by themselves
        slow = 0.3 * speed * h
      else
        local forward = g.vx * sx + g.vz * sz
        local target = drive.steer * math.max(-6, math.min(6, forward)) * 0.35
        g.wy = g.wy + (target - g.wy) * math.min(1, 6 * h)
        -- tyres grip: little sliding sideways
        local side = g.vx * sz - g.vz * sx
        local keep = side * math.max(0, 1 - 5 * h)
        g.vx, g.vz = g.vx + (keep - side) * sz, g.vz - (keep - side) * sx
        speed = math.sqrt(g.vx * g.vx + g.vz * g.vz)
        -- rolling: a little slowing down (brakes: a lot)
        slow = (drive.brake and 4 * speed or (0.8 + 0.45 * speed)) * h
      end
      if speed <= slow then g.vx, g.vz = 0, 0
      else g.vx, g.vz = g.vx * (1 - slow / speed), g.vz * (1 - slow / speed) end
    end
  end
  -- a little air drag on spinning
  local keep = math.max(0, 1 - 0.15 * h)
  g.wx, g.wy, g.wz = g.wx * keep, g.wy * keep, g.wz * keep
end

-- world point of a sample on a prop
local function samplePoint(e, p)
  local m = e.rot
  local x, y, z = p[1], p[2], p[3]
  return e.x + m[1] * x + m[2] * y + m[3] * z, e.y + m[4] * x + m[5] * y + m[6] * z,
    e.z + m[7] * x + m[8] * y + m[9] * z
end

-- points of prop e sunk into prop o (a box): contacts
local function pointsInto(e, o, h, skipUp)
  local ga, gb = e.group, o.group
  local m = o.rot
  local ohx, ohy, ohz = o.hx, o.hy, o.hz
  for _, p in ipairs(e.samples) do
    local wx, wy, wz = samplePoint(e, p)
    local rx, ry, rz = wx - o.x, wy - o.y, wz - o.z
    local lx, ly, lz = m[1] * rx + m[4] * ry + m[7] * rz, m[2] * rx + m[5] * ry + m[8] * rz,
      m[3] * rx + m[6] * ry + m[9] * rz
    local px, py, pz = ohx - math.abs(lx), ohy - math.abs(ly), ohz - math.abs(lz)
    if px > -0.02 and py > -0.02 and pz > -0.02 then
      -- out through the nearest side of o
      local depth, nx, ny, nz
      if px <= py and px <= pz then
        local s = lx >= 0 and 1 or -1
        depth, nx, ny, nz = px, m[1] * s, m[4] * s, m[7] * s
      elseif py <= pz then
        local s = ly >= 0 and 1 or -1
        depth, nx, ny, nz = py, m[2] * s, m[5] * s, m[8] * s
      else
        local s = lz >= 0 and 1 or -1
        depth, nx, ny, nz = pz, m[3] * s, m[6] * s, m[9] * s
      end
      -- only one side outside counts (near a corner of o: no contact)
      local outside = (px < 0 and 1 or 0) + (py < 0 and 1 or 0) + (pz < 0 and 1 or 0)
      depth = depth + e.inset -- (the points sit a little inside the box)
      if outside <= 1 and not (skipUp and ny > 0.7) then
        if ga.dyn then
          addContact(ga, gb, wx, wy, wz, nx, ny, nz, depth, MU, h)
        else
          addContact(gb, ga, wx, wy, wz, -nx, -ny, -nz, depth, MU, h)
        end
      end
    end
  end
end

-- a wheel's axle in the world (front wheels of a driven build turn with
-- the steering)
local function wheelAxle(e)
  local m = e.rot
  local ax, ay, az = m[1], m[4], m[7]
  if e.steer ~= 0 and e.steerUp then
    local u, c, sn = e.steerUp, math.cos(e.steer), math.sin(e.steer)
    local k = (u[1] * ax + u[2] * ay + u[3] * az) * (1 - c)
    ax, ay, az = ax * c + (u[2] * az - u[3] * ay) * sn + u[1] * k,
      ay * c + (u[3] * ax - u[1] * az) * sn + u[2] * k,
      az * c + (u[1] * ay - u[2] * ax) * sn + u[3] * k
  end
  return ax, ay, az
end

local WHEEL_ROLL, WHEEL_GRIP, WHEEL_BRAKE = 0.025, 0.9, 0.7

-- a wheel on the ground: it touches at the lowest point of each rim, rolls
-- easily and grips sideways. Returns false when it lies flat (then its rim
-- points touch like any prop).
local function wheelGround(g, e, h)
  local ax, ay, az = wheelAxle(e)
  local flat = math.sqrt(math.max(0, 1 - ay * ay))
  if flat < 0.35 then return false end
  -- straight down, across the axle
  local dx, dy, dz = ay * ax / flat, (ay * ay - 1) / flat, ay * az / flat
  local r = e.radius
  -- rolling direction (axle x up)
  local tx, tz = -az, ax
  local roll = (isDriven(g) and drive.brake) and WHEEL_BRAKE or WHEEL_ROLL
  for side = -1, 1, 2 do
    local w = side * e.hx * 0.9
    local px, py, pz = e.x + ax * w + dx * r, e.y + ay * w + dy * r, e.z + az * w + dz * r
    local depth = (env.groundAt(px, pz) or 0) - py
    if depth > -0.03 then
      addContact(g, nil, px, py, pz, 0, 1, 0, depth, roll, h, tx, 0, tz, WHEEL_GRIP)
      g.grounded, e.touch = true, true
    end
  end
  return true
end

local function moving(g)
  return g.dyn and (g.vx * g.vx + g.vy * g.vy + g.vz * g.vz + g.wx * g.wx + g.wy * g.wy + g.wz * g.wz > 0.05)
end

-- ---------- the world's blocks and the physics cubes ----------
local IDENT = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }

-- a world block as a box that never moves
local blockCache = setmetatable({}, { __mode = "k" })
local function blockEntity(c)
  local hh = c[4] * 0.5
  local b = blockCache[c]
  if not b or b.hx ~= hh then
    b = { hx = hh, hy = hh, hz = hh, rot = IDENT, sampleStep = 0.5, size = 1 }
    b.samples = samplePoints(b)
    b.group = { dyn = false, frozen = true, px = 0, py = 0, pz = 0, vx = 0, vy = 0, vz = 0, wx = 0, wy = 0, wz = 0,
      invMass = 0, invI = { 0, 0, 0, 0, 0, 0, 0, 0, 0 }, members = {}, still = 0 }
    blockCache[c] = b
  end
  b.x, b.y, b.z = c[1], c[2], c[3]
  b.group.px, b.group.py, b.group.pz = c[1], c[2], c[3]
  return b
end

-- a physics cube as a body in this step (its speed goes back afterwards)
local physUsed, physCount = {}, 0
local physByIndex = {}
local cubeSamples = {}
local function physEntity(b, j)
  local e = physByIndex[j]
  if e then return e end
  local h = b.h
  local samples = cubeSamples[h]
  if not samples then
    samples = samplePoints({ hx = h, hy = h, hz = h, sampleStep = 10 })
    cubeSamples[h] = samples
  end
  local mass = 8 * h * h * h * PHYS_DENSITY
  local ii = 6 / (mass * 4 * h * h)
  e = { x = b.x, y = b.y, z = b.z, hx = h, hy = h, hz = h, rot = physRot(b.m), samples = samples,
    inset = math.min(0.012, h * 0.1), index = j,
    group = { dyn = b.asleep == 0, physCube = true, px = b.x, py = b.y, pz = b.z, vx = b.vx, vy = b.vy, vz = b.vz,
      wx = b.wx, wy = b.wy, wz = b.wz, invMass = 1 / mass, invI = { ii, 0, 0, 0, ii, 0, 0, 0, ii }, still = 0 } }
  physByIndex[j] = e
  physCount = physCount + 1
  physUsed[physCount] = e
  return e
end

local function worldContacts(h)
  for k = 1, physCount do physByIndex[physUsed[k].index] = nil physUsed[k] = nil end
  physCount = 0
  local blocks = env.blocks and env.blocks()
  local P = env.phys
  local usePhys = P and P.count > 0 and P.query
  for _, e in ipairs(M.entities) do
    local g = e.group
    -- the world's blocks (walls, boxes, the roof): every side
    if g.dyn and blocks then
      for _, c in ipairs(blocks) do
        local hh = c[4] * 0.5
        if math.abs(e.x - c[1]) < e.bx + hh and math.abs(e.y - c[2]) < e.by + hh and
          math.abs(e.z - c[3]) < e.bz + hh then
          local o = blockEntity(c)
          local before = contactCount
          -- (a wheel already rolls on block tops)
          pointsInto(e, o, h, e.radius ~= nil)
          pointsInto(o, e, h)
          if contactCount > before then g.grounded = true end
        end
      end
    end
    -- physics cubes: they push props and props push them
    if usePhys then
      P.query(e.x - e.bx - 0.6, e.y - e.by - 0.6, e.z - e.bz - 0.6, e.x + e.bx + 0.6, e.y + e.by + 0.6,
        e.z + e.bz + 0.6, function(b, j)
          local awake = b.asleep == 0
          if not g.dyn and not awake then return false end
          local reachC = b.h * 1.75
          if math.abs(e.x - b.x) > e.bx + reachC or math.abs(e.y - b.y) > e.by + reachC or
            math.abs(e.z - b.z) > e.bz + reachC then return false end
          local o = physEntity(b, j)
          if g.asleep and awake and b.vx * b.vx + b.vy * b.vy + b.vz * b.vz > 0.05 then
            wake(g) g.dyn = not g.frozen
          end
          if not awake and moving(g) then P.wake(b) o.group.dyn = true end
          if not (g.dyn or o.group.dyn) then return false end
          local before = contactCount
          pointsInto(e, o, h)
          pointsInto(o, e, h)
          if contactCount > before and not o.group.dyn then g.grounded = true end
          return false
        end)
    end
  end
end

-- the physics cubes take their new speeds back
local function physWriteBack()
  local P = env.phys
  if physCount == 0 or not P then return end
  for k = 1, physCount do
    local e = physUsed[k]
    local g = e.group
    if g.dyn and e.index < P.count then
      local b = P.bodies[e.index]
      if b.asleep ~= 0 then P.wake(b) end
      b.vx, b.vy, b.vz, b.wx, b.wy, b.wz = g.vx, g.vy, g.vz, g.wx, g.wy, g.wz
    end
  end
end

-- 2. contacts with the ground and between props
local function findContacts(h)
  contactCount = 0
  for _, g in ipairs(groups) do
    g.grounded = false
    if g.dyn then
      local mu = MU
      if isDriven(g) and (g.rolling or M.seat.aircraft) then mu = MU_DRIVEN
      elseif hasRunningEngine(g) then mu = MU_ENGINE end
      for _, e in ipairs(g.members) do
        if not (e.radius and wheelGround(g, e, h)) then
          for _, p in ipairs(e.samples) do
            local wx, wy, wz = samplePoint(e, p)
            local depth = ((env.hillAt or env.groundAt)(wx, wz) or 0) - wy + e.inset
            if depth > -0.03 then
              -- (on ice everything slides)
              addContact(g, nil, wx, wy, wz, 0, 1, 0, depth, (env.iceAt and env.iceAt(wx, wz)) and mu * 0.06 or mu, h)
              g.grounded = true
            end
          end
        end
      end
    end
  end
  -- props against props (of other bodies)
  local list = M.entities
  for _, e in ipairs(list) do
    local x, y, z = reach(e)
    e.bx, e.by, e.bz = x + 0.03, y + 0.03, z + 0.03
  end
  for i = 1, #list do
    local a = list[i]
    for j = i + 1, #list do
      local b = list[j]
      local ga, gb = a.group, b.group
      if ga ~= gb and (ga.dyn or gb.dyn) and math.abs(a.x - b.x) < a.bx + b.bx and
        not (#M.joints > 0 and M.jointed(ga, gb)) and
        math.abs(a.y - b.y) < a.by + b.by and math.abs(a.z - b.z) < a.bz + b.bz then
        -- something moving bumps a sleeping body: it wakes up
        if ga.asleep and moving(gb) then wake(ga) ga.dyn = not ga.frozen end
        if gb.asleep and moving(ga) then wake(gb) gb.dyn = not gb.frozen end
        if ga.dyn or gb.dyn then
          local before = contactCount
          pointsInto(a, b, h)
          pointsInto(b, a, h)
          if contactCount > before then
            -- lying on something counts as on the ground (for driving)
            ga.grounded, gb.grounded = ga.grounded or gb.dyn == false, gb.grounded or ga.dyn == false
          end
        end
      end
    end
  end
  worldContacts(h)
end

-- 3. move and turn
local function integrate(g, h)
  if not g.dyn then return end
  g.px, g.py, g.pz = g.px + g.vx * h, g.py + g.vy * h, g.pz + g.vz * h
  local wx, wy, wz = g.wx * h * 0.5, g.wy * h * 0.5, g.wz * h * 0.5
  local qw, qx, qy, qz = g.qw, g.qx, g.qy, g.qz
  qw, qx, qy, qz = qw - wx * qx - wy * qy - wz * qz, qx + wx * qw + wy * qz - wz * qy,
    qy + wy * qw + wz * qx - wx * qz, qz + wz * qw + wx * qy - wy * qx
  local l = math.sqrt(qw * qw + qx * qx + qy * qy + qz * qz)
  g.qw, g.qx, g.qy, g.qz = qw / l, qx / l, qy / l, qz / l
  quatMatrixInto(g.R, g.qw, g.qx, g.qy, g.qz)
  updateMembers(g)
  -- lying still for a moment: asleep
  local carried = holdOf(g)
  if not carried and not isDriven(g) and not hasRunningEngine(g) and g.grounded and
    g.vx * g.vx + g.vy * g.vy + g.vz * g.vz < 0.012 and g.wx * g.wx + g.wy * g.wy + g.wz * g.wz < 0.02 then
    g.still = g.still + h
    if g.still > SLEEP_AFTER then
      g.asleep = true
      g.vx, g.vy, g.vz, g.wx, g.wy, g.wz = 0, 0, 0, 0, 0, 0
    end
  else
    g.still = 0
  end
end

-- ---------- strings (ropes) ----------
-- a rope end in the world: on a prop (its own space) or a fixed point
local function ropeEnd(e, l)
  if not e then return l[1], l[2], l[3] end
  local x, y, z = apply(e.rot, l[1], l[2], l[3])
  return e.x + x, e.y + y, e.z + z
end

local function ropeLength(r)
  local ax, ay, az = ropeEnd(r.a, r.la)
  local bx, by, bz = ropeEnd(r.b, r.lb)
  local dx, dy, dz = bx - ax, by - ay, bz - az
  return math.sqrt(dx * dx + dy * dy + dz * dz), ax, ay, az, bx, by, bz
end

-- a rope never gets longer than it is: like a contact that pulls the two
-- ends together once it is tight (slack: it lets them come that far)
local function ropeContact(r, h)
  local a, b = r.a, r.b
  local la, lb = r.la, r.lb
  if not a then a, b, la, lb = b, a, lb, la end -- the prop end first
  local ga, gb = a.group, b and b.group
  if ga == gb or not (ga.dyn or (gb and gb.dyn)) then return end
  local d, ax, ay, az, bx, by, bz = ropeLength({ a = a, la = la, b = b, lb = lb })
  if d < 1e-4 or d < r.length - 0.5 then return end
  local nx, ny, nz = (bx - ax) / d, (by - ay) / d, (bz - az) / d
  contactCount = contactCount + 1
  local c = contacts[contactCount]
  if not c then c = {} contacts[contactCount] = c end
  c.a, c.b = ga, gb
  c.rax, c.ray, c.raz = ax - ga.px, ay - ga.py, az - ga.pz
  if gb then c.rbx, c.rby, c.rbz = bx - gb.px, by - gb.py, bz - gb.pz else c.rbx, c.rby, c.rbz = 0, 0, 0 end
  c.nx, c.ny, c.nz = nx, ny, nz
  c.t1x, c.t1y, c.t1z, c.t2x, c.t2y, c.t2z = 0, 0, 0, 0, 0, 0
  local kn = softness(ga, c.rax, c.ray, c.raz, nx, ny, nz) + softness(gb, c.rbx, c.rby, c.rbz, nx, ny, nz)
  c.mn, c.m1, c.m2 = kn > 0 and 1 / kn or 0, 0, 0
  c.mu, c.mu2 = 0, 0
  c.jn, c.j1, c.j2 = 0, 0, 0
  c.bi = false
  local stretch = d - r.length
  if stretch < 0 then c.bias = stretch / h
  else c.bias = math.min(MAX_BIAS, BETA / h * math.max(0, stretch - SLOP)) end
end

-- a hinge / motor: two points on its axis stay together (both ways)
local function jointRows(jn, h)
  local A, pin = jn.a, jn.pin
  local ga, gb = A.group, pin.group
  if ga == gb or not (ga.dyn or gb.dyn) then return end
  for i = 1, 2 do
    local l, q = jn.la[i], jn.lp[i]
    local x, y, z = apply(A.rot, l[1], l[2], l[3])
    local ax, ay, az = A.x + x, A.y + y, A.z + z
    x, y, z = apply(pin.rot, q[1], q[2], q[3])
    local bx, by, bz = pin.x + x, pin.y + y, pin.z + z
    for axis = 1, 3 do
      local nx, ny, nz = axis == 1 and 1 or 0, axis == 2 and 1 or 0, axis == 3 and 1 or 0
      contactCount = contactCount + 1
      local c = contacts[contactCount]
      if not c then c = {} contacts[contactCount] = c end
      c.a, c.b = ga, gb
      c.rax, c.ray, c.raz = ax - ga.px, ay - ga.py, az - ga.pz
      c.rbx, c.rby, c.rbz = bx - gb.px, by - gb.py, bz - gb.pz
      c.nx, c.ny, c.nz = nx, ny, nz
      c.t1x, c.t1y, c.t1z, c.t2x, c.t2y, c.t2z = 0, 0, 0, 0, 0, 0
      local kn = softness(ga, c.rax, c.ray, c.raz, nx, ny, nz) + softness(gb, c.rbx, c.rby, c.rbz, nx, ny, nz)
      c.mn, c.m1, c.m2 = kn > 0 and 1 / kn or 0, 0, 0
      c.mu, c.mu2 = 0, 0
      c.jn, c.j1, c.j2 = 0, 0, 0
      c.bi = true
      local err = (bx - ax) * nx + (by - ay) * ny + (bz - az) * nz
      c.bias = math.max(-2 * MAX_BIAS, math.min(2 * MAX_BIAS, 0.4 / h * err))
    end
  end
end

-- a motor turns its prop round the axis (stopped: it holds it, a bit)
local MOTOR_SPEED, MOTOR_TORQUE = 7, 90
local function motorDrive(jn, h)
  local A, pin = jn.a, jn.pin
  if pin.kind ~= "motor" then return end
  local ga, gb = A.group, pin.group
  if ga == gb then return end
  local ax, ay, az = pin.rot[1], pin.rot[4], pin.rot[7]
  local function turnOf(g)
    if not g.dyn then return 0 end
    local ix, iy, iz = apply(g.invI, ax, ay, az)
    return ix * ax + iy * ay + iz * az
  end
  local wa = ga.dyn and (ga.wx * ax + ga.wy * ay + ga.wz * az) or 0
  local wb = gb.dyn and (gb.wx * ax + gb.wy * ay + gb.wz * az) or 0
  local rel = wa - wb
  pin.spinRate = rel
  local kk = turnOf(ga) + turnOf(gb)
  if kk <= 0 then return end
  local k = pin.size * pin.size * pin.size
  local maxJ = MOTOR_TORQUE * k * h * (pin.drive ~= 0 and 1 or 0.25)
  local j = math.max(-maxJ, math.min(maxJ, (MOTOR_SPEED * pin.drive - rel) / kk))
  if ga.dyn then
    local ix, iy, iz = apply(ga.invI, ax, ay, az)
    ga.wx, ga.wy, ga.wz = ga.wx + ix * j, ga.wy + iy * j, ga.wz + iz * j
  end
  if gb.dyn then
    local ix, iy, iz = apply(gb.invI, ax, ay, az)
    gb.wx, gb.wy, gb.wz = gb.wx - ix * j, gb.wy - iy * j, gb.wz - iz * j
  end
end

-- are these two bodies joined by a hinge / motor (then they don't bump)?
function M.jointed(ga, gb)
  for _, jn in ipairs(M.joints) do
    local a, b = jn.a.group, jn.pin.group
    if (a == ga and b == gb) or (a == gb and b == ga) then return true end
  end
  return false
end

local function physicsStep(h)
  -- hinged bodies wake each other (a running motor wakes both)
  for _, jn in ipairs(M.joints) do
    local ga, gb = jn.a.group, jn.pin.group
    if ga ~= gb then
      local run = jn.pin.kind == "motor" and jn.pin.drive ~= 0
      if (run or (not gb.frozen and not gb.asleep)) and not ga.frozen then wake(ga) end
      if (run or (not ga.frozen and not ga.asleep)) and not gb.frozen then wake(gb) end
    end
  end
  -- a tight rope wakes what hangs on it
  for _, r in ipairs(ropes) do
    if ropeLength(r) > r.length + 0.01 then
      if r.a then wake(r.a.group) end
      if r.b then wake(r.b.group) end
    end
  end
  for _, g in ipairs(groups) do
    if holdOf(g) or isDriven(g) or hasRunningEngine(g) or g.float then wake(g) end
    g.dyn = not g.frozen and not g.asleep
    if g.frozen then g.vx, g.vy, g.vz, g.wx, g.wy, g.wz = 0, 0, 0, 0, 0, 0 end
  end
  for _, g in ipairs(groups) do applyForces(g, h) end
  for _, jn in ipairs(M.joints) do motorDrive(jn, h) end
  findContacts(h)
  for _, r in ipairs(ropes) do ropeContact(r, h) end
  for _, jn in ipairs(M.joints) do jointRows(jn, h) end
  solveContacts()
  physWriteBack()
  for _, g in ipairs(groups) do integrate(g, h) end
end

-- For the engine sound: is any engine running (switched on, or in a build
-- you drive)? Distance to the nearest one from (x, y, z), how fast its build
-- moves and how hard you press the gas.
function M.engineSound(x, y, z)
  local best, speed, throttle, plane
  for _, e in ipairs(M.entities) do
    if e.kind == "engine" then
      local g = e.group
      local driven = isDriven(g)
      if e.on or driven then
        local dx, dy, dz = e.x - x, e.y - y, e.z - z
        local d = math.sqrt(dx * dx + dy * dy + dz * dz)
        if not best or d < best then
          best = d
          speed = math.sqrt(g.vx * g.vx + g.vz * g.vz)
          throttle = driven and (M.seat.aircraft and drive.power or math.abs(drive.throttle)) or (e.on and 1 or 0)
          plane = false -- (an engine that turns a propeller sounds like a plane)
          for _, s in ipairs(shafts) do if s.engine == e then plane = true end end
        end
      end
    end
  end
  return best ~= nil, best or 0, speed or 0, throttle or 0, plane
end

-- the jet thrusters' sound: how far the nearest burning one is, how hard it burns
function M.loopSounds(x, y, z)
  local best, level
  for _, e in ipairs(M.entities) do
    if e.kind == "thruster" and (e.level or 0) > 0.02 then
      local d = math.sqrt((e.x - x) ^ 2 + (e.y - y) ^ 2 + (e.z - z) ^ 2)
      if not best or d < best then best, level = d, e.level end
    end
  end
  return best, level or 0
end

-- put a prop (and what is welded to it) at a place, facing yaw, standing
-- upright and still (or turned by turn, a 3x3 matrix)
function M.place(e, x, y, z, yaw, turn)
  local g = e.group
  turn = turn or yawMatrix(yaw or e.yaw)
  local D = mulTInto({}, turn, e.rot)
  local ox, oy, oz = e.x, e.y, e.z
  for _, m in ipairs(g.members) do
    local dx, dy, dz = apply(D, m.x - ox, m.y - oy, m.z - oz)
    m.x, m.y, m.z = x + dx, y + dy, z + dz
    m.rot = mulInto({}, D, m.rot)
  end
  rebuildBody(g)
  g.vx, g.vy, g.vz, g.wx, g.wy, g.wz = 0, 0, 0, 0, 0, 0
  wake(g)
end

-- wire a button to an engine
function M.ropeCount() return #ropes end

-- an engine turns a propeller
function M.connectPropeller(engine, propeller)
  for _, s in ipairs(shafts) do if s.engine == engine and s.propeller == propeller then return end end
  shafts[#shafts + 1] = { engine = engine, propeller = propeller }
end

function M.connect(button, engine)
  for _, w in ipairs(wires) do if w.button == button and w.engine == engine then return end end
  wires[#wires + 1] = { button = button, engine = engine }
end
M.weld = weld

-- ---------- tools ----------
local function toolById(id)
  for _, t in ipairs(TOOLS) do if t.id == id then return t end end
end
local function modeById(id)
  for _, t in ipairs(MODES) do if t.id == id then return t end end
end

-- the side of a prop's box that a world point is on: its outward normal
local function surfaceNormal(e, px, py, pz)
  local q = { applyT(e.rot, px - e.x, py - e.y, pz - e.z) }
  local h = { e.hx, e.hy, e.hz }
  local best, k = -1, 1
  for axis = 1, 3 do
    local v = math.abs(q[axis]) / h[axis]
    if v > best then best, k = v, axis end
  end
  local s = q[k] >= 0 and 1 or -1
  local m = e.rot
  return m[k] * s, m[3 + k] * s, m[6 + k] * s
end

-- a turn whose own x axis points along n
local function frameFromAxis(nx, ny, nz)
  local ux, uy, uz = -nx * ny, 1 - ny * ny, -nz * ny -- the world's up, across n
  local l = math.sqrt(ux * ux + uy * uy + uz * uz)
  if l < 0.3 then
    -- n points (nearly) up or down: use where you look instead
    local fx, fz = math.sin(env.camera.yaw), math.cos(env.camera.yaw)
    local k = fx * nx + fz * nz
    ux, uy, uz = fx - nx * k, -ny * k, fz - nz * k
    l = math.sqrt(ux * ux + uy * uy + uz * uz)
  end
  ux, uy, uz = ux / l, uy / l, uz / l
  local zx, zy, zz = ny * uz - nz * uy, nz * ux - nx * uz, nx * uy - ny * ux
  return { nx, ux, zx, ny, uy, zy, nz, uz, zz }
end

-- where the aim meets the ground (nil: looking up)
local function groundPoint(o, d, maxDist)
  if d[2] > -0.02 then return nil end
  local t = (o[2] - (env.groundAt(o[1], o[3]) or 0)) / -d[2]
  for _ = 1, 3 do
    local g = env.groundAt(o[1] + d[1] * t, o[3] + d[3] * t) or 0
    t = (o[2] - g) / -d[2]
  end
  if t > maxDist then return nil end
  return o[1] + d[1] * t, o[2] + d[2] * t, o[3] + d[3] * t
end

local function zapAt(x, y, z) zap, zapTime = { x, y, z }, 0.18 end

-- put a wheel / propeller on a prop's side (welded to it), or loose on the
-- ground when host is nil
local placer = {} -- placing parts: see placement() further down
local function attach(item, host, px, py, pz, nx, ny, nz)
  local e = placer.attached(item, px, py, pz, nx, ny, nz)
  M.entities[#M.entities + 1] = e
  newGroup(e)
  spawnOrder[#spawnOrder + 1] = e
  if host then weld(host, e) end
  if env.sound then env.sound() end
  return e
end

-- a hinge / motor: prop A turns round axis n through point p, on base (a
-- prop, or the world when nil)
function M.makeJoint(A, base, p, n, motor, dir)
  local pin = attach(motor and MOTOR_ITEM or HINGE_ITEM, nil, p[1], p[2], p[3], n[1], n[2], n[3])
  pin.dir = dir or 1
  if base then weld(base, pin) else pin.group.frozen = true end
  local jn = { a = A, pin = pin, la = {}, lp = {} }
  for i, s in ipairs({ -0.25, 0.25 }) do
    local wx, wy, wz = p[1] + n[1] * s, p[2] + n[2] * s, p[3] + n[3] * s
    jn.la[i] = { applyT(A.rot, wx - A.x, wy - A.y, wz - A.z) }
    jn.lp[i] = { applyT(pin.rot, wx - pin.x, wy - pin.y, wz - pin.z) }
  end
  pin.joint = jn
  M.joints[#M.joints + 1] = jn
  wake(A.group)
  return pin, jn
end

local function resize(e, k)
  local new = math.max(0.25, math.min(4, e.size * k))
  k = new / e.size
  if math.abs(k - 1) < 1e-3 then say(new >= 4 and "THIS IS THE BIGGEST SIZE" or "THIS IS THE SMALLEST SIZE", 1.5) return end
  local _, oldY = reach(e)
  e.size = new
  e.hx, e.hy, e.hz = e.hx * k, e.hy * k, e.hz * k
  if e.radius then e.radius = e.radius * k end
  if e.span then e.span = e.span * k end
  if e.model then e.scale = e.scale * k end
  e.mass = math.max(0.05, e.mass * k * k * k)
  e.samples = samplePoints(e)
  local g = e.group
  if #g.members == 1 then
    -- keep its bottom where it was
    local _, newY = reach(e)
    e.y = e.y + newY - oldY
  end
  for _, r in ipairs(ropes) do
    if r.a == e then r.la = { r.la[1] * k, r.la[2] * k, r.la[3] * k } end
    if r.b == e then r.lb = { r.lb[1] * k, r.lb[2] * k, r.lb[3] * k } end
  end
  rebuildBody(g)
  wake(g)
  say(string.format("SIZE %d%%", math.floor(new * 100 + 0.5)), 1.2)
end

local ropePick -- string: { entity, point in its own space (or the world) }

-- ---------- placing parts (wheel, propeller, thruster, light, balloon) ----------
-- Worked out the same way for the see-through ghost (every frame, where the
-- part would go) and for the click that places it, so it lands exactly where
-- the ghost was. G: grid snap (the spot jumps in GRID steps: on a prop, on its
-- own sides from its middle; on the ground, on the world's lines).
placer.GRID = 0.25
M.gridSnap = false
placer.PLACING = { wheel = true, propeller = true, thruster = true, light = true, balloon = true }

function placer.snap(e, x, y, z)
  if not M.gridSnap then return x, y, z end
  if e then
    local q = { applyT(e.rot, x - e.x, y - e.y, z - e.z) }
    local h = { e.hx, e.hy, e.hz }
    local best, k = -1, 1
    for a = 1, 3 do
      local v = math.abs(q[a]) / h[a]
      if v > best then best, k = v, a end
    end
    for a = 1, 3 do
      if a ~= k then q[a] = math.max(-h[a], math.min(h[a], math.floor(q[a] / placer.GRID + 0.5) * placer.GRID)) end
    end
    local wx, wy, wz = apply(e.rot, q[1], q[2], q[3])
    return e.x + wx, e.y + wy, e.z + wz
  end
  return math.floor(x / placer.GRID + 0.5) * placer.GRID, y, math.floor(z / placer.GRID + 0.5) * placer.GRID
end

-- a part standing out of a side (n: out of the side), not placed yet
function placer.attached(item, px, py, pz, nx, ny, nz)
  local e = makeEntity(item, 0, 0, 0, 0)
  e.rot = frameFromAxis(nx, ny, nz)
  local out = e.hx + 0.005
  e.x, e.y, e.z = px + nx * out, py + ny * out, pz + nz * out
  e.yaw = math.atan2(e.rot[3], e.rot[9])
  return e
end

-- a light shining out of a side (on the ground: standing, shining the way
-- you look), not placed yet
function placer.lightAt(x, y, z, nx, ny, nz, standing)
  local l = makeEntity(LIGHT_ITEM, 0, 0, 0, 0)
  local bx, by, bz = nx, ny, nz -- (the beam: the light's own +z)
  if standing then bx, by, bz = math.sin(env.camera.yaw), 0, math.cos(env.camera.yaw) end
  local ux, uy, uz = 0, 1, 0
  if math.abs(by) > 0.9 then ux, uy, uz = math.sin(env.camera.yaw), 0, math.cos(env.camera.yaw) end
  local ax, ay, az = uy * bz - uz * by, uz * bx - ux * bz, ux * by - uy * bx -- across = up x beam
  local al = math.sqrt(ax * ax + ay * ay + az * az)
  ax, ay, az = ax / al, ay / al, az / al
  ux, uy, uz = by * az - bz * ay, bz * ax - bx * az, bx * ay - by * ax -- up = beam x across
  l.rot = { ax, ux, bx, ay, uy, by, az, uz, bz }
  if standing then
    l.x, l.y, l.z = x, y + l.hy + 0.01, z
  else
    local out = l.hz + 0.005
    l.x, l.y, l.z = x + nx * out, y + ny * out, z + nz * out
  end
  l.yaw = math.atan2(l.rot[3], l.rot[9])
  return l
end

function placer.balloonItem()
  for _, it in ipairs(ITEMS) do if it.id == "balloon" then return it end end
end

-- where the part of this toolgun mode would go: { part, host (the prop it
-- welds / ties to, or nil), x, y, z (the spot clicked) }, or nil
function placer.placement(mode)
  if not placer.PLACING[mode] then return nil end
  local e, t, o, d, world = aimed(40, true)
  local x, y, z, nx, ny, nz
  if e then
    x, y, z = o[1] + d[1] * t, o[2] + d[2] * t, o[3] + d[3] * t
    nx, ny, nz = surfaceNormal(e, x, y, z)
    x, y, z = placer.snap(e, x, y, z)
  else
    local reachTo = mode == "balloon" and 40 or 12
    if world then x, y, z, nx, ny, nz = world[2], world[3], world[4], world[5], world[6], world[7]
    else
      x, y, z = groundPoint(o, d, reachTo)
      nx, ny, nz = 0, 1, 0
    end
    if not x then return nil end
    x, y, z = placer.snap(nil, x, y, z)
  end
  local part
  if mode == "wheel" then
    if not e and ny > 0.7 then
      -- standing on the ground / a block top
      local rx, rz = math.cos(env.camera.yaw), -math.sin(env.camera.yaw)
      part = placer.attached(WHEEL_ITEM, x, y + WHEEL_ITEM.radius + 0.01, z, rx, 0, rz)
      part.x, part.z = x, z
    else
      part = placer.attached(WHEEL_ITEM, x, y, z, nx, ny, nz)
    end
  elseif mode == "propeller" then
    part = placer.attached(PROPELLER_ITEM, x, y, z, nx, ny, nz)
  elseif mode == "thruster" then
    part = placer.attached(THRUSTER_ITEM, x, y, z, nx, ny, nz)
  elseif mode == "light" then
    part = placer.lightAt(x, y, z, nx, ny, nz, not e and ny > 0.7)
  elseif mode == "balloon" then
    part = makeEntity(placer.balloonItem(), x, y + 2.4, z, 0)
  end
  return { part = part, host = e, x = x, y = y, z = z }
end

-- put a planned part in the world
function placer.place(plan)
  local e = plan.part
  M.entities[#M.entities + 1] = e
  newGroup(e)
  spawnOrder[#spawnOrder + 1] = e
  if plan.host and e.kind ~= "balloon" then weld(plan.host, e) end
  if env.sound then env.sound() end
  return e
end

-- every frame with the toolgun: the ghost of the part
function M.updateGhost()
  local plan = M.tool == "toolgun" and not M.menuOpen and not M.seat and placer.placement(M.mode)
  if plan then
    plan.part.ghost = true
    plan.part.group = { members = { plan.part } }
    M.ghost = plan.part
  else
    M.ghost = nil
  end
end

local function useToolgun(pressed, rightPressed)
  local mode = M.mode
  if not (pressed or rightPressed) then return end
  local e, t, o, d, world = aimed(40, true)
  local hx, hy, hz
  if e then hx, hy, hz = o[1] + d[1] * t, o[2] + d[2] * t, o[3] + d[3] * t end
  -- not a prop: a world block (or the ground) where the aim stops
  local function surface(maxDist)
    if world then return world[2], world[3], world[4], world[5], world[6], world[7] end
    local x, y, z = groundPoint(o, d, maxDist)
    if x then return x, y, z, 0, 1, 0 end
  end
  if not e and world and (mode == "weld" or mode == "wire" or mode == "remove" or mode == "size") then
    zapAt(world[2], world[3], world[4])
    pick = nil
    say("THAT BLOCK IS PART OF THE WORLD", 1.5)
    return
  end
  if mode == "weld" and pressed then
    if not e then pick = nil return end
    zapAt(hx, hy, hz)
    if not pick then pick = e say("NOW CLICK THE SECOND PROP", 3)
    elseif pick == e then pick = nil
    else
      if weld(pick, e) then say("WELDED") else say("ALREADY WELDED") end
      pick = nil
    end
  elseif mode == "wire" and pressed then
    if not e then pick = nil return end
    zapAt(hx, hy, hz)
    if e.kind ~= "button" and e.kind ~= "barrel" and e.kind ~= "driverseat" and not powered(e) then
      say("WIRE: A BUTTON, AN ENGINE, A PROPELLER, A LIGHT OR A BARREL") return
    end
    local kinds = pick and { [pick.kind] = pick, [e.kind] = e }
    if kinds and kinds.driverseat and kinds.light then
      -- a light wired to the driver seat: its button builds itself on the
      -- left of the steering wheel (F while driving)
      M.connect(kinds.driverseat, kinds.light)
      say("WIRED: THE LIGHT BUTTON BUILDS ON THE STEERING WHEEL (F WHILE DRIVING)", 3.5)
      pick = nil
    elseif kinds and kinds.button and kinds.light then
      M.connect(kinds.button, kinds.light)
      say("WIRED: PRESS E ON THE BUTTON TO SWITCH THE LIGHT", 3)
      pick = nil
    elseif kinds and kinds.driverseat and pick ~= e then
      say("A DRIVER SEAT WIRES TO A LIGHT", 3)
      pick = nil
    elseif kinds and kinds.button and kinds.conveyor then
      M.connect(kinds.button, kinds.conveyor)
      say("WIRED: THE BUTTON SWITCHES THE BELT", 3)
      pick = nil
    elseif kinds and kinds.button and kinds.motor then
      M.connect(kinds.button, kinds.motor)
      say("WIRED: PRESS E ON THE BUTTON TO RUN THE MOTOR", 3)
      pick = nil
    elseif kinds and kinds.button and kinds.thruster then
      M.connect(kinds.button, kinds.thruster)
      say("WIRED: PRESS E ON THE BUTTON TO LIGHT THE THRUSTER", 3)
      pick = nil
    elseif kinds and (kinds.engine or kinds.propeller) and kinds.thruster then
      say("A THRUSTER NEEDS NO ENGINE: WIRE A BUTTON TO IT (OR PRESS E ON IT)", 3.5)
      pick = nil
    elseif kinds and kinds.button and kinds.barrel then
      M.connect(kinds.button, kinds.barrel)
      say("WIRED: PRESS E ON THE BUTTON TO BLOW THE BARREL UP", 3)
      pick = nil
    elseif kinds and kinds.button and kinds.engine then
      M.connect(kinds.button, kinds.engine)
      say("WIRED: PRESS E ON THE BUTTON")
      pick = nil
    elseif kinds and kinds.engine and kinds.propeller then
      M.connectPropeller(kinds.engine, kinds.propeller)
      say("WIRED: THE ENGINE TURNS THE PROPELLER (E ON THE ENGINE OR ITS BUTTON)", 3.5)
      pick = nil
    elseif kinds and kinds.button and kinds.propeller then
      say("A PROPELLER NEEDS AN ENGINE: WIRE THE BUTTON TO AN ENGINE", 3)
      pick = nil
    else
      pick = e
      say(e.kind == "button" and "NOW CLICK AN ENGINE, A THRUSTER, A MOTOR, A LIGHT OR A BARREL" or
        e.kind == "driverseat" and "NOW CLICK A LIGHT" or
        e.kind == "light" and "NOW CLICK A BUTTON OR A DRIVER SEAT" or
        (e.kind == "barrel" or e.kind == "thruster" or e.kind == "motor" or e.kind == "conveyor") and
        "NOW CLICK A BUTTON" or
        (e.kind == "propeller" and "NOW CLICK AN ENGINE" or "NOW CLICK A BUTTON OR A PROPELLER"), 3)
    end
  elseif mode == "remove" and pressed then
    if e then zapAt(hx, hy, hz) removeEntity(e) say("REMOVED " .. e.item.label, 1.2) end
  elseif mode == "wheel" and pressed then
    local plan = placer.placement(mode)
    if not plan then return end
    zapAt(plan.x, plan.y, plan.z)
    local w = placer.place(plan)
    if not plan.host then rebuildBody(w.group) end
    say(plan.host and "WHEEL WELDED ON" or "WHEEL", 1.2)
  elseif mode == "propeller" then
    local plan = placer.placement(mode)
    if not plan then return end
    zapAt(plan.x, plan.y, plan.z)
    local p = placer.place(plan)
    p.thrust = pressed and -1 or 1
    say(p.thrust < 0 and "PROPELLER (PUSHES) - WIRE AN ENGINE TO IT" or
      "PROPELLER (PULLS) - WIRE AN ENGINE TO IT", 3)
  elseif mode == "balloon" and pressed then
    local plan = placer.placement(mode)
    if not plan then return end
    zapAt(plan.x, plan.y, plan.z)
    local b = plan.part
    b.rot = yawMatrix(math.random() * 6.28) -- (each one turned its own way)
    placer.place(plan)
    local x, y, z = plan.x, plan.y, plan.z
    local la = { x, y, z }
    if e then la = { applyT(e.rot, x - e.x, y - e.y, z - e.z) } end
    ropes[#ropes + 1] = { a = e, la = la, b = b, lb = { 0, -b.hy, 0 }, length = 2.0 }
    if e then wake(e.group) end
    say("BALLOON - SHOOT IT TO POP IT", 2)
  elseif (mode == "hinge" or mode == "motor") and (pressed or rightPressed) then
    local jp = M.jointPick
    if not jp or jp.mode ~= mode then
      if not e then say("FIRST CLICK THE PART THAT TURNS", 2) M.jointPick = nil return end
      local nx, ny, nz = surfaceNormal(e, hx, hy, hz)
      zapAt(hx, hy, hz)
      M.jointPick = { e = e, mode = mode, p = { hx, hy, hz }, n = { nx, ny, nz }, dir = rightPressed and -1 or 1 }
      say("NOW CLICK WHAT IT TURNS ON (A PROP OR THE GROUND)", 3)
    else
      local A = jp.e
      if A.gone or not A.group then M.jointPick = nil return end
      if e and e.group == A.group then say("CLICK SOMETHING ELSE (OR THE GROUND)", 2) return end
      if not e then
        local x = surface(40)
        if not x then return end
      end
      local x, y, z = hx, hy, hz
      if not e then x, y, z = surface(40) end
      zapAt(x, y, z)
      M.makeJoint(A, e, jp.p, jp.n, mode == "motor", jp.dir)
      M.jointPick = nil
      say(mode == "motor" and "MOTOR - E ON IT, WIRE A BUTTON, OR W/S IN A DRIVER SEAT" or "HINGED", 3)
    end
  elseif mode == "light" and pressed then
    local plan = placer.placement(mode)
    if not plan then return end
    zapAt(plan.x, plan.y, plan.z)
    placer.place(plan)
    say("LIGHT - E ON IT, WIRE A BUTTON, OR WIRE IT TO A DRIVER SEAT (F)", 3)
  elseif mode == "thruster" and pressed then
    local plan = placer.placement(mode)
    if not plan then return end
    zapAt(plan.x, plan.y, plan.z)
    placer.place(plan)
    say("JET THRUSTER - E ON IT, WIRE A BUTTON, OR SIT IN A DRIVER SEAT AND HOLD W", 3.5)
  elseif mode == "string" and pressed then
    local x, y, z = hx, hy, hz
    if not e then x, y, z = surface(30) end
    if not x then ropePick = nil return end
    zapAt(x, y, z)
    local l = e and { applyT(e.rot, x - e.x, y - e.y, z - e.z) } or { x, y, z }
    if not ropePick then
      ropePick = { e, l }
      say("NOW CLICK WHERE THE OTHER END GOES", 3)
    else
      local r = { a = ropePick[1], la = ropePick[2], b = e, lb = l }
      if r.a == nil and r.b == nil then say("TIE AT LEAST ONE END TO A PROP") ropePick = nil return end
      r.length = math.max(0.05, (ropeLength(r)))
      ropes[#ropes + 1] = r
      if r.a then wake(r.a.group) end
      if e then wake(e.group) end
      say(string.format("STRING %.1f M", r.length), 1.5)
      ropePick = nil
    end
  elseif mode == "size" then
    if not e then return end
    zapAt(hx, hy, hz)
    resize(e, pressed and 1.25 or 0.8)
  end
end

local netUseTool -- (multiplayer player: the host does it, below)
local function useTool(pressed, released, rightPressed)
  if M.netClient then return netUseTool(pressed, released, rightPressed) end
  local tool = M.tool
  if tool == "physgun" then
    if pressed then
      local e, t, o, d = aimed(40, true)
      if e then
        local px, py, pz = o[1] + d[1] * t, o[2] + d[2] * t, o[3] + d[3] * t
        e.group.frozen = false
        wake(e.group)
        local lx, ly, lz = applyT(e.rot, px - e.x, py - e.y, pz - e.z) -- (in the prop's own space)
        held = { group = e.group, entity = e, dist = t, lx = lx, ly = ly, lz = lz }
      end
    end
    if released and held then held = nil end
    if rightPressed then
      local g = held and held.group
      if not g then
        local e = aimed(40, true)
        g = e and e.group
      end
      if g then
        g.frozen = not g.frozen
        g.vx, g.vy, g.vz, g.wx, g.wy, g.wz = 0, 0, 0, 0, 0, 0
        wake(g)
        if g.frozen and held and held.group == g then held = nil end
        say(g.frozen and "FROZEN" or "UNFROZEN", 1.2)
      end
    end
  elseif tool == "toolgun" then
    useToolgun(pressed, rightPressed)
  end
end

-- one toolgun click where you look (used by tests)
function M.toolgunClick(right) useToolgun(not right, right) end

-- "physgun", "toolgun", or a toolgun mode ("weld", "wheel", ...)
function M.selectTool(id)
  if modeById(id) then M.mode, id = id, "toolgun" end
  M.tool = id
  pick, held, ropePick = nil, nil, nil
  if env.unequip then env.unequip() end
  M.setMenu(false)
  if id == "toolgun" then
    local mode = modeById(M.mode)
    say("TOOLGUN " .. mode.label .. ": " .. mode.help, 4)
  else
    say(toolById(id).label .. ": " .. toolById(id).help, 4)
  end
end

function M.setMenu(open)
  if M.menuOpen == open then return end
  M.menuOpen = open
  env.SDL.SDL_SetRelativeMouseMode(open and 0 or 1)
  env.SDL.SDL_ShowCursor(open and 1 or 0)
  mouseWas = true -- the click that closes the menu is not a tool click
end
function M.toggleMenu() M.setMenu(not M.menuOpen) end

-- Every frame while playing. blocked: dead, chat, in a vehicle...
-- ---------- the explosive barrel ----------
-- Shoot it: it springs a burning leak (a jet of fire that pushes it about)
-- and blows up a moment later; shoot it again and it blows up at once.
-- E: lights the fuse on its lid (3 s). A wired button, a hard crash or
-- another barrel's blast close by set it off too.
local BLAST_RADIUS = 6
local BLAST_PUSH = 60        -- N s at the middle of the blast (less further out)
local IMPACT_SPEED = 11      -- m/s: hitting something this hard sets it off

-- No sounds in the game for these: put your own .wav files here (the game
-- plays them if they exist).
M.SOUND = {
  tankfire = "assets/weapon(sound)/tank shoot.mp3",        -- the tank's gun
  tankreload = "assets/weapon(sound)/tank ammo fill.wav",  -- the next shell goes in
  shellhit = "assets/weapon(sound)/explode5.wav",          -- a tank shell lands
  pop = "assets/weapon(sound)/balloon-pop.mp3",            -- a balloon pops
  thrusterLoop = "assets/weapon(sound)/thruster.wav",      -- (loops while a jet thruster burns: see M.loopSounds)
  propIdle = "assets/weapon(sound)/propeller-plane-idle-01.wav",            -- (a plane's engine, slow:
  propFlying = "assets/weapon(sound)/propeller-plane-flying-steady-01.wav", --  and fast, loops)
  explode = "assets/weapon(sound)/explode5.wav",
  leak = "assets/sound/barrel/leak.wav",
  fuse = "assets/sound/barrel/fuse.wav",
}
-- F in a driver seat: its wired lights on / off. false: not for us (the
-- game's own F then)
function M.toggleSeatLights()
  if M.netClient or not (M.seat and M.seat.entity.item.seat == "driver") then return false end
  local e = M.seat.entity
  if not e.lightWired then say("NO LIGHTS: TOOLGUN WIRE A LIGHT TO THIS SEAT", 2.5) return true end
  if (e.lightBuild or 0) < 1 then say("WAIT: THE LIGHT BUTTON IS STILL BUILDING", 1.5) return true end
  e.on = not e.on
  e.lightPress = 1
  say(e.on and "LIGHTS ON" or "LIGHTS OFF", 1)
  return true
end

-- the lights that are on (the nearest few): where, which way
function M.lightSources(cx, cz, most)
  local list = {}
  for _, e in ipairs(M.entities) do
    if e.kind == "light" and e.on and not e.gone then
      local m, k = e.rot, e.size or 1
      local ax, ay, az = apply(m, 0, 0.02 * k, 0.12 * k)
      local x, y, z = e.x + ax, e.y + ay, e.z + az
      list[#list + 1] = { pos = { x, y, z }, dir = { m[3], m[6], m[9] }, d = (x - cx) ^ 2 + (z - cz) ^ 2 }
    end
  end
  table.sort(list, function(a, b) return a.d < b.d end)
  for i = #list, (most or 4) + 1, -1 do list[i] = nil end
  return list
end

function M.playSound(name, x, y, z)
  local path = M.SOUND[name]
  if path and env.playFile then env.playFile(path, x, y, z) end
end

local function toWorldLocal(e, lx, ly, lz)
  local x, y, z = apply(e.rot, lx, ly, lz)
  return e.x + x, e.y + y, e.z + z
end

local function explode(e)
  if e.gone then return end
  e.gone = true
  local x, y, z = e.x, e.y, e.z
  local g = e.group
  local vx, vy, vz = 0, 0, 0
  if g then vx, vy, vz = g.vx * 0.4, g.vy * 0.4, g.vz * 0.4 end
  if held and held.entity == e then held = nil end
  if M.seat and M.seat.entity.group == g and M.seat.entity ~= e then
    -- (sitting on a build that blows up: you are thrown off)
    M.seat.planeControl = false
    M.leaveSeat()
  end
  removeEntity(e)
  if FX then
    FX.explode(x, y, z, BLAST_RADIUS)
    FX.shards(x, y, z, e.hx, e.hy * 2, 14, vx, vy, vz)
  end
  M.playSound("explode", x, y, z)
  M.blastAt(x, y, z, BLAST_RADIUS, 1)
end
M.explode = explode

-- a blast at (x, y, z), radius R (power: how hard it throws things)
function M.blastAt(x, y, z, R, power)
  local BLAST_RADIUS = R
  power = power or 1
  -- props: thrown away from the middle, spinning (frozen ones stay put)
  for _, o in ipairs(M.entities) do
    local dx, dy, dz = o.x - x, o.y - y, o.z - z
    local d = math.sqrt(dx * dx + dy * dy + dz * dz)
    if d < BLAST_RADIUS then
      if o.kind == "balloon" and not o.gone then o.popIn = 0.02 + d * 0.02 end
      if o.kind == "barrel" and not o.gone then
        -- chain reaction: close ones go up almost at once
        local t = 0.08 + d * 0.05 + math.random() * 0.06
        o.chain = math.min(o.chain or 99, t)
      end
      local og = o.group
      if og and not og.frozen then
        wake(og)
        og.dyn = true
        local k = 1 - d / BLAST_RADIUS
        local push = (BLAST_PUSH * k * k + 4 * k) * power
        local l = math.max(d, 0.2)
        local nx, ny, nz = dx / l, dy / l + 0.45, dz / l
        local nl = math.sqrt(nx * nx + ny * ny + nz * nz)
        nx, ny, nz = nx / nl, ny / nl, nz / nl
        -- (a light prop flies, a heavy build only rocks: at most 22 m/s)
        push = math.min(push, 22 / og.invMass / #og.members)
        -- hits the side facing the blast: it tumbles
        local hx, hy, hz = o.x - nx * o.hx * 0.5, o.y - ny * o.hy * 0.5, o.z - nz * o.hz * 0.5
        kick(og, hx - og.px, hy - og.py, hz - og.pz, nx * push, ny * push, nz * push)
      end
    end
  end
  -- physics cubes
  local P = env.phys
  if P and P.count > 0 and P.query then
    local R = BLAST_RADIUS
    P.query(x - R, y - R, z - R, x + R, y + R, z + R, function(b)
      local dx, dy, dz = b.x - x, b.y - y, b.z - z
      local d = math.sqrt(dx * dx + dy * dy + dz * dz)
      if d < R then
        local k = 1 - d / R
        local dv = (20 * k * k + 2 * k) * power
        local l = math.max(d, 0.2)
        P.wake(b)
        b.vx, b.vy, b.vz = b.vx + dx / l * dv, b.vy + (dy / l + 0.5) * dv, b.vz + dz / l * dv
        b.wx, b.wy, b.wz = b.wx + (math.random() - 0.5) * 14 * k, b.wy + (math.random() - 0.5) * 14 * k,
          b.wz + (math.random() - 0.5) * 14 * k
      end
      return false
    end)
  end
  -- you, the enemy and the vehicles (main.lua)
  if env.blast then env.blast(x, y, z, BLAST_RADIUS, power) end
end

-- What a ray (o, d: unit) hits first within maxDist: t, what, thing, nx, ny, nz
-- what: "prop" (thing = entity), "block", "cube" (thing = index), "ground".
-- skip: a group to ignore (the thing that shoots).
function M.rayWorld(o, d, maxDist, skip)
  local bestT, what, thing, nx, ny, nz = maxDist, nil, nil, 0, 1, 0
  for _, e in ipairs(M.entities) do
    if e.group ~= skip and not e.gone then
      local t = rayHit(e, o[1], o[2], o[3], d[1], d[2], d[3])
      if t and t < bestT then bestT, what, thing, nx, ny, nz = t, "prop", e, -d[1], -d[2], -d[3] end
    end
  end
  if env.blocks then
    for _, c in ipairs(env.blocks()) do
      local t, axis, side = rayBlock(c, o[1], o[2], o[3], d[1], d[2], d[3], bestT)
      if t and t < bestT then
        local n = { 0, 0, 0 }
        n[axis] = side
        bestT, what, thing, nx, ny, nz = t, "block", c, n[1], n[2], n[3]
      end
    end
  end
  local P = env.phys
  if P and P.count > 0 and P.rayHit then
    local j, t = P.rayHit(o[1], o[2], o[3], d[1], d[2], d[3], bestT)
    if j and t < bestT then bestT, what, thing, nx, ny, nz = t, "cube", j, -d[1], -d[2], -d[3] end
  end
  -- the ground: march along the ray
  local ground = env.hillAt or env.groundAt
  local step = 0.5
  local t = 0
  local prevAbove = true
  while t < bestT do
    local tt = math.min(t + step, bestT)
    local x, y, z = o[1] + d[1] * tt, o[2] + d[2] * tt, o[3] + d[3] * tt
    local gy = ground(x, z) or 0
    if y <= gy then
      -- narrow it down
      local a, b = t, tt
      for _ = 1, 8 do
        local m = (a + b) * 0.5
        local mx, my, mz = o[1] + d[1] * m, o[2] + d[2] * m, o[3] + d[3] * m
        if my <= (ground(mx, mz) or 0) then b = m else a = m end
      end
      return b, "ground", nil, 0, 1, 0
    end
    t = tt
  end
  local _ = prevAbove
  if what then return bestT, what, thing, nx, ny, nz end
  return nil
end

-- a jet thruster's blast: light props and physics cubes in the flame get
-- shoved away (and barrels in it catch fire)
function M.jetBlast(e, nx, ny, nz, ax, ay, az, dt)
  local len = 3.2 * e.size * (0.3 + 0.7 * e.level)
  local function inFlame(x, y, z, r)
    local dx, dy, dz = x - nx, y - ny, z - nz
    local along = dx * ax + dy * ay + dz * az
    if along < -r or along > len + r then return nil end
    local px, py, pz = dx - ax * along, dy - ay * along, dz - az * along
    local width = 0.3 * e.size + along * 0.25
    if px * px + py * py + pz * pz > (width + r) ^ 2 then return nil end
    return 1 - math.max(0, along) / len
  end
  for _, o in ipairs(M.entities) do
    if o.group ~= e.group and not o.gone then
      local k = inFlame(o.x, o.y, o.z, math.max(o.hx, o.hy, o.hz))
      if k then
        local og = o.group
        if og and not og.frozen then
          wake(og)
          og.dyn = true
          local f = 160 * e.size * e.size * e.level * k * dt
          kick(og, 0, 0, 0, ax * f, ay * f, az * f)
        end
        if o.kind == "balloon" and not o.popIn then o.popIn = 0.05 end
        if o.kind == "barrel" and not o.leak and not o.fuse then
          o.fuse, o.fuseMax = 0.8, 0.8 -- cooked by the flame
        end
      end
    end
  end
  local P = env.phys
  if P and P.count > 0 and P.query then
    local cx, cy, cz = nx + ax * len * 0.5, ny + ay * len * 0.5, nz + az * len * 0.5
    local r = len * 0.6 + 1
    P.query(cx - r, cy - r, cz - r, cx + r, cy + r, cz + r, function(b)
      local k = inFlame(b.x, b.y, b.z, b.h)
      if k then
        P.wake(b)
        local dv = 90 * e.level * k * dt
        b.vx, b.vy, b.vz = b.vx + ax * dv, b.vy + ay * dv + 4 * dt * k, b.vz + az * dv
      end
      return false
    end)
  end
end

-- a bullet / bolt: the prop it hits first (distance, prop)
function M.rayProp(o, d, maxDist)
  local best, bestT
  for _, e in ipairs(M.entities) do
    local t = rayHit(e, o[1], o[2], o[3], d[1], d[2], d[3])
    if t and t <= maxDist and (not bestT or t < bestT) then best, bestT = e, t end
  end
  if best then return bestT, best end
end

-- conveyor belts carry what lies on them (along their own forward, 3 m/s)
local BELT_SPEED = 3
function M.updateConveyors(dt)
  local P = env.phys
  for _, c in ipairs(M.entities) do
    if c.kind == "conveyor" and c.on then
      c.belt = (c.belt + BELT_SPEED * dt) % 10
      local m = c.rot
      local dx, dy, dz = m[3], m[6], m[9]
      local cg = c.group
      local base = 0
      if cg and cg.dyn then base = cg.vx * dx + cg.vy * dy + cg.vz * dz end
      local gain = math.min(1, 12 * dt)
      local function onTop(x, y, z, half)
        local lx, ly, lz = applyT(m, x - c.x, y - c.y, z - c.z)
        return math.abs(lx) < c.hx + 0.05 and math.abs(lz) < c.hz + 0.05 and ly > c.hy - 0.05 and
          ly < c.hy + half + 0.25
      end
      for _, o in ipairs(M.entities) do
        local g = o.group
        if g ~= cg and not g.frozen and not holdOf(g) then
          local _, oy = reach(o)
          if onTop(o.x, o.y, o.z, oy) then
            wake(g)
            g.dyn = true
            local along = g.vx * dx + g.vy * dy + g.vz * dz
            local dv = (BELT_SPEED + base - along) * gain
            g.vx, g.vy, g.vz = g.vx + dx * dv, g.vy + dy * dv, g.vz + dz * dv
          end
        end
      end
      if P and P.count > 0 and P.query then
        local r = math.max(c.hx, c.hz) + 1
        P.query(c.x - r, c.y - 0.5, c.z - r, c.x + r, c.y + c.hy + 1.5, c.z + r, function(b)
          if onTop(b.x, b.y, b.z, b.h) then
            P.wake(b)
            local along = b.vx * dx + b.vy * dy + b.vz * dz
            local dv = (BELT_SPEED + base - along) * gain
            b.vx, b.vy, b.vz = b.vx + dx * dv, b.vy + dy * dv, b.vz + dz * dv
          end
          return false
        end)
      end
    end
  end
end

-- ---------- vehicles: the hovercraft and the tank ----------
-- (both are driver seats: E gets in, W / S / A / D drive; the tank's turret
-- follows where you look and LEFT CLICK fires a shell)
function M.vehicleForces(g, e, h, driven)
  local m = e.rot
  local fx, fz = m[3], m[9]
  local fl = math.sqrt(fx * fx + fz * fz)
  if fl < 0.2 then return end
  fx, fz = fx / fl, fz / fl
  local throttle = driven and drive.throttle or 0
  local steer = driven and drive.steer or 0
  if e.item.vehicle == "hover" then
    -- the skirt fills up while someone drives it (and empties when they get off)
    e.lift = e.lift + ((driven and 1 or 0) - e.lift) * math.min(1, 1.5 * h)
    if e.lift < 0.02 then return end
    local k = e.size
    local H = 0.95 * k
    local K = g.mass * GRAVITY / (4 * 0.4 * k)
    local D = 2 * math.sqrt(K * g.mass / 4) * 0.8
    for _, c in ipairs({ { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } }) do
      local lx, ly, lz = apply(m, c[1] * e.hx * 0.8, -e.hy, c[2] * e.hz * 0.8)
      local px, py, pz = e.x + lx, e.y + ly, e.z + lz
      local gy = env.groundAt(px, pz) or 0
      if env.waterAt then
        local w = env.waterAt(px, pz)
        if w and w > gy then gy = w end -- (it rides on water too)
      end
      local d = py - gy
      if d < H then
        local rx, ry, rz = px - g.px, py - g.py, pz - g.pz
        local _, vy = velAt(g, rx, ry, rz)
        local f = ((H - d) * K - vy * D) * e.lift
        if f > 0 then kick(g, rx, ry, rz, 0, f * h, 0) end
      end
    end
    -- it stays level (and doesn't wobble)
    local ux, uz = m[2], m[8]
    g.wx, g.wz = g.wx - uz * 6 * h, g.wz + ux * 6 * h
    local keep = math.max(0, 1 - 3 * h)
    g.wx, g.wz = g.wx * keep, g.wz * keep
    -- the fans push, the rudders turn it, it slides (a little grip sideways)
    g.vx, g.vz = g.vx + fx * throttle * 11 * h, g.vz + fz * throttle * 11 * h
    g.wy = g.wy + (steer * 1.9 - g.wy) * math.min(1, 3 * h)
    local side = g.vx * fz - g.vz * fx
    local grip = math.min(1, 1.2 * h)
    g.vx, g.vz = g.vx - fz * side * grip, g.vz + fx * side * grip
    keep = math.max(0, 1 - 0.3 * h)
    g.vx, g.vz = g.vx * keep, g.vz * keep
  else
    -- the tank: tracks grip the ground; it turns on the spot
    g.rolling = true
    if driven and g.grounded then
      local fwd = g.vx * fx + g.vz * fz
      local target = throttle * 8.5
      local acc = (throttle ~= 0 and 6 or 10) * h
      local dv = math.max(-acc, math.min(acc, target - fwd))
      g.vx, g.vz = g.vx + fx * dv, g.vz + fz * dv
      local side = g.vx * fz - g.vz * fx
      local grip = math.min(1, 10 * h)
      g.vx, g.vz = g.vx - fz * side * grip, g.vz + fx * side * grip
      g.wy = g.wy + (steer * 1.25 - g.wy) * math.min(1, 8 * h)
    end
  end
end

-- the turret and the gun of a tank, as frames (x, y, z, rot): the gun's own
-- x axis points along the barrel
function M.tankFrames(e)
  local k = e.size
  local tRot = frameMul(e.rot, yawMatrix(e.turret))
  local tx, ty, tz = toWorldLocal(e, 0, 0.15 * k, -0.1 * k)
  local turret = { x = tx, y = ty, z = tz, rot = tRot, size = k }
  local c, sn = math.cos(e.gun), math.sin(e.gun)
  local bRot = frameMul(tRot, { 0, 0, -1, sn, c, 0, c, -sn, 0 })
  local x, y, z = apply(tRot, 0, 0.24 * k, 0.8 * k)
  local gun = { x = tx + x, y = ty + y, z = tz + z, rot = bRot, size = k }
  return turret, gun
end

M.shells = {}
local function angleDiff(a)
  return (a + math.pi) % (math.pi * 2) - math.pi
end

function M.updateVehicles(dt)
  local cam = env.camera
  for _, e in ipairs(M.entities) do
    local v = e.item.vehicle
    if v then
      local g = e.group
      local seated = M.seat and M.seat.entity == e
      local m = e.rot
      local fwd = g.vx * m[3] + g.vy * m[6] + g.vz * m[9]
      if v == "hover" then
        e.fanRate = e.fanRate + (((seated and 18 or 0) + (seated and math.abs(drive.throttle) * 30 or 0)) - e.fanRate) *
          math.min(1, 2 * dt)
        e.fan = (e.fan + e.fanRate * dt) % (math.pi * 2)
        -- spray / snow blown out from under the skirt
        if e.lift > 0.3 and FX then
          e.spray = (e.spray or 0) - dt
          if e.spray <= 0 then
            e.spray = 0.05
            local a = math.random() * math.pi * 2
            local x, z = e.x + math.cos(a) * e.hx * 1.1, e.z + math.sin(a) * e.hz * 1.0
            local gy = env.groundAt(x, z) or 0
            if env.waterAt then local w = env.waterAt(x, z) if w and w > gy then gy = w end end
            FX.puff(x, gy + 0.15, z, 0.35, 0.7, 0, 0.6, 4)
          end
        end
      else
        local wy = g.wy or 0
        e.trackL = e.trackL + (fwd - wy * e.hx) * dt
        e.trackR = e.trackR + (fwd + wy * e.hx) * dt
        local before = e.reload
        e.reload = math.max(0, e.reload - dt)
        if before > 1.25 and e.reload <= 1.25 then M.playSound("tankreload", e.x, e.y, e.z) end
        e.recoil = math.max(0, e.recoil - dt * 1.2)
        if seated then
          -- the turret turns (not too fast) to where you look; the gun lifts
          local diff = angleDiff(cam.yaw - e.yaw - e.turret)
          local step = 1.4 * dt
          e.turret = e.turret + math.max(-step, math.min(step, diff))
          local want = math.max(-0.12, math.min(0.42, cam.pitch or 0))
          e.gun = e.gun + (want - e.gun) * math.min(1, 4 * dt)
          if M.clicked then
            if e.reload > 0 then
              say("RELOADING...", 0.6)
            else
              M.fireShell(e)
            end
          end
        end
      end
    end
  end
  -- the shells fly (a little gravity) until they hit something: boom
  for i = #M.shells, 1, -1 do
    local sh = M.shells[i]
    if sh.custom then goto nextShell end -- (rockets and paintballs: weapon/gadgets.lua moves them)
    sh.life = sh.life - dt
    sh.vy = sh.vy - GRAVITY * 0.5 * dt
    local sp = math.sqrt(sh.vx * sh.vx + sh.vy * sh.vy + sh.vz * sh.vz)
    local d = { sh.vx / sp, sh.vy / sp, sh.vz / sp }
    local t, what, thing = M.rayWorld({ sh.x, sh.y, sh.z }, d, sp * dt, sh.from)
    if t then
      local x, y, z = sh.x + d[1] * t, sh.y + d[2] * t, sh.z + d[3] * t
      table.remove(M.shells, i)
      if what == "prop" and thing.kind == "barrel" then explode(thing) end
      if FX then FX.explode(x, y + 0.2, z, 4.5) end
      M.playSound("shellhit", x, y, z)
      M.blastAt(x, y, z, 5, 1.3)
    elseif sh.life <= 0 then
      table.remove(M.shells, i)
    else
      sh.x, sh.y, sh.z = sh.x + sh.vx * dt, sh.y + sh.vy * dt, sh.z + sh.vz * dt
      if FX and math.random() < 0.6 then FX.puff(sh.x, sh.y, sh.z, 0.12, 0.5, 0.4, 0.2, 2) end
    end
    ::nextShell::
  end
end

-- the tank fires: a shell out of the muzzle, a flash, smoke, the tank rocks back
function M.fireShell(e)
  local _, gun = M.tankFrames(e)
  local k = e.size
  local dx, dy, dz = gun.rot[1], gun.rot[4], gun.rot[7]
  local L = 2.7 * k
  local x, y, z = gun.x + dx * L, gun.y + dy * L, gun.z + dz * L
  local g = e.group
  local speed = 80
  M.shells[#M.shells + 1] = { shell = true, x = x, y = y, z = z, vx = dx * speed + g.vx, vy = dy * speed + g.vy,
    vz = dz * speed + g.vz, life = 6, from = g }
  e.reload, e.recoil = 1.6, 0.3
  kick(g, x - g.px, y - g.py, z - g.pz, -dx * 260, -dy * 260, -dz * 260)
  if FX then
    for _ = 1, 4 do FX.jet(x, y, z, dx, dy, dz, 1, 2.2, 0, 0, 0) end
    for _ = 1, 5 do
      FX.puff(x + dx * math.random() * 1.5, y + dy * math.random(), z + dz * math.random() * 1.5, 0.6, 1.6, 0.45,
        0.8, 4)
    end
  end
  M.playSound("tankfire", x, y, z)
end

-- a balloon pops: gone, with a puff and bits of rubber
function M.pop(e)
  if e.gone then return end
  e.gone = true
  local x, y, z = e.x, e.y, e.z
  if held and held.entity == e then held = nil end
  removeEntity(e)
  if FX then
    FX.puff(x, y, z, 0.35, 0.35, 0, 0.5, 6)
    FX.shards(x, y, z, 0.2, 0.3, 6, 0, 0, 0)
  end
  M.playSound("pop", x, y, z)
end

-- a shot hits prop e (power: how hard it pushes, N s)
function M.shoot(e, o, d, t, power)
  if not e or e.gone then return end
  if e.kind == "balloon" then M.pop(e) return end
  local px, py, pz = o[1] + d[1] * t, o[2] + d[2] * t, o[3] + d[3] * t
  local g = e.group
  if g and not g.frozen then
    wake(g)
    g.dyn = true
    local p = power or 3
    kick(g, px - g.px, py - g.py, pz - g.pz, d[1] * p, d[2] * p, d[3] * p)
  end
  if e.kind ~= "barrel" then return end
  if e.leak or (e.fuse and e.fuse < e.fuseMax - 0.3) then
    explode(e) -- second hit
    return
  end
  -- a hole: where it was hit, pointing out of the barrel's side (or lid)
  local lx, ly, lz = applyT(e.rot, px - e.x, py - e.y, pz - e.z)
  local nx, ny, nz
  if math.abs(ly) > e.hy * 0.9 then
    nx, ny, nz = 0, ly > 0 and 1 or -1, 0
  else
    local l = math.sqrt(lx * lx + lz * lz)
    if l < 1e-4 then lx, lz, l = 0, 1, 1 end
    nx, ny, nz = lx / l, 0, lz / l
    lx, lz = nx * e.hx, nz * e.hz
  end
  e.leak = { x = lx, y = ly, z = lz, nx = nx, ny = ny, nz = nz, time = 1.3 + math.random() * 0.7 }
  e.leakMax = e.leak.time
  M.playSound("leak", px, py, pz)
end

-- props that fall in lava catch fire and burn away (barrels blow up)
local function updateLava(dt)
  if not env.lavaAt then return end
  for i = #M.entities, 1, -1 do
    local e = M.entities[i]
    if e and not e.gone then
      local reachY = math.max(e.hx, e.hy, e.hz)
      local g = (env.hillAt or env.groundAt)(e.x, e.z) or 0
      if not e.burning and e.y - reachY < g + 0.25 and env.lavaAt(e.x, e.z) then
        e.burning = 1.6
        if e.kind == "barrel" then e.chain = 0.05 end
        if M.seat and M.seat.entity.group == e.group then M.seat.planeControl = false M.leaveSeat() end
      end
      if e.burning then
        e.burning = e.burning - dt
        if FX then
          FX.leak(e.x + (math.random() - 0.5) * e.hx * 2, e.y + e.hy * 0.5, e.z + (math.random() - 0.5) * e.hz * 2, 0, 1, 0, 1)
        end
        if e.burning <= 0 and not e.gone then
          if FX then
            for _ = 1, 4 do FX.puff(e.x, e.y, e.z, 0.5, 2.5, 0.6, 1.5, 2) end
          end
          e.gone = true
          if held and held.entity == e then held = nil end
          removeEntity(e)
        end
      end
    end
  end
end

-- everything spawned goes (a new map)
function M.clearAll()
  if M.seat then M.seat = nil end
  held, pick, ropePick = nil, nil, nil
  for k in pairs(remoteHolds) do remoteHolds[k] = nil end
  for i = #M.entities, 1, -1 do removeEntity(M.entities[i]) end
  for i = #wires, 1, -1 do wires[i] = nil end
  for i = #shafts, 1, -1 do shafts[i] = nil end
  for i = #ropes, 1, -1 do ropes[i] = nil end
  for i = #M.joints, 1, -1 do M.joints[i] = nil end
  M.jointPick = nil
  if FX then FX.clear() end
end

local function updateBarrels(dt)
  local list = {}
  for _, e in ipairs(M.entities) do
    if e.kind == "barrel" then list[#list + 1] = e end
  end
  for _, e in ipairs(list) do
    if not e.gone then
      local g = e.group
      local boom = false
      -- a wired button
      if e.on then boom = true end
      -- a hard crash (not while you carry it)
      if g and e.lastV and not g.frozen and not holdOf(g) then
        local dx, dy, dz = g.vx - e.lastV[1], g.vy - e.lastV[2], g.vz - e.lastV[3]
        if dx * dx + dy * dy + dz * dz > IMPACT_SPEED * IMPACT_SPEED then boom = true end
      end
      if g then e.lastV = { g.vx, g.vy, g.vz } end
      -- the fuse
      if e.fuse then
        e.fuse = e.fuse - dt
        if FX then
          local k = math.max(0, e.fuse / e.fuseMax)
          local tx, ty, tz = toWorldLocal(e, 0.12 * e.size, e.hy + (0.05 + 0.16 * k) * e.size, -0.1 * e.size)
          FX.fuseSparks(tx, ty, tz)
        end
        if e.fuse <= 0 then boom = true end
      end
      -- the burning leak: fire out of the hole, pushing the barrel the other way
      local L = e.leak
      if L then
        L.time = L.time - dt
        local wx, wy, wz = toWorldLocal(e, L.x, L.y, L.z)
        local nx, ny, nz = apply(e.rot, L.nx, L.ny, L.nz)
        if FX then
          local heat = 1 - math.max(0, L.time / e.leakMax)
          for _ = 1, 3 do FX.leak(wx, wy, wz, nx, ny, nz, heat) end
        end
        if g and not g.frozen then
          wake(g)
          g.dyn = true
          local f = 90 * dt
          kick(g, wx - g.px, wy - g.py, wz - g.pz, -nx * f, -ny * f, -nz * f)
          e.lastV = { g.vx, g.vy, g.vz }
        end
        if L.time <= 0 then boom = true end
      end
      if e.chain then
        e.chain = e.chain - dt
        if e.chain <= 0 then boom = true end
      end
      if boom then explode(e) end
    end
  end
  if FX then FX.update(dt) end
end

-- physgun + E held: the mouse turns what you carry instead of looking
-- (main.lua asks M.turningHeld() and hands the mouse to M.turnHeld)
function M.turningHeld() return M.turning == true end
function M.turnHeld(dx, dy)
  if not held then return end
  held.turnX, held.turnY = (held.turnX or 0) + dx, (held.turnY or 0) + dy
end

function M.update(dt, keys, blocked)
  if messageTime > 0 then messageTime = messageTime - dt end
  -- E while carrying with the physgun: turn it (E then does nothing else)
  M.turning = held ~= nil and M.tool == "physgun" and keys[8] ~= 0 and not blocked and not M.menuOpen
  if M.turning then
    env.takeE()
    if not held.turnHint then held.turnHint = true say("TURNING: MOVE THE MOUSE  (LET GO OF E TO LOOK AGAIN)", 2) end
    -- the mouse moved this frame: a turn speed for this frame (left-right
    -- round straight up, up-down round your right)
    local k = 0.008 / math.max(dt, 1 / 240)
    local yaw, pitch = (held.turnX or 0) * k, (held.turnY or 0) * k
    local cy = env.camera.yaw
    local rx, rz = math.cos(cy), -math.sin(cy)
    held.w = { rx * pitch, yaw, rz * pitch }
    wake(held.group)
  elseif held then
    held.w = nil
  end
  if held then held.turnX, held.turnY = 0, 0 end
  if zapTime > 0 then zapTime = zapTime - dt end
  if M.tool and env.weaponEquipped() then M.tool, pick, held, ropePick = nil, nil, nil, nil end
  local buttons = tonumber(env.SDL.SDL_GetMouseState(nil, nil)) or 0
  local left, right = buttons % 2 == 1, math.floor(buttons / 4) % 2 == 1
  -- G with the toolgun: grid snap on / off
  local gDown = keys[10] ~= 0
  if gDown and not M.gWas and not blocked and M.tool == "toolgun" then
    M.gridSnap = not M.gridSnap
    say(M.gridSnap and string.format("GRID SNAP ON (%.2f M STEPS)", placer.GRID) or "GRID SNAP OFF", 1.5)
  end
  M.gWas = gDown
  if blocked then M.ghost = nil else M.updateGhost() end
  if M.tool and not blocked and not M.menuOpen and not M.seat then
    useTool(left and not mouseWas, mouseWas and not left, right and not rightWas)
  elseif held then
    held = nil
  elseif M.netHolding then
    M.netHolding = false
    M.netSend("drop")
  end
  M.clicked = left and not mouseWas and not blocked and not M.menuOpen
  mouseWas, rightWas = left, right
  clock = clock + dt
  -- a driver seat whose build has a propeller wired to an engine builds its
  -- AIRPLANE MODE CONTROL button (and takes it away when that is gone)
  for _, e in ipairs(M.entities) do
    if e.item.seat == "driver" then
      local ready = false
      for _, shaft in ipairs(shafts) do
        if shaft.propeller.group == e.group and shaft.engine.group == e.group then ready = true end
      end
      -- (a jet thruster on the build is an airplane engine too)
      for _, o in ipairs(e.group.members) do if o.kind == "thruster" then ready = true end end
      if ready and not e.planeReady then
        e.planeBuildStart = clock
        if M.seat and M.seat.entity == e then say("BUILDING THE AIRPLANE MODE CONTROL BUTTON...", 2) end
      end
      e.planeReady = ready
      local b = e.planeBuild or 0
      b = ready and math.min(1, b + dt / 2.2) or math.max(0, b - dt / 0.6)
      if b >= 1 and (e.planeBuild or 0) < 1 and M.seat and M.seat.entity == e then
        say("AIRPLANE MODE CONTROL READY: PRESS M", 3)
      end
      e.planeBuild = b
      if e.planePress then e.planePress = math.max(0, e.planePress - dt * 4) end
      -- lights wired to this seat: the light button builds on the wheel's left
      local lit = false
      for _, w in ipairs(wires) do if w.button == e and w.engine.kind == "light" then lit = true end end
      if lit and not e.lightWired and M.seat and M.seat.entity == e then say("BUILDING THE LIGHT BUTTON...", 2) end
      e.lightWired = lit
      local lb = e.lightBuild or 0
      lb = lit and math.min(1, lb + dt / 1.3) or math.max(0, lb - dt / 0.6)
      if lb >= 1 and (e.lightBuild or 0) < 1 and M.seat and M.seat.entity == e then
        say("LIGHT BUTTON READY: PRESS F", 3)
      end
      e.lightBuild = lb
      if not lit then e.on = false end
      if e.lightPress then e.lightPress = math.max(0, e.lightPress - dt * 4) end
    end
  end
  -- M: the driver seat's AIRPLANE MODE CONTROL button
  local mDown = keys[16] ~= 0
  if M.seat and M.seat.entity.item.seat == "driver" and mDown and not mWas and not blocked then
    local e = M.seat.entity
    if not e.planeReady then
      say("NO AIRPLANE MODE CONTROL: WIRE A PROPELLER TO AN ENGINE ON THIS BUILD", 3)
    elseif e.planeBuild < 1 then
      say("WAIT: THE BUTTON IS STILL BUILDING", 1.5)
    else
      M.seat.planeControl = not M.seat.planeControl
      e.planePress = 1
      say(M.seat.planeControl and "AIRPLANE MODE CONTROL ON  (E WILL NOT GET YOU OUT)" or
        "AIRPLANE MODE CONTROL OFF  (E GET OUT)", 3)
    end
  end
  mWas = mDown
  if M.seat and M.seat.planeControl and not M.seat.entity.planeReady then
    M.seat.planeControl = false
    say("AIRPLANE MODE CONTROL GONE (NO PROPELLER WIRED TO AN ENGINE)", 3)
  end
  -- E: press a button / switch an engine without wires
  local eDown = keys[8] ~= 0
  if M.seat and eDown and not eWas then
    if M.seat.planeControl then
      -- safety: no falling out of a flying plane
      say("AIRPLANE MODE CONTROL IS ON: PRESS M TO TURN IT OFF, THEN E", 3)
    else
      M.leaveSeat()
    end
    env.takeE()
  elseif eDown and not eWas and not blocked and not env.eTaken() and M.netClient then
    -- multiplayer player: the host switches it (its world is the real one)
    local e = aimed(3.5)
    if e and e.item.seat then
      say("ONLY THE HOST CAN SIT IN BUILDS (FOR NOW)", 2.5)
      env.takeE()
    elseif e and (e.kind == "button" or e.kind == "barrel" or powered(e)) then
      M.netSend("use")
      env.takeE()
    end
  elseif eDown and not eWas and not blocked and not env.eTaken() then
    local e = aimed(3.5)
    if e and e.item.seat then
      M.seat = { entity = e, lastYaw = e.yaw }
      M.tool, pick, held = nil, nil, nil
      env.takeE()
      say(e.item.seat ~= "driver" and "E GET OUT" or (e.planeReady and
        "W/S DRIVE  A/D STEER  SPACE BRAKE  M: AIRPLANE MODE CONTROL  E GET OUT" or
        "W/S DRIVE  A/D STEER  SPACE BRAKE  E GET OUT"), 4)
    elseif e and e.kind == "button" then
      e.on = not e.on
      env.takeE()
      say(e.on and "BUTTON ON" or "BUTTON OFF", 1)
    elseif e and e.kind == "barrel" then
      if not e.fuse then
        e.fuse, e.fuseMax = 3, 3
        say("FUSE LIT!  RUN!", 2.5)
        M.playSound("fuse", e.x, e.y, e.z)
      end
      env.takeE()
    elseif e and e.kind == "propeller" then
      say("A PROPELLER NEEDS AN ENGINE: TOOLGUN WIRE, CLICK AN ENGINE AND THIS PROPELLER", 3.5)
      env.takeE()
    elseif e and powered(e) then
      local wired = false
      for _, w in ipairs(wires) do if w.engine == e then wired = true end end
      if wired then say("THIS " .. e.item.label .. " IS WIRED: USE ITS BUTTON")
      else e.on = not e.on say(e.item.label .. (e.on and " ON" or " OFF"), 1) end
      env.takeE()
    end
  end
  eWas = eDown
  if M.seat then
    local driver = M.seat.entity.item.seat == "driver" and not blocked
    local wasAircraft = M.seat.aircraft
    -- with AIRPLANE MODE CONTROL on, a build with a propeller (an engine
    -- wired to it) flies like the plane
    M.seat.aircraft = false
    if M.seat.entity.item.seat == "driver" and M.seat.planeControl then
      M.seat.aircraft = M.seat.entity.planeReady == true
    end
    if M.seat.aircraft and not wasAircraft then
      say("SHIFT/CTRL POWER  W/S PITCH  A/D ROLL (STEER)  SPACE BRAKE", 5)
    end
    if M.seat.aircraft then
      local more = driver and (keys[225] ~= 0 or keys[229] ~= 0) and 1 or 0
      local less = driver and (keys[224] ~= 0 or keys[228] ~= 0) and 1 or 0
      drive.power = math.max(0, math.min(1, drive.power + (more - less) * 0.6 * dt))
      drive.pitch = driver and ((keys[22] ~= 0 and 1 or 0) - (keys[26] ~= 0 and 1 or 0)) or 0 -- S up, W down
      drive.roll = driver and ((keys[7] ~= 0 and 1 or 0) - (keys[4] ~= 0 and 1 or 0)) or 0
      drive.throttle, drive.steer = 0, drive.roll
    else
      drive.throttle = driver and ((keys[26] ~= 0 and 1 or 0) - (keys[22] ~= 0 and 1 or 0)) or 0
      drive.steer = driver and ((keys[7] ~= 0 and 1 or 0) - (keys[4] ~= 0 and 1 or 0)) or 0
      drive.pitch, drive.roll = 0, 0
    end
    drive.brake = driver and keys[44] ~= 0
    drive.wheel = drive.wheel + (drive.steer * 0.45 - drive.wheel) * math.min(1, 8 * dt)
  else
    drive.throttle, drive.steer, drive.brake, drive.pitch, drive.roll, drive.power = 0, 0, false, 0, 0, 0
  end
  updatePower()
  -- wheels: the ones in front of a driven build steer
  for _, e in ipairs(M.entities) do
    if e.radius then
      e.touch = false
      local g = e.group
      if isDriven(g) then
        local seat = M.seat.entity
        local m = seat.rot
        local ahead = (e.x - g.px) * m[3] + (e.y - g.py) * m[6] + (e.z - g.pz) * m[9]
        e.steerUp = { m[2], m[5], m[8] }
        e.steer = ahead > 0.15 and drive.wheel * 1.2 or 0
      else
        e.steer = 0
      end
    end
  end
  -- physics in small steps
  local steps = math.max(1, math.min(5, math.ceil(dt / 0.0085)))
  local h = math.min(dt, 0.05) / steps
  for _ = 1, steps do physicsStep(h) end
  -- wheels spin as fast as they roll
  for _, e in ipairs(M.entities) do
    if e.radius then
      local g = e.group
      if e.touch and g.dyn then
        local ax, _, az = wheelAxle(e)
        local vx, _, vz = velAt(g, e.x - g.px, e.y - g.py, e.z - g.pz)
        -- turning once round the axle rolls it one rim length forward
        e.spinRate = (-az * vx + ax * vz) / e.radius
      else
        e.spinRate = e.spinRate * math.max(0, 1 - 0.6 * dt)
      end
      e.spin = (e.spin + e.spinRate * dt) % (math.pi * 2)
    end
  end
  for _, e in ipairs(M.entities) do
    if e.kind == "propeller" then
      -- spins up and down (and pushes as hard as it spins)
      e.spinRate = e.spinRate + ((e.on and 25 * (e.power or 1) or 0) - e.spinRate) * math.min(1, 2 * dt)
      e.spin = (e.spin + e.spinRate * dt) % (math.pi * 2)
    end
    if e.kind == "motor" then e.spin = (e.spin + (e.spinRate or 0) * dt) % (math.pi * 2) end
    if e.kind == "thruster" then
      -- spools up (and down): the fan spins, the flame grows
      local target = e.firing and (e.power or 1) or 0
      local rate = target > e.level and 1.8 or 2.6
      e.level = e.level + (target - e.level) * math.min(1, rate * dt)
      if e.level < 0.003 then e.level = 0 end
      e.spinRate = 8 + 70 * e.level
      if e.level == 0 and not e.firing then e.spinRate = math.max(0, (e.spinRate or 0) * (1 - dt)) end
      e.spin = (e.spin + (e.level > 0 and e.spinRate or 0) * dt) % (math.pi * 2)
      e.wasFiring = e.firing
      if e.level > 0.04 and FX then
        -- the exhaust: fire out of the nozzle, smoke behind it
        local ax, ay, az = e.rot[1], e.rot[4], e.rot[7]
        local k = e.size
        local nx, ny, nz = e.x + ax * e.hx, e.y + ay * e.hx, e.z + az * e.hx
        local g = e.group
        local vx, vy, vz = 0, 0, 0
        if g then vx, vy, vz = g.vx, g.vy, g.vz end
        e.emit = (e.emit or 0) - dt
        if e.emit <= 0 then
          e.emit = 0.03
          FX.jet(nx, ny, nz, ax, ay, az, e.level, k, vx, vy, vz)
        end
        -- the blast shoves light things behind it
        M.jetBlast(e, nx, ny, nz, ax, ay, az, dt)
      end
    end
    if e.kind == "engine" then
      local driving = M.seat and M.seat.entity.group == e.group and M.seat.entity.item.seat == "driver" and
        drive.throttle ~= 0
      local flying = M.seat and M.seat.aircraft and e.turnsPropeller and drive.power > 0.01
      if e.on or driving or flying then e.spin = e.spin + dt * 14 end
    end
    -- fell out of the world: gone
  end
  for i = #M.entities, 1, -1 do
    if M.entities[i].y < -50 then removeEntity(M.entities[i]) end
  end
  for i = #M.entities, 1, -1 do
    local e = M.entities[i]
    if e and e.kind == "balloon" then
      if e.popIn then
        e.popIn = e.popIn - dt
        if e.popIn <= 0 then M.pop(e) end
      elseif e.y > 160 then
        M.pop(e) -- floated away
      end
    end
  end
  M.updateConveyors(dt)
  M.updateVehicles(dt)
  updateLava(dt)
  updateBarrels(dt)
end

local drawBox, drawUpright -- (further down)

-- ---------- seats ----------
-- Seat parts in the seat's own space (x right, y up, z forward; the seat box
-- goes from y -0.5 to 0.5). Same spacing as the buggy's driver seat, so the
-- hands land on the steering wheel.
local HIP = { 0, -0.14, -0.28 }
local WHEEL = { 0, 0.26, 0.40 }

local function seatPoint(e, l)
  local k = e.size
  local x, y, z = apply(e.rot, l[1] * k, l[2] * k, l[3] * k)
  return e.x + x, e.y + y, e.z + z
end

-- for the body: sitting pose, hips on the cushion, facing the seat's way
function M.sitInfo()
  if not M.seat then return nil end
  local e = M.seat.entity
  local m = e.rot
  local hx, hy, hz = seatPoint(e, e.item.hip or HIP)
  local driver = e.item.seat == "driver"
  return { kind = driver and "car" or "passenger", yaw = e.yaw, wheelTurn = driver and drive.wheel * 3 or 0,
    R = { m[1], m[4], m[7] }, U = { m[2], m[5], m[8] }, F = { m[3], m[6], m[9] }, hip = { hx, hy, hz } }
end

-- every frame after everything moved: keep you (and the view) in the seat
function M.applySeat()
  if not M.seat then return end
  local e = M.seat.entity
  local hip = e.item.hip or HIP
  local x, y, z = seatPoint(e, { hip[1], hip[2] + 0.78, hip[3] + 0.05 })
  local turn = e.yaw - M.seat.lastYaw
  if turn > math.pi then turn = turn - 2 * math.pi elseif turn < -math.pi then turn = turn + 2 * math.pi end
  env.sitAt(x, y, z, turn)
  M.seat.lastYaw = e.yaw
end

function M.leaveSeat()
  if not M.seat then return end
  local e = M.seat.entity
  M.seat = nil
  -- step out on the left side
  local x, _, z = seatPoint(e, { -(e.hx / e.size + 0.6), 0, 0 })
  env.standAt(x, z)
end

local function drawSeat(e, r, g, b)
  local k = e.size
  local function part(lx, ly, lz, hx, hy, hz, cr, cg, cb)
    drawBox(e, lx * k, ly * k, lz * k, hx * k, hy * k, hz * k, cr, cg, cb)
  end
  -- base, cushion and back rest
  part(0, -0.485, -0.22, 0.28, 0.015, 0.27, 50, 54, 60)
  part(0, -0.37, -0.22, 0.26, 0.1, 0.25, r, g, b)
  part(0, 0.1, -0.52, 0.26, 0.38, 0.05, r, g, b)
  if e.item.seat ~= "driver" then return end
  local function round(lx, ly, lz, rad, hy, cr, cg, cb, n, axis, colorOf, alpha)
    drawUpright(e, lx * k, ly * k, lz * k, rad * k, hy * k, cr, cg, cb, n, axis, colorOf, alpha)
  end
  -- steering column (round) and wheel (turns when you steer), with the
  -- light button on its left and the AIRPLANE MODE CONTROL button on its right
  round(0, -0.13, 0.43, 0.025, 0.37, 40, 42, 46, 12)
  M.drawWheelPods(e, part, round)
  local n = { 0, 0.45, -1 }
  local nl = math.sqrt(n[2] * n[2] + n[3] * n[3])
  n = { 0, n[2] / nl, n[3] / nl }
  local u = { 1, 0, 0 }                                  -- across
  local v = { 0, -n[3], n[2] }                           -- up the wheel face
  local turn = (M.seat and M.seat.entity == e) and drive.wheel * 3 or 0
  local function rim(angle, radius)
    local ca, sa = math.cos(angle) * radius, math.sin(angle) * radius
    return { seatPoint(e, { WHEEL[1] + u[1] * ca + v[1] * sa, WHEEL[2] + u[2] * ca + v[2] * sa,
      WHEEL[3] + u[3] * ca + v[3] * sa }) }
  end
  local steps = 14
  for i = 0, steps - 1 do
    local a1, a2 = turn + i / steps * math.pi * 2, turn + (i + 1) / steps * math.pi * 2
    env.fillPolygon({ rim(a1, 0.15), rim(a1, 0.19), rim(a2, 0.19), rim(a2, 0.15) }, 32, 34, 38)
  end
  for k = 0, 2 do
    local a = turn + math.pi * 0.5 + k * math.pi * 2 / 3
    env.fillPolygon({ rim(a - 0.12, 0.02), rim(a - 0.06, 0.16), rim(a + 0.06, 0.16), rim(a + 0.12, 0.02) }, 45, 47, 52)
  end
end

-- The AIRPLANE MODE CONTROL console beside the driver seat. It builds
-- itself: the post rises, the panel slides out, the safety cover flips open,
-- the big button pops up and the lights come on.
local function phase(b, from, to)
  return math.max(0, math.min(1, (b - from) / (to - from)))
end
local function easeOut(t) return 1 - (1 - t) * (1 - t) end
local function easeBack(t) -- overshoots a little, then settles
  local c = 2.2
  t = t - 1
  return 1 + (c + 1) * t * t * t + c * t * t
end
-- The two pods on the steering column, on arms that slide out of it:
--   left:  the LIGHT button (a light wired to this seat, F)
--   right: the AIRPLANE MODE CONTROL button (a propeller wired to an engine
--          on this build, M). It builds itself: the arm slides out, the pod
--          spins in with its hazard ring, the LED ring lights up one by one,
--          the clear safety cover flips open and the dome button pops up.
--          Off: red, the LEDs breathe. On: green, the LEDs chase round, the
--          hazard ring turns and a glowing ring floats over the button.
local POD_Y, POD_Z, POD_X = -0.02, 0.43, 0.165
local function podArm(e, part, round, side, grow)
  local reach = (POD_X - 0.03) * grow
  round(0, POD_Y, POD_Z, 0.036, 0.028, 52, 54, 60, 16) -- clamp round the column
  if reach > 0.002 then
    round(side * (0.03 + reach * 0.5), POD_Y, POD_Z, 0.013, reach * 0.5, 78, 82, 92, 10, "x")
  end
  if grow < 1 then
    for i = 1, 4 do -- sparks while it slides out
      local a = clock * 11 + i * 1.6
      local r = 0.02 + ((clock * 3 + i * 0.31) % 1) * 0.06
      part(side * (0.03 + reach) + math.cos(a) * r * 0.4, POD_Y + math.sin(a) * r, POD_Z + math.cos(a * 1.3) * r,
        0.005, 0.005, 0.005, 255, 225 - i * 20, 110)
    end
  end
end

-- a pod's own frame: it sits at (side * POD_X, POD_Y, POD_Z) on the seat and
-- its face is tilted to point at the driver's eyes (fixed: it does not turn
-- with the wheel). Gives part / round / point drawers in seat coordinates.
local EYES = { 0, 0.5, -0.25 }
local function podFrame(e, side)
  local k = e.size
  local px, py, pz = side * POD_X, POD_Y, POD_Z
  local ux, uy, uz = EYES[1] - px, EYES[2] - py, EYES[3] - pz
  local l = math.sqrt(ux * ux + uy * uy + uz * uz)
  ux, uy, uz = ux / l, uy / l, uz / l
  local ax, ay, az = 1 - ux * ux, -uy * ux, -uz * ux -- (across, square to the face)
  l = math.sqrt(ax * ax + ay * ay + az * az)
  ax, ay, az = ax / l, ay / l, az / l
  local zx, zy, zz = ay * uz - az * uy, az * ux - ax * uz, ax * uy - ay * ux
  local c1, c2, c3 = { apply(e.rot, ax, ay, az) }, { apply(e.rot, ux, uy, uz) }, { apply(e.rot, zx, zy, zz) }
  local wx, wy, wz = seatPoint(e, { px, py, pz })
  local P = { x = wx, y = wy, z = wz, size = k,
    rot = { c1[1], c2[1], c3[1], c1[2], c2[2], c3[2], c1[3], c2[3], c3[3] } }
  local function part(lx, ly, lz, hx, hy, hz, cr, cg, cb)
    drawBox(P, (lx - px) * k, (ly - py) * k, (lz - pz) * k, hx * k, hy * k, hz * k, cr, cg, cb)
  end
  local function round(lx, ly, lz, rad, hy, cr, cg, cb, n, axis, colorOf, alpha)
    drawUpright(P, (lx - px) * k, (ly - py) * k, (lz - pz) * k, rad * k, hy * k, cr, cg, cb, n, axis, colorOf, alpha)
  end
  local function point(lx, ly, lz) return seatPoint(P, { lx - px, ly - py, lz - pz }) end
  -- a point on the tilted pod, back in the seat's own (upright) coordinates
  local function toSeat(lx, ly, lz)
    lx, ly, lz = lx - px, ly - py, lz - pz
    return px + ax * lx + ux * ly + zx * lz, py + ay * lx + uy * ly + zy * lz, pz + az * lx + uz * ly + zz * lz
  end
  return part, round, point, toSeat
end

function M.drawWheelPods(e, part, round)
  local X, Y, Z = POD_X, POD_Y, POD_Z
  ---------------------------------------------------------------- left: lights
  local lb = e.lightBuild or 0
  if lb > 0 then
    local x = -X
    podArm(e, part, round, -1, easeOut(phase(lb, 0, 0.3)))
    local part, round = podFrame(e, -1)
    local base = easeBack(phase(lb, 0.25, 0.5))
    if base > 0 then
      round(x, Y - 0.008, Z, 0.058 * base, 0.016, 34, 36, 42, 18)
      round(x, Y + 0.01, Z, 0.062 * base, 0.004, 235, 160, 30, 18) -- amber rim
    end
    local pop = easeBack(phase(lb, 0.5, 0.85))
    if pop > 0 then
      local on = e.on
      local press = (e.lightPress or 0) * 0.01
      local cr, cg, cb = 200, 140, 40
      if on then cr, cg, cb = 255, 246, 210 end
      round(x, Y + 0.022 * pop, Z, 0.032, 0.008 * pop, 110, 112, 120, 14) -- collar
      round(x, Y + (0.036 - press) * pop, Z, 0.03, 0.009 * pop, cr, cg, cb, 16) -- the cap
      -- headlight sign on the cap: a lamp and three rays
      local top = Y + (0.046 - press) * pop
      local ir, ig, ib = on and 255 or 60, on and 255 or 50, on and 255 or 30
      round(x - 0.008, top, Z, 0.009, 0.001, ir, ig, ib, 10)
      for i = -1, 1 do part(x + 0.01, top, Z + i * 0.009, 0.007, 0.001, 0.0018, ir, ig, ib) end
      -- the blue "lights on" lamp behind it
      round(x - 0.04, Y + 0.016, Z - 0.03, 0.008, 0.008, on and 70 or 20, on and 140 or 30, on and 255 or 60, 10)
      if on then
        local glow = 0.75 + 0.25 * math.sin(clock * 4)
        round(x, Y + 0.02, Z, 0.07, 0.001, 255, 240, 190, 18, nil, nil, math.floor(60 * glow))
      end
    end
  end
  ---------------------------------------------------------------- right: airplane mode
  local b = e.planeBuild or 0
  if b <= 0 then return end
  local on = M.seat and M.seat.entity == e and M.seat.planeControl
  podArm(e, part, round, 1, easeOut(phase(b, 0, 0.2)))
  local upright = round -- (the seat's own: straight up)
  local part, round, point, toSeat = podFrame(e, 1)
  local base = easeBack(phase(b, 0.15, 0.35))
  if base <= 0 then return end
  -- the pod and its hazard ring (it turns while building, and when on)
  round(X, Y - 0.01, Z, 0.075 * base, 0.018, 30, 32, 38, 20)
  local turn = math.floor(clock * (on and 10 or (b < 1 and 6 or 0)))
  round(X, Y + 0.011, Z, 0.08 * base, 0.006, 0, 0, 0, 20, nil, function(i)
    if (i + turn) % 2 == 0 then return 245, 200, 30 end
    return 22, 22, 24
  end)
  -- the LED ring: lights up one by one, then breathes (off) or chases (on)
  local leds = math.floor(phase(b, 0.35, 0.55) * 10 + 0.001)
  local lead = clock * 14
  for i = 0, leds - 1 do
    local a = i / 10 * math.pi * 2
    local cr, cg, cb
    if b < 0.6 then
      cr, cg, cb = 255, 255, 255 -- (just lit)
    elseif on then
      local d = (lead - i) % 10
      local k = math.max(0.18, 1 - d / 4)
      cr, cg, cb = math.floor(60 * k), math.floor(255 * k), math.floor(120 * k)
    else
      local k = 0.3 + 0.7 * (0.5 + 0.5 * math.sin(clock * 2.2 + i * 0.25))
      cr, cg, cb = math.floor(255 * k), math.floor(40 * k), math.floor(30 * k)
    end
    round(X + math.cos(a) * 0.06, Y + 0.02, Z + math.sin(a) * 0.06, 0.008, 0.005, cr, cg, cb, 8)
  end
  if b < 0.55 then return end
  -- the clear red safety cover flips open (hinged at the front: it opens
  -- away from you)
  local open = easeBack(phase(b, 0.55, 0.72))
  local angle = open * 1.95
  local hz0, sy = Z + 0.065, Y + 0.022
  local function lid(lx, along, up)
    return { point(lx, sy + math.sin(angle) * along + up, hz0 - math.cos(angle) * along) }
  end
  env.fillPolygon({ lid(X - 0.055, 0, 0), lid(X + 0.055, 0, 0), lid(X + 0.055, 0.13, 0), lid(X - 0.055, 0.13, 0) },
    220, 40, 36, 150)
  part(X, sy, hz0, 0.055, 0.008, 0.008, 70, 70, 78) -- the hinge
  if b < 0.68 then return end
  -- the dome button pops up
  local pop = easeBack(phase(b, 0.68, 0.88))
  local press = (e.planePress or 0) * 0.014
  local rr, rg, rb = 230, 36, 30
  if on then rr, rg, rb = 50, 235, 95 end
  local glow = 0.7 + 0.3 * math.sin(clock * (on and 7 or 3))
  round(X, Y + 0.03 * pop, Z, 0.044, 0.008 * pop, 130, 132, 142, 18) -- chrome collar
  round(X, Y + (0.047 - press) * pop, Z, 0.038, 0.01 * pop, rr, rg, rb, 20) -- the dome, in layers
  round(X, Y + (0.06 - press) * pop, Z, 0.03, 0.004 * pop, math.min(255, rr + 20), math.min(255, rg + 20),
    math.min(255, rb + 20), 18)
  round(X, Y + (0.066 - press) * pop, Z, 0.018, 0.003 * pop, math.min(255, rr + 70), math.min(255, rg + 70),
    math.min(255, rb + 70), 14)
  if b < 0.88 then return end
  -- glow round the button, and on: a ring of light floating over it
  round(X, Y + 0.026, Z, 0.07, 0.001, rr, rg, rb, 20, nil, nil, math.floor(70 * glow))
  if on then
    local h = 0.1 + 0.015 * math.sin(clock * 3)
    round(X, Y + h, Z, 0.05 + 0.006 * math.sin(clock * 5), 0.002, 80, 255, 140, 20, nil, nil, 70)
    round(X, Y + h + 0.03, Z, 0.032, 0.002, 80, 255, 140, 16, nil, nil, 45)
  end
  -- a little antenna at the back with a smooth blinking tip: it stands
  -- straight up (the pod is tilted, the pole is not)
  local grow = easeOut(phase(b, 0.88, 1))
  if grow > 0 then
    local ax, ay, az = toSeat(X + 0.05, Y + 0.012, Z - 0.05)
    round(X + 0.05, Y + 0.012, Z - 0.05, 0.009, 0.006, 70, 72, 80, 10) -- its foot
    local pole = 0.07 * grow
    upright(ax, ay + pole, az, 0.004, pole, 150, 150, 160, 8)
    local t = 0.5 + 0.5 * math.sin(clock * 3)
    if on then
      upright(ax, ay + 2 * pole + 0.004, az, 0.01 * grow, 0.009 * grow,
        math.floor(40 + 40 * t), math.floor(120 + 135 * t), math.floor(60 + 40 * t), 12)
    else
      upright(ax, ay + 2 * pole + 0.004, az, 0.01 * grow, 0.009 * grow,
        math.floor(90 + 165 * t), math.floor(20 + 40 * t), math.floor(20 + 30 * t), 12)
    end
  end
end

-- ---------- drawing ----------
local function toWorld(e, lx, ly, lz)
  local x, y, z = apply(e.rot, lx, ly, lz)
  return e.x + x, e.y + y, e.z + z
end

local SUN = { 0.45, 0.8, 0.4 }
local function shadeOf(nx, ny, nz)
  local l = nx * SUN[1] + ny * SUN[2] + nz * SUN[3]
  return 0.55 + 0.45 * math.max(0, l)
end

function drawBox(e, lx, ly, lz, hx, hy, hz, r, g, b)
  local cam = env.camera
  local cx, cy, cz = toWorld(e, lx, ly, lz)
  -- local axes in the world
  local m = e.rot
  local ax = { { m[1], m[4], m[7] }, { m[2], m[5], m[8] }, { m[3], m[6], m[9] } }
  local half = { hx, hy, hz }
  for axis = 1, 3 do
    for side = -1, 1, 2 do
      local n = { ax[axis][1] * side, ax[axis][2] * side, ax[axis][3] * side }
      local fx, fy, fz = cx + n[1] * half[axis], cy + n[2] * half[axis], cz + n[3] * half[axis]
      if n[1] * (cam.x - fx) + n[2] * (cam.y - fy) + n[3] * (cam.z - fz) > 0 then
        local u, v = (axis % 3) + 1, ((axis + 1) % 3) + 1
        local pts = {}
        for k, corner in ipairs({ { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } }) do
          local du, dv = corner[1] * half[u], corner[2] * half[v]
          pts[k] = { fx + ax[u][1] * du + ax[v][1] * dv, fy + ax[u][2] * du + ax[v][2] * dv,
            fz + ax[u][3] * du + ax[v][3] * dv }
        end
        local shade = shadeOf(n[1], n[2], n[3])
        env.fillPolygon(pts, math.floor(r * shade), math.floor(g * shade), math.floor(b * shade))
      end
    end
  end
end

-- a round part of a prop: middle (lx, ly, lz), radius, half length along
-- the prop's own y (axis "x" / "z": along that one instead). colorOf(i):
-- the colour of side i (stripes); alpha: see-through
function drawUpright(e, lx, ly, lz, radius, hy, r, g, b, sides, axis, colorOf, alpha)
  local cam = env.camera
  local cx, cy, cz = toWorld(e, lx, ly, lz)
  local m = e.rot
  local X, Y, Z = { m[1], m[4], m[7] }, { m[2], m[5], m[8] }, { m[3], m[6], m[9] }
  local A, B, H = X, Z, Y
  if axis == "z" then A, B, H = X, Y, Z elseif axis == "x" then A, B, H = Y, Z, X end
  local n = sides or 16
  local ring = {}
  for i = 1, n do
    local a = (i - 1) / n * math.pi * 2
    local c, sn = math.cos(a), math.sin(a)
    ring[i] = { A[1] * c + B[1] * sn, A[2] * c + B[2] * sn, A[3] * c + B[3] * sn }
  end
  local function at(d, h)
    return { cx + d[1] * radius + H[1] * h, cy + d[2] * radius + H[2] * h, cz + d[3] * radius + H[3] * h }
  end
  for i = 1, n do
    local d0, d1 = ring[i], ring[i % n + 1]
    local nx, ny, nz = d0[1] + d1[1], d0[2] + d1[2], d0[3] + d1[3]
    local mx, my, mz = cx + nx * radius * 0.5, cy + ny * radius * 0.5, cz + nz * radius * 0.5
    if nx * (cam.x - mx) + ny * (cam.y - my) + nz * (cam.z - mz) > 0 then
      local l = math.sqrt(nx * nx + ny * ny + nz * nz)
      local shade = shadeOf(nx / l, ny / l, nz / l)
      local cr, cg, cb = r, g, b
      if colorOf then cr, cg, cb = colorOf(i) end
      env.fillPolygon({ at(d0, -hy), at(d1, -hy), at(d1, hy), at(d0, hy) },
        math.floor(cr * shade), math.floor(cg * shade), math.floor(cb * shade), alpha)
    end
  end
  for side = -1, 1, 2 do
    local fx, fy, fz = cx + H[1] * hy * side, cy + H[2] * hy * side, cz + H[3] * hy * side
    if H[1] * side * (cam.x - fx) + H[2] * side * (cam.y - fy) + H[3] * side * (cam.z - fz) > 0 then
      local pts = {}
      for i = 1, n do pts[i] = at(ring[i], hy * side) end
      local shade = shadeOf(H[1] * side, H[2] * side, H[3] * side)
      env.fillPolygon(pts, math.floor(r * shade), math.floor(g * shade), math.floor(b * shade), alpha)
    end
  end
end

-- The LIGHT: a round car headlight on a bracket. It shines forward (its own
-- +z) when on: the game lights the world in its beam (M.lightSources), and
-- you see a soft glow round the glass and a faint beam in the air.
local function drawLight(e, r, g, b)
  local k = e.size or 1
  local cam = env.camera
  local m = e.rot
  local on = e.on
  local fx, fy, fz = toWorld(e, 0, 0.02 * k, 0.12 * k)
  local inFront = m[3] * (cam.x - fx) + m[6] * (cam.y - fy) + m[9] * (cam.z - fz) > 0
  local function beam()
    if not on or env.low() then return end
    local dx, dz = e.x - cam.x, e.z - cam.z
    if dx * dx + dz * dz > 30 * 30 then return end
    -- a faint cone in the air (6 see-through sides)
    local function P(a, rad, z)
      return { toWorld(e, math.cos(a) * rad, 0.02 * k + math.sin(a) * rad, z) }
    end
    for i = 0, 5 do
      local a0, a1 = i / 6 * math.pi * 2, (i + 1) / 6 * math.pi * 2
      env.fillPolygon({ P(a0, 0.11 * k, 0.12 * k), P(a1, 0.11 * k, 0.12 * k), P(a1, 0.9 * k, 2.8 * k),
        P(a0, 0.9 * k, 2.8 * k) }, 255, 244, 205, 16)
    end
  end
  if not inFront then beam() end -- (seen from behind: the beam is further away)
  -- bracket under it, the housing, a chrome ring and the glass
  drawBox(e, 0, -0.13 * k, -0.04 * k, 0.05 * k, 0.045 * k, 0.07 * k, 70, 72, 78)
  drawUpright(e, 0, 0.02 * k, -0.03 * k, 0.14 * k, 0.1 * k, r, g, b, 20, "z")
  drawUpright(e, 0, 0.02 * k, 0.085 * k, 0.155 * k, 0.018 * k, 205, 208, 214, 22, "z")
  local lr, lg, lb = 150, 160, 172
  if on then lr, lg, lb = 255, 248, 222 end
  drawUpright(e, 0, 0.02 * k, 0.106 * k, 0.127 * k, 0.004 * k, lr, lg, lb, 22, "z")
  -- the bulb behind the glass (a brighter dot)
  drawUpright(e, 0, 0.02 * k, 0.112 * k, 0.04 * k, 0.002 * k, on and 255 or 120, on and 255 or 126,
    on and 240 or 132, 12, "z")
  if on then
    -- soft glow round the glass
    drawUpright(e, 0, 0.02 * k, 0.118 * k, 0.22 * k, 0.001 * k, 255, 245, 200, 20, "z", nil, 55)
  end
  if inFront then beam() end
end

-- The explosive barrel: a red steel drum with rolled rims, two raised
-- ribs, a yellow-and-black hazard band, flammable warning diamonds, a bung
-- and a vent on the lid and a fuse. It glows hotter while it is about to go.
local function drawBarrel(e)
  local cam = env.camera
  local k = e.size
  local r, hh = e.hx, e.hy
  local N = 16
  local heat = 0
  if e.leak then heat = 1 - math.max(0, e.leak.time / e.leakMax) end
  if e.fuse then heat = math.max(heat, 1 - math.max(0, e.fuse / e.fuseMax)) end
  local pulse = heat > 0 and (0.5 + 0.5 * math.sin(clock * (8 + heat * 20))) * heat or 0
  local function tint(cr, cg, cb, sh)
    local h = pulse * 0.6
    return math.floor((cr * (1 - h) + 255 * h) * sh), math.floor((cg * (1 - h) + 120 * h) * sh),
      math.floor((cb * (1 - h) + 40 * h) * sh)
  end
  local function W(lx, ly, lz) return { toWorldLocal(e, lx, ly, lz) } end
  local function facing(lx, ly, lz, nx, ny, nz)
    local wx, wy, wz = toWorldLocal(e, lx, ly, lz)
    local ax, ay, az = apply(e.rot, nx, ny, nz)
    return ax * (cam.x - wx) + ay * (cam.y - wy) + az * (cam.z - wz) > 0, ax, ay, az
  end
  -- a band of the side between heights y0 and y1 (skew: turns the top edge,
  -- for the slanted hazard stripes)
  local function band(y0, y1, rad, colorOf, skew)
    for i = 0, N - 1 do
      local a0, a1 = i / N * math.pi * 2, (i + 1) / N * math.pi * 2
      local am = (a0 + a1) * 0.5 + (skew or 0) * 0.5
      local nx, nz = math.sin(am), math.cos(am)
      local vis, ax, ay, az = facing(nx * rad, (y0 + y1) * 0.5, nz * rad, nx, 0, nz)
      if vis then
        local cr, cg, cb = colorOf(i)
        local cr2, cg2, cb2 = tint(cr, cg, cb, shadeOf(ax, ay, az))
        local sk = skew or 0
        env.fillPolygon({ W(math.sin(a0) * rad, y0, math.cos(a0) * rad), W(math.sin(a1) * rad, y0, math.cos(a1) * rad),
          W(math.sin(a1 + sk) * rad, y1, math.cos(a1 + sk) * rad), W(math.sin(a0 + sk) * rad, y1, math.cos(a0 + sk) * rad) },
          cr2, cg2, cb2)
      end
    end
  end
  local RED = function() return 196, 36, 28 end
  local DARK = function() return 110, 22, 18 end
  local RIB = function() return 160, 28, 22 end
  local step = math.pi * 2 / N
  -- bottom (from below)
  if facing(0, -hh, 0, 0, -1, 0) then
    local pts = {}
    for i = 1, N do local a = i / N * math.pi * 2 pts[i] = W(math.sin(a) * r, -hh, math.cos(a) * r) end
    env.fillPolygon(pts, 60, 16, 14)
  end
  band(-hh, -hh + 0.035 * k, r, DARK)
  band(-hh + 0.035 * k, -0.1 * k, r * 0.985, RED)
  -- the hazard band: slanted yellow / black stripes
  band(-0.1 * k, 0.08 * k, r * 0.985, function(i)
    if i % 2 == 0 then return 240, 196, 30 end
    return 26, 24, 22
  end, step)
  band(0.08 * k, hh - 0.035 * k, r * 0.985, RED)
  band(hh - 0.035 * k, hh, r, DARK)
  -- raised ribs
  for _, ry in ipairs({ -0.25 * k, 0.34 * k }) do band(ry - 0.016 * k, ry + 0.016 * k, r * 1.03, RIB) end
  -- the warning diamonds (front and back): white edge, orange, black flame
  for side = -1, 1, 2 do
    if facing(0, 0.19 * k, side * r, 0, 0, side) then
      local cy = 0.19 * k
      local function at(x, y, out)
        local z = math.sqrt(math.max(0, r * r - x * x)) + out
        return W(x, y, z * side)
      end
      local s1, s2 = 0.105 * k, 0.085 * k
      env.fillPolygon({ at(0, cy + s1, 0.004), at(s1, cy, 0.004), at(0, cy - s1, 0.004), at(-s1, cy, 0.004) }, 240, 240, 236)
      env.fillPolygon({ at(0, cy + s2, 0.006), at(s2, cy, 0.006), at(0, cy - s2, 0.006), at(-s2, cy, 0.006) }, 236, 120, 26)
      local f = 0.04 * k
      env.fillPolygon({ at(0, cy + f * 1.1, 0.008), at(f * 0.45, cy + f * 0.1, 0.008), at(f * 0.5, cy - f * 0.55, 0.008),
        at(0, cy - f * 0.8, 0.008), at(-f * 0.5, cy - f * 0.55, 0.008), at(-f * 0.45, cy + f * 0.1, 0.008),
        at(-f * 0.15, cy + f * 0.45, 0.008) }, 22, 20, 18)
      env.fillPolygon({ at(-0.075 * k, cy - s1 - 0.03 * k, 0.004), at(0.075 * k, cy - s1 - 0.03 * k, 0.004),
        at(0.075 * k, cy - s1 - 0.012 * k, 0.004), at(-0.075 * k, cy - s1 - 0.012 * k, 0.004) }, 240, 240, 236)
    end
  end
  -- the lid, with its rolled rim, bung and vent
  if facing(0, hh, 0, 0, 1, 0) then
    local pts, inner = {}, {}
    for i = 1, N do
      local a = i / N * math.pi * 2
      pts[i] = W(math.sin(a) * r, hh, math.cos(a) * r)
      inner[i] = W(math.sin(a) * r * 0.88, hh + 0.004, math.cos(a) * r * 0.88)
    end
    local cr, cg, cb = tint(150, 30, 24, shadeOf(apply(e.rot, 0, 1, 0)))
    env.fillPolygon(pts, cr, cg, cb)
    cr, cg, cb = tint(176, 34, 26, shadeOf(apply(e.rot, 0, 1, 0)))
    env.fillPolygon(inner, cr, cg, cb)
  end
  drawBox(e, 0.13 * k, hh + 0.018 * k, 0.1 * k, 0.045 * k, 0.018 * k, 0.045 * k, 150, 150, 156) -- bung
  drawBox(e, 0.13 * k, hh + 0.04 * k, 0.1 * k, 0.02 * k, 0.006 * k, 0.02 * k, 90, 90, 96)
  drawBox(e, -0.12 * k, hh + 0.012 * k, -0.09 * k, 0.03 * k, 0.012 * k, 0.03 * k, 120, 120, 126) -- vent
  -- the fuse (burns down when lit)
  local left = e.fuse and math.max(0, e.fuse / e.fuseMax) or 1
  local fl = (0.05 + 0.16 * left) * k
  drawBox(e, 0.12 * k, hh + fl * 0.5, -0.1 * k, 0.008 * k, fl * 0.5, 0.008 * k, 70, 60, 48)
  if e.fuse then
    local g = 0.6 + 0.4 * math.sin(clock * 40)
    drawBox(e, 0.12 * k, hh + fl, -0.1 * k, 0.016 * k, 0.016 * k, 0.016 * k, 255, math.floor(200 * g), 60)
  end
  -- the bullet hole: dark, glowing round the edge
  local L = e.leak
  if L and facing(L.x, L.y, L.z, L.nx, L.ny, L.nz) then
    local ux, uy, uz = -L.nz, 0, L.nx
    if L.ny ~= 0 then ux, uy, uz = 1, 0, 0 end
    local vx, vy, vz = L.ny * uz - L.nz * uy, L.nz * ux - L.nx * uz, L.nx * uy - L.ny * ux
    for ring = 1, 2 do
      local rr = (ring == 1 and 0.04 or 0.022) * k
      local pts = {}
      for i = 1, 8 do
        local a = i / 8 * math.pi * 2
        local c, sn = math.cos(a) * rr, math.sin(a) * rr
        pts[i] = W(L.x + L.nx * 0.006 + ux * c + vx * sn, L.y + L.ny * 0.006 + uy * c + vy * sn,
          L.z + L.nz * 0.006 + uz * c + vz * sn)
      end
      if ring == 1 then env.fillPolygon(pts, 255, math.floor(110 + 80 * pulse), 30) else env.fillPolygon(pts, 18, 12, 10) end
    end
  end
end

local ENGINE_COLOR = { 70, 86, 120 }
local function drawEngine(e)
  local cam = env.camera
  local dx, dz = e.x - cam.x, e.z - cam.z
  local d2 = dx * dx + dz * dz
  -- the car's engine (same plate, belt, piston, glowing pipe, flames and
  -- smoke); fewer details far away, a plain box only very far away
  if env.engineLook and d2 < 60 * 60 then
    local g = e.group
    local driven = g and isDriven(g)
    local on = (e.on or driven) and true or false
    local power = driven and (M.seat and M.seat.aircraft and drive.power or math.abs(drive.throttle or 0)) or
      (e.on and 0.35 or 0)
    if env.engineLook(e, on, power, env.low() or d2 > 18 * 18) then return end
  end
  if env.low() or d2 > 18 * 18 or not engineMesh then
    drawBox(e, 0, 0, 0, e.hx, e.hy, e.hz, ENGINE_COLOR[1], ENGINE_COLOR[2], ENGINE_COLOR[3])
    return
  end
  local spin = e.spin
  local mid = engineMid
  local m = e.rot
  local k = e.size
  local faces = {}
  local function emit(face, fp, fn)
    local pts = {}
    for i, q in ipairs(face.pts) do
      local p = fp and fp(q) or q
      local x, y, z = apply(m, (p[1] - mid[1]) * k, (p[2] - mid[2]) * k, (p[3] - mid[3]) * k)
      pts[i] = { e.x + x, e.y + y, e.z + z }
    end
    local n = fn and fn(face.n) or face.n
    local wn = { apply(m, n[1], n[2], n[3]) }
    local p1 = pts[1]
    if wn[1] * (cam.x - p1[1]) + wn[2] * (cam.y - p1[2]) + wn[3] * (cam.z - p1[3]) > 0 then
      faces[#faces + 1] = { pts = pts, shade = shadeOf(wn[1], wn[2], wn[3]) }
    end
  end
  for _, job in ipairs({ "static", "pump" }) do
    for _, part in ipairs(engineMesh[job]) do
      for _, f in ipairs(part.faces) do emit(f) end
    end
  end
  do -- big wheel turns round x
    local ax = engineMesh.wheelAxis
    local ca, sa = math.cos(spin), math.sin(spin)
    local function rp(q)
      local dy, dz2 = q[2] - ax[2], q[3] - ax[3]
      return { q[1], ax[2] + dy * ca - dz2 * sa, ax[3] + dy * sa + dz2 * ca }
    end
    local function rn(n) return { n[1], n[2] * ca - n[3] * sa, n[2] * sa + n[3] * ca } end
    for _, part in ipairs(engineMesh.spinX) do
      for _, f in ipairs(part.faces) do emit(f, rp, rn) end
    end
  end
  local piston = engineMesh.piston
  if piston.dir then
    local push = piston.stroke * (0.5 - 0.5 * math.cos(spin * 1.4))
    local function slide(q) return { q[1] + piston.dir[1] * push, q[2] + piston.dir[2] * push, q[3] + piston.dir[3] * push } end
    for _, part in ipairs(piston) do
      for _, f in ipairs(part.faces) do emit(f, slide) end
    end
  end
  for _, job in ipairs({ "rope1", "rope2" }) do
    local list = engineMesh[job]
    local pv = list.pivot
    local ca, sa = math.cos(-spin), math.sin(-spin)
    local function rp(q)
      local px, pz = q[1] - pv[1], q[3] - pv[3]
      return { pv[1] + px * ca - pz * sa, q[2], pv[3] + px * sa + pz * ca }
    end
    local function rn(n) return { n[1] * ca - n[3] * sa, n[2], n[1] * sa + n[3] * ca } end
    for _, part in ipairs(list) do
      for _, f in ipairs(part.faces) do emit(f, rp, rn) end
    end
  end
  -- far faces first (when there is no depth buffer)
  for _, f in ipairs(faces) do
    local depth = 0
    for _, q in ipairs(f.pts) do
      local ddx, ddy, ddz = q[1] - cam.x, q[2] - cam.y, q[3] - cam.z
      depth = depth + ddx * ddx + ddy * ddy + ddz * ddz
    end
    f.depth = depth / #f.pts
  end
  M.sortFar(faces)
  local glow = e.on and 1.15 or 1
  for _, f in ipairs(faces) do
    local k = f.shade * glow
    env.fillPolygon(f.pts, math.min(255, math.floor(ENGINE_COLOR[1] * k)),
      math.min(255, math.floor(ENGINE_COLOR[2] * k)), math.min(255, math.floor(ENGINE_COLOR[3] * k)))
  end
end

-- a tyre: tread all round, two sides, a hub that shows the turning
local function drawWheel(e, r, g, b)
  local cam = env.camera
  local m = e.rot
  if e.steer ~= 0 and e.steerUp then
    -- turned by the steering (round the build's up)
    local u, c, sn = e.steerUp, math.cos(e.steer), math.sin(e.steer)
    local t = 1 - c
    local S = { c + u[1] * u[1] * t, u[1] * u[2] * t - u[3] * sn, u[1] * u[3] * t + u[2] * sn,
      u[2] * u[1] * t + u[3] * sn, c + u[2] * u[2] * t, u[2] * u[3] * t - u[1] * sn,
      u[3] * u[1] * t - u[2] * sn, u[3] * u[2] * t + u[1] * sn, c + u[3] * u[3] * t }
    m = mulInto({}, S, m)
  end
  local function W(lx, ly, lz)
    local x, y, z = apply(m, lx, ly, lz)
    return { e.x + x, e.y + y, e.z + z }
  end
  local function facing(nx, ny, nz, p)
    local wx, wy, wz = apply(m, nx, ny, nz)
    return wx * (cam.x - p[1]) + wy * (cam.y - p[2]) + wz * (cam.z - p[3]) > 0, shadeOf(wx, wy, wz)
  end
  local N = (env.low() and 10) or 16
  local R, w = e.radius, e.hx
  local spin = e.spin
  local rim = {}
  for i = 0, N do
    local a = spin + i / N * math.pi * 2
    rim[i] = { math.cos(a), math.sin(a) }
  end
  -- tread (stripes show it turning)
  for i = 0, N - 1 do
    local c1, c2 = rim[i], rim[i + 1]
    local p1 = W(-w, c1[1] * R, c1[2] * R)
    local mid = (i + 0.5) / N * math.pi * 2 + spin
    local show, shade = facing(0, math.cos(mid), math.sin(mid), p1)
    if show then
      local k = shade * (i % 2 == 0 and 1 or 0.8)
      env.fillPolygon({ p1, W(w, c1[1] * R, c1[2] * R), W(w, c2[1] * R, c2[2] * R), W(-w, c2[1] * R, c2[2] * R) },
        math.floor(r * k), math.floor(g * k), math.floor(b * k))
    end
  end
  -- sides and hubs
  for side = -1, 1, 2 do
    local x = side * w
    local show, shade = facing(side, 0, 0, W(x, 0, 0))
    if show then
      local pts = {}
      for i = 0, N - 1 do pts[#pts + 1] = W(x, rim[i][1] * R, rim[i][2] * R) end
      env.fillPolygon(pts, math.floor(r * 1.2 * shade), math.floor(g * 1.2 * shade), math.floor(b * 1.2 * shade))
      local hub = {}
      for i = 0, 5 do
        local a = spin + i / 6 * math.pi * 2
        hub[#hub + 1] = W(x + side * 0.006, math.cos(a) * R * 0.5, math.sin(a) * R * 0.5)
      end
      env.fillPolygon(hub, math.floor(170 * shade), math.floor(172 * shade), math.floor(178 * shade))
      -- a bolt off the middle
      local a = spin
      local bc, bs = math.cos(a) * R * 0.32, math.sin(a) * R * 0.32
      local bw = R * 0.07
      env.fillPolygon({ W(x + side * 0.012, bc - bw, bs - bw), W(x + side * 0.012, bc + bw, bs - bw),
        W(x + side * 0.012, bc + bw, bs + bw), W(x + side * 0.012, bc - bw, bs + bw) },
        math.floor(90 * shade), math.floor(92 * shade), math.floor(98 * shade))
    end
  end
end

-- the plane's propeller, turning round its axis (its own x); the spinner
-- points out
local function drawPlanePropeller(e)
  local cam = env.camera
  local m = e.rot
  local k = e.span / propMesh.radius
  local c, zmid = propMesh.centre, propMesh.zmid
  local ca, sa = math.cos(e.spin), math.sin(e.spin)
  local faces = {}
  for _, f in ipairs(propMesh.faces) do
    local pts = {}
    for i, q in ipairs(f.pts) do
      local dx, dy = q[1] - c[1], q[2] - c[2]
      dx, dy = dx * ca - dy * sa, dx * sa + dy * ca
      -- plane forward (z) is the propeller's axis (x)
      local x, y, z = apply(m, (q[3] - zmid) * k, dy * k, -dx * k)
      pts[i] = { e.x + x, e.y + y, e.z + z }
    end
    local n = f.n
    local nx, ny = n[1] * ca - n[2] * sa, n[1] * sa + n[2] * ca
    local wx, wy, wz = apply(m, n[3], ny, -nx)
    local p1 = pts[1]
    if wx * (cam.x - p1[1]) + wy * (cam.y - p1[2]) + wz * (cam.z - p1[3]) > 0 then
      local depth = 0
      for _, q in ipairs(pts) do
        local ddx, ddy, ddz = q[1] - cam.x, q[2] - cam.y, q[3] - cam.z
        depth = depth + ddx * ddx + ddy * ddy + ddz * ddz
      end
      faces[#faces + 1] = { pts = pts, shade = shadeOf(wx, wy, wz), color = f.color, depth = depth / #pts }
    end
  end
  M.sortFar(faces)
  for _, f in ipairs(faces) do
    local col, sh = f.color, f.shade
    env.fillPolygon(f.pts, math.min(255, math.floor(col[1] * sh)), math.min(255, math.floor(col[2] * sh)),
      math.min(255, math.floor(col[3] * sh)))
  end
end

-- (no plane model: a hub and three twisted blades turning round its axis)
-- a round part along prop e's own x: from x0 (radius r0) to x1 (r1); caps:
-- close the ends; colorOf(i) -> r, g, b for each of the N faces round it;
-- turn: spins the faces round the axis
local function drawRound(e, x0, r0, x1, r1, colorOf, caps, N, turn)
  local cam = env.camera
  N = N or 12
  turn = turn or 0
  local slope = (r0 - r1) / math.max(1e-4, x1 - x0)
  local function W(x, rad, a)
    return { toWorldLocal(e, x, math.cos(a) * rad, math.sin(a) * rad) }
  end
  local function facing(x, rad, a, nx, ny, nz)
    local wx, wy, wz = toWorldLocal(e, x, math.cos(a) * rad, math.sin(a) * rad)
    local ax, ay, az = apply(e.rot, nx, ny, nz)
    return ax * (cam.x - wx) + ay * (cam.y - wy) + az * (cam.z - wz) > 0, ax, ay, az
  end
  for i = 0, N - 1 do
    local a0, a1 = turn + i / N * math.pi * 2, turn + (i + 1) / N * math.pi * 2
    local am = (a0 + a1) * 0.5
    local vis, ax, ay, az = facing((x0 + x1) * 0.5, (r0 + r1) * 0.5, am, slope, math.cos(am), math.sin(am))
    if vis then
      local cr, cg, cb = colorOf(i)
      local sh = shadeOf(ax, ay, az)
      env.fillPolygon({ W(x0, r0, a0), W(x0, r0, a1), W(x1, r1, a1), W(x1, r1, a0) },
        math.floor(cr * sh), math.floor(cg * sh), math.floor(cb * sh))
    end
  end
  if caps then
    for _, c in ipairs({ { x0, r0, -1 }, { x1, r1, 1 } }) do
      local vis, ax, ay, az = facing(c[1], 0, 0, c[3], 0, 0)
      if vis and c[2] > 0 then
        local pts = {}
        for i = 1, N do pts[i] = W(c[1], c[2], turn + i / N * math.pi * 2) end
        local cr, cg, cb = colorOf(-1)
        local sh = shadeOf(ax, ay, az)
        env.fillPolygon(pts, math.floor(cr * sh), math.floor(cg * sh), math.floor(cb * sh))
      end
    end
  end
end

-- a flat face of a solid (points in fe's own space), seen only from
-- outside: (cx, cy, cz) is a point inside the solid
local function facePoly(fe, pts, cx, cy, cz, r, g, b, a)
  local cam = env.camera
  local w = {}
  local mx, my, mz = 0, 0, 0
  for i, p in ipairs(pts) do
    local x, y, z = toWorldLocal(fe, p[1], p[2], p[3])
    w[i] = { x, y, z }
    mx, my, mz = mx + x, my + y, mz + z
  end
  local n = #w
  mx, my, mz = mx / n, my / n, mz / n
  local ax, ay, az = w[2][1] - w[1][1], w[2][2] - w[1][2], w[2][3] - w[1][3]
  local bx, by, bz = w[n][1] - w[1][1], w[n][2] - w[1][2], w[n][3] - w[1][3]
  local nx, ny, nz = ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx
  local l = math.sqrt(nx * nx + ny * ny + nz * nz)
  if l < 1e-9 then return end
  nx, ny, nz = nx / l, ny / l, nz / l
  local ox, oy, oz = toWorldLocal(fe, cx, cy, cz)
  if nx * (mx - ox) + ny * (my - oy) + nz * (mz - oz) < 0 then nx, ny, nz = -nx, -ny, -nz end
  if nx * (cam.x - mx) + ny * (cam.y - my) + nz * (cam.z - mz) <= 0 then return end
  local sh = shadeOf(nx, ny, nz)
  env.fillPolygon(w, math.floor(r * sh), math.floor(g * sh), math.floor(b * sh), a)
end

-- a solid made by pushing a side outline (z, y points) along x from x0 to x1
local function prismX(fe, prof, x0, x1, col, capCol)
  local n = #prof
  local cy, cz = 0, 0
  for _, p in ipairs(prof) do cz, cy = cz + p[1], cy + p[2] end
  cy, cz = cy / n, cz / n
  local cx = (x0 + x1) * 0.5
  for i = 1, n do
    local a, b = prof[i], prof[i % n + 1]
    facePoly(fe, { { x0, a[2], a[1] }, { x1, a[2], a[1] }, { x1, b[2], b[1] }, { x0, b[2], b[1] } }, cx, cy, cz,
      col[1], col[2], col[3])
  end
  capCol = capCol or col
  for _, x in ipairs({ x0, x1 }) do
    local pts = {}
    for i, p in ipairs(prof) do pts[i] = { x, p[2], p[1] } end
    facePoly(fe, pts, cx, cy, cz, capCol[1], capCol[2], capCol[3])
  end
end

-- a solid made by lifting a floor outline (x, z points) from y0 to y1 (the
-- top outline shrunk by top round the middle)
local function prismY(fe, prof, y0, y1, top, col, topCol, bottom)
  local n = #prof
  local cx, cz = 0, 0
  for _, p in ipairs(prof) do cx, cz = cx + p[1], cz + p[2] end
  cx, cz = cx / n, cz / n
  local cy = (y0 + y1) * 0.5
  local function up(p) return cx + (p[1] - cx) * top, y1, cz + (p[2] - cz) * top end
  for i = 1, n do
    local a, b = prof[i], prof[i % n + 1]
    local ax, ay, az = up(a)
    local bx, by, bz = up(b)
    facePoly(fe, { { a[1], y0, a[2] }, { b[1], y0, b[2] }, { bx, by, bz }, { ax, ay, az } }, cx, cy, cz,
      col[1], col[2], col[3])
  end
  local pts = {}
  for i, p in ipairs(prof) do pts[i] = { up(p) } end
  topCol = topCol or col
  facePoly(fe, pts, cx, cy, cz, topCol[1], topCol[2], topCol[3])
  if bottom then
    local q = {}
    for i, p in ipairs(prof) do q[i] = { p[1], y0, p[2] } end
    facePoly(fe, q, cx, cy, cz, col[1] * 0.6, col[2] * 0.6, col[3] * 0.6)
  end
end

-- frames turned so a part's own x axis points along fe's y or z
local X_TO_Y = { 0, 0, 1, 1, 0, 0, 0, 1, 0 }
local X_TO_Z = { 0, 0, -1, 0, 1, 0, 1, 0, 0 }
local function sub(fe, lx, ly, lz, turn)
  local x, y, z = toWorldLocal(fe, lx, ly, lz)
  return { x = x, y = y, z = z, rot = turn and frameMul(fe.rot, turn) or fe.rot, size = fe.size }
end

-- the TANK: an olive hull with a sloped front, tracks with moving tread
-- pads and six road wheels a side, side skirts, an engine deck, fuel drums;
-- a turret that turns to where you look with a cupola, an open hatch, an
-- antenna and smoke launchers, and a long gun with a fume extractor and a
-- muzzle brake that kicks back when it fires
function M.drawTank(e, r, g, b)
  local k = e.size
  local olive = { r, g, b }
  local dark = { r * 0.72, g * 0.72, b * 0.72 }
  local S = function(t) local o = {} for i, p in ipairs(t) do o[i] = { p[1] * k, p[2] * k } end return o end
  local hull = S({ { -2.0, -0.48 }, { -2.06, -0.1 }, { -1.9, 0.15 }, { 1.3, 0.15 }, { 2.05, -0.2 }, { 1.95, -0.48 } })
  prismX(e, hull, -0.9 * k, 0.9 * k, olive)
  -- tracks
  local track = S({ { -2.05, -0.32 }, { -1.85, -0.08 }, { 1.85, -0.08 }, { 2.08, -0.3 }, { 1.86, -0.6 }, { -1.86, -0.6 } })
  for side = -1, 1, 2 do
    local x0, x1 = side * 0.9 * k, side * 1.28 * k
    prismX(e, track, math.min(x0, x1), math.max(x0, x1), { 40, 40, 38 }, { 46, 46, 42 })
    -- tread pads on the top run, moving with the track
    local off = ((side < 0 and e.trackL or e.trackR) % 0.3) * k
    for i = -6, 6 do
      local z = i * 0.3 * k + off
      if math.abs(z) < 1.8 * k then
        drawBox(e, side * 1.09 * k, -0.07 * k, z, 0.19 * k, 0.015 * k, 0.05 * k, 66, 66, 60)
      end
    end
    -- road wheels (they turn with the track)
    local spin = (side < 0 and e.trackL or e.trackR) / (0.24 * k)
    for i = 0, 5 do
      local z = (-1.55 + i * 0.62) * k
      local w = sub(e, side * 1.25 * k, -0.36 * k, z)
      drawRound(w, -0.045 * k, 0.24 * k, 0.045 * k, 0.24 * k, function(j)
        if j < 0 then return 76, 84, 58 end
        return j % 3 == 0 and 50 or 64, j % 3 == 0 and 52 or 70, j % 3 == 0 and 44 or 52
      end, true, 10, spin)
      drawRound(w, 0.045 * k * side, 0.08 * k, 0.07 * k * side, 0.08 * k, function() return 120, 124, 110 end, true, 6)
    end
    -- the drive sprocket at the back, the idler at the front
    for _, z in ipairs({ -1.95 * k, 1.95 * k }) do
      local w = sub(e, side * 1.2 * k, -0.3 * k, z)
      drawRound(w, -0.08 * k, 0.17 * k, 0.08 * k, 0.17 * k, function(j)
        if j < 0 then return 90, 96, 76 end
        return j % 2 == 0 and 60 or 44, j % 2 == 0 and 62 or 44, j % 2 == 0 and 54 or 40
      end, true, 12, spin)
    end
    -- fender and side skirt
    drawBox(e, side * 1.09 * k, -0.035 * k, 0, 0.21 * k, 0.02 * k, 2.0 * k, dark[1], dark[2], dark[3])
    drawBox(e, side * 1.3 * k, -0.2 * k, 0.1 * k, 0.016 * k, 0.15 * k, 1.6 * k, r * 0.9, g * 0.9, b * 0.9)
    -- headlight and exhaust
    drawBox(e, side * 0.62 * k, 0.05 * k, 1.62 * k, 0.07 * k, 0.05 * k, 0.04 * k, 240, 236, 200)
    local ex = sub(e, side * 0.5 * k, 0.05 * k, -2.08 * k, X_TO_Z)
    drawRound(ex, -0.08 * k, 0.07 * k, 0.04 * k, 0.07 * k, function(j) if j < 0 then return 20, 20, 20 end return 70, 66, 60 end, true, 8)
  end
  -- engine deck grilles and fuel drums
  for i = -3, 3 do
    drawBox(e, 0, 0.155 * k, (-1.35 + i * 0.1) * k, 0.62 * k, 0.008 * k, 0.03 * k, 38, 42, 30)
  end
  for side = -1, 1, 2 do
    local d = sub(e, side * 0.5 * k, -0.05 * k, -2.18 * k)
    drawRound(d, -0.3 * k, 0.16 * k, 0.3 * k, 0.16 * k, function(j)
      if j < 0 then return 70, 80, 52 end
      return j % 2 == 0 and 74 or 82, j % 2 == 0 and 86 or 94, j % 2 == 0 and 54 or 60
    end, true, 12)
  end
  -- the turret
  local tur, gun = M.tankFrames(e)
  local tprof = S({ { -0.8, -0.95 }, { 0.8, -0.95 }, { 0.95, -0.15 }, { 0.62, 0.85 }, { -0.62, 0.85 }, { -0.95, -0.15 } })
  prismY(tur, tprof, 0, 0.42 * k, 0.86, olive, { r * 1.05, g * 1.05, b * 1.05 })
  drawBox(tur, 0, 0.2 * k, -1.1 * k, 0.62 * k, 0.15 * k, 0.17 * k, dark[1], dark[2], dark[3]) -- the bustle
  -- the cupola, its open hatch, the antenna
  local cup = sub(tur, 0.32 * k, 0.42 * k, -0.3 * k, X_TO_Y)
  drawRound(cup, 0, 0.22 * k, 0.13 * k, 0.2 * k, function(j) if j < 0 then return 40, 44, 36 end return r * 0.95, g * 0.95, b * 0.95 end, true, 12)
  local lid = sub(tur, 0.32 * k, 0.62 * k, -0.52 * k, { 1, 0, 0, 0, 0.3, -0.954, 0, 0.954, 0.3 })
  drawBox(lid, 0, 0, 0, 0.2 * k, 0.02 * k, 0.2 * k, r * 0.9, g * 0.9, b * 0.9)
  local ant = sub(tur, -0.6 * k, 0.42 * k, -0.85 * k)
  drawBox(ant, 0, 0.9 * k, 0, 0.012 * k, 0.9 * k, 0.012 * k, 30, 30, 30)
  drawBox(ant, 0, 1.8 * k, 0, 0.03 * k, 0.03 * k, 0.03 * k, 200, 40, 30)
  -- smoke launchers on the front corners
  for side = -1, 1, 2 do
    for i = 0, 2 do
      local sm = sub(tur, side * (0.62 + i * 0.07) * k, 0.3 * k, 0.55 * k, X_TO_Z)
      drawRound(sm, 0, 0.035 * k, 0.15 * k, 0.035 * k, function(j) if j < 0 then return 20, 20, 20 end return 60, 66, 48 end, true, 6)
    end
  end
  -- the gun: mantlet, barrel (kicks back), fume extractor, muzzle brake
  local back = e.recoil * 1.1 * k
  drawRound(gun, -0.2 * k, 0.22 * k, 0.18 * k, 0.2 * k, function(j) if j < 0 then return dark[1], dark[2], dark[3] end return r * 0.85, g * 0.85, b * 0.85 end, true, 10)
  drawRound(gun, 0.1 * k - back, 0.09 * k, 2.5 * k - back, 0.08 * k, function(j)
    if j < 0 then return 30, 30, 28 end
    return r * 0.9, g * 0.9, b * 0.9
  end, true, 10)
  drawRound(gun, 1.15 * k - back, 0.13 * k, 1.5 * k - back, 0.13 * k, function(j) if j < 0 then return 70, 76, 56 end return r, g, b end, true, 10)
  drawRound(gun, 2.45 * k - back, 0.12 * k, 2.7 * k - back, 0.12 * k, function(j)
    if j < 0 then return 16, 16, 16 end
    return j % 3 == 0 and 30 or 70, j % 3 == 0 and 30 or 70, j % 3 == 0 and 28 or 66
  end, true, 6)
end

-- the HOVERCRAFT: a black rubber skirt that puffs up, an orange and white
-- deck, a cockpit with a windscreen, a lift fan, two big ducted fans at the
-- back with spinning blades and rudders that turn with your steering
function M.drawHover(e, r, g, b)
  local k = e.size
  local base = { { -0.95, -1.75 }, { 0.95, -1.75 }, { 1.1, -1.2 }, { 1.1, 0.9 }, { 0.7, 1.75 }, { -0.7, 1.75 },
    { -1.1, 0.9 }, { -1.1, -1.2 } }
  local function ring(sc, y)
    local o = {}
    for i, p in ipairs(base) do o[i] = { p[1] * sc * k, y * k, p[2] * sc * k } end
    return o
  end
  -- the skirt: two rubber bands (fatter when it is full of air)
  local puff = 1 + 0.06 * e.lift
  local rings = { ring(0.98, -0.12), ring(1.04 * puff, -0.26), ring(0.93, -0.4) }
  for band = 1, 2 do
    local A, B = rings[band], rings[band + 1]
    for i = 1, #A do
      local j = i % #A + 1
      local c = (i % 2 == 0) and 30 or 38
      facePoly(e, { A[i], A[j], B[j], B[i] }, 0, -0.26 * k, 0, c, c, c + 2)
    end
  end
  -- the deck
  local deck = {}
  for i, p in ipairs(base) do deck[i] = { p[1] * 0.97 * k, p[2] * 0.97 * k } end
  prismY(e, deck, -0.13 * k, 0.04 * k, 0.97, { r, g, b }, { 232, 232, 228 })
  -- orange stripe round the deck top, black / yellow on the bow
  drawBox(e, 0, 0.045 * k, 1.35 * k, 0.5 * k, 0.004, 0.08 * k, 30, 28, 26)
  drawBox(e, 0, 0.047 * k, 1.35 * k, 0.12 * k, 0.004, 0.08 * k, 240, 190, 30)
  -- cockpit: the tub, the dashboard, the windscreen
  drawBox(e, 0, 0.12 * k, 0.15 * k, 0.4 * k, 0.08 * k, 0.5 * k, 40, 44, 52)
  drawBox(e, 0, 0.22 * k, 0.6 * k, 0.36 * k, 0.07 * k, 0.06 * k, 30, 32, 36)
  drawBox(e, 0.12 * k, 0.295 * k, 0.6 * k, 0.04 * k, 0.006, 0.03 * k, 60, 220, 120)
  facePoly(e, { { -0.5 * k, 0.04 * k, 0.75 * k }, { 0.5 * k, 0.04 * k, 0.75 * k }, { 0.42 * k, 0.48 * k, 0.6 * k },
    { -0.42 * k, 0.48 * k, 0.6 * k } }, 0, 0.1 * k, 0, 150, 200, 235, 110)
  -- the lift fan intake behind the cockpit
  local lift = sub(e, 0, 0.045 * k, -0.6 * k, X_TO_Y)
  drawRound(lift, 0, 0.36 * k, 0.03 * k, 0.36 * k, function(j) if j < 0 then return 28, 30, 34 end return 150, 154, 160 end, true, 14)
  for i = 0, 5 do
    local a = e.fan * 1.4 + i / 6 * math.pi * 2
    local bx, bz = math.cos(a) * 0.3 * k, math.sin(a) * 0.3 * k
    facePoly(e, { { 0, 0.08 * k, -0.6 * k }, { bx, 0.08 * k, -0.6 * k + bz }, { bx * 0.8 - bz * 0.3, 0.08 * k, -0.6 * k + bz * 0.8 + bx * 0.3 } },
      0, -1, -0.6 * k, 120, 124, 130)
  end
  -- the two thrust fans with their rudders
  for side = -1, 1, 2 do
    local cx, cy, cz = side * 0.55 * k, 0.42 * k, -1.45 * k
    drawBox(e, cx, 0.18 * k, cz, 0.05 * k, 0.16 * k, 0.05 * k, 60, 62, 70) -- strut
    local duct = sub(e, cx, cy, cz, X_TO_Z)
    drawRound(duct, -0.2 * k, 0.4 * k, 0.2 * k, 0.4 * k, function(j)
      if j < 0 then return 40, 40, 44 end
      return j % 2 == 0 and r or r * 0.85, j % 2 == 0 and g or g * 0.85, j % 2 == 0 and b or b * 0.85
    end, false, 16)
    -- the blades (seen through both ends of the duct)
    for i = 0, 4 do
      local a = e.fan * (side) + i / 5 * math.pi * 2
      local p1 = { 0, math.cos(a) * 0.07 * k, math.sin(a) * 0.07 * k }
      local p2 = { 0, math.cos(a + 0.25) * 0.37 * k, math.sin(a + 0.25) * 0.37 * k }
      local p3 = { 0, math.cos(a + 0.75) * 0.37 * k, math.sin(a + 0.75) * 0.37 * k }
      local w = {}
      for n, p in ipairs({ p1, p2, p3 }) do w[n] = { toWorldLocal(duct, p[1], p[2], p[3]) } end
      env.fillPolygon(w, 70, 72, 78)
    end
    drawRound(duct, -0.06 * k, 0.07 * k, 0.06 * k, 0.07 * k, function() return 200, 60, 30 end, true, 8)
    -- the rudder behind it
    local rud = sub(e, cx, cy, cz - 0.42 * k, yawMatrix(-drive.wheel * 1.4 * ((M.seat and M.seat.entity == e) and 1 or 0)))
    drawBox(rud, 0, 0, -0.1 * k, 0.025 * k, 0.36 * k, 0.12 * k, 232, 232, 228)
  end
  -- headlights
  for side = -1, 1, 2 do
    drawBox(e, side * 0.45 * k, 0.0, 1.66 * k, 0.09 * k, 0.04 * k, 0.03 * k, 250, 246, 210)
  end
end

-- a tank shell: a bright tracer streak
function M.drawShell(sh)
  if sh.draw then sh.draw(sh) return end
  local cam = env.camera
  local sp = math.sqrt(sh.vx * sh.vx + sh.vy * sh.vy + sh.vz * sh.vz)
  local dx, dy, dz = sh.vx / sp, sh.vy / sp, sh.vz / sp
  local ux, uy, uz = cam.x - sh.x, cam.y - sh.y, cam.z - sh.z
  local sx, sy, sz = dy * uz - dz * uy, dz * ux - dx * uz, dx * uy - dy * ux
  local sl = math.sqrt(sx * sx + sy * sy + sz * sz)
  if sl < 1e-6 then return end
  sx, sy, sz = sx / sl, sy / sl, sz / sl
  local function streak(len, w, r, g, b, a)
    env.fillPolygon({ { sh.x + dx * 0.2, sh.y + dy * 0.2, sh.z + dz * 0.2 },
      { sh.x - dx * len * 0.3 + sx * w, sh.y - dy * len * 0.3 + sy * w, sh.z - dz * len * 0.3 + sz * w },
      { sh.x - dx * len, sh.y - dy * len, sh.z - dz * len },
      { sh.x - dx * len * 0.3 - sx * w, sh.y - dy * len * 0.3 - sy * w, sh.z - dz * len * 0.3 - sz * w } }, r, g, b, a)
  end
  streak(2.2, 0.16, 255, 140, 40, 120)
  streak(1.4, 0.06, 255, 240, 190, 240)
end

-- a conveyor belt: a steel frame, yellow side rails, a rubber belt with
-- slats and yellow arrows that move, rollers at both ends, a motor box
local function drawConveyor(e)
  local cam = env.camera
  local hx, hy, hz = e.hx, e.hy, e.hz
  local k = e.size
  drawBox(e, 0, -0.04 * k, 0, hx - 0.1 * k, hy - 0.04 * k, hz - 0.14 * k, 74, 78, 88)
  for side = -1, 1, 2 do
    drawBox(e, side * (hx - 0.05 * k), 0.02 * k, 0, 0.05 * k, hy - 0.02 * k, hz, 232, 182, 34)
    -- black stripes on the rail's outside
    for i = -4, 4 do
      drawBox(e, side * (hx + 0.002), 0.02 * k, i * hz / 4.5, 0.004, hy * 0.7, 0.07 * k, 28, 26, 24)
    end
  end
  -- the motor box on one side, with its light
  drawBox(e, hx + 0.12 * k, -0.02 * k, -hz + 0.35 * k, 0.12 * k, hy * 0.8, 0.22 * k, 52, 56, 64)
  local lit = e.on and { 60, 230, 100 } or { 200, 40, 30 }
  drawBox(e, hx + 0.245 * k, 0.04 * k, -hz + 0.35 * k, 0.006, 0.03 * k, 0.03 * k, lit[1], lit[2], lit[3])
  -- the belt (only seen from above)
  local ux, uy, uz = apply(e.rot, 0, 1, 0)
  local tx, ty, tz = toWorldLocal(e, 0, hy, 0)
  local bw = hx - 0.1 * k
  local z0, z1 = -hz + 0.14 * k, hz - 0.14 * k
  local top = hy + 0.004
  if ux * (cam.x - tx) + uy * (cam.y - ty) + uz * (cam.z - tz) > 0 then
    local function q(x0, za, x1, zb, r, g, b)
      env.fillPolygon({ { toWorldLocal(e, x0, top, za) }, { toWorldLocal(e, x1, top, za) },
        { toWorldLocal(e, x1, top, zb) }, { toWorldLocal(e, x0, top, zb) } }, r, g, b)
    end
    q(-bw, z0, bw, z1, 34, 34, 38)
    local gap = 0.3 * k
    local off = (e.belt * k) % gap
    local z = z0 + off
    while z < z1 do
      q(-bw, math.max(z0, z - 0.04 * k), bw, math.min(z1, z + 0.04 * k), 58, 58, 64)
      z = z + gap
    end
    -- arrows
    local agap = 0.9 * k
    z = z0 + (e.belt * k) % agap
    local function lift(x, zz) return { toWorldLocal(e, x, top + 0.002, zz) } end
    while z < z1 - 0.2 * k do
      local w = bw * 0.55
      local a = 0.16 * k
      env.fillPolygon({ lift(-w, z), lift(0, z + a), lift(w, z), lift(w, z + 0.07 * k), lift(0, z + a + 0.07 * k),
        lift(-w, z + 0.07 * k) }, 232, 182, 34)
      z = z + agap
    end
  end
  -- end rollers
  for _, zz in ipairs({ z0, z1 }) do
    local wx, wy, wz = toWorldLocal(e, 0, 0, zz)
    local roller = { x = wx, y = wy, z = wz, rot = e.rot }
    drawRound(roller, -bw, hy, bw, hy, function(i)
      if i < 0 then return 150, 154, 162 end
      return i % 2 == 0 and 44 or 64, i % 2 == 0 and 44 or 64, i % 2 == 0 and 48 or 70
    end, true, 10, e.belt / hy)
  end
end

-- a hinge: a pin with three knuckles (alternating bright / dark steel)
local function drawHinge(e, r, g, b)
  local L, R = e.hx, e.hy
  local seg = L * 2 / 3
  for i = 0, 2 do
    local x0, x1 = -L + i * seg + 0.006, -L + (i + 1) * seg - 0.006
    local k = i == 1 and 0.78 or 1
    drawRound(e, x0, R, x1, R, function() return r * k, g * k, b * k end, true, 10)
  end
  -- the pin's heads
  drawRound(e, -L - 0.02, R * 0.55, -L, R * 0.55, function() return 220, 222, 228 end, true, 8)
  drawRound(e, L, R * 0.55, L + 0.02, R * 0.55, function() return 220, 222, 228 end, true, 8)
end

-- a motor: a finned housing with a warning band, a turning output disc with
-- bolts on the side of the part it turns, and a light (green: running)
local function drawMotor(e, r, g, b)
  local L, R = e.hx, e.hy
  local fins = function(i) if i % 2 == 0 then return r + 18, g + 18, b + 20 end return r, g, b end
  drawRound(e, -L + 0.06, R * 0.96, L - 0.08, R, fins, true, 16)
  drawRound(e, -L * 0.1, R * 1.03, L * 0.25, R * 1.03, function(i)
    if i < 0 then return 40, 40, 40 end
    if i % 2 == 0 then return 236, 176, 30 end
    return 30, 28, 26
  end, false, 16)
  drawRound(e, L - 0.08, R * 0.8, L, R * 0.8, function() return 70, 74, 84 end, true, 12)
  -- the output disc (it turns with the part)
  drawRound(e, -L, R * 0.9, -L + 0.06, R * 0.9, function(i)
    if i < 0 then return 170, 172, 180 end
    if i % 4 == 0 then return 236, 176, 30 end
    return 150, 154, 162
  end, true, 12, e.spin)
  -- the light
  local run = e.drive ~= 0
  local lr, lg, lb = 60, 20, 20
  if run then lr, lg, lb = 60, 240, 110 end
  local px, py, pz = toWorldLocal(e, L * 0.55, R * 1.02, 0)
  local cam = env.camera
  local ux, uy, uz = apply(e.rot, 0, 1, 0)
  if ux * (cam.x - px) + uy * (cam.y - py) + uz * (cam.z - pz) > 0 then
    local s = 0.035
    local ax, ay, az = apply(e.rot, s, 0, 0)
    local bx, by, bz = apply(e.rot, 0, 0, s)
    env.fillPolygon({ { px + ax, py + ay, pz + az }, { px + bx, py + by, pz + bz }, { px - ax, py - ay, pz - az },
      { px - bx, py - by, pz - bz } }, lr, lg, lb)
  end
end

-- a balloon: a shiny pear shape (narrower at the bottom), the knot, a
-- highlight where the sun shines on it
local function drawBalloon(e)
  local cam = env.camera
  local c = e.tint or { 230, 40, 50 }
  local rx, ry = e.hx, e.hy
  local LAT, LON = 7, 12
  local function at(th, ph)
    local f = 1 - 0.22 * math.max(0, -math.cos(th)) ^ 1.5
    return math.sin(th) * rx * f * math.cos(ph), math.cos(th) * ry, math.sin(th) * rx * f * math.sin(ph)
  end
  local sx, sy, sz = SUN[1], SUN[2], SUN[3]
  for i = 0, LAT - 1 do
    local t0, t1 = i / LAT * math.pi, (i + 1) / LAT * math.pi
    for j = 0, LON - 1 do
      local p0, p1 = j / LON * math.pi * 2, (j + 1) / LON * math.pi * 2
      local nx, ny, nz = at((t0 + t1) * 0.5, (p0 + p1) * 0.5)
      local wx, wy, wz = toWorldLocal(e, nx, ny, nz)
      local ax, ay, az = apply(e.rot, nx / rx, ny / ry, nz / rx)
      local al = math.sqrt(ax * ax + ay * ay + az * az)
      ax, ay, az = ax / al, ay / al, az / al
      local vx, vy, vz = cam.x - wx, cam.y - wy, cam.z - wz
      if ax * vx + ay * vy + az * vz > 0 then
        local light = ax * sx + ay * sy + az * sz
        local sh = 0.5 + 0.5 * math.max(0, light)
        -- shine: the sun's reflection towards you
        local vl = math.sqrt(vx * vx + vy * vy + vz * vz)
        local hx, hy, hz = sx + vx / vl, sy + vy / vl, sz + vz / vl
        local hl = math.sqrt(hx * hx + hy * hy + hz * hz)
        local spec = math.max(0, (ax * hx + ay * hy + az * hz) / hl) ^ 24
        local function ch(v) return math.floor(math.min(255, v * sh + 255 * spec * 0.8)) end
        local pts = {}
        for k, q in ipairs({ { t0, p0 }, { t0, p1 }, { t1, p1 }, { t1, p0 } }) do
          pts[k] = { toWorldLocal(e, at(q[1], q[2])) }
        end
        env.fillPolygon(pts, ch(c[1]), ch(c[2]), ch(c[3]))
      end
    end
  end
  -- the knot
  local kx, ky, kz = toWorldLocal(e, 0, -ry, 0)
  local s = 0.045 * e.size
  local ax, ay, az = apply(e.rot, s, 0, 0)
  local bx, by, bz = apply(e.rot, 0, -s * 1.4, 0)
  env.fillPolygon({ { kx - ax, ky - ay, kz - az }, { kx + ax, ky + ay, kz + az }, { kx + bx, ky + by, kz + bz } },
    math.floor(c[1] * 0.6), math.floor(c[2] * 0.6), math.floor(c[3] * 0.6))
end

-- the jet thruster: along its own x, intake (-x) to nozzle (+x).
-- Mounting flange, intake lip, spinning fan with its spinner, the nacelle
-- with panel lines and a warning band, turkey-feather nozzle petals, the
-- glowing hot section and (when lit) an afterburner flame with shock
-- diamonds.
local function drawThruster(e, br, bg, bb)
  local cam = env.camera
  local k = e.size
  local L, R = e.hx, e.hy
  local lv = e.level or 0
  local N = 14
  local hot = e.group.frozen and 0 or lv
  local function W(x, y, z) return { toWorldLocal(e, x, y, z) } end
  local function P(x, rad, a) return W(x, math.cos(a) * rad, math.sin(a) * rad) end
  local function seen(x, rad, a, nx, ny, nz)
    local wx, wy, wz = toWorldLocal(e, x, math.cos(a) * rad, math.sin(a) * rad)
    local ax, ay, az = apply(e.rot, nx, ny, nz)
    return ax * (cam.x - wx) + ay * (cam.y - wy) + az * (cam.z - wz) > 0, ax, ay, az
  end
  -- a cone band from (x0, r0) to (x1, r1); colorOf(i) -> r, g, b[, a]
  local function band(x0, r0, x1, r1, colorOf, inside)
    local slope = (r0 - r1) / math.max(1e-4, x1 - x0)
    local flip = inside and -1 or 1
    for i = 0, N - 1 do
      local a0, a1 = i / N * math.pi * 2, (i + 1) / N * math.pi * 2
      local am = (a0 + a1) * 0.5
      local nx, ny, nz = slope * flip, math.cos(am) * flip, math.sin(am) * flip
      local vis, ax, ay, az = seen((x0 + x1) * 0.5, (r0 + r1) * 0.5, am, nx, ny, nz)
      if vis then
        local cr, cg, cb, ca = colorOf(i)
        local sh = shadeOf(ax, ay, az)
        env.fillPolygon({ P(x0, r0, a0), P(x0, r0, a1), P(x1, r1, a1), P(x1, r1, a0) },
          math.floor(cr * sh), math.floor(cg * sh), math.floor(cb * sh), ca)
      end
    end
  end
  local function disc(x, rad, side, cr, cg, cb, ca)
    local vis, ax, ay, az = seen(x, 0, 0, side, 0, 0)
    if not vis then return end
    local pts = {}
    for i = 1, N do pts[i] = P(x, rad, i / N * math.pi * 2) end
    local sh = ca and 1 or shadeOf(ax, ay, az)
    env.fillPolygon(pts, math.floor(cr * sh), math.floor(cg * sh), math.floor(cb * sh), ca)
  end
  local function solid(cr, cg, cb) return function() return cr, cg, cb end end
  local panel = function(i) if i % 2 == 0 then return br, bg, bb end return br - 12, bg - 12, bb - 10 end
  local x0 = -L
  -- the mounting flange (a square plate with four bolts) behind the intake
  do
    local f = R * 1.12
    local fx = x0 - 0.02 * k
    for side = -1, 1, 2 do
      if seen(fx, 0, 0, side, 0, 0) then
        local xx = fx + side * 0.02 * k
        env.fillPolygon({ W(xx, -f, -f), W(xx, f, -f), W(xx, f, f), W(xx, -f, f) },
          math.floor(58 * (side > 0 and 1 or 0.7)), math.floor(60 * (side > 0 and 1 or 0.7)), math.floor(66 * (side > 0 and 1 or 0.7)))
      end
    end
  end
  -- intake lip (polished), the fan face inside
  band(x0, R * 0.9, x0 + 0.06 * k, R * 1.0, solid(196, 200, 208))
  band(x0, R * 0.9, x0 + 0.1 * k, R * 0.86, solid(40, 42, 48), true)
  disc(x0 + 0.1 * k, R * 0.86, -1, 24, 26, 30)
  if seen(x0, 0, 0, -1, 0, 0) then
    -- fan blades (spin with the engine), then the spinner cone
    local blades = 12
    local fx = x0 + 0.095 * k
    for i = 0, blades - 1 do
      local a = e.spin + i / blades * math.pi * 2
      local w = 0.16
      env.fillPolygon({ P(fx, R * 0.22, a - w), P(fx, R * 0.84, a - w * 0.35), P(fx, R * 0.84, a + w * 0.55),
        P(fx, R * 0.22, a + w) }, 150, 154, 162)
    end
    local tip = x0 + 0.01 * k
    for i = 0, 7 do
      local a0, a1 = i / 8 * math.pi * 2, (i + 1) / 8 * math.pi * 2
      local c = (i % 2 == 0) and 230 or 40 -- the white swirl painted on the spinner
      env.fillPolygon({ W(tip, 0, 0), P(fx, R * 0.24, a0 + e.spin), P(fx, R * 0.24, a1 + e.spin) }, c, c, c + 6)
    end
  end
  -- the nacelle: panels, a raised ring, the warning band, more panels
  local xa, xb, xc, xd = x0 + 0.06 * k, x0 + 0.34 * k, x0 + 0.48 * k, L - 0.26 * k
  band(xa, R * 1.0, xb, R * 1.02, panel)
  band(xb, R * 1.02, xb + 0.03 * k, R * 1.06, solid(150, 154, 162))
  band(xb + 0.03 * k, R * 1.02, xc, R * 1.0, function(i)
    if i % 2 == 0 then return 236, 176, 30 end
    return 30, 28, 26
  end)
  band(xc, R * 1.0, xd, R * 0.86, panel)
  -- the hot section: blued titanium that glows when it runs
  band(xd, R * 0.86, L - 0.12 * k, R * 0.78, function(i)
    local g = hot * (0.7 + 0.3 * math.sin(clock * 9 + i))
    return math.floor(96 + 150 * g), math.floor(92 + 30 * g), math.floor(120 - 60 * g)
  end)
  -- nozzle petals (turkey feathers), opening wider at full power
  local open = R * (0.62 + 0.08 * lv)
  band(L - 0.12 * k, R * 0.78, L, open, function(i)
    if i % 2 == 0 then return 84, 82, 90 end
    return 64, 62, 70
  end)
  band(L - 0.12 * k, R * 0.7, L, open * 0.96, function()
    return math.floor(36 + 200 * hot), math.floor(30 + 90 * hot), math.floor(30 + 20 * hot)
  end, true)
  -- the turbine glow at the back of the nozzle
  disc(L - 0.12 * k, R * 0.7, 1, math.floor(30 + 225 * hot), math.floor(28 + 150 * hot), math.floor(30 + 60 * hot))
  -- the afterburner flame
  if lv > 0.03 then
    local flick = 1 + 0.08 * math.sin(clock * 47 + e.x) + 0.05 * math.sin(clock * 83)
    local len = (0.5 + 2.4 * lv) * k * flick
    -- a flame shape round the axis: out from the nozzle, fattest a quarter
    -- of the way, then to a point (only its sides that face the camera)
    local function cone(r0, length, cr, cg, cb, ca)
      local xs = { L, L + length * 0.25, L + length }
      local rs = { r0, r0 * 1.3, 0 }
      for seg = 1, 2 do
        local xa, xb, ra, rb = xs[seg], xs[seg + 1], rs[seg], rs[seg + 1]
        local slope = (ra - rb) / (xb - xa)
        for i = 0, N - 1 do
          local a0, a1 = i / N * math.pi * 2, (i + 1) / N * math.pi * 2
          local am = (a0 + a1) * 0.5
          if seen((xa + xb) * 0.5, (ra + rb) * 0.5, am, slope, math.cos(am), math.sin(am)) then
            env.fillPolygon({ P(xa, ra, a0), P(xa, ra, a1), P(xb, rb, a1), P(xb, rb, a0) }, cr, cg, cb, ca)
          end
        end
      end
    end
    cone(open * 1.15, len, 255, 96, 24, math.floor(120 * lv))
    cone(open * 0.85, len * 0.75, 255, 168, 60, math.floor(170 * lv))
    cone(open * 0.55, len * 0.5, 255, 236, 190, math.floor(220 * lv))
    cone(open * 0.3, len * 0.28, 170, 200, 255, math.floor(235 * lv))
    -- shock diamonds: bright little stars down the middle of the flame
    if lv > 0.45 then
      local ux, uy, uz = cam.x - e.x, cam.y - e.y, cam.z - e.z
      local ax, ay, az = e.rot[1], e.rot[4], e.rot[7]
      -- a side that faces the camera, across the flame
      local sx, sy, sz = ay * uz - az * uy, az * ux - ax * uz, ax * uy - ay * ux
      local sl = math.sqrt(sx * sx + sy * sy + sz * sz)
      if sl > 1e-4 then
        sx, sy, sz = sx / sl, sy / sl, sz / sl
        for d = 1, 3 do
          local xx = L + len * (0.16 + 0.17 * d)
          local cx, cy, cz = toWorldLocal(e, xx, 0, 0)
          local w = open * (0.42 - 0.08 * d) * (0.8 + 0.2 * math.sin(clock * 60 + d))
          local hl = w * 1.5
          env.fillPolygon({ { cx + ax * hl, cy + ay * hl, cz + az * hl }, { cx + sx * w, cy + sy * w, cz + sz * w },
            { cx - ax * hl, cy - ay * hl, cz - az * hl }, { cx - sx * w, cy - sy * w, cz - sz * w } },
            255, 245, 220, math.floor(220 * lv))
        end
      end
    end
  end
end

local function drawPropeller(e, r, g, b)
  if propMesh then return drawPlanePropeller(e) end
  local m = e.rot
  local R = e.span
  drawBox(e, 0, 0, 0, e.hx, R * 0.13, R * 0.13, 70, 72, 80)
  local glow = e.on and 1.1 or 1
  local shade = shadeOf(math.abs(m[1]), math.abs(m[4]), math.abs(m[7])) * glow
  local function W(lx, ly, lz)
    local x, y, z = apply(m, lx, ly, lz)
    return { e.x + x, e.y + y, e.z + z }
  end
  for i = 0, 2 do
    local a = e.spin + i / 3 * math.pi * 2
    local uy, uz = math.cos(a), math.sin(a)   -- along the blade
    local vy, vz = -math.sin(a), math.cos(a)  -- across it
    local r0, w0, w1, tw = R * 0.12, R * 0.12, R * 0.07, R * 0.05
    local function P(x, along, across)
      return W(x, uy * along + vy * across, uz * along + vz * across)
    end
    env.fillPolygon({ P(-tw, r0, -w0), P(tw, r0, w0), P(tw * 0.4, R, w1), P(-tw * 0.4, R, -w1) },
      math.min(255, math.floor(r * shade)), math.min(255, math.floor(g * shade)), math.min(255, math.floor(b * shade)))
  end
end

function M.drawEntity(e)
  if e.ghost and not placer.drawing then
    -- the ghost: the real part, but every face see-through and pale blue
    placer.drawing = true
    local fill = env.fillPolygon
    local pulse = 0.85 + 0.15 * math.sin(clock * 5)
    env.fillPolygon = function(pts, r, g, b, a)
      fill(pts, math.floor(r * 0.35 + 110), math.floor(g * 0.35 + 170), math.floor(b * 0.35 + 165),
        math.floor((a or 255) * 0.42 * pulse))
    end
    local ok, err = pcall(M.drawEntity, e)
    env.fillPolygon = fill
    placer.drawing = false
    if not ok then error(err, 0) end
    return
  end
  if e.shell then M.drawShell(e) return end
  if not e.item then FX.draw(e) return end -- (fire, smoke, shards of a blast)
  local col = e.paint or e.item.color or { 200, 200, 200 } -- (paint: the paint gun)
  local r, g, b = col[1], col[2], col[3]
  if pick == e or (held and held.group == e.group) then
    r, g, b = math.min(255, r + 60), math.min(255, g + 80), math.min(255, b + 100)
  end
  if e.group.frozen then r, g, b = math.floor(r * 0.75 + 40), math.floor(g * 0.75 + 60), math.floor(b * 0.75 + 90) end
  if e.kind == "engine" then
    drawEngine(e)
  elseif e.radius then
    drawWheel(e, r, g, b)
  elseif e.kind == "propeller" then
    drawPropeller(e, r, g, b)
  elseif e.kind == "thruster" then
    drawThruster(e, r, g, b)
  elseif e.item.vehicle then
    if e.item.vehicle == "tank" then M.drawTank(e, r, g, b) else M.drawHover(e, r, g, b) end
    if M.seat and M.seat.entity == e and env.drawRider then env.drawRider() end
  elseif e.kind == "balloon" then
    drawBalloon(e)
  elseif e.kind == "conveyor" then
    drawConveyor(e)
  elseif e.kind == "hinge" then
    drawHinge(e, r, g, b)
  elseif e.kind == "motor" then
    drawMotor(e, r, g, b)
  elseif e.kind == "light" then
    drawLight(e, r, g, b)
  elseif e.kind == "button" then
    -- round: a round base and a round cap on top
    local rad = math.min(e.hx, e.hz)
    drawUpright(e, 0, -e.hy * 0.35, 0, rad, e.hy * 0.65, r, g, b, 20)
    local press = e.on and 0.04 or 0
    local br, bg, bb = 220, 50, 40
    if e.on then br, bg, bb = 60, 210, 90 end
    drawUpright(e, 0, e.hy * 0.55 - press, 0, rad * 0.6, e.hy * 0.35, br, bg, bb, 18)
  elseif e.kind == "barrel" then
    drawBarrel(e)
  elseif e.kind == "shellbox" then
    -- a red box of shells: a yellow band round it and a dark lid on top
    drawBox(e, 0, -e.hy * 0.12, 0, e.hx, e.hy * 0.88, e.hz, r, g, b)
    drawBox(e, 0, -e.hy * 0.05, 0, e.hx * 1.01, e.hy * 0.28, e.hz * 1.01, 236, 196, 60)
    drawBox(e, 0, e.hy * 0.88, 0, e.hx * 1.02, e.hy * 0.12, e.hz * 1.02, math.floor(r * 0.55), math.floor(g * 0.55), math.floor(b * 0.55))
  elseif e.item.seat then
    drawSeat(e, r, g, b)
    if M.seat and M.seat.entity == e and env.drawRider then env.drawRider() end
  elseif e.model then
    env.drawMesh(e.model, e.scale, e.mid, e.x, e.y, e.z, e.rot, e.axes)
  else
    drawBox(e, 0, 0, 0, e.hx, e.hy, e.hz, r, g, b)
  end
end

-- the props, for sorting with the rest of the world: { entity, depth } ...
-- a blast shakes the camera (on before drawing the world, off after)
local shakeSaved
function M.shake(on)
  local cam = env.camera
  if on then
    local k = FX and FX.shake() or 0
    if k < 0.01 then shakeSaved = nil return end
    shakeSaved = { cam.yaw, cam.pitch, cam.y }
    local t = clock * 47
    cam.yaw = cam.yaw + math.sin(t) * 0.035 * k
    cam.pitch = (cam.pitch or 0) + math.sin(t * 1.37 + 1) * 0.03 * k
    cam.y = cam.y + math.sin(t * 0.83 + 2) * 0.12 * k
  elseif shakeSaved then
    cam.yaw, cam.pitch, cam.y = shakeSaved[1], shakeSaved[2], shakeSaved[3]
    shakeSaved = nil
  end
end

function M.visible()
  local list = {}
  if FX then FX.visible(list) end
  for _, sh in ipairs(M.shells) do
    if env.sphereVisible(sh.x, sh.y, sh.z, 1) then
      local _, _, depth = env.rotatePoint(sh.x, sh.y, sh.z)
      list[#list + 1] = { sh, depth }
    end
  end
  for _, e in ipairs(M.entities) do
    local radius = math.max(e.hx, e.hy, e.hz) * 1.8
    if env.sphereVisible(e.x, e.y, e.z, radius) then
      local _, _, depth = env.rotatePoint(e.x, e.y, e.z)
      list[#list + 1] = { e, depth }
    end
  end
  local g = M.ghost
  if g and env.sphereVisible(g.x, g.y, g.z, math.max(g.hx, g.hy, g.hz) * 1.8) then
    local _, _, depth = env.rotatePoint(g.x, g.y, g.z)
    list[#list + 1] = { g, depth }
  end
  return list
end

function M.drawShadows()
  if FX then FX.drawGround() end
  if env.low() then return end
  for _, e in ipairs(M.entities) do
    local ground = env.groundAt(e.x, e.z) or 0
    local h = e.y - e.hy - ground
    if ground < 0.05 and h < 4 then
      local ex, _, ez = reach(e)
      env.groundShadow(e.x, e.z, math.max(ex, ez) * 2 * (1 - h / 6))
    end
  end
end

function M.drawWires()
  for _, l in ipairs(M.netLines or {}) do
    local on = l[4]
    if l[1] == "r" then env.line3D(l[2], l[3], 214, 190, 140)
    elseif l[1] == "s" then env.line3D(l[2], l[3], on and 120 or 60, on and 230 or 70, on and 255 or 90)
    else env.line3D(l[2], l[3], on and 255 or 90, on and 210 or 90, on and 60 or 100) end
  end
  for _, rope in ipairs(ropes) do
    local _, ax, ay, az, bx, by, bz = ropeLength(rope)
    env.line3D({ ax, ay, az }, { bx, by, bz }, 214, 190, 140)
  end
  if zap and zapTime > 0 and M.tool == "toolgun" then
    -- the toolgun's beam, from just below and right of your eyes
    local cam = env.camera
    local cy, sy, cp, sp = math.cos(cam.yaw), math.sin(cam.yaw), math.cos(cam.pitch), math.sin(cam.pitch)
    local fx, fy, fz = sy * cp, sp, cy * cp
    local gx, gy, gz = cam.x + fx * 0.5 + cy * 0.22, cam.y + fy * 0.5 - 0.18, cam.z + fz * 0.5 - sy * 0.22
    env.line3D({ gx, gy, gz }, zap, 120, 220, 255)
  end
  for _, s in ipairs(shafts) do
    local a, b = s.engine, s.propeller
    local on = b.on
    env.line3D({ toWorld(a, 0, a.hy, 0) }, { toWorld(b, 0, 0, 0) }, on and 120 or 60, on and 230 or 70, on and 255 or 90)
  end
  for _, w in ipairs(wires) do
    local a, b = w.button, w.engine
    local on = a.on
    env.line3D({ toWorld(a, 0, a.hy, 0) }, { toWorld(b, 0, b.hy, 0) }, on and 255 or 90, on and 210 or 90, on and 60 or 100)
  end
end

-- ---------- screen ----------
-- The spawn menu (Q): a big panel.
--   left:  PROPS / MODELS tabs over a grid of tiles (click: spawn it)
--   right: the tools (PHYSGUN, TOOLGUN) and the toolgun's modes in a list,
--          with what the chosen mode does in a box under them
M.menuTab = "props"
local function tabItems(tab)
  local list = {}
  for _, item in ipairs(ITEMS) do
    if (tab == "models") == (item.model ~= nil) then list[#list + 1] = item end
  end
  return list
end

-- TWO PLAYERS helper (weapon/two_players.lua): player 2 has the spawn menu
-- as a panel in the TOP RIGHT, not over everything - player 1 keeps playing
-- and sees in front. M.sidePanel: that panel is there; M.sideOpen: opened
-- (else only its SPAWN MENU tab shows); M.sideMouse(): player 2's cursor.
M.sidePanel, M.sideOpen = false, false
local function sideShown() return M.sidePanel and not M.menuOpen end
local function sideArea(width, height)
  local pw = math.floor(math.min(width - 24, math.max(560, width * 0.44)))
  local ph = math.floor(math.min(height - 24, math.max(480, height * 0.62)))
  return width - pw - 12, 12, pw, ph
end
local function sideTab(width)
  return { x = width - 172, y = 12, w = 160, h = 36 }
end

local layoutIn
local function menuLayout(width, height)
  if not sideShown() then return layoutIn(width, height) end
  -- the same menu, laid out for the panel's size, then moved to the top right
  local ax, ay, aw, ah = sideArea(width, height)
  local L = layoutIn(aw + 40, ah + 40, true)
  local dx, dy = ax - L.x, ay - L.y
  local function move(r) r.x, r.y = r.x + dx, r.y + dy end
  move(L)
  for _, list in ipairs({ L.items, L.tabs, L.tools, L.modes }) do for _, r in ipairs(list) do move(r) end end
  move(L.right) move(L.left) move(L.help)
  L.toolsLabelY, L.modesLabelY = L.toolsLabelY + dy, L.modesLabelY + dy
  L.close = { x = L.x + L.w - 44, y = L.y + 8, w = 36, h = 36 }
  return L
end
layoutIn = function(width, height, small)
  local w, h = math.min(1180, width - 40), math.min(740, height - 40)
  local x, y = math.floor((width - w) / 2), math.floor((height - h) / 2)
  local L = { x = x, y = y, w = w, h = h, items = {}, tabs = {}, tools = {}, modes = {} }
  local gap = 10
  -- right column
  local rw = math.floor(math.max(250, math.min(340, w * 0.3)))
  local rx = x + w - rw - 16
  L.right = { x = rx - 10, y = y + 60, w = rw + 20, h = h - 60 - 10 }
  L.toolsLabelY = y + 72
  local tw = math.floor((rw - gap) / 2)
  for i, tool in ipairs(TOOLS) do
    L.tools[i] = { x = rx + (i - 1) * (tw + gap), y = y + 96, w = tw, h = 42, tool = tool }
  end
  L.modesLabelY = y + 154
  local helpH = small and 60 or 96 -- (the side panel: a smaller help box)
  local top, bottom = y + 176, y + h - 20 - helpH - gap
  local mh = math.max(22, math.min(36, math.floor((bottom - top) / #MODES)))
  for i, mode in ipairs(MODES) do
    L.modes[i] = { x = rx, y = top + (i - 1) * mh, w = rw, h = mh - 4, mode = mode }
  end
  L.help = { x = rx, y = y + h - 20 - helpH, w = rw, h = helpH }
  -- left: tabs and the grid
  local lx, lw = x + 16, rx - 26 - (x + 16)
  for i, tab in ipairs({ { id = "props", label = "PROPS" }, { id = "models", label = "MODELS" } }) do
    L.tabs[i] = { x = lx + (i - 1) * (150 + gap), y = y + 66, w = 150, h = 38, tab = tab }
  end
  local cols = math.max(2, math.floor((lw + gap) / (170 + gap)))
  local bw = math.floor((lw - gap * (cols - 1)) / cols)
  local bh = 70
  local list = tabItems(M.menuTab)
  if small then
    -- the side panel: shorter buttons, so every prop fits above the hint line
    local rows = math.ceil(#list / cols)
    bh = math.max(24, math.min(70, math.floor((h - 120 - 40) / rows) - gap))
  end
  for i, item in ipairs(list) do
    local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
    L.items[i] = { x = lx + col * (bw + gap), y = y + 120 + row * (bh + gap), w = bw, h = bh, item = item }
  end
  L.left = { x = lx, y = y + 112, w = lw, h = h - 112 - 70 }
  return L
end

local function inside(px, py, r) return px >= r.x and px <= r.x + r.w and py >= r.y and py <= r.y + r.h end

-- where a menu button is (its middle), by prop or tool id
function M.buttonAt(id, width, height)
  local L = menuLayout(width, height)
  for _, b in ipairs(L.items) do if b.item.id == id then return b.x + b.w / 2, b.y + b.h / 2 end end
  for _, b in ipairs(L.tools) do if b.tool.id == id then return b.x + b.w / 2, b.y + b.h / 2 end end
  for _, b in ipairs(L.modes) do if b.mode.id == id then return b.x + b.w / 2, b.y + b.h / 2 end end
end

local function textWidth(text, scale) return #text * 4 * scale - scale end

-- text that starts at x even when the font size setting makes it bigger
-- (bigger text grows from its middle)
local function leftText(text, x, y, scale, r, g, b)
  local k = env.fontScale and env.fontScale() or 1
  env.text(text, x + textWidth(text, scale) * (k - 1) * 0.5, y, scale, r, g, b)
end
-- text in the middle of a button (smaller if it does not fit)
local function buttonText(text, b, r, g, bl)
  local k = env.fontScale and env.fontScale() or 1
  local scale = textWidth(text, 2) * k <= b.w - 14 and 2 or (textWidth(text, 1.5) * k <= b.w - 10 and 1.5 or 1)
  env.text(text, b.x + (b.w - textWidth(text, scale)) / 2, b.y + (b.h - 5 * scale) / 2, scale, r, g, bl)
end

function M.menuClick(px, py, width, height)
  if sideShown() then
    -- the side panel: its tab opens it, its X closes it
    if not M.sideOpen then
      if inside(px, py, sideTab(width)) then M.sideOpen = true end
      return
    end
  end
  local L = menuLayout(width, height)
  if L.close and inside(px, py, L.close) then M.sideOpen = false return end
  for _, b in ipairs(L.tabs) do
    if inside(px, py, b) then M.menuTab = b.tab.id return end
  end
  for _, b in ipairs(L.items) do
    if inside(px, py, b) then M.spawn(b.item) return end
  end
  for _, b in ipairs(L.tools) do
    if inside(px, py, b) then M.selectTool(b.tool.id) return end
  end
  for _, b in ipairs(L.modes) do
    if inside(px, py, b) then M.selectTool(b.mode.id) return end
  end
end

-- a few words per line (for the help box)
local function wrapWords(text, n)
  local out, line = {}, ""
  for word in text:gmatch("%S+") do
    if line == "" then line = word
    elseif #line + 1 + #word <= n then line = line .. " " .. word
    else out[#out + 1] = line line = word end
  end
  if line ~= "" then out[#out + 1] = line end
  return out
end

-- is (px, py) on the side panel (or its tab)? (player 2's clicks there
-- are the panel's; anywhere else they do nothing)
function M.sideHit(px, py, width, height)
  if not sideShown() then return false end
  if not M.sideOpen then return inside(px, py, sideTab(width)) end
  local ax, ay, aw, ah = sideArea(width, height)
  return px >= ax and px <= ax + aw and py >= ay and py <= ay + ah
end

function M.drawMenu(width, height)
  local side = sideShown()
  if not M.menuOpen and not side then return end
  local mx, my
  if side and M.sideMouse then mx, my = M.sideMouse() else mx, my = env.mouse() end
  if side and not M.sideOpen then
    -- only the tab: SPAWN MENU (player 2's)
    local t = sideTab(width)
    if inside(mx, my, t) then env.color(66, 133, 117) else env.color(25, 49, 54, 230) end
    env.rect(t.x, t.y, t.w, t.h)
    env.color(255, 150, 60) env.rect(t.x, t.y + t.h - 3, t.w, 3)
    buttonText("SPAWN MENU", t, 245, 215, 120)
    return
  end
  local L = menuLayout(width, height)
  local k = env.fontScale and env.fontScale() or 1
  -- panel and title bar
  env.color(10, 16, 20, 230)
  env.rect(L.x, L.y, L.w, L.h)
  env.color(25, 49, 54)
  env.rect(L.x, L.y, L.w, 52)
  env.color(245, 215, 120)
  env.rect(L.x, L.y + 52, L.w, 2)
  if side then
    leftText("PLAYER 2 - SPAWN MENU", L.x + 20, L.y + 18, 2, 255, 170, 90)
    local c = L.close
    if inside(mx, my, c) then env.color(170, 70, 60) else env.color(60, 40, 40) end
    env.rect(c.x, c.y, c.w, c.h)
    buttonText("X", c, 245, 245, 238)
  else
    leftText("LUA 3D ENGINE MOD - SPAWN MENU", L.x + 20, L.y + 16, 3, 245, 215, 120)
  end
  -- left: tabs
  for _, b in ipairs(L.tabs) do
    local on = M.menuTab == b.tab.id
    if on then env.color(66, 133, 117) elseif inside(mx, my, b) then env.color(40, 72, 70) else env.color(24, 36, 40) end
    env.rect(b.x, b.y, b.w, b.h)
    if on then env.color(245, 215, 120) env.rect(b.x, b.y + b.h - 3, b.w, 3) end
    buttonText(b.tab.label, b, on and 255 or 190, on and 255 or 200, on and 245 or 200)
  end
  env.color(16, 26, 30)
  env.rect(L.left.x - 6, L.left.y, L.left.w + 12, L.left.h)
  -- the grid: a colour chip (the prop's colour) and its name
  for _, b in ipairs(L.items) do
    local hot = inside(mx, my, b)
    if hot then env.color(66, 133, 117) else env.color(30, 45, 49) end
    env.rect(b.x, b.y, b.w, b.h)
    local c = b.item.color or { 150, 150, 158 }
    env.color(c[1], c[2], c[3])
    env.rect(b.x + 10, b.y + 12, 28, b.h - 24)
    env.color(0, 0, 0, 90)
    env.rect(b.x + 10, b.y + b.h - 16, 28, 4)
    local tb = { x = b.x + 44, y = b.y, w = b.w - 50, h = b.h }
    buttonText(b.item.label, tb, 245, 245, 238)
  end
  -- right column: tools and toolgun modes
  env.color(16, 26, 30)
  env.rect(L.right.x, L.right.y, L.right.w, L.right.h)
  leftText("TOOLS", L.right.x + 10, L.toolsLabelY, 2, 170, 213, 201)
  for _, b in ipairs(L.tools) do
    if M.tool == b.tool.id then env.color(70, 110, 150)
    elseif inside(mx, my, b) then env.color(66, 133, 117)
    else env.color(30, 45, 49) end
    env.rect(b.x, b.y, b.w, b.h)
    buttonText(b.tool.label, b, 245, 245, 238)
  end
  leftText("TOOLGUN MODE", L.right.x + 10, L.modesLabelY, 2, 170, 213, 201)
  local shown -- (the mode whose help is in the box: under the mouse, else the chosen one)
  for _, b in ipairs(L.modes) do
    local chosen = M.mode == b.mode.id
    local hot = inside(mx, my, b)
    if hot then shown = b.mode end
    if chosen and M.tool == "toolgun" then env.color(70, 110, 150)
    elseif hot then env.color(66, 133, 117)
    else env.color(30, 45, 49) end
    env.rect(b.x, b.y, b.w, b.h)
    if chosen then env.color(245, 215, 120) env.rect(b.x, b.y, 4, b.h) end
    local scale = b.h >= 26 and 2 or 1.5
    leftText(b.mode.label, b.x + 14, b.y + (b.h - 5 * scale * k) / 2, scale, 245, 245, 238)
  end
  shown = shown or modeById(M.mode)
  local hb = L.help
  env.color(24, 40, 44)
  env.rect(hb.x, hb.y, hb.w, hb.h)
  leftText(shown.label, hb.x + 10, hb.y + 8, 2, 245, 215, 120)
  local n = math.max(10, math.floor((hb.w - 20) / (6 * k)))
  for i, line in ipairs(wrapWords(shown.help, n)) do
    if i > 6 then break end
    leftText(line, hb.x + 10, hb.y + 26 + (i - 1) * 11 * k, 1.5, 200, 215, 215)
  end
  -- keys
  if side then
    leftText("CLICK A PROP: IT SPAWNS WHERE PLAYER 1 LOOKS. A TOOL: PLAYER 1 HOLDS IT.",
      L.x + 20, L.y + L.h - 26, 1.5, 190, 200, 200)
    return
  end
  leftText("CLICK A PROP: IT SPAWNS WHERE YOU LOOK.  CLICK A TOOL OR MODE TO HOLD IT.",
    L.x + 20, L.y + L.h - 50, 2, 190, 200, 200)
  leftText("Q CLOSE   Z UNDO   E PRESS BUTTON   1 - 7 WEAPONS", L.x + 20, L.y + L.h - 28, 2, 190, 200, 200)
end

function M.drawHud(width, height)
  local y = height - 96
  -- a blast close by: the screen flashes
  local flash = FX and FX.flash() or 0
  if flash > 0.01 then
    env.color(255, 226, 170, math.floor(230 * flash))
    env.rect(0, 0, width, height)
  end
  if M.tool then
    local text
    if M.tool == "toolgun" then
      local mode = modeById(M.mode)
      text = "TOOLGUN: " .. mode.label .. "   " .. mode.help
      if placer.PLACING[mode.id] then text = text .. "   G GRID: " .. (M.gridSnap and "ON" or "OFF") end
    else
      local tool = toolById(M.tool)
      text = "TOOL: " .. tool.label .. "   " .. tool.help
      if tool.id == "physgun" then text = text .. "   HOLD E: TURN IT" end
    end
    env.debugText(text, math.floor(width * 0.5 - #text * 4), y, 150, 220, 255)
  elseif not M.menuOpen then
    env.debugText("Q  SPAWN MENU (LUA 3D ENGINE MOD)", 12, height - 64, 235, 235, 235)
  end
  local se = M.seat and M.seat.entity
  if se and se.item.seat == "driver" and (se.planeBuild or 0) > 0 then
    -- the AIRPLANE MODE CONTROL button (only on a build with a propeller wired to an engine)
    local on = M.seat.planeControl
    local ready = se.planeBuild >= 1
    local label = not ready and "BUILDING AIRPLANE MODE CONTROL..." or
      (on and "AIRPLANE MODE CONTROL: ON" or "AIRPLANE MODE CONTROL: OFF")
    local hint = not ready and "" or (on and "M: OFF   (E LOCKED)" or "M: ON   E: GET OUT")
    local bw = (math.max(#label, #hint) * 8 + 24)
    local grow = math.min(1, se.planeBuild * 3)
    local cw = math.floor(bw * grow)
    local bx, by = math.floor(width * 0.5 - cw * 0.5), y - 70
    local pulse = on and (0.75 + 0.25 * math.sin(clock * 6)) or 1
    env.color(on and math.floor(40 * pulse) or 30, on and math.floor(120 * pulse) or 34, on and math.floor(60 * pulse) or 40, 225)
    env.rect(bx, by, cw, 40)
    -- hazard stripes along the top and bottom
    for sx = 0, cw - 1, 16 do
      env.color(240, 200, 40, 230) env.rect(bx + sx, by, math.min(8, cw - sx), 3) env.rect(bx + sx, by + 37, math.min(8, cw - sx), 3)
    end
    if not ready then
      env.color(120, 200, 255, 230)
      env.rect(bx, by + 33, math.floor(cw * se.planeBuild), 3)
    end
    if grow >= 1 then
      env.debugText(label, math.floor(width * 0.5 - #label * 4), by + 8, on and 140 or 255, 255, on and 160 or 220)
      env.debugText(hint, math.floor(width * 0.5 - #hint * 4), by + 22, 210, 210, 210)
    end
  end
  if M.seat and M.seat.aircraft then
    local g = M.seat.entity.group
    local text = string.format("POWER %d%%   SPEED %d M/S   HEIGHT %d M", math.floor(drive.power * 100 + 0.5),
      math.floor(math.sqrt(g.vx * g.vx + g.vy * g.vy + g.vz * g.vz) + 0.5), math.floor(math.max(0, g.py - (env.groundAt(g.px, g.pz) or 0))))
    env.debugText(text, math.floor(width * 0.5 - #text * 4), y + 22, 150, 220, 255)
  end
  if message and messageTime > 0 then
    env.debugText(message, math.floor(width * 0.5 - #message * 4), y - 22, 255, 235, 140)
  end
end

-- ---------- multiplayer: one shared world ----------
-- The host's props are the real ones. The host sends them to the players
-- (M.netSnapshot); a player keeps copies that only move where the host says
-- (M.netApply, M.netSmooth). What a player does to props (spawn, physgun,
-- toolgun, undo, E) goes to the host as an action (M.netSend), and the host
-- does it for them, aiming along their view (M.netRun).
M.net = { nextId = 0, peers = {}, seq = 0 }
local NET_FIELDS = { wheel = { "spin" }, propeller = { "spin" }, motor = { "spin" }, hinge = { "spin" },
  engine = { "spin" }, thruster = { "spin", "level" }, tank = { "turret", "gun", "trackL", "trackR", "recoil" },
  hovercraft = { "fan", "lift" }, conveyor = { "belt" } }

-- a player: send one action, with where they look from and to
function M.netSend(action, arg)
  if not M.netClient then return end
  local o, d = env.ray()
  M.netClient(string.format("%s|%s|%.2f,%.2f,%.2f,%.4f,%.4f,%.4f,%.3f", action, arg or "",
    o[1], o[2], o[3], d[1], d[2], d[3], env.camera.yaw))
end

netUseTool = function(pressed, released, rightPressed)
  local feedback = pressed or rightPressed
  if M.tool == "physgun" then
    if pressed then M.netSend("grab") M.netHolding = true end
    if M.netHolding and not pressed and not released and clock - (M.net.lastHold or 0) >= 0.05 then
      M.net.lastHold = clock
      M.netSend("hold")
    end
    if released and M.netHolding then M.netHolding = false M.netSend("drop") end
    if rightPressed then M.netSend("freeze") end
    feedback = false
  elseif M.tool == "toolgun" and (pressed or rightPressed) then
    M.netSend("tool", M.mode .. ":" .. (pressed and "L" or "R"))
  end
  if feedback then
    -- the beam, to what you hit here
    local _, t, o, d, world = aimed(40)
    if t then zapAt(o[1] + d[1] * t, o[2] + d[2] * t, o[3] + d[3] * t)
    elseif world then zapAt(world[2], world[3], world[4]) end
  end
end

local function itemById(id)
  for _, item in ipairs(ITEMS) do if item.id == id then return item end end
end

-- host: do it as that player would (their aim, their tool, their picks)
local function runAs(st, o, d, yaw, fn)
  local realRay, realCam = env.ray, env.camera
  local saved = { pick, held, ropePick, M.jointPick, M.tool, M.mode, message, messageTime, zap, zapTime }
  env.ray = function() return o, d end
  env.camera = setmetatable({ yaw = yaw }, { __index = realCam })
  pick, held, ropePick, M.jointPick, message = st.pick, st.hold, st.rope, st.joint, nil
  local ok, err = pcall(fn)
  st.pick, st.hold, st.rope, st.joint = pick, held, ropePick, M.jointPick
  local reply = message
  env.ray, env.camera = realRay, realCam
  pick, held, ropePick, M.jointPick, M.tool, M.mode, message, messageTime, zap, zapTime =
    saved[1], saved[2], saved[3], saved[4], saved[5], saved[6], saved[7], saved[8], saved[9], saved[10]
  -- what they removed may have been yours
  if pick and pick.gone then pick = nil end
  if held and held.entity.gone then held = nil end
  if ropePick and ropePick[1] and ropePick[1].gone then ropePick = nil end
  if not ok then io.stderr:write("multiplayer action failed: ", tostring(err), "\n") end
  return reply
end

-- host: one action from player `id` (text from M.netSend); returns a message for them
function M.netRun(id, text, where)
  local action, arg, nums = text:match("^(%a+)|([%w_:]*)|([^|]+)$")
  if not action then return end
  local v = {}
  for n in nums:gmatch("[^,]+") do v[#v + 1] = tonumber(n) end
  if #v ~= 7 then return end
  for i = 1, 7 do if not v[i] or v[i] ~= v[i] or math.abs(v[i]) > 100000 then return end end
  local dl = math.sqrt(v[4] * v[4] + v[5] * v[5] + v[6] * v[6])
  if dl < 0.5 then return end
  -- (their eyes must be near where they are)
  if where and (v[1] - where[1]) ^ 2 + (v[3] - where[3]) ^ 2 > 36 then return end
  local o, d = { v[1], v[2], v[3] }, { v[4] / dl, v[5] / dl, v[6] / dl }
  local st = M.net.peers[id] or { spawns = {} }
  M.net.peers[id] = st
  st.seen = clock
  local reply
  if action == "hold" then
    if st.hold then st.hold.ray, st.hold.t = { o, d }, clock end
    return
  elseif action == "drop" then
    st.hold, remoteHolds[id] = nil, nil
    return
  elseif action == "spawn" then
    local item = itemById(arg)
    if not item then return end
    if #M.entities >= 400 then return "TOO MANY PROPS IN THIS WORLD" end
    local before = #spawnOrder
    reply = runAs(st, o, d, v[7], function() M.spawn(item) end)
    if #spawnOrder > before then
      local e = table.remove(spawnOrder)
      e.owner = id
      st.spawns[#st.spawns + 1] = e
    end
  elseif action == "undo" then
    local e
    repeat e = table.remove(st.spawns) until not e or not e.gone
    if not e then return "NOTHING TO UNDO" end
    removeEntity(e)
    return "UNDONE: " .. e.item.label
  elseif action == "grab" or action == "freeze" then
    reply = runAs(st, o, d, v[7], function()
      M.tool = "physgun"
      useTool(action == "grab", false, action == "freeze")
    end)
  elseif action == "tool" then
    local mode, side = arg:match("^([%w_]+):([LR])$")
    if not mode or not modeById(mode) then return end
    reply = runAs(st, o, d, v[7], function()
      M.tool, M.mode = "toolgun", mode
      useToolgun(side == "L", side == "R")
    end)
  elseif action == "use" then
    reply = runAs(st, o, d, v[7], function()
      local e = aimed(3.5)
      if not e then return end
      if e.kind == "button" then
        e.on = not e.on
        say(e.on and "BUTTON ON" or "BUTTON OFF", 1)
      elseif e.kind == "barrel" then
        if not e.fuse then
          e.fuse, e.fuseMax = 3, 3
          say("FUSE LIT!  RUN!", 2.5)
          M.playSound("fuse", e.x, e.y, e.z)
        end
      elseif powered(e) and e.kind ~= "propeller" then
        for _, w in ipairs(wires) do if w.engine == e then say("THIS " .. e.item.label .. " IS WIRED: USE ITS BUTTON") return end end
        e.on = not e.on
        say(e.item.label .. (e.on and " ON" or " OFF"), 1)
      end
    end)
  end
  if st.hold then
    st.hold.ray, st.hold.t = { o, d }, clock
    remoteHolds[id] = st.hold
  else
    remoteHolds[id] = nil
  end
  return reply
end

-- host: let go of what players hold when they stop sending (they left)
function M.netForget(now)
  for id, h in pairs(remoteHolds) do
    if clock - (h.t or 0) > 1 then
      remoteHolds[id] = nil
      if M.net.peers[id] then M.net.peers[id].hold = nil end
    end
  end
end

local function toQuat(m)
  local tr = m[1] + m[5] + m[9]
  local w, x, y, z
  if tr > 0 then
    local s = math.sqrt(tr + 1) * 2
    w, x, y, z = 0.25 * s, (m[8] - m[6]) / s, (m[3] - m[7]) / s, (m[4] - m[2]) / s
  elseif m[1] > m[5] and m[1] > m[9] then
    local s = math.sqrt(1 + m[1] - m[5] - m[9]) * 2
    w, x, y, z = (m[8] - m[6]) / s, 0.25 * s, (m[2] + m[4]) / s, (m[3] + m[7]) / s
  elseif m[5] > m[9] then
    local s = math.sqrt(1 + m[5] - m[1] - m[9]) * 2
    w, x, y, z = (m[3] - m[7]) / s, (m[2] + m[4]) / s, 0.25 * s, (m[6] + m[8]) / s
  else
    local s = math.sqrt(1 + m[9] - m[1] - m[5]) * 2
    w, x, y, z = (m[4] - m[2]) / s, (m[3] + m[7]) / s, (m[6] + m[8]) / s, 0.25 * s
  end
  if w < 0 then w, x, y, z = -w, -x, -y, -z end
  return w, x, y, z
end

-- host: every prop as one line of text, and the ropes / wires as lines
function M.netSnapshot()
  local list = {}
  for _, e in ipairs(M.entities) do
    if not e.netId then
      M.net.nextId = M.net.nextId + 1
      e.netId = M.net.nextId
    end
    local w, x, y, z = toQuat(e.rot)
    local extra = {}
    if e.kind == "cube" then
      local c = e.item.color
      extra = { string.format("%.3f", e.item.size[1]), c[1], c[2], c[3] }
    elseif e.kind == "balloon" then
      extra = { e.tintIndex or 1 }
    end
    for _, f in ipairs(NET_FIELDS[e.kind] or {}) do extra[#extra + 1] = string.format("%.2f", tonumber(e[f]) or 0) end
    local p = e.paint
    -- (flags: 1 on, 2 frozen; last: the prop its weld group is named after)
    local g = e.group
    local first = g.members[1]
    if first and not first.netId then
      M.net.nextId = M.net.nextId + 1
      first.netId = M.net.nextId
    end
    list[#list + 1] = { id = e.netId, text = string.format("%d,%s,%.2f,%.2f,%.2f,%.3f,%.3f,%.3f,%.3f,%.2f,%d,%s,%s,%d",
      e.netId, e.kind, e.x, e.y, e.z, w, x, y, z, e.size or 1, (e.on and 1 or 0) + (g.frozen and 2 or 0),
      p and string.format("%02x%02x%02x", p[1], p[2], p[3]) or "-", table.concat(extra, ":"),
      first and first.netId or e.netId) }
  end
  local lines = {}
  local function add(kind, a, b, on)
    lines[#lines + 1] = string.format("%s,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%d", kind, a[1], a[2], a[3], b[1], b[2], b[3],
      on and 1 or 0)
  end
  for _, r in ipairs(ropes) do
    local _, ax, ay, az, bx, by, bz = ropeLength(r)
    add("r", { ax, ay, az }, { bx, by, bz }, true)
  end
  for _, s in ipairs(shafts) do
    add("s", { toWorld(s.engine, 0, s.engine.hy, 0) }, { toWorld(s.propeller, 0, 0, 0) }, s.propeller.on)
  end
  for _, w in ipairs(wires) do
    add("w", { toWorld(w.button, 0, w.button.hy, 0) }, { toWorld(w.engine, 0, w.engine.hy, 0) }, w.button.on)
  end
  return list, lines
end

local SPECIAL = { light = LIGHT_ITEM, wheel = WHEEL_ITEM, propeller = PROPELLER_ITEM, thruster = THRUSTER_ITEM, hinge = HINGE_ITEM,
  motor = MOTOR_ITEM }

-- player: the host's props, one line each (see M.netSnapshot)
function M.netApply(text)
  local f = {}
  for part in (text .. ","):gmatch("([^,]*),") do f[#f + 1] = part end
  if #f < 13 then return end
  local id, kind = tonumber(f[1]), f[2]
  local n = {}
  for i = 3, 10 do n[i] = tonumber(f[i]) if not n[i] or n[i] ~= n[i] or math.abs(n[i]) > 100000 then return end end
  if not id or not kind:match("^[%w_]+$") then return end
  local extra = {}
  for part in f[13]:gmatch("[^:]+") do extra[#extra + 1] = tonumber(part) or 0 end
  M.mirror = M.mirror or {}
  local e = M.mirror[id]
  if e and e.kind ~= kind then removeEntity(e) e = nil end
  if not e then
    local item = SPECIAL[kind] or itemById(kind)
    local k = 1
    if kind == "cube" then
      local s = extra[1] or 0.5
      item = { id = "cube", label = "CUBE", size = { s, s, s }, color = { extra[2] or 200, extra[3] or 200, extra[4] or 200 },
        mass = s * s * s * PHYS_DENSITY }
      k = 5
    end
    if not item then return end
    e = makeEntity(item, n[3], n[4], n[5], 0)
    if not e then return end
    e.netId, e.netFields = id, k
    if kind == "balloon" then
      e.tintIndex = extra[1] or 1
      e.tint = BALLOON_COLORS[e.tintIndex] or e.tint
      e.netFields = 2
    end
    M.entities[#M.entities + 1] = e
    local g = newGroup(e)
    g.frozen, g.mirror = true, true
    M.mirror[id] = e
    e.netQ = { n[6], n[7], n[8], n[9] }
    quatMatrixInto(e.rot, n[6], n[7], n[8], n[9])
  end
  local size = n[10]
  if size > 0.1 and math.abs(size - (e.size or 1)) > 0.005 then
    local k = size / e.size
    e.size = size
    e.hx, e.hy, e.hz = e.hx * k, e.hy * k, e.hz * k
    if e.radius then e.radius = e.radius * k end
    if e.span then e.span = e.span * k end
    if e.model then e.scale = e.scale * k end
    e.samples = samplePoints(e)
  end
  e.netTo = { n[3], n[4], n[5], n[6], n[7], n[8], n[9] }
  local flags = tonumber(f[11]) or 0
  e.on = flags % 2 == 1
  e.netFrozen = flags >= 2
  e.netGroup = tonumber(f[14])
  if f[12] ~= "-" and #f[12] == 6 then
    e.paint = { tonumber(f[12]:sub(1, 2), 16), tonumber(f[12]:sub(3, 4), 16), tonumber(f[12]:sub(5, 6), 16) }
  else
    e.paint = nil
  end
  local fields = NET_FIELDS[kind]
  if fields then
    for i, name in ipairs(fields) do e[name] = extra[(e.netFields or 1) - 1 + i] or 0 end
  end
  e.netSeen = M.net.seq
end

-- player: a full list from the host ended: what was not in it is gone
function M.netKeepOnly(ids)
  if not M.mirror then return end
  for id, e in pairs(M.mirror) do
    if not ids[id] then removeEntity(e) end
  end
end

-- player: glide the copies to where the host says
function M.netSmooth(dt)
  if not M.mirror then return end
  local k = math.min(1, dt * 15)
  for _, e in pairs(M.mirror) do
    local t = e.netTo
    if t then
      local dx, dy, dz = t[1] - e.x, t[2] - e.y, t[3] - e.z
      local q = e.netQ
      if dx * dx + dy * dy + dz * dz > 9 then
        e.x, e.y, e.z = t[1], t[2], t[3]
        q[1], q[2], q[3], q[4] = t[4], t[5], t[6], t[7]
      else
        e.x, e.y, e.z = e.x + dx * k, e.y + dy * k, e.z + dz * k
        local s = (q[1] * t[4] + q[2] * t[5] + q[3] * t[6] + q[4] * t[7]) < 0 and -1 or 1
        for i = 1, 4 do q[i] = q[i] + (t[i + 3] * s - q[i]) * k end
        local l = math.sqrt(q[1] * q[1] + q[2] * q[2] + q[3] * q[3] + q[4] * q[4])
        for i = 1, 4 do q[i] = q[i] / l end
      end
      quatMatrixInto(e.rot, q[1], q[2], q[3], q[4])
      e.yaw = math.atan2(e.rot[3], e.rot[9])
      local g = e.group
      g.px, g.py, g.pz = e.x, e.y, e.z
    end
  end
end

-- player: the host's ropes and wires (just lines to draw)
function M.netSetLines(text)
  local lines = {}
  for rec in text:gmatch("[^;]+") do
    local kind, a, b, c, d, e, f, on = rec:match("^(%a),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([^,]+),([01])$")
    a, b, c, d, e, f = tonumber(a), tonumber(b), tonumber(c), tonumber(d), tonumber(e), tonumber(f)
    if kind and a and b and c and d and e and f then lines[#lines + 1] = { kind, { a, b, c }, { d, e, f }, on == "1" } end
  end
  M.netLines = lines
end

function M.netSay(text) say(text, 2) end

-- host hand-over: this player is the host now. The copies become real props
-- again: welded together as the host had them, frozen ones stay frozen.
-- (Ropes, wires and hinges were only lines here: they are not rebuilt.)
function M.netBecomeHost()
  M.netClient, M.netHolding, M.netLines = nil, false, nil
  local byGroup, top = {}, 0
  for _, e in ipairs(M.entities) do
    if e.netId then top = math.max(top, e.netId) end
    local g = e.group
    g.mirror = nil
    g.frozen = e.netFrozen or false
    e.netTo, e.netQ = nil, nil
    -- (where the copy is now: the body starts there)
    g.px, g.py, g.pz = e.x, e.y, e.z
    rebuildBody(g)
    local key = e.netGroup
    if key then
      local first = byGroup[key]
      if first then weld(first, e) else byGroup[key] = e end
    end
    wake(e.group)
  end
  M.net.nextId = math.max(M.net.nextId, top)
  M.net.peers = {}
  M.mirror = nil
end

-- leaving a game: back to your own (empty) world
function M.netLeave()
  M.netClient, M.netHolding, M.netLines = nil, false, nil
  if M.mirror then M.clearAll() end
  M.mirror = nil
  M.net.peers = {}
end

function M.init(options)
  env = options
  M.sortFar = dofile((env.dir or "./") .. "weapon/depth_sort.lua") -- (farthest first, fast)
  FX = dofile((env.dir or "./") .. "weapon/explosion_fx.lua")
  FX.init(env)
  M.fx = FX
  if env.objLib then
    local ok, mesh = pcall(env.objLib.load, env.dir .. "assets/model/engine/engine.obj",
      { size = 0.27, centreX = 0, centreZ = 0, floorY = 0 })
    if ok and mesh then
      local mn, mx = { 1e9, 1e9, 1e9 }, { -1e9, -1e9, -1e9 }
      for _, job in ipairs({ "static", "spinX", "pump", "piston", "rope1", "rope2" }) do
        for _, part in ipairs(mesh[job]) do
          for _, f in ipairs(part.faces) do
            for _, q in ipairs(f.pts) do
              for k = 1, 3 do mn[k] = math.min(mn[k], q[k]) mx[k] = math.max(mx[k], q[k]) end
            end
          end
        end
      end
      engineMesh = mesh
      engineMid = { (mn[1] + mx[1]) / 2, (mn[2] + mx[2]) / 2, (mn[3] + mx[3]) / 2 }
      engineHalf = { (mx[1] - mn[1]) / 2, (mx[2] - mn[2]) / 2, (mx[3] - mn[3]) / 2 }
    end
  end
  engineHalf = engineHalf or { 0.5, 0.4, 0.5 }
  -- the plane's propeller, for toolgun propellers
  local pm = env.planeModel
  if pm and pm.prop and #pm.prop > 0 and pm.propCentre and (pm.propRadius or 0) > 0 then
    local zmin, zmax = math.huge, -math.huge
    for _, f in ipairs(pm.prop) do
      for _, q in ipairs(f.pts) do zmin, zmax = math.min(zmin, q[3]), math.max(zmax, q[3]) end
    end
    propMesh = { faces = pm.prop, centre = pm.propCentre, radius = pm.propRadius,
      zmid = (zmin + zmax) / 2, halfDepth = (zmax - zmin) / 2 }
  end
end

return M
