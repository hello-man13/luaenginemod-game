-- Physics cubes: loose (not anchored) cubes that fall, tumble, rotate,
-- bounce off the ground, the world's blocks and each other, and come to rest.
--
-- How it stays fast with thousands of cubes:
--  * cube state lives in one flat FFI array (no Lua tables per cube);
--  * a cube that has stopped moving goes to sleep and costs nothing until
--    something hits it, pushes it, or takes away what it was resting on;
--  * only nearby cubes are tested against each other (a grid of 1 m cells);
--  * a cube's spin resistance is the same around every axis, so turning
--    pushes into spin is just a multiply (no matrices per contact).

local ffi = require("ffi")
pcall(ffi.cdef, [[
typedef struct {
  double x, y, z, vx, vy, vz;
  double qw, qx, qy, qz;      // rotation (quaternion)
  double wx, wy, wz;          // spin (radians per second, world axes)
  double m[9];                // rotation as a matrix (columns = the cube's x, y, z axes)
  float h, invMass, invI, still;
  int32_t asleep;
  uint8_t r, g, b, a;
} PhysCube;
]])

local phys = {}
phys.gravity = 18          -- same pull as the player's
phys.capacity = 0
phys.count = 0
phys.bodies = nil
phys.substeps = 1
phys.iterations = 8
phys.friction = 0.9
phys.bounce = 0.15
phys.awakeCount = 0
phys.contactCount = 0

local sqrt, floor, abs, max, min = math.sqrt, math.floor, math.abs, math.max, math.min

function phys.reserve(n)
  if n <= phys.capacity then return end
  local cap = max(n, phys.capacity * 2, 256)
  local fresh = ffi.new("PhysCube[?]", cap)
  if phys.bodies and phys.count > 0 then ffi.copy(fresh, phys.bodies, ffi.sizeof("PhysCube") * phys.count) end
  phys.bodies, phys.capacity = fresh, cap
end

local function updateMatrix(b)
  local w, x, y, z = b.qw, b.qx, b.qy, b.qz
  local m = b.m
  m[0] = 1 - 2 * (y * y + z * z); m[1] = 2 * (x * y + w * z); m[2] = 2 * (x * z - w * y)
  m[3] = 2 * (x * y - w * z); m[4] = 1 - 2 * (x * x + z * z); m[5] = 2 * (y * z + w * x)
  m[6] = 2 * (x * z + w * y); m[7] = 2 * (y * z - w * x); m[8] = 1 - 2 * (x * x + y * y)
end

-- Adds a cube. size = edge length (m). Returns its number.
function phys.add(x, y, z, size, r, g, bl, opts)
  opts = opts or {}
  phys.reserve(phys.count + 1)
  local b = phys.bodies[phys.count]
  phys.count = phys.count + 1
  b.x, b.y, b.z = x, y, z
  b.vx, b.vy, b.vz = opts.vx or 0, opts.vy or 0, opts.vz or 0
  b.wx, b.wy, b.wz = opts.wx or 0, opts.wy or 0, opts.wz or 0
  -- rotation: around an axis by an angle
  local ax, ay, az, angle = opts.ax or 0, opts.ay or 1, opts.az or 0, opts.angle or 0
  local al = sqrt(ax * ax + ay * ay + az * az)
  if al < 1e-9 then ax, ay, az, al = 0, 1, 0, 1 end
  local s = math.sin(angle * 0.5) / al
  b.qw, b.qx, b.qy, b.qz = math.cos(angle * 0.5), ax * s, ay * s, az * s
  updateMatrix(b)
  b.h = size * 0.5
  local mass = size * size * size * 400 -- (wood-ish; only ratios matter)
  b.invMass = 1 / mass
  b.invI = 6 / (mass * size * size)
  b.still = 0
  b.asleep = opts.asleep and 1 or 0
  b.r, b.g, b.b, b.a = r, g, bl, 255
  phys.sleepDirty = true
  return phys.count - 1
end

function phys.clear()
  phys.count = 0
  phys.sleepDirty = true
end

---------------------------------------------------------------- grid
-- Cubes are put in buckets by their 1 m cell (a hashed, fixed-size table:
-- two cells sharing a bucket only means a few extra distance checks).

local CELL = 1.0
local BUCKETS = 65536
local MASK = BUCKETS - 1
local bxor, band = bit.bxor, bit.band
local function bucketOf(ix, iy, iz)
  return band(bxor(ix * 73856093, iy * 19349663, iz * 83492791), MASK)
end

local awakeHead = ffi.new("int32_t[?]", BUCKETS)
local awakeStamp = ffi.new("int32_t[?]", BUCKETS)
local sleepHead = ffi.new("int32_t[?]", BUCKETS)
local sleepStamp = ffi.new("int32_t[?]", BUCKETS)
local nextAwake, nextSleep = nil, nil
local gridStamp, sleepGridStamp = 0, 0
local awakeList = {}

local function ensureLinks()
  if not nextAwake or ffi.sizeof(nextAwake) < 4 * phys.capacity then
    nextAwake = ffi.new("int32_t[?]", phys.capacity)
    nextSleep = ffi.new("int32_t[?]", phys.capacity)
    phys.sleepDirty = true
  end
end

local function rebuildSleepGrid()
  sleepGridStamp = sleepGridStamp + 1
  local bodies = phys.bodies
  for i = 0, phys.count - 1 do
    local b = bodies[i]
    if b.asleep ~= 0 then
      local k = bucketOf(floor(b.x / CELL), floor(b.y / CELL), floor(b.z / CELL))
      if sleepStamp[k] ~= sleepGridStamp then sleepStamp[k] = sleepGridStamp sleepHead[k] = -1 end
      nextSleep[i] = sleepHead[k]
      sleepHead[k] = i
    end
  end
  phys.sleepDirty = false
end

local function rebuildAwakeGrid()
  gridStamp = gridStamp + 1
  local bodies = phys.bodies
  local n = 0
  for i = 0, phys.count - 1 do
    local b = bodies[i]
    if b.asleep == 0 then
      n = n + 1
      awakeList[n] = i
      local k = bucketOf(floor(b.x / CELL), floor(b.y / CELL), floor(b.z / CELL))
      if awakeStamp[k] ~= gridStamp then awakeStamp[k] = gridStamp awakeHead[k] = -1 end
      nextAwake[i] = awakeHead[k]
      awakeHead[k] = i
    end
  end
  for k = n + 1, #awakeList do awakeList[k] = nil end
  phys.awakeCount = n
  return n
end

