-- Buggy: a small car on four spring + damper wheels.
--
-- Each wheel looks straight down for the ground. The spring pushes the body
-- up by how far it is squeezed; the damper pushes against how fast it is
-- squeezing, so the body settles instead of bouncing. All four wheel forces
-- together lift the body and tip it (pitch / roll), so on a steep slope the
-- car leans with the ground and stays level on its springs.
--
-- Everything is "per kilogram" (forces are accelerations), so mass drops out.
-- The game passes groundAt(x, z) -> ground height there.

local buggy = {}

buggy.defaults = {
  wheelBase = 1.3,      -- front/back wheels this far from the middle (m): long body
  track = 0.95,         -- left/right wheels this far from the middle (m): under the body sides
  mountHeight = -0.05,  -- where the springs attach under the body (m, body space)
  restLength = 0.37,    -- spring length with nothing on it (mount -> wheel centre)
  wheelRadius = 0.4,    -- big off-road tyres
  maxTravel = 0.3,      -- spring squeezes this much, then it bottoms out (soaks the hit, no rebound)
  spring = 22,          -- stiffness per wheel (bigger = harder, less sag)
  damper = 4.4,         -- per wheel: higher = less bouncing/shaking, too high = harsh
  maxDamperPush = 18,   -- caps the damper on hard hits so a bump can't throw the car
  holdDown = 7,         -- damper may also pull the wheel down (keeps it on the ground)
  pitchInertia = 0.9,   -- how hard it is to tip nose up/down
  rollInertia = 0.45,   -- how hard it is to tip sideways
  airLevel = 4.0,       -- in the air: levels itself so it lands on its wheels, not its nose
  airSpinDamping = 3.0, -- in the air: stops it spinning end over end
  tiltDamping = 2.0,    -- on the ground: calms nose/side rocking (anti-shake)
  gravity = 9.8,
  engine = 10,          -- m/s^2 at full throttle (enough for steep hills)
  brake = 14,
  maxSpeed = 15,
  maxReverse = 5,
  rolling = 0.6,        -- slows down by itself when coasting
  steerMax = 0.55,      -- radians at the front wheels
  steerRate = 3.0,      -- how fast the wheel turns to the target
  substeps = 8,         -- physics steps per frame (smaller steps = steadier springs)
}

local function axes(car)
  local cy, sy = math.cos(car.yaw), math.sin(car.yaw)
  local cp, sp = math.cos(car.pitch), math.sin(car.pitch)
  local cr, sr = math.cos(car.roll), math.sin(car.roll)
  -- yaw, then pitch (nose up = +), then roll (right side up = +)
  local f0x, f0z = sy, cy
  local r0x, r0z = cy, -sy
  local fx, fy, fz = f0x * cp, sp, f0z * cp
  local ux, uy, uz = -f0x * sp, cp, -f0z * sp
  local rx, ry, rz = r0x * cr + ux * sr, uy * sr, r0z * cr + uz * sr
  ux, uy, uz = ux * cr - r0x * sr, uy * cr, uz * cr - r0z * sr
  return { rx, ry, rz }, { ux, uy, uz }, { fx, fy, fz }
end
buggy.axes = axes

function buggy.new(x, z, yaw, groundAt, settings)
  local p = {}
  for key, value in pairs(buggy.defaults) do p[key] = value end
  for key, value in pairs(settings or {}) do p[key] = value end
  local car = {
    p = p, x = x, z = z, yaw = yaw or 0, pitch = 0, roll = 0,
    vy = 0, pitchVel = 0, rollVel = 0, speed = 0, steer = 0, spin = 0,
    wheels = {},
  }
  for _, side in ipairs({ { -1, 1 }, { 1, 1 }, { -1, -1 }, { 1, -1 } }) do
    car.wheels[#car.wheels + 1] = {
      lx = side[1] * p.track, lz = side[2] * p.wheelBase, front = side[2] > 0,
      compression = 0, contact = false, drop = p.restLength,
    }
  end
  -- start resting on its springs
  local sag = p.gravity / (4 * p.spring)
  car.y = (groundAt and groundAt(x, z) or 0) + p.wheelRadius + p.restLength - sag - p.mountHeight
  return car
