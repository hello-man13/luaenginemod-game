-- Plane: your model (assets/model/plane.obj from Roblox Studio) with a
-- simple, easy-to-fly flight model.
--
-- Controls (given by the game):
--   input.pitch  +1 = nose up (S), -1 = nose down (W)
--   input.roll   +1 = right (D), -1 = left (A)  (on the ground: steer)
--   input.throttle  +1 more power, -1 less power (held)
--   on the ground: hold S with low power (under half) to slow down -
--   small planes have no wheel brakes, the tail drags on the grass
--
-- Space: x right, y up, z forward (metres). The model's Roblox z is flipped
-- so the propeller is at the front (+z).

local plane = {}

local SCALE = 0.3        -- metres per Roblox stud
local GEAR = 3.6         -- studs: fuselage bottom above the wheels (prop clears the ground)
local GRAVITY = 9.8
local THRUST = 13        -- m/s^2 at full throttle
local DRAG = 0.0085      -- top speed ~ sqrt(THRUST/DRAG) = 39 m/s
local STALL, FLY = 12, 27 -- m/s: no lift below STALL, full lift from FLY (less power = it sinks)
local LIMIT = 495        -- how far from the middle you may fly (m): the world edge

-- colours (there is no plane.mtl, so picked here)
local RED = { 170, 42, 38 }
local CREAM = { 232, 220, 190 }
local STRUT = { 92, 62, 40 }
local WOOD = { 128, 84, 44 }
local SILVER = { 200, 200, 206 }
local NAVY = { 30, 40, 64 }
local GREY = { 118, 122, 128 }
local DARK = { 34, 34, 38 }
local KNOB = { 180, 40, 40 }
local TYRE = { 26, 26, 28 }
plane.colors = { RED = RED, CREAM = CREAM, GREY = GREY }

local PARTS = {
  -- name = { colour, job }
  Union1 = { RED }, Part6 = { RED }, Part34 = { RED }, Part5 = { RED }, Part35 = { RED },
  Part28 = { RED }, Part29 = { RED }, Part30 = { RED }, Part32 = { RED },
  Part9 = { CREAM }, Part3 = { CREAM }, Part36 = { CREAM }, Part4 = { CREAM }, Part37 = { CREAM },
  Part8 = { CREAM }, Part33 = { CREAM },
  Part1 = { STRUT }, Part2 = { STRUT }, Part38 = { STRUT }, Part39 = { STRUT },
  Part7 = { WOOD, "prop" }, Part10 = { WOOD, "prop" }, Part11 = { WOOD, "prop" }, Part31 = { WOOD, "prop" },
  Part12 = { WOOD, "prop" }, Part13 = { SILVER, "prop" }, Part27 = { GREY },
  Driverseat1 = { NAVY }, Driverseat2 = { NAVY }, Seat1 = { NAVY }, Seat2 = { NAVY },
  Seat3 = { NAVY }, Seat4 = { NAVY },
  Part20 = { DARK }, Part21 = { DARK }, Part22 = { DARK }, Part23 = { DARK },
  Part24 = { KNOB }, Part26 = { KNOB }, Part25 = { DARK },
  -- the engine: the same engine as the car's, so the game draws the car's
  -- engine here (checker plate, running belt, piston, flames, smoke)
  EngineWheel1 = { GREY, "engine" }, EngineWheel2 = { GREY, "engine" }, Engine1 = { GREY, "engine" },
  Exaust1 = { GREY, "engine" }, Exaust2 = { GREY, "engine" }, EnginePartPump1 = { GREY, "engine" },
  Part14 = { GREY, "engine" }, Part15 = { GREY, "engine" },
  RopeHere1 = { GREY, "engine" }, Part18 = { GREY, "engine" }, Part19 = { GREY, "engine" },
  RopeHere2 = { GREY, "engine" }, Part16 = { GREY, "engine" }, Part17 = { GREY, "engine" },
}