-- Wakes a cube, and every sleeping cube resting on it (and on those...),
-- so a stack falls when its bottom is knocked away.
local wakeQueue = {}
function phys.wake(b)
  if b.asleep == 0 then return end
  b.asleep = 0
  b.still = 0
  phys.sleepDirty = true
  if not nextSleep then return end
  local bodies = phys.bodies
  local qn = 1
  wakeQueue[1] = b
  while qn > 0 do
    local cur = wakeQueue[qn]
    wakeQueue[qn] = nil
    qn = qn - 1
    local cx, cy, cz = floor(cur.x / CELL), floor(cur.y / CELL), floor(cur.z / CELL)
    for dz = -1, 1 do for dy = 0, 1 do for dx = -1, 1 do
      local k = bucketOf(cx + dx, cy + dy, cz + dz)
      if sleepStamp[k] == sleepGridStamp then
        local j = sleepHead[k]
        while j >= 0 do
          local o = bodies[j]
          if o.asleep ~= 0 then
            local reach = (o.h + cur.h) * 0.8
            if o.y > cur.y + 0.05 and abs(o.x - cur.x) < reach and abs(o.z - cur.z) < reach and
              o.y - cur.y < (o.h + cur.h) * 1.6 then
              o.asleep = 0
              o.still = 0
              qn = qn + 1
              wakeQueue[qn] = o
            end
          end
          j = nextSleep[j]
        end
      end
    end end end
  end
end

---------------------------------------------------------------- contacts

pcall(ffi.cdef, [[
typedef struct {
  int32_t a, b;              // b = -1: something that does not move
  double px, py, pz, nx, ny, nz, depth, jn, mass;
  double rax, ray, raz, rbx, rby, rbz;
  double t1x, t1y, t1z, t2x, t2y, t2z, m1, m2, j1, j2;
  int32_t slot, partner;
  double ka, kb; // how much each side gives way (the lower cube of a stack: less)
} PhysContact;
]])
local contacts = ffi.new("PhysContact[?]", 4096)
local contactCap = 4096
local nContacts = 0

-- Each cube corner remembers its last push (what it touched and how hard),
-- so the next step starts from it ("warm start": stacks stand steady).
local slotPartner, slotJn, slotJ1, slotJ2
local slotCap = 0
local function ensureSlots()
  local need = phys.capacity * 9 -- 8 corners + 1 core (see coreOverlap)
  if need <= slotCap then return end
  local p, a, b, c = ffi.new("int32_t[?]", need), ffi.new("double[?]", need), ffi.new("double[?]", need), ffi.new("double[?]", need)
  for k = 0, need - 1 do p[k] = -99 end
  if slotCap > 0 then
    ffi.copy(p, slotPartner, 4 * slotCap)
    ffi.copy(a, slotJn, 8 * slotCap) ffi.copy(b, slotJ1, 8 * slotCap) ffi.copy(c, slotJ2, 8 * slotCap)
  end
  slotPartner, slotJn, slotJ1, slotJ2, slotCap = p, a, b, c, need
end

local function addContact(a, b, px, py, pz, nx, ny, nz, depth, slot, partner)
  if nContacts >= contactCap then
    local fresh = ffi.new("PhysContact[?]", contactCap * 2)
    ffi.copy(fresh, contacts, ffi.sizeof("PhysContact") * contactCap)
    contacts, contactCap = fresh, contactCap * 2
  end
  local c = contacts[nContacts]
  nContacts = nContacts + 1
  c.a, c.b = a, b
  c.px, c.py, c.pz = px, py, pz
  c.nx, c.ny, c.nz = nx, ny, nz
  c.depth = depth
  c.slot, c.partner = slot, partner
  if slotPartner[slot] == partner then
    c.jn, c.j1, c.j2 = slotJn[slot], slotJ1[slot], slotJ2[slot]
  else
    c.jn, c.j1, c.j2 = 0, 0, 0
  end
end

local SX = { -1, 1, -1, 1, -1, 1, -1, 1 }
local SY = { -1, -1, 1, 1, -1, -1, 1, 1 }
local SZ = { -1, -1, -1, -1, 1, 1, 1, 1 }

-- corners of a inside b -> contacts with the normal from b to a.
-- mode 0: both move; 1: b is still; 2: a is still (stored the other way round)
local MARGIN = 0.02 -- contacts start this close (before touching): no jitter
local function cornersInto(ai, a, bi, b, mode)
  local am, bm = a.m, b.m
  local h, hb = a.h, b.h
  local r2 = (hb + MARGIN) * (hb + MARGIN) * 3
  -- push out through the face of b that faces a's middle (so a cube
  -- standing on another is pushed up, not sideways off its edge)
  local ox, oy, oz = a.x - b.x, a.y - b.y, a.z - b.z
  local fx = ox * bm[0] + oy * bm[1] + oz * bm[2]
  local fy = ox * bm[3] + oy * bm[4] + oz * bm[5]
  local fz = ox * bm[6] + oy * bm[7] + oz * bm[8]
  -- side by side along two directions at once (a neighbour across an
  -- edge, like in a wall): they only touch along that edge, nothing to do
  local afx, afy, afz = abs(fx), abs(fy), abs(fz)
  local far = (h + hb) * 0.85
  if (afx > far and afy > far) or (afx > far and afz > far) or (afy > far and afz > far) then
    -- (only when both stand straight the same way; turned cubes can cross edges)
    local ax_ = abs(am[0] * bm[0] + am[1] * bm[1] + am[2] * bm[2])
    local ay_ = abs(am[3] * bm[3] + am[4] * bm[4] + am[5] * bm[5])
    if ax_ > 0.995 and ay_ > 0.995 then return false end
  end
  local axis, s
  if abs(fx) >= abs(fy) and abs(fx) >= abs(fz) then axis, s = 0, fx > 0 and 1 or -1
  elseif abs(fy) >= abs(fz) then axis, s = 3, fy > 0 and 1 or -1
  else axis, s = 6, fz > 0 and 1 or -1 end
  local nx, ny, nz = bm[axis] * s, bm[axis + 1] * s, bm[axis + 2] * s
  local found = false
  for c = 1, 8 do
    local sx, sy, sz = SX[c] * h, SY[c] * h, SZ[c] * h
    local px = a.x + am[0] * sx + am[3] * sy + am[6] * sz
    local py = a.y + am[1] * sx + am[4] * sy + am[7] * sz
    local pz = a.z + am[2] * sx + am[5] * sy + am[8] * sz
    local dx, dy, dz = px - b.x, py - b.y, pz - b.z
    if dx * dx + dy * dy + dz * dz < r2 then
      local lx = dx * bm[0] + dy * bm[1] + dz * bm[2]
      local ly = dx * bm[3] + dy * bm[4] + dz * bm[5]
      local lz = dx * bm[6] + dy * bm[7] + dz * bm[8]
      local edge = hb + MARGIN
      if abs(lx) < edge and abs(ly) < edge and abs(lz) < edge then
        local l = axis == 0 and lx or (axis == 3 and ly or lz)
        local depth = hb - s * l -- below 0: a small gap still
        local slot = ai * 8 + c - 1
        if mode == 0 then addContact(ai, bi, px, py, pz, nx, ny, nz, depth, slot, bi)
        elseif mode == 1 then addContact(ai, -1, px, py, pz, nx, ny, nz, depth, slot, bi)
        else addContact(bi, -1, px, py, pz, -nx, -ny, -nz, depth, slot, bi) end
        found = true
      end
    end
  end
  return found