end

-- Ground under a wheel: the wheel is round, so it touches the highest point
-- near it (this rounds off sharp slope edges = less jolting).
local function wheelGround(groundAt, x, z, fx, fz, radius)
  local reach = radius * 0.7
  local g = groundAt(x, z)
  g = math.max(g, groundAt(x + fx * reach, z + fz * reach) - radius * 0.29)
  g = math.max(g, groundAt(x - fx * reach, z - fz * reach) - radius * 0.29)
  return g
end

local function step(car, dt, input, groundAt, blocked)
  local p = car.p
  local right, up, forward = axes(car)
  local flatFX, flatFZ = math.sin(car.yaw), math.cos(car.yaw)
  local lift, pitchTorque, rollTorque, contacts = 0, 0, 0, 0
  for _, wheel in ipairs(car.wheels) do
    local mx = car.x + right[1] * wheel.lx + forward[1] * wheel.lz + up[1] * p.mountHeight
    local my = car.y + right[2] * wheel.lx + forward[2] * wheel.lz + up[2] * p.mountHeight
    local mz = car.z + right[3] * wheel.lx + forward[3] * wheel.lz + up[3] * p.mountHeight
    local ground = wheelGround(groundAt, mx, mz, flatFX, flatFZ, p.wheelRadius)
    local length = my - (ground + p.wheelRadius)
    local compression = p.restLength - length
    local before = wheel.compression
    wheel.x, wheel.z = mx, mz
    if compression > 0 then
      local rate = wheel.contact and (compression - before) / dt or 0
      local damping = math.max(-p.holdDown, math.min(p.maxDamperPush, p.damper * rate))
      local force = p.spring * math.min(compression, p.maxTravel) + damping
      force = math.max(-p.holdDown, force)
      wheel.force = force
      lift = lift + force
      pitchTorque = pitchTorque + force * wheel.lz
      rollTorque = rollTorque + force * wheel.lx
      contacts = contacts + 1
      wheel.contact = true
      wheel.compression = math.min(compression, p.maxTravel + 0.05)
      wheel.drop = p.restLength - wheel.compression
      wheel.groundY = ground
    else
      wheel.contact = false
      wheel.compression = 0
      wheel.force = 0
      -- hanging wheel drops back to full length (smoothly)
      wheel.drop = wheel.drop + (p.restLength - wheel.drop) * math.min(1, dt * 12)
    end
  end
  car.contacts = contacts

  -- body: up/down, nose up/down, side to side
  car.vy = car.vy + (lift * math.cos(car.pitch) * math.cos(car.roll) - p.gravity) * dt
  car.pitchVel = car.pitchVel + pitchTorque / p.pitchInertia * dt
  car.rollVel = car.rollVel + rollTorque / p.rollInertia * dt
  if contacts > 0 then
    local calm = math.max(0, 1 - p.tiltDamping * (contacts / 4) * dt)
    car.pitchVel = car.pitchVel * calm
    car.rollVel = car.rollVel * calm
  else
    local calm = math.max(0, 1 - p.airSpinDamping * dt)
    car.pitchVel = (car.pitchVel - car.pitch * p.airLevel * dt) * calm
    car.rollVel = (car.rollVel - car.roll * p.airLevel * 2 * dt) * calm
  end
  car.y = car.y + car.vy * dt
  car.pitch = car.pitch + car.pitchVel * dt
  car.roll = car.roll + car.rollVel * dt
  car.pitch = math.max(-1.3, math.min(1.3, car.pitch))
  car.roll = math.max(-1.2, math.min(1.2, car.roll))

  -- Bottomed out: instead of a stiff spring that throws the car back up
  -- (that was the bouncing), lift the body just enough and stop it moving
  -- further into the ground. The hit is soaked up, nothing is stored.
  right, up, forward = axes(car)
  local lift2, liftPitch, liftRoll, bottomed = 0, 0, 0, 0
  for _, wheel in ipairs(car.wheels) do
    if wheel.contact then
      local mx = car.x + right[1] * wheel.lx + forward[1] * wheel.lz + up[1] * p.mountHeight
      local my = car.y + right[2] * wheel.lx + forward[2] * wheel.lz + up[2] * p.mountHeight
      local mz = car.z + right[3] * wheel.lx + forward[3] * wheel.lz + up[3] * p.mountHeight
      local ground = wheelGround(groundAt, mx, mz, flatFX, flatFZ, p.wheelRadius)
      local excess = (p.restLength - (my - ground - p.wheelRadius)) - p.maxTravel
      if excess > 0 then
        bottomed = bottomed + 1
        lift2 = lift2 + excess
        liftPitch = liftPitch + excess * wheel.lz
        liftRoll = liftRoll + excess * wheel.lx
      end
    end
  end
  if bottomed > 0 then
    car.y = car.y + lift2 / bottomed
    car.pitch = car.pitch + liftPitch / (4 * p.wheelBase * p.wheelBase) * 0.5
    car.roll = car.roll + liftRoll / (4 * p.track * p.track) * 0.5
    if car.vy < 0 then car.vy = 0 end
    if liftPitch * car.pitchVel < 0 then car.pitchVel = 0 end
    if liftRoll * car.rollVel < 0 then car.rollVel = 0 end
  end

  -- driving
  local throttle = input and input.throttle or 0
  local steerTarget = (input and input.steer or 0) * p.steerMax
  car.steer = car.steer + (steerTarget - car.steer) * math.min(1, dt * p.steerRate)
  local grip = contacts / 4
  if grip > 0 then
    if input and input.brake then
      local drop = p.brake * dt
      car.speed = math.abs(car.speed) <= drop and 0 or car.speed - drop * (car.speed > 0 and 1 or -1)
    elseif throttle ~= 0 then
      if car.speed * throttle < 0 then
        car.speed = car.speed + throttle * p.brake * dt -- pressing the other way brakes first
      else
        car.speed = car.speed + throttle * p.engine * dt
      end
    else
      local drop = p.rolling * dt
      car.speed = math.abs(car.speed) <= drop and 0 or car.speed - drop * (car.speed > 0 and 1 or -1)
    end
    -- hills: gravity pulls you back down the slope
    car.speed = car.speed - p.gravity * math.sin(car.pitch) * grip * dt
    car.speed = math.max(-p.maxReverse, math.min(p.maxSpeed, car.speed))
    car.yaw = car.yaw + car.speed * math.tan(car.steer) / (2 * p.wheelBase) * dt * grip
  end
  local move = car.speed * math.cos(car.pitch) * dt
  local nx, nz = car.x + flatFX * move, car.z + flatFZ * move
  if blocked and blocked(car, nx, nz) then
    car.speed = -car.speed * 0.25
    car.crashed = true
  else
    car.x, car.z = nx, nz
  end
  car.spin = car.spin + car.speed * dt / p.wheelRadius
end

-- input: { throttle = -1..1, steer = -1..1 (right = +), brake = bool }
-- blocked(car, x, z) -> true when the car can't move there (walls)
function buggy.update(car, dt, input, groundAt, blocked)
  if not dt or dt <= 0 then return end -- no time passed (first frame / paused)
  dt = math.min(dt, 0.05)
  local n = car.p.substeps
  for _ = 1, n do step(car, dt / n, input, groundAt, blocked) end
end

-- Seat (driver's head) in the world: the left one of the two seats.
function buggy.seat(car)
  local right, up, forward = axes(car)
  local side = -0.38 -- driver seat on the left
  local back = 0.28
  local x = car.x + up[1] * 1.0 - forward[1] * back + right[1] * side
  local y = car.y + up[2] * 1.0 - forward[2] * back + right[2] * side
  local z = car.z + up[3] * 1.0 - forward[3] * back + right[3] * side
  return x, y, z, right, up, forward
end

-- The look (polygons) lives in buggy_model.lua.

return buggy
