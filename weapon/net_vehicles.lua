-- Multiplayer: ONE car and ONE plane for everybody.
-- Whoever sits in it drives it on their own computer (as before) and the
-- others see them in it. Nobody in it: it stands where the HOST has it
-- ("V2|car...|plane...", 10 times a second), so it is in the same place on
-- every screen. While someone else has it, your copy is hidden (their ride
-- is drawn) and you cannot get in. Blowing up and coming back follow the host.
local V = {}
local P            -- the game's `player` table
local state        -- player: the host's last V2
V.applying = false -- (set while we copy the host: do not tell the host back)

function V.init(player) P = player end

local function unit(v)
  local l = math.sqrt(v[1] * v[1] + v[2] * v[2] + v[3] * v[3])
  if l < 1e-6 then return nil end
  return { v[1] / l, v[2] / l, v[3] / l }
end

-- right = up x forward (as in plane.lua)
local function setPlaneAxes(p, F, U)
  F, U = unit(F), unit(U)
  if not F or not U then return end
  p.F, p.U = F, U
  p.R = unit({ U[2] * F[3] - U[3] * F[2], U[3] * F[1] - U[1] * F[3], U[1] * F[2] - U[2] * F[1] }) or p.R
end

-- host: who has it ("HOST", a player id, or "-") and what they send
local function taker(kind)
  if kind == "car" and P.buggy.driving then return "HOST" end
  if kind == "plane" and P.plane.flying then return "HOST" end
  for id, v in pairs(P.network.vehicles or {}) do
    if id ~= "HOST" and v.kind == kind then return id, v end
  end
  return "-"
end

-- host, every frame: a player drives ours -> ours goes where they are (hidden)
function V.host()
  local car, p = P.buggy, P.plane
  local id, data = taker("car")
  if data then
    car.x, car.y, car.z, car.yaw, car.pitch, car.roll = data.x, data.y, data.z, data.yaw, data.pitch, data.roll
    car.speed = 0
    car.netTaken = id
  else
    car.netTaken = nil
  end
  id, data = taker("plane")
  if data and not p.crashed and not p.gone then
    p.x, p.y, p.z = data.x, data.y, data.z
    setPlaneAxes(p, data.F, data.U)
    p.speed = 0
    p.netTaken = id
  else
    p.netTaken = nil
  end
  car.netParked, p.netParked = nil, nil
end

-- host: the packet
function V.hostText()
  local car, p = P.buggy, P.plane
  local F, U = p.F or { 0, 0, 1 }, p.U or { 0, 1, 0 }
  return string.format("V2|%s,%.2f,%.2f,%.2f,%.3f,%.3f,%.3f,%.1f,%d|%s,%.2f,%.2f,%.2f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.1f,%d",
    (taker("car")), car.x, car.y, car.z, car.yaw or 0, car.pitch or 0, car.roll or 0, car.health or 100,
    car.exploded and 1 or 0,
    (taker("plane")), p.x, p.y, p.z, F[1], F[2], F[3], U[1], U[2], U[3], p.health or 100,
    p.gone and 2 or (p.crashed and 1 or 0))
end

-- player: the host's packet
function V.apply(text)
  local c, pl = text:match("^V2|([^|]+)|([^|]+)$")
  if not c then return end
  local function parse(s, n)
    local f = {}
    for part in s:gmatch("[^,]+") do f[#f + 1] = part end
    if #f ~= n or not f[1]:match("^[%w%-]+$") then return nil end
    local v = { taker = f[1] }
    for k = 2, n do
      v[k] = tonumber(f[k])
      if not v[k] or v[k] ~= v[k] or math.abs(v[k]) > 100000 then return nil end
    end
    return v
  end
  local car, plane = parse(c, 9), parse(pl, 12)
  if car and plane then state = { car = car, plane = plane } end
end

local function glide(o, x, y, z, k)
  local dx, dy, dz = x - o.x, y - o.y, z - o.z
  if dx * dx + dy * dy + dz * dz > 25 then k = 1 end
  o.x, o.y, o.z = o.x + dx * k, o.y + dy * k, o.z + dz * k
end

-- player, every frame: follow the host's car and plane
function V.client(dt)
  if not state then return end
  local me = P.network.localId
  local k = math.min(1, dt * 12)
  V.applying = true
  -- the car
  local s, car = state.car, P.buggy
  if s[9] == 1 and not car.exploded then
    car.driving = false
    P.explodeBuggy()
  elseif s[9] == 0 and car.exploded then
    P.buggy = P.buggyLib.new(s[2], s[4], s[5], P.groundAt)
    P.buggy.useHeld = true
    P.carWreck = nil
    car = P.buggy
  end
  car = P.buggy
  if car.driving then
    car.netTaken, car.netParked = nil, nil
  elseif not car.exploded then
    car.netTaken = (s.taker ~= "-" and s.taker ~= me) and s.taker or nil
    car.netParked = true
    if s.taker ~= me then
      glide(car, s[2], s[3], s[4], car.netTaken and 1 or k)
      car.yaw, car.pitch, car.roll = s[5], s[6], s[7]
      car.speed = 0
      car.health = s[8]
    end
  end
  -- the plane
  local q, p = state.plane, P.plane
  if q[12] == 1 and not p.crashed and not p.gone then
    p.flying = false
    P.crashPlane()
  elseif q[12] == 0 and p.crashed then
    P.plane = P.newPlane()
    P.plane.useHeld = true
    P.planeWreck = nil
  end
  p = P.plane
  if p.flying then
    p.netTaken, p.netParked = nil, nil
  elseif not p.crashed and not p.gone then
    p.netTaken = (q.taker ~= "-" and q.taker ~= me) and q.taker or nil
    p.netParked = true
    if q.taker ~= me then
      glide(p, q[2], q[3], q[4], p.netTaken and 1 or k)
      setPlaneAxes(p, { q[5], q[6], q[7] }, { q[8], q[9], q[10] })
      p.speed = 0
      p.health = q[11]
    end
  end
  V.applying = false
end

-- back to your own world (left the game)
function V.reset()
  state = nil
  for _, v in ipairs({ P.buggy, P.plane }) do v.netTaken, v.netParked = nil, nil end
end

return V