end

-- Every cube holds a ball as wide as the cube. If the two balls overlap,
-- the cubes are surely inside each other, even when no corner went in
-- (edge across edge, or one sunk deep into the other): push them apart along
-- the line between their middles. Cubes only resting on each other are never
-- this close, so this never fights a steady stack.
local function coreOverlap(ai, a, bi, b, mode)
  local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
  local reach = a.h + b.h
  local d2 = dx * dx + dy * dy + dz * dz
  if d2 >= reach * reach then return end
  local d = sqrt(d2)
  local nx, ny, nz
  if d > 1e-6 then nx, ny, nz = dx / d, dy / d, dz / d else nx, ny, nz = 0, 1, 0 end
  local px, py, pz = b.x + nx * b.h, b.y + ny * b.h, b.z + nz * b.h
  local depth = reach - d
  local slot = phys.capacity * 8 + ai
  if mode == 0 then addContact(ai, bi, px, py, pz, nx, ny, nz, depth, slot, bi)
  elseif mode == 1 then addContact(ai, -1, px, py, pz, nx, ny, nz, depth, slot, bi)
  else addContact(bi, -1, px, py, pz, -nx, -ny, -nz, depth, phys.capacity * 8 + bi, ai) end
end

-- corners of a inside a still box (x0..x1, y0..y1, z0..z1) of the world
local function cornersIntoAABB(ai, a, x0, y0, z0, x1, y1, z1)
  local am, h = a.m, a.h
  for c = 1, 8 do
    local sx, sy, sz = SX[c] * h, SY[c] * h, SZ[c] * h
    local px = a.x + am[0] * sx + am[3] * sy + am[6] * sz
    local py = a.y + am[1] * sx + am[4] * sy + am[7] * sz
    local pz = a.z + am[2] * sx + am[5] * sy + am[8] * sz
    if px > x0 and px < x1 and py > y0 and py < y1 and pz > z0 and pz < z1 then
      local best, nx, ny, nz = px - x0, -1, 0, 0
      local d = x1 - px if d < best then best, nx, ny, nz = d, 1, 0, 0 end
      d = py - y0 if d < best then best, nx, ny, nz = d, 0, -1, 0 end
      d = y1 - py if d < best then best, nx, ny, nz = d, 0, 1, 0 end
      d = pz - z0 if d < best then best, nx, ny, nz = d, 0, 0, -1 end
      d = z1 - pz if d < best then best, nx, ny, nz = d, 0, 0, 1 end
      addContact(ai, -1, px, py, pz, nx, ny, nz, best, ai * 8 + c - 1, -2)
    end
  end
end