local function sub(a, b) return { a[1] - b[1], a[2] - b[2], a[3] - b[3] } end
local function dot(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
local function cross(a, b) return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] } end
local function norm(a)
  local l = math.sqrt(dot(a, a))
  if l < 1e-12 then return { 0, 1, 0 } end
  return { a[1] / l, a[2] / l, a[3] / l }
end
-- turn v round unit axis k by angle a
local function turn(v, k, a)
  local c, s = math.cos(a), math.sin(a)
  local kv = dot(k, v)
  local kx = cross(k, v)
  return { v[1] * c + kx[1] * s + k[1] * kv * (1 - c), v[2] * c + kx[2] * s + k[2] * kv * (1 - c),
    v[3] * c + kx[3] * s + k[3] * kv * (1 - c) }
end

-- objLib: engine_obj.lua (readObj, mergeFaces, pairStrips)
function plane.load(path, objLib)
  local V, N, groups = objLib.readObj(path)
  if not V then return nil end
  local body
  for _, g in ipairs(groups) do if g.name == "Union1" then body = g end end
  if not body then return nil end
  local lo, hi = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
  for _, f in ipairs(body.faces) do
    for _, c in ipairs(f) do
      local p = V[c[1]]
      for k = 1, 3 do lo[k] = math.min(lo[k], p[k]); hi[k] = math.max(hi[k], p[k]) end
    end
  end
  local cx, cz, bottom = (lo[1] + hi[1]) / 2, (lo[3] + hi[3]) / 2, lo[2]
  local function place(p)
    return { (p[1] - cx) * SCALE, (p[2] - bottom + GEAR) * SCALE, -(p[3] - cz) * SCALE }
  end
  local model = { static = {}, prop = {}, wheel = {}, rope1 = {}, rope2 = {}, engine = {}, centres = {} }
  for _, g in ipairs(groups) do
    local tris = {}
    local gmin, gmax = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
    for _, f in ipairs(g.faces) do
      local pts, nsum = {}, { 0, 0, 0 }
      for i, c in ipairs(f) do
        pts[i] = place(V[c[1]])
        for k = 1, 3 do gmin[k] = math.min(gmin[k], pts[i][k]); gmax[k] = math.max(gmax[k], pts[i][k]) end
        local vn = c[2] and N[c[2]]
        if vn then nsum = { nsum[1] + vn[1], nsum[2] + vn[2], nsum[3] - vn[3] } end
      end
      if #pts >= 3 then
        local n = norm(cross(sub(pts[3], pts[1]), sub(pts[2], pts[1])))
        if dot(nsum, nsum) > 1e-12 and dot(n, nsum) < 0 then n = { -n[1], -n[2], -n[3] } end
        tris[#tris + 1] = { pts = pts, n = n }
      end
    end
    model.centres[g.name] = { (gmin[1] + gmax[1]) / 2, (gmin[2] + gmax[2]) / 2, (gmin[3] + gmax[3]) / 2,
      min = gmin, max = gmax }
    local faces = objLib.pairStrips(objLib.mergeFaces(tris), 16)
    local info = PARTS[g.name]
    local color = info and info[1] or (g.name:match("^FanBelt") and DARK or GREY)
    local job = info and info[2] or (g.name:match("^FanBelt") and "engine" or "static")
    local list = model[job]
    for _, f in ipairs(faces) do list[#list + 1] = { pts = f.pts, n = f.n, color = color } end
  end
  local C = model.centres
  -- where the engine sits (its block), for the car's engine drawn in its place
  model.engineBlock = C.Engine1
  model.propCentre = C.Part12 and { C.Part12[1], C.Part12[2], C.Part12[3] } or { 0, 1, 3 }
  model.wheelAxis = C.EngineWheel1 and { C.EngineWheel1[1], C.EngineWheel1[2], C.EngineWheel1[3] }
  model.rope1Pivot = C.RopeHere1 and { C.RopeHere1[1], C.RopeHere1[2], C.RopeHere1[3] }
  model.rope2Pivot = C.RopeHere2 and { C.RopeHere2[1], C.RopeHere2[2], C.RopeHere2[3] }
  -- pilot: the front seat (with the control wheel in front of it)
  local seat = C.Driverseat1
  model.seat = seat and { seat[1], seat.max[2] + 0.75, seat[3] - 0.05 } or { 0, 1.8, 0.5 }
  model.length = (hi[3] - lo[3]) * SCALE
  model.span = C.Part9 and (C.Part9.max[1] - C.Part9.min[1]) or 7
  model.nose = C.Part13 and C.Part13.max[3] or model.length / 2
  model.tail = C.Part32 and C.Part32.min[3] or -model.length / 2
  -- simple landing gear (the model has none): two wheels under the wings and
  -- a tail wheel, so the propeller clears the ground
  local gearZ = (C.Part3 and C.Part3[3] or 1)
  local gearH = GEAR * SCALE
  model.gear = {
    { -0.9, gearZ, 0.3 }, { 0.9, gearZ, 0.3 }, { 0, model.tail + 0.3, 0.16 },
  }
  model.gearH = gearH
  -- propeller size (a spinning propeller hurts whoever walks into it)
  local r = 0
  for _, f in ipairs(model.prop) do
    for _, q in ipairs(f.pts) do
      r = math.max(r, math.sqrt((q[1] - model.propCentre[1]) ^ 2 + (q[2] - model.propCentre[2]) ^ 2))
    end
  end
  model.propRadius = r
  return model
end

function plane.new(model, x, z, yaw, groundAt)
  local p = {
    model = model, x = x, z = z, y = (groundAt and groundAt(x, z) or 0),
    R = { math.cos(yaw), 0, -math.sin(yaw) }, U = { 0, 1, 0 }, F = { math.sin(yaw), 0, math.cos(yaw) },
    speed = 0, vy = 0, throttle = 0, onGround = true, prop = 0, propSpeed = 0,
    rpm = 0, runTime = 0,
  }
  return p
end

local function orthonormal(p)
  p.F = norm(p.F)
  p.R = norm(cross(p.U, p.F))
  p.U = cross(p.F, p.R)
end

function plane.world(p, l)
  return { p.x + p.R[1] * l[1] + p.U[1] * l[2] + p.F[1] * l[3],
    p.y + p.R[2] * l[1] + p.U[2] * l[2] + p.F[2] * l[3],
    p.z + p.R[3] * l[1] + p.U[3] * l[2] + p.F[3] * l[3] }
end

-- Heading / climb / bank angles (for the camera and the HUD).
function plane.angles(p)
  local yaw = math.atan2(p.F[1], p.F[3])
  local pitch = math.asin(math.max(-1, math.min(1, p.F[2])))
  local roll = math.atan2(p.R[2], p.U[2])
  return yaw, pitch, roll
end

-- returns "crash" when it hits the ground too hard or flies into something
function plane.update(p, dt, input, groundAt, solidAt)
  if not dt or dt <= 0 then return end
  dt = math.min(dt, 0.05)
  input = input or {}
  -- engine: cranks, catches, then the throttle works
  if p.flying then p.runTime = p.runTime + dt else p.runTime = 0 end
  -- fuel: full power empties the tank in about 2.5 minutes; empty = engine stops
  p.fuel = p.fuel or 100
  local engineOn = p.flying and p.runTime > 1.6 and p.fuel > 0
  if engineOn then
    p.fuel = math.max(0, p.fuel - (0.15 + 0.5 * p.throttle) * dt)
    p.throttle = math.max(0, math.min(1, p.throttle + (input.throttle or 0) * 0.55 * dt))
  else
    p.throttle = math.max(0, p.throttle - dt)
  end
  local targetSpin = engineOn and (14 + p.throttle * 36) or (p.flying and 4 or 0)
  p.propSpeed = p.propSpeed + (targetSpin - p.propSpeed) * math.min(1, dt * (targetSpin > p.propSpeed and 2 or 0.8))
  p.prop = p.prop + p.propSpeed * dt
  p.engineOn = engineOn

  local speed = p.speed
  local thrust = engineOn and p.throttle * THRUST or 0
  speed = speed + (thrust - DRAG * speed * speed - GRAVITY * p.F[2]) * dt
  local lift = math.max(0, math.min(1, (speed - STALL) / (FLY - STALL)))
  local authority = math.max(0.2, math.min(1, speed / 18))
  local pitchIn, rollIn = input.pitch or 0, input.roll or 0

  if p.onGround then
    -- hold S with the power low: tail down, it drags and slows (no wheel brakes).
    -- Just landed: S only slows you down (never lifts off again) until you
    -- let go of S, and it pulls the power back to idle.
    if pitchIn <= 0 then p.landingRoll = false end
    local braking = pitchIn > 0 and (p.throttle < 0.5 or p.landingRoll)
    if braking and p.landingRoll then p.throttle = math.max(0, p.throttle - dt * 1.5) end
    speed = speed - (braking and 5 or 0.6) * dt
    speed = math.max(0, speed)
    -- steer with A / D (slow turns when barely moving)
    local steer = rollIn * 0.9 * math.max(0.35, math.min(1, speed / 6))
    p.F = turn(p.F, { 0, 1, 0 }, steer * dt)
    -- level on the wheels
    p.F = norm({ p.F[1], 0, p.F[3] })
    p.U = { 0, 1, 0 }
    orthonormal(p)
    p.vy = 0
    -- lift off: enough speed and pull up (S)
    if lift > 0.6 and pitchIn > 0.2 and not braking then
      p.onGround = false
      p.F = turn(p.F, p.R, -0.12)
      orthonormal(p)
    end
  else
    -- S / W: nose up / down round the wing line (no loops: it stops at ~63 degrees)
    local climb = math.asin(math.max(-1, math.min(1, p.F[2])))
    if (pitchIn > 0 and climb > 1.1) or (pitchIn < 0 and climb < -1.1) then pitchIn = 0 end
    local pitchRate = -pitchIn * 0.8 * authority
    if lift < 0.5 then pitchRate = pitchRate + (0.5 - lift) * 0.9 end -- stalling: the nose drops
    -- landing help: close to the ground, coming down and not pushing W, the
    -- nose comes up to level by itself so it settles onto its wheels
    local height = p.y - groundAt(p.x, p.z)
    if height < 10 and pitchIn >= 0 and climb < -0.04 then
      pitchRate = pitchRate - math.min(1.2, (-0.04 - climb) * 3) -- ends gently sinking
    end
    p.F = turn(p.F, p.R, pitchRate * dt)
    p.U = turn(p.U, p.R, pitchRate * dt)
    -- A / D: bank (up to ~66 degrees); let go and the wings level again.
    -- bank < 0 = right wing down
    local bank = math.atan2(p.R[2], p.U[2])
    if (rollIn > 0 and bank < -1.15) or (rollIn < 0 and bank > 1.15) then rollIn = 0 end
    local rollRate = -rollIn * 1.6 * authority
    if rollIn == 0 then rollRate = math.max(-1.5, math.min(1.5, -bank * 1.2)) end
    p.R = turn(p.R, p.F, rollRate * dt)
    p.U = turn(p.U, p.F, rollRate * dt)
    -- banked wings turn the plane
    local yawRate = -p.R[2] * 1.3 * lift
    p.F = turn(p.F, { 0, 1, 0 }, yawRate * dt)
    p.U = turn(p.U, { 0, 1, 0 }, yawRate * dt)
    orthonormal(p)
    -- not enough lift: it sinks
    p.vy = p.vy - GRAVITY * (1 - lift) * dt
    p.vy = p.vy * (1 - math.min(1, lift * dt * 2.5))
  end
  p.speed = math.max(0, speed)
  p.lift = lift

  p.x = p.x + p.F[1] * p.speed * dt
  p.y = p.y + (p.F[2] * p.speed + p.vy) * dt
  p.z = p.z + p.F[3] * p.speed * dt
  p.x = math.max(-LIMIT, math.min(LIMIT, p.x))
  p.z = math.max(-LIMIT, math.min(LIMIT, p.z))
  p.y = math.min(p.y, 150)

  -- touching down: wheels, tail or a wing tip reach the ground first.
  -- Only a really hard hit blows it up; a normal landing (even nose-up,
  -- a bit steep or a bit banked) just sets it down on its wheels.
  local m = p.model
  local half = m.span * 0.5
  local ground = groundAt(p.x, p.z)
  local fall = p.F[2] * p.speed + p.vy
  local function touchDown()
    if fall < -13 or math.abs(p.R[2]) > 0.75 or p.F[2] < -0.6 then return "crash" end
    p.onGround = true
    p.vy = 0
    p.throttle = math.min(p.throttle, 0.3) -- wheels down: engine back to idle
    p.landingRoll = true
    p.F = norm({ p.F[1], 0, p.F[3] })
    p.U = { 0, 1, 0 }
    orthonormal(p)
    p.y = ground
    if fall < -7 then
      p.speed = p.speed * 0.6 -- hard landing: big bump
      p.bump = -fall          -- (the game turns this into damage)
    end
  end
  if p.onGround then
    if p.y > ground + 0.3 then p.onGround = false else p.y = ground end -- rolled off an edge?
  elseif p.y <= ground then
    if touchDown() then return "crash" end
  elseif fall < 0 then -- coming down (not just lifting off with the tail still on the grass)
    for _, l in ipairs({ { 0, 0.16, m.tail + 0.3 }, { 0, m.gearH + 0.6, m.tail },
      { -half, m.gearH + 1.6, 0.9 }, { half, m.gearH + 1.6, 0.9 }, { 0, m.gearH + 0.5, m.nose } }) do
      local w = plane.world(p, l)
      if w[2] < groundAt(w[1], w[3]) then
        if touchDown() then return "crash" end
        break
      end
    end
  end

  -- the body flying into blocks: nose, wing tips, tail, top of the upper wing
  local probes = { { 0, m.gearH + 0.5, m.nose }, { -half, m.gearH + 1.6, 0.9 }, { half, m.gearH + 1.6, 0.9 },
    { 0, m.gearH + 0.6, m.tail }, { 0, m.gearH + 2.7, 0.9 } }
  for _, l in ipairs(probes) do
    local w = plane.world(p, l)
    if solidAt and solidAt(w[1], w[2], w[3]) then
      if p.speed > 6 or not p.onGround then return "crash" end
      p.speed = 0 -- taxied gently into something: just stop
    end
  end
end

-- Pilot's head in the world.
function plane.seat(p)
  return plane.world(p, p.model.seat)
end

-- All polygons in the world (points, normal, color), propeller turning.
function plane.shape(p, far)
  local m = p.model
  local polys = {}
  local function emit(face, fp, fn)
    local pts = {}
    for i, q in ipairs(face.pts) do pts[i] = plane.world(p, fp and fp(q) or q) end
    local n = fn and fn(face.n) or face.n
    polys[#polys + 1] = { points = pts, color = face.color,
      normal = { p.R[1] * n[1] + p.U[1] * n[2] + p.F[1] * n[3], p.R[2] * n[1] + p.U[2] * n[2] + p.F[2] * n[3],
        p.R[3] * n[1] + p.U[3] * n[2] + p.F[3] * n[3] } }
  end
  for _, f in ipairs(m.static) do
    if not (far and f.color == DARK and #f.pts <= 4 and (f.pts[1][2] > 1.5)) then emit(f) end
  end
  -- propeller: turns round the nose line
  do
    local c, a = m.propCentre, p.prop
    local ca, sa = math.cos(a), math.sin(a)
    local function rp(q)
      local dx, dy = q[1] - c[1], q[2] - c[2]
      return { c[1] + dx * ca - dy * sa, c[2] + dx * sa + dy * ca, q[3] }
    end
    local function rn(n) return { n[1] * ca - n[2] * sa, n[1] * sa + n[2] * ca, n[3] } end
    for _, f in ipairs(m.prop) do emit(f, rp, rn) end
  end
  -- engine: big wheel and the two rope wheels turn with the engine
  local spin = p.prop * 0.35
  if m.wheelAxis then
    local c = m.wheelAxis
    local ca, sa = math.cos(spin), math.sin(spin)
    local function rp(q)
      local dy, dz = q[2] - c[2], q[3] - c[3]
      return { q[1], c[2] + dy * ca - dz * sa, c[3] + dy * sa + dz * ca }
    end
    local function rn(n) return { n[1], n[2] * ca - n[3] * sa, n[2] * sa + n[3] * ca } end
    for _, f in ipairs(m.wheel) do emit(f, rp, rn) end
  end
  for _, job in ipairs({ "rope1", "rope2" }) do
    local c = m[job .. "Pivot"]
    if c then
      local ca, sa = math.cos(-spin), math.sin(-spin)
      local function rp(q)
        local dx, dz = q[1] - c[1], q[3] - c[3]
        return { c[1] + dx * ca - dz * sa, q[2], c[3] + dx * sa + dz * ca }
      end
      local function rn(n) return { n[1] * ca - n[3] * sa, n[2], n[1] * sa + n[3] * ca } end
      for _, f in ipairs(m[job]) do emit(f, rp, rn) end
    end
  end
  -- landing gear: a strut and a round tyre on each
  for _, g in ipairs(m.gear) do
    local x, z, r = g[1], g[2], g[3]
    local top = { x * 0.4, m.gearH, z }
    local hub = { x, r, z }
    -- strut (thin box from the body down to the hub)
    local w = 0.04
    local sx = x >= 0 and 1 or -1
    emit({ pts = { { top[1] - w, top[2], z - w }, { hub[1] - w, hub[2], z - w }, { hub[1] - w, hub[2], z + w },
      { top[1] - w, top[2], z + w } }, n = { -1, 0, 0 }, color = STRUT })
    emit({ pts = { { top[1] + w, top[2], z + w }, { hub[1] + w, hub[2], z + w }, { hub[1] + w, hub[2], z - w },
      { top[1] + w, top[2], z - w } }, n = { 1, 0, 0 }, color = STRUT })
    emit({ pts = { { top[1] - w, top[2], z + w }, { hub[1] - w, hub[2], z + w }, { hub[1] + w, hub[2], z + w },
      { top[1] + w, top[2], z + w } }, n = { 0, 0, 1 }, color = STRUT })
    emit({ pts = { { top[1] + w, top[2], z - w }, { hub[1] + w, hub[2], z - w }, { hub[1] - w, hub[2], z - w },
      { top[1] - w, top[2], z - w } }, n = { 0, 0, -1 }, color = STRUT })
    -- tyre: two round sides and the tread
    local n = 10
    local tw = r * 0.45
    local ring = {}
    for i = 0, n - 1 do
      local a = i / n * math.pi * 2
      ring[i] = { math.cos(a) * r, math.sin(a) * r }
    end
    for side = -1, 1, 2 do
      local pts = {}
      for i = 0, n - 1 do
        local k = side > 0 and i or (n - 1 - i)
        pts[#pts + 1] = { x + side * tw, r + ring[k][2], z + ring[k][1] }
      end
      emit({ pts = pts, n = { side, 0, 0 }, color = TYRE })
    end
    for i = 0, n - 1 do
      local a, b = ring[i], ring[(i + 1) % n]
      local mid = (i + 0.5) / n * math.pi * 2
      emit({ pts = { { x - tw, r + a[2], z + a[1] }, { x - tw, r + b[2], z + b[1] }, { x + tw, r + b[2], z + b[1] },
        { x + tw, r + a[2], z + a[1] } }, n = { 0, math.sin(mid), math.cos(mid) }, color = TYRE })
    end
  end
  return polys
end

return plane