local function findContacts(env)
  nContacts = 0
  ensureSlots()
  local bodies = phys.bodies
  local groundAt = env.groundAt
  local statics = env.staticGrid
  local wakeList = phys.wakeList
  for n = 1, phys.awakeCount do
    local i = awakeList[n]
    local a = bodies[i]
    local am, h = a.m, a.h
    local reach = h * 1.733
    -- the ground
    local gHere = groundAt(a.x, a.z)
    if a.y - reach < gHere + 0.3 then
      for c = 1, 8 do
        local sx, sy, sz = SX[c] * h, SY[c] * h, SZ[c] * h
        local py = a.y + am[1] * sx + am[4] * sy + am[7] * sz
        if py < gHere + 0.3 then
          local px = a.x + am[0] * sx + am[3] * sy + am[6] * sz
          local pz = a.z + am[2] * sx + am[5] * sy + am[8] * sz
          local g = groundAt(px, pz)
          if py < g + MARGIN then addContact(i, -1, px, py, pz, 0, 1, 0, g - py, i * 8 + c - 1, -1) end
        end
      end
    end
    -- the world's still blocks (walls, roof, boxes)
    if statics then
      local list = statics(a.x, a.y, a.z, reach)
      if list then
        for k = 1, #list do
          local s = list[k]
          local sh = s[4] * 0.5
          if abs(a.x - s[1]) < sh + reach and abs(a.y - s[2]) < sh + reach and abs(a.z - s[3]) < sh + reach then
            cornersIntoAABB(i, a, s[1] - sh, s[2] - sh, s[3] - sh, s[1] + sh, s[2] + sh, s[3] + sh)
          end
        end
      end
    end
    -- other cubes nearby
    local cx, cy, cz = floor(a.x / CELL), floor(a.y / CELL), floor(a.z / CELL)
    local speed2 = a.vx * a.vx + a.vy * a.vy + a.vz * a.vz + (a.wx * a.wx + a.wy * a.wy + a.wz * a.wz) * h * h
    for dz = -1, 1 do for dy = -1, 1 do for dx = -1, 1 do
      local k = bucketOf(cx + dx, cy + dy, cz + dz)
      if awakeStamp[k] == gridStamp then
        local j = awakeHead[k]
        while j >= 0 do
          if j > i then
            local b = bodies[j]
            local ex, ey, ez = b.x - a.x, b.y - a.y, b.z - a.z
            local r = (h + b.h) * 1.733
            if ex * ex + ey * ey + ez * ez < r * r then
              local before = nContacts
              cornersInto(i, a, j, b, 0)
              if nContacts - before < 3 then cornersInto(j, b, i, a, 0) end
              coreOverlap(i, a, j, b, 0)
            end
          end
          j = nextAwake[j]
        end
      end
      if sleepStamp[k] == sleepGridStamp then
        local j = sleepHead[k]
        while j >= 0 do
          local b = bodies[j]
          if b.asleep ~= 0 then
            local ex, ey, ez = b.x - a.x, b.y - a.y, b.z - a.z
            local r = (h + b.h) * 1.733
            if ex * ex + ey * ey + ez * ez < r * r then
              local before = nContacts
              cornersInto(i, a, j, b, 1)
              if nContacts - before < 3 then cornersInto(j, b, i, a, 2) end
              coreOverlap(i, a, j, b, 1)
              local onTop = b.y > a.y + h * 0.5 and abs(ex) < (h + b.h) * 0.8 and abs(ez) < (h + b.h) * 0.8
              if nContacts > before and (speed2 > 0.5 or onTop) then
                wakeList[#wakeList + 1] = j -- woken: moves from the next step
              end
            end
          end
          j = nextSleep[j]
        end
      end
    end end end
  end
  phys.contactCount = nContacts
end

---------------------------------------------------------------- solving

local function solve(dt)
  local invDt = 1 / dt
  local bodies = phys.bodies
  local mu, e = phys.friction, phys.bounce
  -- how hard a push along (dx,dy,dz) at the contact is to make
  local function massAlong(c, a, b, dx, dy, dz)
    local cx, cy, cz = c.ray * dz - c.raz * dy, c.raz * dx - c.rax * dz, c.rax * dy - c.ray * dx
    local denom = (a.invMass + a.invI * (cx * cx + cy * cy + cz * cz)) * c.ka
    if b then
      cx, cy, cz = c.rby * dz - c.rbz * dy, c.rbz * dx - c.rbx * dz, c.rbx * dy - c.rby * dx
      denom = denom + (b.invMass + b.invI * (cx * cx + cy * cy + cz * cz)) * c.kb
    end
    return 1 / denom
  end
  -- once per step: lever arms, sliding directions, and masses
  for k = 0, nContacts - 1 do
    local c = contacts[k]
    local a = bodies[c.a]
    local nx, ny, nz = c.nx, c.ny, c.nz
    c.rax, c.ray, c.raz = c.px - a.x, c.py - a.y, c.pz - a.z
    local b = nil
    if c.b >= 0 then
      b = bodies[c.b]
      c.rbx, c.rby, c.rbz = c.px - b.x, c.py - b.y, c.pz - b.z
    end
    -- two directions along the surface
    local t1x, t1y, t1z
    if abs(nx) < 0.57 then t1x, t1y, t1z = 0, nz, -ny else t1x, t1y, t1z = -nz, 0, nx end
    local tl = 1 / sqrt(t1x * t1x + t1y * t1y + t1z * t1z)
    t1x, t1y, t1z = t1x * tl, t1y * tl, t1z * tl
    c.t1x, c.t1y, c.t1z = t1x, t1y, t1z
    c.t2x, c.t2y, c.t2z = ny * t1z - nz * t1y, nz * t1x - nx * t1z, nx * t1y - ny * t1x
    -- one on top of the other: the lower one acts heavier, so the weight
    -- above goes straight down the stack instead of squashing it
    c.ka, c.kb = 1, 1
    if b and abs(ny) > 0.6 then
      if a.y < b.y then c.ka = 0.15 else c.kb = 0.15 end
    end
    c.mass = massAlong(c, a, b, nx, ny, nz)
    c.m1 = massAlong(c, a, b, t1x, t1y, t1z)
    c.m2 = massAlong(c, a, b, c.t2x, c.t2y, c.t2z)
  end
  local function apply(c, a, bi, ix, iy, iz)
    local rax, ray, raz = c.rax, c.ray, c.raz
    local im, ii = a.invMass * c.ka, a.invI * c.ka
    a.vx, a.vy, a.vz = a.vx + ix * im, a.vy + iy * im, a.vz + iz * im
    a.wx = a.wx + (ray * iz - raz * iy) * ii
    a.wy = a.wy + (raz * ix - rax * iz) * ii
    a.wz = a.wz + (rax * iy - ray * ix) * ii
    if bi >= 0 then
      local b = bodies[bi]
      local rbx, rby, rbz = c.rbx, c.rby, c.rbz
      im, ii = b.invMass * c.kb, b.invI * c.kb
      b.vx, b.vy, b.vz = b.vx - ix * im, b.vy - iy * im, b.vz - iz * im
      b.wx = b.wx - (rby * iz - rbz * iy) * ii
      b.wy = b.wy - (rbz * ix - rbx * iz) * ii
      b.wz = b.wz - (rbx * iy - rby * ix) * ii
    end
  end
  local function relative(c, a, bi)
    local rax, ray, raz = c.rax, c.ray, c.raz
    local vx = a.vx + a.wy * raz - a.wz * ray
    local vy = a.vy + a.wz * rax - a.wx * raz
    local vz = a.vz + a.wx * ray - a.wy * rax
    if bi >= 0 then
      local b = bodies[bi]
      local rbx, rby, rbz = c.rbx, c.rby, c.rbz
      vx = vx - (b.vx + b.wy * rbz - b.wz * rby)
      vy = vy - (b.vy + b.wz * rbx - b.wx * rbz)
      vz = vz - (b.vz + b.wx * rby - b.wy * rbx)
    end
    return vx, vy, vz
  end
  for k = 0, nContacts - 1 do
    local c = contacts[k]
    if c.jn ~= 0 or c.j1 ~= 0 or c.j2 ~= 0 then
      local jn, j1, j2 = c.jn, c.j1, c.j2
      apply(c, bodies[c.a], c.b, c.nx * jn + c.t1x * j1 + c.t2x * j2, c.ny * jn + c.t1y * j1 + c.t2y * j2,
        c.nz * jn + c.t1z * j1 + c.t2z * j2)
    end
  end
  for it = 1, phys.iterations do
    -- every other pass goes backwards (keeps stacks from leaning one way)
    local k0, k1, ks = 0, nContacts - 1, 1
    if it % 2 == 0 then k0, k1, ks = nContacts - 1, 0, -1 end
    for k = k0, k1, ks do
      local c = contacts[k]
      local a = bodies[c.a]
      local bi = c.b
      local nx, ny, nz = c.nx, c.ny, c.nz
      -- friction first (limited by how hard it was pressed so far)
      local vx, vy, vz = relative(c, a, bi)
      local limit = mu * c.jn
      local j1 = c.j1 - (vx * c.t1x + vy * c.t1y + vz * c.t1z) * c.m1
      local j2 = c.j2 - (vx * c.t2x + vy * c.t2y + vz * c.t2z) * c.m2
      local jl = j1 * j1 + j2 * j2
      if jl > limit * limit then
        local sc = limit / sqrt(jl)
        j1, j2 = j1 * sc, j2 * sc
      end
      local d1, d2 = j1 - c.j1, j2 - c.j2
      c.j1, c.j2 = j1, j2
      apply(c, a, bi, c.t1x * d1 + c.t2x * d2, c.t1y * d1 + c.t2y * d2, c.t1z * d1 + c.t2z * d2)
      -- then the push apart
      vx, vy, vz = relative(c, a, bi)
      local vn = vx * nx + vy * ny + vz * nz
      local target = 0
      local depth = c.depth
      if depth < 0 then target = depth * invDt -- may still close the gap, no more
      elseif vn < -2.5 then target = -e * vn end -- a hard hit bounces a little
      local j = (target - vn) * c.mass
      local old = c.jn
      local new = old + j
      if new < 0 then new = 0 end
      j = new - old
      c.jn = new
      apply(c, a, bi, nx * j, ny * j, nz * j)
    end
  end
  for k = 0, nContacts - 1 do
    local c = contacts[k]
    local slot = c.slot
    slotPartner[slot], slotJn[slot], slotJ1[slot], slotJ2[slot] = c.partner, c.jn, c.j1, c.j2
  end
  -- move out of each other (a part of the overlap each step)
  for k = 0, nContacts - 1 do
    local c = contacts[k]
    local depth = c.depth - 0.004
    if depth > 0 then
      local a = bodies[c.a]
      local wa = a.invMass
      local bi = c.b
      local wb = bi >= 0 and bodies[bi].invMass or 0
      local push = depth * 0.45 / (wa + wb)
      local nx, ny, nz = c.nx, c.ny, c.nz
      a.x, a.y, a.z = a.x + nx * push * wa, a.y + ny * push * wa, a.z + nz * push * wa
      if bi >= 0 then
        local b = bodies[bi]
        b.x, b.y, b.z = b.x - nx * push * wb, b.y - ny * push * wb, b.z - nz * push * wb
      end
    end
  end
end

---------------------------------------------------------------- stepping

local function integrate(dt, edge)
  local bodies = phys.bodies
  local g = phys.gravity
  local linDamp = 1 - min(1, 0.05 * dt)
  local angDamp = 1 - min(1, 0.6 * dt)
  for n = 1, phys.awakeCount do
    local b = bodies[awakeList[n]]
    if b.asleep == 0 then
      b.x, b.y, b.z = b.x + b.vx * dt, b.y + b.vy * dt, b.z + b.vz * dt
      if abs(b.x) > edge then b.x = edge * (b.x > 0 and 1 or -1) b.vx = -b.vx * 0.3 end
      if abs(b.z) > edge then b.z = edge * (b.z > 0 and 1 or -1) b.vz = -b.vz * 0.3 end
      if b.y < -50 then b.y = 5 b.vy = 0 end
      -- turn by the spin
      local wx, wy, wz = b.wx, b.wy, b.wz
      local qw, qx, qy, qz = b.qw, b.qx, b.qy, b.qz
      local hd = dt * 0.5
      qw, qx, qy, qz =
        qw + (-wx * qx - wy * qy - wz * qz) * hd,
        qx + (wx * qw + wy * qz - wz * qy) * hd,
        qy + (wy * qw + wz * qx - wx * qz) * hd,
        qz + (wz * qw + wx * qy - wy * qx) * hd
      local ql = 1 / sqrt(qw * qw + qx * qx + qy * qy + qz * qz)
      b.qw, b.qx, b.qy, b.qz = qw * ql, qx * ql, qy * ql, qz * ql
      updateMatrix(b)
      b.vx, b.vy, b.vz = b.vx * linDamp, b.vy * linDamp, b.vz * linDamp
      b.wx, b.wy, b.wz = wx * angDamp, wy * angDamp, wz * angDamp
      -- falling asleep when it has stopped
      local speed2 = b.vx * b.vx + b.vy * b.vy + b.vz * b.vz
      local spin2 = (b.wx * b.wx + b.wy * b.wy + b.wz * b.wz) * b.h * b.h
      if speed2 + spin2 < 0.4 then
        -- nearly still: settle (no endless creeping in a pile)
        local k = 1 - min(1, 5 * dt)
        b.vx, b.vz = b.vx * k, b.vz * k
        b.wx, b.wy, b.wz = b.wx * k, b.wy * k, b.wz * k
      end
      if speed2 < 0.05 and spin2 < 0.05 then
        b.still = b.still + dt
        if b.still > 0.35 then
          b.asleep = 1
          b.vx, b.vy, b.vz, b.wx, b.wy, b.wz = 0, 0, 0, 0, 0, 0
          phys.sleepDirty = true
        end
      else
        b.still = 0
      end
    end
  end
end

-- env: groundAt(x,z), staticGrid(x,y,z,r) -> list of {x,y,z,size} or nil,
--      pushers = list of { x,y,z, r, vx,vy,vz } (the player, the car, ...)
--      edge = how far from the middle cubes may go
function phys.step(frameDt, env)
  if phys.count == 0 then phys.awakeCount = 0 return end
  ensureLinks()
  if phys.sleepDirty then rebuildSleepGrid() end
  phys.wakeList = phys.wakeList or {}
  -- pushers (player, car) shove cubes and wake them
  if env.pushers then phys.push(env.pushers) end
  local steps = phys.substeps
  local dt = min(frameDt, 1 / 30) / steps
  for _ = 1, steps do
    if phys.sleepDirty then rebuildSleepGrid() end
    local n = rebuildAwakeGrid()
    if n == 0 then break end
    local bodies = phys.bodies
    local g = phys.gravity * dt
    for k = 1, n do
      local b = bodies[awakeList[k]]
      b.vy = b.vy - g
    end
    findContacts(env)
    solve(dt)
    integrate(dt, env.edge or 499)
    -- cubes woken by a hit join from the next step
    local wl = phys.wakeList
    for k = 1, #wl do phys.wake(bodies[wl[k]]) wl[k] = nil end
  end
end

-- Multiplayer player: the host's cube i, put where the host has it (it
-- does not move by itself here). Makes more cubes when needed.
function phys.setPose(i, x, y, z, qw, qx, qy, qz, size, r, g, bl)
  if i < 0 or i > 20000 then return end
  if i >= phys.count then
    phys.reserve(i + 1)
    for k = phys.count, i - 1 do
      local o = phys.bodies[k]
      o.x, o.y, o.z, o.h, o.qw, o.qx, o.qy, o.qz = 0, -1000, 0, 0.25, 1, 0, 0, 0
      o.asleep, o.a = 1, 255
      updateMatrix(o)
    end
    phys.count = i + 1
  end
  local b = phys.bodies[i]
  b.x, b.y, b.z = x, y, z
  local l = sqrt(qw * qw + qx * qx + qy * qy + qz * qz)
  if l < 1e-6 then qw, qx, qy, qz, l = 1, 0, 0, 0, 1 end
  b.qw, b.qx, b.qy, b.qz = qw / l, qx / l, qy / l, qz / l
  updateMatrix(b)
  b.h = size * 0.5
  b.vx, b.vy, b.vz, b.wx, b.wy, b.wz = 0, 0, 0, 0, 0, 0
  b.invMass, b.invI = 0, 0
  b.asleep, b.still = 1, 0
  b.r, b.g, b.b, b.a = r, g, bl, 255
  phys.sleepDirty = true
end

-- host hand-over: copies become real cubes again (weight back, and awake so
-- the ones that were falling go on falling; resting ones go back to sleep)
function phys.makeReal()
  for i = 0, phys.count - 1 do
    local b = phys.bodies[i]
    local size = b.h * 2
    local mass = size * size * size * 400
    b.invMass = 1 / mass
    b.invI = 6 / (mass * size * size)
    b.asleep, b.still = 0, 0
  end
  phys.sleepDirty = true
end

-- (multiplayer player) the host has this many cubes
function phys.setCount(n)
  if n >= 0 and n < phys.count then
    phys.count = n
    phys.sleepDirty = true
  end
end

-- (multiplayer player) after setPose: the lookup grid for standing on cubes
function phys.refresh()
  phys.awakeCount = 0
  if phys.count == 0 then return end
  ensureLinks()
  if phys.sleepDirty then rebuildSleepGrid() end
  rebuildAwakeGrid() -- (none awake: but the lookup needs a fresh empty grid)
end

-- Spheres (the player's body, the car) push cubes out of the way.
function phys.push(pushers)
  local bodies = phys.bodies
  for p = 1, #pushers do
    local s = pushers[p]
    local r = s.r
    local reach = r + 0.9
    local cx0, cx1 = floor((s.x - reach) / CELL), floor((s.x + reach) / CELL)
    local cy0, cy1 = floor((s.y - reach) / CELL), floor((s.y + reach) / CELL)
    local cz0, cz1 = floor((s.z - reach) / CELL), floor((s.z + reach) / CELL)
    for i = 0, phys.count - 1 do
      local b = bodies[i]
      local fx, fy, fz = floor(b.x / CELL), floor(b.y / CELL), floor(b.z / CELL)
      if fx >= cx0 and fx <= cx1 and fy >= cy0 and fy <= cy1 and fz >= cz0 and fz <= cz1 then
        -- closest point of the cube to the sphere's middle
        local m, h = b.m, b.h
        local dx, dy, dz = s.x - b.x, s.y - b.y, s.z - b.z
        local lx = dx * m[0] + dy * m[1] + dz * m[2]
        local ly = dx * m[3] + dy * m[4] + dz * m[5]
        local lz = dx * m[6] + dy * m[7] + dz * m[8]
        local qx = lx < -h and -h or (lx > h and h or lx)
        local qy = ly < -h and -h or (ly > h and h or ly)
        local qz = lz < -h and -h or (lz > h and h or lz)
        local ex, ey, ez = lx - qx, ly - qy, lz - qz
        local d2 = ex * ex + ey * ey + ez * ez
        if d2 < r * r then
          -- world direction from the sphere to the cube
          local wx = -(m[0] * ex + m[3] * ey + m[6] * ez)
          local wy = -(m[1] * ex + m[4] * ey + m[7] * ez)
          local wz = -(m[2] * ex + m[5] * ey + m[8] * ez)
          local d = sqrt(d2)
          if d < 1e-4 then wx, wy, wz, d = b.x - s.x, b.y - s.y, b.z - s.z, 1 end
          local l = sqrt(wx * wx + wy * wy + wz * wz) + 1e-9
          wx, wy, wz = wx / l, wy / l, wz / l
          if wy < 0 then wy = wy * 0.2 end -- don't push cubes into the ground
          phys.wake(b)
          -- out of the sphere, and moving at least as fast as the pusher
          local overlap = r - d
          b.x, b.y, b.z = b.x + wx * overlap, b.y + wy * overlap, b.z + wz * overlap
          local along = (s.vx or 0) * wx + (s.vy or 0) * wy + (s.vz or 0) * wz
          local now = b.vx * wx + b.vy * wy + b.vz * wz
          local want = max(along, 0) + 0.4
          if now < want then
            local add = want - now
            b.vx, b.vy, b.vz = b.vx + wx * add, b.vy + wy * add, b.vz + wz * add
            -- pushed off-centre (at the touching point): it starts to tumble
            local px = m[0] * qx + m[3] * qy + m[6] * qz
            local py = m[1] * qx + m[4] * qy + m[7] * qz
            local pz = m[2] * qx + m[5] * qy + m[8] * qz
            local k = add * 0.6 / (h * h)
            b.wx = b.wx + (py * wz - pz * wy) * k
            b.wy = b.wy + (pz * wx - px * wz) * k
            b.wz = b.wz + (px * wy - py * wx) * k
          end
        end
      end
    end
  end
end

---------------------------------------------------------------- the player

-- calls fn(b) for every cube whose cell is in the box (awake or asleep)
local function eachNear(x0, y0, z0, x1, y1, z1, fn)
  if phys.count == 0 or not nextAwake then return end
  local bodies = phys.bodies
  local seen = phys.seenStamp or 0
  for cz = floor(z0 / CELL), floor(z1 / CELL) do
    for cy = floor(y0 / CELL), floor(y1 / CELL) do
      for cx = floor(x0 / CELL), floor(x1 / CELL) do
        local k = bucketOf(cx, cy, cz)
        if awakeStamp[k] == gridStamp then
          local j = awakeHead[k]
          while j >= 0 do
            local b = bodies[j]
            if b.asleep == 0 and fn(b) then return true end
            j = nextAwake[j]
          end
        end
        if sleepStamp[k] == sleepGridStamp then
          local j = sleepHead[k]
          while j >= 0 do
            local b = bodies[j]
            if b.asleep ~= 0 and fn(b) then return true end
            j = nextSleep[j]
          end
        end
      end
    end
  end
  return false
end

local function sphereHits(b, x, y, z, r)
  local m, h = b.m, b.h
  local dx, dy, dz = x - b.x, y - b.y, z - b.z
  local lx = dx * m[0] + dy * m[1] + dz * m[2]
  local ly = dx * m[3] + dy * m[4] + dz * m[5]
  local lz = dx * m[6] + dy * m[7] + dz * m[8]
  local ex = abs(lx) - h ex = ex > 0 and ex or 0
  local ey = abs(ly) - h ey = ey > 0 and ey or 0
  local ez = abs(lz) - h ez = ez > 0 and ez or 0
  return ex * ex + ey * ey + ez * ez < r * r
end

-- For the mod (sandbox): calls fn(b, index) for every cube near the box
-- (awake or asleep). Stops when fn returns true.
function phys.query(x0, y0, z0, x1, y1, z1, fn)
  if phys.count == 0 or not nextAwake then return false end
  local bodies = phys.bodies
  for cz = floor(z0 / CELL), floor(z1 / CELL) do
    for cy = floor(y0 / CELL), floor(y1 / CELL) do
      for cx = floor(x0 / CELL), floor(x1 / CELL) do
        local k = bucketOf(cx, cy, cz)
        if awakeStamp[k] == gridStamp then
          local j = awakeHead[k]
          while j >= 0 do
            if bodies[j].asleep == 0 and fn(bodies[j], j) then return true end
            j = nextAwake[j]
          end
        end
        if sleepStamp[k] == sleepGridStamp then
          local j = sleepHead[k]
          while j >= 0 do
            if bodies[j].asleep ~= 0 and fn(bodies[j], j) then return true end
            j = nextSleep[j]
          end
        end
      end
    end
  end
  return false
end

-- The nearest cube a ray hits: index and distance (or nil)
function phys.rayHit(ox, oy, oz, dx, dy, dz, maxDist)
  local bodies = phys.bodies
  local best, bestT
  for i = 0, phys.count - 1 do
    local b = bodies[i]
    local ex, ey, ez = b.x - ox, b.y - oy, b.z - oz
    local along = ex * dx + ey * dy + ez * dz
    local h = b.h
    -- quick: is the ray anywhere near it?
    if along > -h * 2 and along < maxDist + h * 2 then
      local px, py, pz = ex - dx * along, ey - dy * along, ez - dz * along
      if px * px + py * py + pz * pz < 3 * h * h then
        local m = b.m
        local lo = { -(ex * m[0] + ey * m[1] + ez * m[2]), -(ex * m[3] + ey * m[4] + ez * m[5]),
          -(ex * m[6] + ey * m[7] + ez * m[8]) }
        local ld = { dx * m[0] + dy * m[1] + dz * m[2], dx * m[3] + dy * m[4] + dz * m[5],
          dx * m[6] + dy * m[7] + dz * m[8] }
        local t0, t1 = 0, maxDist
        for k = 1, 3 do
          if abs(ld[k]) < 1e-9 then
            if abs(lo[k]) > h then t0 = t1 + 1 break end
          else
            local a, c = (-h - lo[k]) / ld[k], (h - lo[k]) / ld[k]
            if a > c then a, c = c, a end
            t0, t1 = max(t0, a), min(t1, c)
            if t0 > t1 then break end
          end
        end
        if t0 <= t1 and (not bestT or t0 < bestT) then best, bestT = i, t0 end
      end
    end
  end
  return best, bestT
end

-- Takes cube i out (the last one moves into its place).
function phys.remove(i)
  if i < 0 or i >= phys.count then return end
  -- what rests on it falls
  if phys.bodies[i].asleep ~= 0 then phys.wake(phys.bodies[i]) end
  local last = phys.count - 1
  if i ~= last then ffi.copy(phys.bodies + i, phys.bodies + last, ffi.sizeof("PhysCube")) end
  phys.count = last
  if slotPartner then
    for k = i * 9, i * 9 + 8 do if k < slotCap then slotPartner[k] = -99 end end
    for k = last * 9, last * 9 + 8 do if k < slotCap then slotPartner[k] = -99 end end
  end
  phys.sleepDirty = true
end

-- Is a sphere (x, y, z, r) inside any cube?
function phys.sphereBlocked(x, y, z, r)
  return eachNear(x - r - 0.5, y - r - 0.5, z - r - 0.5, x + r + 0.5, y + r + 0.5, z + r + 0.5, function(b)
    return sphereHits(b, x, y, z, r)
  end)
end

-- Highest cube top under the square x +- r, z +- r that is not above maxY
-- (what you can stand on). Returns nil if none.
function phys.floorAt(x, z, r, maxY)
  local best
  eachNear(x - r - 0.5, maxY - 1.5, z - r - 0.5, x + r + 0.5, maxY + 0.5, z + r + 0.5, function(b)
    local m, h = b.m, b.h
    -- the cube's box from above (a turned cube reaches out further)
    local ext = (abs(m[0]) + abs(m[3]) + abs(m[6])) * h
    local ezt = (abs(m[2]) + abs(m[5]) + abs(m[8])) * h
    if abs(x - b.x) < ext + r and abs(z - b.z) < ezt + r then
      local top = b.y + (abs(m[1]) + abs(m[4]) + abs(m[7])) * h
      if top <= maxY and (not best or top > best) then best = top end
    end
    return false
  end)
  return best
end

---------------------------------------------------------------- drawing

local MAXV = 65536
local vertices = ffi.new("SDL_Vertex[?]", MAXV)
local indices = ffi.new("int[?]", MAXV / 4 * 6)
local depths = ffi.new("float[?]", MAXV) -- for the C# depth buffer
for q = 0, MAXV / 4 - 1 do
  local v, i = q * 4, q * 6
  indices[i], indices[i + 1], indices[i + 2] = v, v + 1, v + 2
  indices[i + 3], indices[i + 4], indices[i + 5] = v, v + 2, v + 3
end
local vcount = 0
local view
local function flush()
  if vcount > 0 then
    local raster = view.raster
    if not (raster and raster.active and raster.geometry(nil, vertices, depths, vcount, indices, vcount / 4 * 6)) then
      view.SDL.SDL_RenderGeometry(view.renderer, nil, vertices, vcount, indices, vcount / 4 * 6)
    end
    vcount = 0
  end
end

local drawOrder, drawDepth = {}, nil
local viewX, viewY, viewZ
local drawCount, drawPos = 0, 1
local bucketCount = {}
phys.drawn = 0

-- Picks the cubes in view and sorts them far to near. Call once per frame
-- (after the camera is set), then drawUntil(depth) while drawing the world.
function phys.prepareDraw(v, maxDistance)
  view = v
  drawCount, drawPos = 0, 1
  phys.drawn = 0
  local n = phys.count
  if n == 0 then return end
  if not drawDepth or ffi.sizeof(drawDepth) < 8 * n then
    drawDepth = ffi.new("double[?]", phys.capacity)
    viewX = ffi.new("double[?]", phys.capacity)
    viewY = ffi.new("double[?]", phys.capacity)
    viewZ = ffi.new("double[?]", phys.capacity)
  end
  local R, c = v.R, v.camera
  local r11, r12, r13 = R[1][1], R[1][2], R[1][3]
  local r21, r22, r23 = R[2][1], R[2][2], R[2][3]
  local r31, r32, r33 = R[3][1], R[3][2], R[3][3]
  local camX, camY, camZ = c.x, c.y, c.z
  local tanX = (v.width * 0.5) / v.focal * 1.15
  local tanY = (v.height * 0.5) / v.focal * 1.15
  local far = maxDistance or 160
  local bodies = phys.bodies
  local minD, maxD = math.huge, -math.huge
  for i = 0, n - 1 do
    local b = bodies[i]
    local dx, dy, dz = b.x - camX, b.y - camY, b.z - camZ
    local z = r13 * dx + r23 * dy + r33 * dz
    local rad = b.h * 1.733
    if z > -rad and z < far then
      local x = r11 * dx + r21 * dy + r31 * dz
      local y = r12 * dx + r22 * dy + r32 * dz
      local zz = z > 0.05 and z or 0.05
      if abs(x) < zz * tanX + rad * 1.5 and abs(y) < zz * tanY + rad * 1.5 then
        drawCount = drawCount + 1
        drawOrder[drawCount] = i
        drawDepth[i], viewX[i], viewY[i], viewZ[i] = z, x, y, z
        if z < minD then minD = z end
        if z > maxD then maxD = z end
      end
    end
  end
  if drawCount == 0 then return end
  -- far to near, in 2 cm buckets
  local scale = 50
  local buckets = floor((maxD - minD) * scale) + 1
  if buckets > 20000 then scale = 20000 / (maxD - minD + 1e-6) buckets = 20001 end
  for k = 1, buckets + 1 do bucketCount[k] = 0 end
  local keys = phys.keys or {}
  phys.keys = keys
  for k = 1, drawCount do
    local i = drawOrder[k]
    local key = floor((maxD - drawDepth[i]) * scale) + 1
    keys[k] = key
    bucketCount[key + 1] = bucketCount[key + 1] + 1
  end
  for k = 2, buckets + 1 do bucketCount[k] = bucketCount[k] + bucketCount[k - 1] end
  local sorted = phys.sorted or {}
  phys.sorted = sorted
  for k = 1, drawCount do
    local key = keys[k]
    local p = bucketCount[key] + 1
    bucketCount[key] = p
    sorted[p] = drawOrder[k]
  end
end

local FACE = { -- axis (1..3), sign
  { 1, 1 }, { 1, -1 }, { 2, 1 }, { 2, -1 }, { 3, 1 }, { 3, -1 } }

local function drawOne(b, i)
  local v = view
  local R = v.R
  local h = b.h
  local m = b.m
  local cx, cy, cz = viewX[i], viewY[i], viewZ[i]
  -- the cube's axes in view space (half size long)
  local a1x = (R[1][1] * m[0] + R[2][1] * m[1] + R[3][1] * m[2]) * h
  local a1y = (R[1][2] * m[0] + R[2][2] * m[1] + R[3][2] * m[2]) * h
  local a1z = (R[1][3] * m[0] + R[2][3] * m[1] + R[3][3] * m[2]) * h
  local a2x = (R[1][1] * m[3] + R[2][1] * m[4] + R[3][1] * m[5]) * h
  local a2y = (R[1][2] * m[3] + R[2][2] * m[4] + R[3][2] * m[5]) * h
  local a2z = (R[1][3] * m[3] + R[2][3] * m[4] + R[3][3] * m[5]) * h
  local a3x = (R[1][1] * m[6] + R[2][1] * m[7] + R[3][1] * m[8]) * h
  local a3y = (R[1][2] * m[6] + R[2][2] * m[7] + R[3][2] * m[8]) * h
  local a3z = (R[1][3] * m[6] + R[2][3] * m[7] + R[3][3] * m[8]) * h
  local hh = h * h
  local d1 = cx * a1x + cy * a1y + cz * a1z
  local d2 = cx * a2x + cy * a2y + cz * a2z
  local d3 = cx * a3x + cy * a3y + cz * a3z
  local near = 0.05
  local w2, h2, f = v.width * 0.5, v.height * 0.5, v.focal
  local sun = v.sun
  local slow = cz - h * 1.733 < near -- some corner may be behind the camera
  for face = 1, 6 do
    local axis, sign = FACE[face][1], FACE[face][2]
    local d = axis == 1 and d1 or (axis == 2 and d2 or d3)
    if sign * d + hh < 0 then -- this side faces the camera
      local nx, ny, nz, ux, uy, uz, wx, wy, wz, wnx, wny, wnz
      if axis == 1 then
        nx, ny, nz = a1x * sign, a1y * sign, a1z * sign
        ux, uy, uz, wx, wy, wz = a2x, a2y, a2z, a3x, a3y, a3z
        wnx, wny, wnz = m[0] * sign, m[1] * sign, m[2] * sign
      elseif axis == 2 then
        nx, ny, nz = a2x * sign, a2y * sign, a2z * sign
        ux, uy, uz, wx, wy, wz = a3x, a3y, a3z, a1x, a1y, a1z
        wnx, wny, wnz = m[3] * sign, m[4] * sign, m[5] * sign
      else
        nx, ny, nz = a3x * sign, a3y * sign, a3z * sign
        ux, uy, uz, wx, wy, wz = a1x, a1y, a1z, a2x, a2y, a2z
        wnx, wny, wnz = m[6] * sign, m[7] * sign, m[8] * sign
      end
      local lit = wnx * sun[1] + wny * sun[2] + wnz * sun[3]
      local shade = (0.5 + 0.62 * (lit > 0 and lit or 0)) * (0.9 + 0.014 * (i * 7 % 15))
      local r, g, bl = b.r * shade, b.g * shade, b.b * shade
      if r > 255 then r = 255 end
      if g > 255 then g = 255 end
      if bl > 255 then bl = 255 end
      local fx, fy, fz = cx + nx, cy + ny, cz + nz
      if v.lights and cz < 26 then
        local zz = fz > near and fz or near
        local light = v.lightAt(w2 + fx / zz * f, h2 - fy / zz * f, zz)
        if light > 0.01 then r, g, bl = v.litColor(light, floor(r), floor(g), floor(bl), 255) end
      end
      if slow then
        -- the slow, exact way (cut where it goes behind the camera)
        flush()
        local wm = { m[0] * h, m[1] * h, m[2] * h, m[3] * h, m[4] * h, m[5] * h, m[6] * h, m[7] * h, m[8] * h }
        local o = (axis - 1) * 3
        local u = (axis % 3) * 3
        local w = ((axis + 1) % 3) * 3
        local px, py, pz = b.x + wm[o + 1] * sign, b.y + wm[o + 2] * sign, b.z + wm[o + 3] * sign
        local pts = {}
        local su = { 1, 1, -1, -1 }
        local sw = { 1, -1, -1, 1 }
        for k = 1, 4 do
          pts[k] = { px + wm[u + 1] * su[k] + wm[w + 1] * sw[k], py + wm[u + 2] * su[k] + wm[w + 2] * sw[k],
            pz + wm[u + 3] * su[k] + wm[w + 3] * sw[k] }
        end
        v.fallback(pts, floor(r), floor(g), floor(bl))
      else
        if vcount + 4 > MAXV then flush() end
        local p1x, p1y, p1z = fx + ux + wx, fy + uy + wy, fz + uz + wz
        local p2x, p2y, p2z = fx + ux - wx, fy + uy - wy, fz + uz - wz
        local p3x, p3y, p3z = fx - ux - wx, fy - uy - wy, fz - uz - wz
        local p4x, p4y, p4z = fx - ux + wx, fy - uy + wy, fz - uz + wz
        depths[vcount], depths[vcount + 1], depths[vcount + 2], depths[vcount + 3] = p1z, p2z, p3z, p4z
        local vt = vertices[vcount]
        vt.position.x, vt.position.y = w2 + p1x / p1z * f, h2 - p1y / p1z * f
        vt.color.r, vt.color.g, vt.color.b, vt.color.a = r, g, bl, 255
        vt = vertices[vcount + 1]
        vt.position.x, vt.position.y = w2 + p2x / p2z * f, h2 - p2y / p2z * f
        vt.color.r, vt.color.g, vt.color.b, vt.color.a = r, g, bl, 255
        vt = vertices[vcount + 2]
        vt.position.x, vt.position.y = w2 + p3x / p3z * f, h2 - p3y / p3z * f
        vt.color.r, vt.color.g, vt.color.b, vt.color.a = r, g, bl, 255
        vt = vertices[vcount + 3]
        vt.position.x, vt.position.y = w2 + p4x / p4z * f, h2 - p4y / p4z * f
        vt.color.r, vt.color.g, vt.color.b, vt.color.a = r, g, bl, 255
        vcount = vcount + 4
      end
    end
  end
end

-- Draws the cubes that are farther than depth (and not drawn yet).
function phys.drawUntil(depth)
  if drawPos > drawCount then return end
  local sorted, bodies = phys.sorted, phys.bodies
  local any = false
  while drawPos <= drawCount do
    local i = sorted[drawPos]
    if drawDepth[i] <= depth then break end
    drawOne(bodies[i], i)
    drawPos = drawPos + 1
    any = true
  end
  if any then
    flush()
    phys.drawn = drawPos - 1
  end
end

function phys.pending() return drawPos <= drawCount end
function phys.debugContacts() return contacts end

return phys
