-- Car look: a boxy car made of thick copper tubes with round joints, a roof
-- panel, a floor, one seat, two front light bars, and an open engine behind
-- the seat (checker-plate block, two pulleys on top joined by a rubber belt,
-- a bent exhaust pipe).
-- Everything is built in the car's own space (x right, y up, z forward,
-- metres) and turned into world polygons.
--
-- model.updateEngine(car, dt, input)  -> rpm, gear, exhaust flames and smoke
-- model.shape(car, time, far)         -> polygons { points, normal, color, noCull }

local model = {}
local axes -- set by model.use(physics)

-- Give the model the physics module (for the car's axes).
function model.use(physics) axes = physics.axes end

-- colours
local COPPER = { 205, 112, 58 }   -- thick shiny tubes
local ROOF = { 120, 66, 40 }      -- roof panel
local FLOOR = { 92, 84, 80 }      -- floor plate
local NAVY = { 30, 40, 64 }       -- seat
local PLATE = { 118, 122, 128 }   -- gray checker plate (engine)
local PLATE_HI = { 165, 170, 177 } -- raised diamonds on the plate
local BELT = { 22, 22, 24 }       -- rubber belt
local BELT_HI = { 150, 150, 156 }   -- marks on the belt (show it moving)
local GREY = { 178, 181, 186 }    -- small box on the engine
local TYRE = { 26, 26, 28 }
local TYRE2 = { 36, 36, 38 }
local HUB = { 70, 72, 78 }
local DARK = { 40, 42, 46 }
local LIGHT = { 255, 252, 240 }   -- headlights
local TAIL = { 230, 30, 25 }

-- Size of the car (car space).
local W = 0.78       -- frame tubes this far left/right of the middle
local TR = 0.09      -- tube radius (thick)
local FZ, RZ = 1.05, -1.55   -- front / back of the bottom frame
local MID = 0.6      -- height where the pillars meet the posts
local TOP = 1.4      -- roof height
local RF, RB = 0.35, -1.0    -- roof front / back
local HZ = FZ + 0.6  -- front of the hood
local LAMPY = 0.48   -- height of the hood top / lamp bar
local LAMP_R = 0.2   -- big dome headlights
local SEATX = -0.38  -- driver seat on the left
local EZ = -1.05     -- engine centre (behind the seat)
local ENGINE_SIZE = 1.2              -- engine is built this much bigger (room between parts)
local ENGINE_BASE = { 0, 0.02, EZ }  -- it grows from here (sits on the floor)
local TIP = { 0.55, 0.2, -1.85 }     -- exhaust end: out past the back of the car
local TIP_OUT = { 0, 0.1, -1 } -- blows backwards, away from the roof

-- Use the engine model file (engine.obj) instead of the built-in engine.
-- dir: the game folder. Keeps the built-in engine if the file is missing.
function model.loadEngine(dir)
  local loader = dofile(dir .. "weapon/engine_obj.lua")
  local mesh = loader.load(dir .. "assets/model/engine/engine.obj",
    { size = 0.27, centreX = -0.12, centreZ = EZ - 0.03, floorY = 0.02 })
  if mesh then
    model.engineMesh = mesh
    if mesh.tip then TIP = mesh.tip end
    -- middle of the engine and of its block (to put the engine somewhere
    -- else: the engine prop, the plane)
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
    model.engineMid = { (mn[1] + mx[1]) / 2, (mn[2] + mx[2]) / 2, (mn[3] + mx[3]) / 2 }
    model.engineHalf = { (mx[1] - mn[1]) / 2, (mx[2] - mn[2]) / 2, (mx[3] - mn[3]) / 2 }
    model.engineBlockMid = mesh.block and mesh.block.centre
  end
  return mesh ~= nil
end

-- the car's axes, or the ones given (an engine on its own: car.axes)
local function frameOf(car)
  if car.axes then return car.axes[1], car.axes[2], car.axes[3] end
  return axes(car)
end

-- Gears: speed bands (m/s). RPM climbs through a band, then drops on the shift.
local GEARS = { 0, 3.5, 7, 10.5, 15.5 }
local IDLE, REDLINE = 950, 6800

-- RPM, gear, flames and smoke. Call once per frame after physics.
function model.updateEngine(car, dt, input)
  if not dt or dt <= 0 then return end
  local throttle = input and math.abs(input.throttle or 0) or 0
  local speed = math.abs(car.speed)
  local gear = 1
  for g = 1, #GEARS - 1 do if speed >= GEARS[g] then gear = g end end
  local low, high = GEARS[gear], GEARS[gear + 1]
  local inBand = math.max(0, math.min(1, (speed - low) / (high - low)))
  local target = IDLE + inBand * (REDLINE - 2400 - IDLE) + (gear > 1 and 1500 or 0)
  if (car.contacts or 0) == 0 then
    -- in the air: wheels spin free, the engine screams
    target = REDLINE * 0.88
  elseif speed < 0.5 then
    -- standing still: the engine revs freely with the pedal
    target = IDLE + throttle * (REDLINE - IDLE) * 0.75
  end
  -- engine on only while someone drives: getting in cranks it (starter),
  -- it catches after a moment; getting out switches it off and it spins down
  if car.driving then
    car.runTime = (car.runTime or 0) + dt
  else
    car.runTime = 0
  end
  local cranking = car.driving and car.runTime < 1.4
  car.engineOn = car.driving and not cranking
  if not car.engineOn then
    throttle = 0
    target = cranking and 260 or 0
  end
  if car.engineOn and not car.caught then
    car.caught = true
    car.backfire = 0.12 -- it catches: one puff from the pipe
    car.smokeTimer = 0
  end
  if not car.driving then car.caught = nil end
  target = target + throttle * 500
  local rate = target > (car.rpm or 0) and 9 or (car.engineOn and 6 or 2.2)
  local before = car.rpm or 0
  car.rpm = before + (target - before) * math.min(1, dt * rate)
  car.throttle = (car.throttle or 0) + (throttle - (car.throttle or 0)) * math.min(1, dt * 10)
  -- shift: a crack of flame from the pipes
  if car.gear and gear > car.gear and car.engineOn then car.backfire = 0.18 end
  -- lift off at high revs: pops and bangs
  if (car.lastThrottle or 0) > 0.5 and throttle < 0.1 and car.rpm > 3500 then car.backfire = 0.25 end
  car.lastThrottle = throttle
  car.gear = gear
  car.backfire = math.max(0, (car.backfire or 0) - dt)
  car.engineAngle = (car.engineAngle or 0) + car.rpm / 60 * 2 * math.pi * dt * 0.25

  model.exhaust(car, dt)
end

-- An engine with no gears (the engine prop, the plane): on/off and how hard
-- it runs (0-1). Same revs, belt, piston, flames and smoke as the car's.
function model.runEngine(car, dt, on, power)
  if not dt or dt <= 0 then return end
  power = math.max(0, math.min(1, power or 0))
  if on and not car.caught then
    car.caught = true
    car.backfire = 0.12 -- it catches: one puff from the pipe
    car.smokeTimer = 0
  end
  if not on then car.caught = nil end
  car.engineOn = on
  local target = on and (IDLE + power * (REDLINE - IDLE) * 0.8) or 0
  local rate = target > (car.rpm or 0) and 9 or (on and 6 or 2.2)
  car.rpm = (car.rpm or 0) + (target - (car.rpm or 0)) * math.min(1, dt * rate)
  local throttle = on and power or 0
  car.throttle = (car.throttle or 0) + (throttle - (car.throttle or 0)) * math.min(1, dt * 10)
  -- lift off at high revs: pops and bangs
  if (car.lastThrottle or 0) > 0.5 and throttle < 0.1 and car.rpm > 3500 then car.backfire = 0.25 end
  car.lastThrottle = throttle
  car.backfire = math.max(0, (car.backfire or 0) - dt)
  car.engineAngle = (car.engineAngle or 0) + car.rpm / 60 * 2 * math.pi * dt * 0.25
  model.exhaust(car, dt)
end

-- exhaust smoke puffs drifting up and fading (few of them: each puff is
-- drawn see-through, and many big see-through puffs cost frames)
local MAX_PUFFS = 14
function model.exhaust(car, dt)
  car.smoke = car.smoke or {}
  car.smokeTimer = (car.smokeTimer or 0) - dt
  if car.smokeTimer <= 0 and car.engineOn then -- engine off: no exhaust
    car.smokeTimer = car.throttle > 0.3 and 0.09 or 0.22
    for _, tip in ipairs(model.exhaustTips(car)) do
      if #car.smoke >= MAX_PUFFS then table.remove(car.smoke, 1) end
      car.smoke[#car.smoke + 1] = {
        x = tip.x, y = tip.y, z = tip.z,
        vx = tip.dx * (1 + car.throttle * 2) + (math.random() - 0.5) * 0.3,
        vy = 0.5 + math.random() * 0.4,
        vz = tip.dz * (1 + car.throttle * 2) + (math.random() - 0.5) * 0.3,
        life = 0, maxLife = 0.9 + math.random() * 0.5,
        shade = car.throttle > 0.5 and 60 or 120,
      }
    end
  end
  for i = #car.smoke, 1, -1 do
    local puff = car.smoke[i]
    puff.life = puff.life + dt
    puff.x, puff.y, puff.z = puff.x + puff.vx * dt, puff.y + puff.vy * dt, puff.z + puff.vz * dt
    puff.vx, puff.vz = puff.vx * (1 - dt * 1.5), puff.vz * (1 - dt * 1.5)
    if puff.life >= puff.maxLife then table.remove(car.smoke, i) end
  end
end


-- Builds all the polygons. far = camera is far away (fewer small details).
-- engineOnly: just the engine, its flames and smoke (an engine on its own:
-- car.axes = { right, up, forward }, car.scale, car.x/y/z where the car's
-- middle would be)
function model.shape(car, time, far, engineOnly)
  local p = car.p
  local right, up, forward = frameOf(car)
  local size = car.scale or 1
  local polys = {}
  local shake = { 0, 0, 0 } -- engine vibration offset for engine parts

  local grow -- engine parts: made in normal size, then grown about the engine's base
  local function world(l)
    if grow then
      l = { ENGINE_BASE[1] + (l[1] - ENGINE_BASE[1]) * grow, ENGINE_BASE[2] + (l[2] - ENGINE_BASE[2]) * grow,
        ENGINE_BASE[3] + (l[3] - ENGINE_BASE[3]) * grow }
    end
    local x, y, z = (l[1] + shake[1]) * size, (l[2] + shake[2]) * size, (l[3] + shake[3]) * size
    return { car.x + right[1] * x + up[1] * y + forward[1] * z,
      car.y + right[2] * x + up[2] * y + forward[2] * z,
      car.z + right[3] * x + up[3] * y + forward[3] * z }
  end
  local function dir(v)
    return { right[1] * v[1] + up[1] * v[2] + forward[1] * v[3],
      right[2] * v[1] + up[2] * v[2] + forward[2] * v[3],
      right[3] * v[1] + up[3] * v[2] + forward[3] * v[3] }
  end
  local function sub(a, b) return { a[1] - b[1], a[2] - b[2], a[3] - b[3] } end
  local function add(a, b) return { a[1] + b[1], a[2] + b[2], a[3] + b[3] } end
  local function mul(a, s) return { a[1] * s, a[2] * s, a[3] * s } end
  local function cross(a, b) return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] } end
  local function norm(a)
    local l = math.sqrt(a[1] * a[1] + a[2] * a[2] + a[3] * a[3])
    if l < 1e-9 then return { 0, 1, 0 } end
    return { a[1] / l, a[2] / l, a[3] / l }
  end
  -- plane: "floor" / "roof" for the big flat panels, so the game can draw
  -- them in the right order (painter sorting gets big panels wrong)
  local plane
  local function poly(points, normal, color, noCull)
    local w = {}
    for i, pt in ipairs(points) do w[i] = world(pt) end
    polys[#polys + 1] = { points = w, normal = dir(normal), color = color, noCull = noCull, plane = plane }
  end
  local X, Y, Z = { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 }

  -- round tube from a to b
  local function tube(a, b, r, color, sides, caps)
    sides = sides or 8
    local d = norm(sub(b, a))
    local u = norm(cross(d, math.abs(d[2]) < 0.9 and Y or X))
    local v = cross(d, u)
    local ra, rb = {}, {}
    for i = 1, sides do
      local ang = (i - 1) / sides * math.pi * 2
      local off = add(mul(u, math.cos(ang) * r), mul(v, math.sin(ang) * r))
      ra[i], rb[i] = add(a, off), add(b, off)
    end
    for i = 1, sides do
      local j = i % sides + 1
      local ang = (i - 0.5) / sides * math.pi * 2
      poly({ ra[i], ra[j], rb[j], rb[i] }, add(mul(u, math.cos(ang)), mul(v, math.sin(ang))), color)
    end
    if caps then
      local ca, cb = {}, {}
      for i = 1, sides do ca[i] = ra[sides - i + 1]; cb[i] = rb[i] end
      poly(ca, mul(d, -1), color)
      poly(cb, d, color)
    end
  end
  -- ball (round joint where thick tubes meet)
  local function ball(c, r, color)
    local lon, lat = 8, 4
    local function pt(i, j)
      local a = i / lon * math.pi * 2
      local e = -math.pi / 2 + j / lat * math.pi
      return { math.cos(e) * math.cos(a), math.sin(e), math.cos(e) * math.sin(a) }
    end
    for i = 0, lon - 1 do
      for j = 0, lat - 1 do
        local p1, p2, p3, p4 = pt(i, j), pt(i + 1, j), pt(i + 1, j + 1), pt(i, j + 1)
        local n = norm(add(add(p1, p2), add(p3, p4)))
        local pts = {}
        for _, q in ipairs({ p1, p4, p3, p2 }) do pts[#pts + 1] = add(c, mul(q, r)) end
        poly(pts, n, color)
      end
    end
  end
  -- thick frame tube with round joints at both ends
  local joints = {}
  local function bar(a, b)
    tube(a, b, TR, COPPER)
    for _, q in ipairs({ a, b }) do
      local key = string.format("%.2f,%.2f,%.2f", q[1], q[2], q[3])
      if not joints[key] then joints[key] = true; ball(q, TR * 1.04, COPPER) end
    end
  end
  -- box with its own axes and half sizes
  local function obox(c, ax, ay, az, hx, hy, hz, color)
    local corners = {}
    local signs = { { -1, -1, -1 }, { 1, -1, -1 }, { 1, 1, -1 }, { -1, 1, -1 },
      { -1, -1, 1 }, { 1, -1, 1 }, { 1, 1, 1 }, { -1, 1, 1 } }
    for i, s in ipairs(signs) do
      corners[i] = add(add(add(c, mul(ax, s[1] * hx)), mul(ay, s[2] * hy)), mul(az, s[3] * hz))
    end
    local faces = {
      { { 4, 3, 7, 8 }, ay }, { { 1, 5, 6, 2 }, mul(ay, -1) },
      { { 5, 8, 7, 6 }, az }, { { 1, 2, 3, 4 }, mul(az, -1) },
      { { 2, 6, 7, 3 }, ax }, { { 1, 4, 8, 5 }, mul(ax, -1) },
    }
    for _, f in ipairs(faces) do
      local i = f[1]
      poly({ corners[i[1]], corners[i[2]], corners[i[3]], corners[i[4]] }, f[2], color)
    end
  end
  local function box(c, hx, hy, hz, color) obox(c, X, Y, Z, hx, hy, hz, color) end
  -- flat disc facing n
  local function disc(c, n, r, color, sides, spin)
    sides = sides or 10
    n = norm(n)
    local u = norm(cross(n, math.abs(n[2]) < 0.9 and Y or X))
    local v = cross(n, u)
    local pts = {}
    for i = 1, sides do
      local ang = (spin or 0) + (i - 1) / sides * math.pi * 2
      pts[i] = add(c, add(mul(u, math.cos(ang) * r), mul(v, math.sin(ang) * r)))
    end
    poly(pts, n, color)
    return u, v
  end
  -- one raised diamond (pointed at both ends) lying on a surface
  local function diamond(centre, along, side, n, len, wid)
    poly({ add(centre, mul(along, -len)), add(centre, mul(side, -wid)),
      add(centre, mul(along, len)), add(centre, mul(side, wid)) }, n, PLATE_HI)
  end
  -- checker plate: rows of thin diamonds, every other one turned the other
  -- way, at a fixed spacing (c = face centre, u/v = face directions with
  -- half sizes hu/hv, n = outward)
  local DIAMOND_GAP = far and 0.22 or 0.13
  local function checker(c, u, v, n, hu, hv)
    local cu, cv = math.max(1, math.floor(2 * hu / DIAMOND_GAP)), math.max(1, math.floor(2 * hv / DIAMOND_GAP))
    for i = 0, cu - 1 do
      for j = 0, cv - 1 do
        local pu = -hu + (i + 0.5) * 2 * hu / cu
        local pv = -hv + (j + 0.5) * 2 * hv / cv
        local centre = add(add(add(c, mul(u, pu)), mul(v, pv)), mul(n, 0.004))
        local flip = ((i + j) % 2 == 0) and 1 or -1
        local along = norm(add(mul(u, 0.7), mul(v, flip)))
        diamond(centre, along, cross(n, along), n, DIAMOND_GAP * 0.38, DIAMOND_GAP * 0.07)
      end
    end
  end

  if not engineOnly then -- (the rest of the car)
  -------------------------------------------------------------- copper frame
  for _, s in ipairs({ -1, 1 }) do
    local x = s * W
    bar({ x, 0, RZ }, { x, 0, HZ })               -- bottom rail (cabin + hood)
    bar({ x, 0, FZ }, { x, MID, FZ })             -- cabin front post
    bar({ x, MID, FZ }, { x, TOP, RF })           -- windscreen pillar
    bar({ x, TOP, RF }, { x, TOP, RB })           -- roof side
    bar({ x, TOP, RB }, { x, MID, RZ })           -- rear pillar
    bar({ x, MID, RZ }, { x, 0, RZ })             -- rear post
    -- hood: a box frame in front of the cabin
    bar({ x, LAMPY, FZ }, { x, LAMPY, HZ })       -- hood top side
    bar({ x, 0, HZ }, { x, LAMPY, HZ })           -- hood front post
  end
  bar({ -W, 0, FZ }, { W, 0, FZ })                -- cabin front bottom
  bar({ -W, MID, FZ }, { W, MID, FZ })            -- cabin front middle
  bar({ -W, 0, RZ }, { W, 0, RZ })                -- rear bottom
  bar({ -W, MID, RZ }, { W, MID, RZ })            -- rear middle
  bar({ -W, TOP, RF }, { W, TOP, RF })            -- roof front
  bar({ -W, TOP, RB }, { W, TOP, RB })            -- roof back
  bar({ -W, 0, HZ }, { W, 0, HZ })                -- hood front bottom
  bar({ -W, LAMPY, HZ }, { W, LAMPY, HZ })        -- hood front top (lamp bar)
  -- big dome headlights on the hood's front corners: a copper half-ball
  -- facing forward with a big white lamp face
  for _, s in ipairs({ -1, 1 }) do
    local c = { s * (W + 0.03), LAMPY, HZ + 0.03 }
    local lon, rings, face = 12, 3, math.rad(40)
    local function pt(i, j)
      local a = i / lon * math.pi * 2
      local e = j / rings * (math.pi / 2 - face) -- 0 = side of the dome, up to the lamp face
      return { math.cos(e) * math.cos(a), math.cos(e) * math.sin(a), math.sin(e) }
    end
    for i = 0, lon - 1 do
      for j = 0, rings - 1 do
        local p1, p2, p3, p4 = pt(i, j), pt(i + 1, j), pt(i + 1, j + 1), pt(i, j + 1)
        local pts = {}
        for _, q in ipairs({ p1, p2, p3, p4 }) do pts[#pts + 1] = add(c, mul(q, LAMP_R)) end
        poly(pts, norm(add(add(p1, p2), add(p3, p4))), COPPER)
      end
    end
    disc(c, { 0, 0, -1 }, LAMP_R, COPPER, lon)                              -- back of the dome
    local fz = math.sin(math.pi / 2 - face) * LAMP_R
    disc(add(c, { 0, 0, fz + 0.003 }), Z, math.cos(math.pi / 2 - face) * LAMP_R * 1.02, LIGHT, lon)
  end
  -- tail lamps on the rear posts
  for _, s in ipairs({ -1, 1 }) do
    disc({ s * W, MID * 0.55, RZ - TR - 0.004 }, { 0, 0, -1 }, 0.05, TAIL, 8)
  end
  -- roof panel, cabin floor, hood floor, and a battery box under the hood
  plane = "roof"
  box({ 0, TOP, (RF + RB) / 2 }, W, 0.014, (RF - RB) / 2, ROOF)
  plane = "floor"
  box({ 0, 0.0, (FZ + RZ) / 2 }, W, 0.016, (FZ - RZ) / 2, FLOOR)
  box({ 0, 0.0, (FZ + HZ) / 2 }, W, 0.016, (HZ - FZ) / 2, FLOOR)
  plane = nil
  box({ 0.38, 0.12, FZ + 0.3 }, 0.12, 0.1, 0.09, GREY)
  box({ 0.32, 0.23, FZ + 0.3 }, 0.025, 0.012, 0.025, DARK)

  -------------------------------------------------------------- seat + steering (driver on the left)
  box({ SEATX, 0.13, -0.2 }, 0.26, 0.1, 0.25, NAVY)
  local backUp, backFwd = norm({ 0, 1, -0.25 }), norm({ 0, 0.25, 1 })
  obox({ SEATX, 0.6, -0.5 }, X, backUp, backFwd, 0.26, 0.38, 0.06, NAVY)
  do
    tube({ SEATX, MID, FZ }, { SEATX, 0.74, 0.44 }, 0.022, DARK, 6)
    local c = { SEATX, 0.76, 0.42 }
    local n = norm({ 0, 0.45, -1 })
    local u = norm(cross(n, Y))
    local v = cross(n, u)
    local turn = car.steer * 3 -- D (right) turns it clockwise, as the driver sees it
    local prev
    for i = 0, 10 do
      local ang = turn + i / 10 * math.pi * 2
      local pt = add(c, add(mul(u, math.cos(ang) * 0.17), mul(v, math.sin(ang) * 0.17)))
      if prev then tube(prev, pt, 0.018, DARK, 4) end
      prev = pt
    end
    for k = 0, 2 do
      local ang = turn + math.pi * 0.5 + k * math.pi * 2 / 3
      tube(c, add(c, add(mul(u, math.cos(ang) * 0.17), mul(v, math.sin(ang) * 0.17))), 0.014, DARK, 4)
    end
  end

  -------------------------------------------------------------- wheels
  for _, wheel in ipairs(car.wheels) do
    local s = wheel.lx > 0 and 1 or -1
    local width = 0.15
    local radius = p.wheelRadius
    local hubY = p.mountHeight - wheel.drop
    local hub = { wheel.lx + s * 0.1, hubY, wheel.lz }
    local steer = wheel.front and car.steer or 0
    local cs, ss = math.cos(steer), math.sin(steer)
    local axle = { cs, 0, -ss }
    local roll = { ss, 0, cs }
    local spin = car.spin
    local outN = mul(axle, s)
    local function radial(ang, r) return add(mul(Y, math.cos(ang) * r), mul(roll, math.sin(ang) * r)) end
    local n = 14
    local outer, inner = {}, {}
    for i = 1, n do
      local ang = spin + (i - 1) / n * math.pi * 2
      outer[i] = add(add(hub, mul(axle, width * s)), radial(ang, radius))
      inner[i] = add(add(hub, mul(axle, -width * s)), radial(ang, radius))
    end
    for i = 1, n do
      local j = i % n + 1
      local ang = spin + (i - 0.5) / n * math.pi * 2
      poly({ outer[i], outer[j], inner[j], inner[i] }, radial(ang, 1), (i % 2 == 0) and TYRE2 or TYRE)
    end
    local ring, back = {}, {}
    for i = 1, n do ring[i] = outer[i]; back[i] = inner[n - i + 1] end
    poly(ring, outN, TYRE)
    poly(back, mul(outN, -1), TYRE)
    local face = add(hub, mul(axle, (width + 0.004) * s))
    disc(face, outN, radius * 0.55, HUB, 10, spin)
    disc(add(face, mul(outN, 0.006)), outN, radius * 0.22, COPPER, 8, spin)
    if not far then
      for k = 0, 4 do
        disc(add(add(face, mul(outN, 0.008)), radial(spin + k / 5 * math.pi * 2, radius * 0.38)), outN, 0.02, DARK, 5)
      end
    end
    -- simple suspension: an arm and a strut from the frame to the hub
    local knuckle = add(hub, mul(axle, -(width + 0.02) * s))
    tube({ s * W, 0, wheel.lz + 0.18 }, knuckle, 0.025, DARK, 5)
    tube({ s * W, 0, wheel.lz - 0.18 }, knuckle, 0.025, DARK, 5)
    tube({ s * W, MID * 0.6, wheel.lz }, add(knuckle, { 0, 0.05, 0 }), 0.03, DARK, 6)
  end

  end -- (the rest of the car)

  -------------------------------------------------------------- engine (blue checker plate)
  -- Built like the model: a block, a big drum lying across its top, and two
  -- big belt wheels on top joined by a rubber belt (the rope), a big upright
  -- wheel and a straight exhaust on the right end. Dark blue checker plate.
  -- Parts: two top wheels with the rubber rope (belt), the pump (drum lying
  -- across), a big upright wheel on the right end, and the exhaust pipe.
  local rpm = car.rpm or 0
  local wobble = car.engineOn and (0.003 + 0.002 * (car.throttle or 0)) * (1 + 900 / math.max(rpm, 300))
    or 0.002 * math.min(1, rpm / 300) -- off: still, cranking: a little shake
  local engineAngle = car.engineAngle or 0
  shake = { math.sin(time * 61) * wobble, math.sin(time * 47 + 1) * wobble, 0 }
  local mesh = model.engineMesh
  if mesh then
    -- the engine from engine.obj (your model): block, pump and exhaust stay
    -- put, the big wheel and the two rope wheels turn, the rope runs round
    local spin = engineAngle * 0.6
    local function emit(face, color, fp, fn)
      local pts = {}
      for i, q in ipairs(face.pts) do pts[i] = fp(q) end
      poly(pts, fn(face.n), color)
    end
    local function same(q) return q end
    for _, part in ipairs(mesh.static) do
      for _, f in ipairs(part.faces) do poly(f.pts, f.n, PLATE) end
    end
    -- big wheel: turns round its own x axis
    do
      local c = mesh.wheelAxis
      local ca, sa = math.cos(spin), math.sin(spin)
      local function rp(q)
        local dy, dz = q[2] - c[2], q[3] - c[3]
        return { q[1], c[2] + dy * ca - dz * sa, c[3] + dy * sa + dz * ca }
      end
      local function rn(n) return { n[1], n[2] * ca - n[3] * sa, n[2] * sa + n[3] * ca } end
      for _, part in ipairs(mesh.spinX) do
        for _, f in ipairs(part.faces) do emit(f, PLATE, rp, rn) end
      end
    end
    -- pump: the tube on top stays still (only its piston moves)
    for _, part in ipairs(mesh.pump) do
      for _, f in ipairs(part.faces) do poly(f.pts, f.n, PLATE) end
    end
    -- piston (Part2 + its end plate Part1): slides in and out of the pump
    -- tube, never rolls
    local piston = mesh.piston
    if piston.dir then
      local push = piston.stroke * (0.5 - 0.5 * math.cos(spin * 1.4))
      local d = mul(piston.dir, push)
      local function slide(q) return add(q, d) end
      for _, part in ipairs(piston) do
        for _, f in ipairs(part.faces) do emit(f, PLATE, slide, same) end
      end
    end
    -- rope wheels: turn round their upright axis, as fast as the rope runs
    local run = spin * (mesh.beltRadius or 0.2)
    local turnA = -run / (mesh.beltRadius or 0.2)
    for _, job in ipairs({ "rope1", "rope2" }) do
      local list = mesh[job]
      local c = list.pivot
      local ca, sa = math.cos(turnA), math.sin(turnA)
      local function rp(q)
        local dx, dz = q[1] - c[1], q[3] - c[3]
        return { c[1] + dx * ca - dz * sa, q[2], c[3] + dx * sa + dz * ca }
      end
      local function rn(n) return { n[1] * ca - n[3] * sa, n[2], n[1] * sa + n[3] * ca } end
      for _, part in ipairs(list) do
        for _, f in ipairs(part.faces) do emit(f, PLATE, rp, rn) end
      end
    end
    -- rubber rope: every piece slides along the loop
    if mesh.beltAt and not far then
      if not mesh.beltMarked then
        -- every 4th piece round the loop is lighter, so you see the rope run
        local order = {}
        for i, piece in ipairs(mesh.belt) do order[i] = piece end
        table.sort(order, function(a, b) return a.s0 < b.s0 end)
        for i, piece in ipairs(order) do piece.color = (i % 4 == 0) and BELT_HI or BELT end
        mesh.beltMarked = true
      end
      for _, piece in ipairs(mesh.belt) do
        local x, z, tx, tz, ox, oz = mesh.beltAt(piece.s0 + run)
        for _, f in ipairs(piece.faces) do
          local pts = {}
          for i, l in ipairs(f.loc) do
            pts[i] = { x + l[1] * tx + l[2] * ox, piece.y + l[3], z + l[1] * tz + l[2] * oz }
          end
          local nl = f.nloc
          poly(pts, { nl[1] * tx + nl[2] * ox, nl[3], nl[1] * tz + nl[2] * oz }, piece.color)
        end
      end
    elseif mesh.beltAt then
      -- far away: the rope as one simple band
      local steps = 16
      for k = 0, steps - 1 do
        local x1, z1, _, _, ox1, oz1 = mesh.beltAt(k / steps * mesh.beltLength)
        local x2, z2, _, _, ox2, oz2 = mesh.beltAt((k + 1) / steps * mesh.beltLength)
        local y0, y1 = mesh.belt[1].y - 0.04, mesh.belt[1].y + 0.04
        poly({ { x1, y0, z1 }, { x2, y0, z2 }, { x2, y1, z2 }, { x1, y1, z1 } }, { ox1 + ox2, 0, oz1 + oz2 }, BELT)
      end
    end
    -- checker plate diamonds on the block
    do
      local b0, b1 = mesh.block.min, mesh.block.max
      local c = { (b0[1] + b1[1]) / 2, (b0[2] + b1[2]) / 2, (b0[3] + b1[3]) / 2 }
      local hx, hy, hz = (b1[1] - b0[1]) / 2, (b1[2] - b0[2]) / 2, (b1[3] - b0[3]) / 2
      checker(add(c, { 0, hy, 0 }), X, Z, Y, hx, hz)
      checker(add(c, { hx, 0, 0 }), Z, Y, X, hz, hy)
      checker(add(c, { -hx, 0, 0 }), Z, Y, { -1, 0, 0 }, hz, hy)
      checker(add(c, { 0, 0, -hz }), X, Y, { 0, 0, -1 }, hx, hy)
      checker(add(c, { 0, 0, hz }), X, Y, Z, hx, hy)
    end
    -- glowing exhaust end (hotter with revs)
    local heat = car.engineOn and math.max(0, math.min(1, (rpm - IDLE) / (REDLINE - IDLE))) or 0
    disc(add(TIP, { 0, 0, -0.004 }), { 0, 0, -1 }, (mesh.tipRadius or 0.08) * 0.7,
      { 15 + 195 * heat, 15 + 90 * heat, 20 }, 10)
  else
  grow = ENGINE_SIZE
  -- the exhaust end in the engine's own (not grown) size
  local tipL = { ENGINE_BASE[1] + (TIP[1] - ENGINE_BASE[1]) / grow, ENGINE_BASE[2] + (TIP[2] - ENGINE_BASE[2]) / grow,
    ENGINE_BASE[3] + (TIP[3] - ENGINE_BASE[3]) / grow }
  -- block
  local bh, bw, bd = 0.26, 0.31, 0.28
  local bc = { 0, 0.02 + bh, EZ }
  box(bc, bw, bh, bd, PLATE)
  checker(add(bc, { 0, bh, 0 }), X, Z, Y, bw, bd)
  checker(add(bc, { bw, 0, 0 }), Z, Y, X, bd, bh)
  checker(add(bc, { -bw, 0, 0 }), Z, Y, { -1, 0, 0 }, bd, bh)
  checker(add(bc, { 0, 0, -bd }), X, Y, { 0, 0, -1 }, bw, bh)
  checker(add(bc, { 0, 0, bd }), X, Y, Z, bw, bh)
  -- drum lying across the top front of the block; it rolls with the belt
  local drumR = 0.14
  local drumC = { 0, bc[2] + bh + drumR * 0.55, EZ + bd - drumR * 0.9 }
  local drumL = bw - 0.02
  tube({ -drumL, drumC[2], drumC[3] }, { drumL, drumC[2], drumC[3] }, drumR, PLATE, 12, true)
  do
    local roll = engineAngle * 0.6
    local rows = far and 2 or 4
    local around = far and 6 or 12
    for a = 0, around - 1 do
      local ang = roll + (a + 0.5) / around * math.pi * 2
      local n = { 0, math.cos(ang), math.sin(ang) }
      for r = 0, rows - 1 do
        local x = -drumL + (r + 0.5) * 2 * drumL / rows
        local centre = add({ x, drumC[2], drumC[3] }, mul(n, drumR + 0.004))
        local tangent = { 0, -math.sin(ang), math.cos(ang) }
        local flip = ((a + r) % 2 == 0) and 1 or -1
        local along = norm(add(mul(X, 0.7), mul(tangent, flip)))
        diamond(centre, along, cross(n, along), n, 0.04, 0.008)
      end
    end
  end
  -- two big belt wheels side by side on top: lower rim, belt groove, top rim
  local wr = 0.16
  local wheelsZ = EZ - 0.06
  local y0 = bc[2] + bh + 0.03            -- bottom of the lower rim
  local beltY0, beltY1 = y0 + 0.05, y0 + 0.12
  local topY = beltY1 + 0.07              -- top of the upper rim
  local belts = { { -wr - 0.05, wheelsZ }, { wr + 0.05, wheelsZ } }
  for i, w in ipairs(belts) do
    local turn = engineAngle * 0.6 * (i == 1 and 1 or 1)
    tube({ w[1], y0, w[2] }, { w[1], beltY0, w[2] }, wr * 0.96, PLATE, 14)        -- lower rim
    tube({ w[1], beltY0, w[2] }, { w[1], beltY1, w[2] }, wr * 0.9, PLATE, 10)     -- groove (under the belt)
    tube({ w[1], beltY1, w[2] }, { w[1], topY, w[2] }, wr * 1.02, PLATE, 14)      -- upper rim
    disc({ w[1], topY, w[2] }, Y, wr * 1.02, PLATE, 14, turn)
    -- diamonds on top turn with the wheel
    local gap = DIAMOND_GAP * 0.85
    local cells = math.floor(2 * wr / gap)
    local ct, st = math.cos(turn), math.sin(turn)
    for a = 0, cells - 1 do
      for b = 0, cells - 1 do
        local lx, lz = -wr + (a + 0.5) * 2 * wr / cells, -wr + (b + 0.5) * 2 * wr / cells
        if lx * lx + lz * lz < (wr * 0.8) ^ 2 then
          local rx, rz = lx * ct - lz * st, lx * st + lz * ct
          local flip = ((a + b) % 2 == 0) and 1 or -1
          local ux, uz = 0.7 * ct - flip * st, 0.7 * st + flip * ct
          local along = norm({ ux, 0, uz })
          diamond({ w[1] + rx, topY + 0.004, w[2] + rz }, along, cross(Y, along), Y, gap * 0.38, gap * 0.07)
        end
      end
    end
  end
  -- black rubber belt wrapped round both wheels (it runs: marks slide along)
  do
    local br = wr + 0.012 -- the belt stands out past the rims so it shows
    local loop = {}
    local steps = far and 5 or 9
    for k = 0, steps do
      local a = -math.pi / 2 + k / steps * math.pi
      loop[#loop + 1] = { belts[2][1] + math.cos(a) * br, wheelsZ + math.sin(a) * br }
    end
    for k = 0, steps do
      local a = math.pi / 2 + k / steps * math.pi
      loop[#loop + 1] = { belts[1][1] + math.cos(a) * br, wheelsZ + math.sin(a) * br }
    end
    local along, run = 0, engineAngle * 0.6 * br
    for i = 1, #loop do
      local a, b = loop[i], loop[i % #loop + 1]
      local dx, dz = b[1] - a[1], b[2] - a[2]
      local len = math.sqrt(dx * dx + dz * dz)
      if len > 1e-6 then
        local col = (math.floor((along - run) / 0.06) % 4 == 0) and BELT_HI or BELT
        along = along + len
        poly({ { a[1], beltY0, a[2] }, { b[1], beltY0, b[2] }, { b[1], beltY1, b[2] }, { a[1], beltY1, a[2] } },
          { dz / len, 0, -dx / len }, col)
      end
    end
  end
  -- big upright wheel on the end of the engine (right side): a thick disc
  -- with a raised middle, turned by the pump drum
  do
    local wheelC = { bw + 0.02, 0.3, EZ + 0.08 }
    local R1, R2 = 0.22, 0.14
    local turn = -engineAngle * 0.6 * drumR / R1
    tube(add(wheelC, { -0.02, 0, 0 }), wheelC, 0.05, PLATE, 8) -- axle
    tube(wheelC, add(wheelC, { 0.07, 0, 0 }), R1, PLATE, 16)
    disc(add(wheelC, { 0.07, 0, 0 }), X, R1, PLATE, 16, turn)
    tube(add(wheelC, { 0.07, 0, 0 }), add(wheelC, { 0.11, 0, 0 }), R2, PLATE, 14)
    disc(add(wheelC, { 0.11, 0, 0 }), X, R2, PLATE, 14, turn)
    -- diamonds on both faces go round with the wheel
    local ct, st = math.cos(turn), math.sin(turn)
    local gap = DIAMOND_GAP * 0.9
    for _, layer in ipairs({ { 0.074, R1, R2 + 0.01 }, { 0.114, R2 * 0.85, 0 } }) do
      local cells = math.floor(2 * layer[2] / gap)
      for i = 0, cells - 1 do
        for j = 0, cells - 1 do
          local ly = -layer[2] + (i + 0.5) * 2 * layer[2] / cells
          local lz = -layer[2] + (j + 0.5) * 2 * layer[2] / cells
          local r2 = ly * ly + lz * lz
          if r2 < (layer[2] * 0.85) ^ 2 and r2 > layer[3] ^ 2 then
            local ry, rz = ly * ct - lz * st, ly * st + lz * ct
            local flip = ((i + j) % 2 == 0) and 1 or -1
            local along = norm({ 0, 0.7 * ct - flip * st, 0.7 * st + flip * ct })
            diamond(add(wheelC, { layer[1], ry, rz }), along, cross(X, along), X, gap * 0.38, gap * 0.07)
          end
        end
      end
    end
  end
  -- exhaust: a thick pipe out of the same end, low down behind the wheel,
  -- turning backwards and running out past the back of the car (so the
  -- smoke goes out behind, not under the roof)
  local pr = 0.075
  local pipeA = { bw, tipL[2], EZ - 0.24 }
  local pipeB = { tipL[1], tipL[2], EZ - 0.24 }
  tube(pipeA, pipeB, pr, PLATE, 10)
  ball(pipeB, pr * 1.02, PLATE)
  tube(pipeB, tipL, pr, PLATE, 10)
  for k = 0, (far and 1 or 4) do
    local t = (k + 0.5) / (far and 2 or 5)
    local centre = add(add(pipeB, mul(sub(tipL, pipeB), t)), { 0, pr + 0.004, 0 })
    local along = norm({ (k % 2 == 0) and 0.7 or -0.7, 0, 1 })
    diamond(centre, along, cross(Y, along), Y, 0.03, 0.006)
  end
  do
    local heat = car.engineOn and math.max(0, math.min(1, (rpm - IDLE) / (REDLINE - IDLE))) or 0
    local back = { 0, 0, -1 }
    disc(tipL, back, pr, PLATE, 10)
    disc(add(tipL, { 0, 0, -0.004 }), back, pr * 0.72, { 15 + 195 * heat, 15 + 90 * heat, 20 }, 10)
  end
  grow = nil
  end
  shake = { 0, 0, 0 }

  -------------------------------------------------------------- flames
  if (car.backfire or 0) > 0 or (car.throttle or 0) > 0.85 and rpm > 5800 then
    local size = (car.backfire or 0) > 0 and (0.45 + math.random() * 0.3) or (0.16 + math.random() * 0.1)
    local out = norm(TIP_OUT)
    for k = 1, 3 do
      local len = size * (1.2 - k * 0.3)
      local spread = 0.05 * (4 - k)
      local wob = (math.random() - 0.5) * 0.04
      local endp = add(TIP, add(mul(out, len), { wob, wob, 0 }))
      local color = k == 1 and { 255, 120, 20 } or (k == 2 and { 255, 190, 40 } or { 255, 245, 170 })
      poly({ add(TIP, { -spread, 0, 0 }), add(TIP, { spread, 0, 0 }), endp }, Y, color, true)
      poly({ add(TIP, { 0, -spread, 0 }), add(TIP, { 0, spread, 0 }), endp }, X, color, true)
    end
  end

  -------------------------------------------------------------- smoke (world space)
  -- one soft round puff each, turned to face the camera (model.viewer);
  -- far away: no smoke (see-through puffs are slow to draw)
  local eye = model.viewer
  if not far then
    for _, puff in ipairs(car.smoke or {}) do
      local t = puff.life / puff.maxLife
      -- grows, gets lighter and fades out
      local r = 0.06 + t * 0.3
      local c = puff.shade + 40 + t * 70
      local col = { c, c, c + 6 }
      local alpha = (1 - t) * 0.45
      local ux, uy, uz, vx, vy, vz, nx, ny, nz = 1, 0, 0, 0, 1, 0, 0, 0, 1
      if eye then
        nx, ny, nz = eye.x - puff.x, eye.y - puff.y, eye.z - puff.z
        local l = math.sqrt(nx * nx + ny * ny + nz * nz)
        if l > 1e-6 then
          nx, ny, nz = nx / l, ny / l, nz / l
          -- side = up x n, then up = n x side
          ux, uy, uz = nz, 0, -nx
          local ul = math.sqrt(ux * ux + uz * uz)
          if ul < 1e-6 then ux, uy, uz = 1, 0, 0 else ux, uz = ux / ul, uz / ul end
          vx, vy, vz = ny * uz - nz * uy, nz * ux - nx * uz, nx * uy - ny * ux
        end
      end
      local pts = {}
      for k = 1, 6 do
        local ang = (k - 1) / 6 * math.pi * 2
        local cu, sv = math.cos(ang) * r, math.sin(ang) * r
        pts[k] = { puff.x + ux * cu + vx * sv, puff.y + uy * cu + vy * sv, puff.z + uz * cu + vz * sv }
      end
      polys[#polys + 1] = { points = pts, normal = { nx, ny, nz }, color = col, noCull = true, smoke = alpha }
    end
  end
  return polys
end

-- Exhaust pipe end in the world, with the direction it blows.
function model.exhaustTips(car)
  local right, up, forward = frameOf(car)
  local k = car.scale or 1
  local l = { TIP[1] * k, TIP[2] * k, TIP[3] * k }
  return { {
    x = car.x + right[1] * l[1] + up[1] * l[2] + forward[1] * l[3],
    y = car.y + right[2] * l[1] + up[2] * l[2] + forward[2] * l[3],
    z = car.z + right[3] * l[1] + up[3] * l[2] + forward[3] * l[3],
    dx = -forward[1] * 0.6, dz = -forward[3] * 0.6,
  } }
end

-- How shiny each material is (strength, tightness). Lights glow (not shaded).
local SHINE = {
  [COPPER] = { 0.6, 22 }, [PLATE] = { 0.4, 14 }, [PLATE_HI] = { 0.6, 14 }, [GREY] = { 0.3, 10 },
  [HUB] = { 0.3, 14 }, [DARK] = { 0.2, 12 }, [ROOF] = { 0.15, 8 }, [NAVY] = { 0.1, 6 },
  [BELT] = { 0.05, 4 }, [TYRE] = { 0.04, 4 }, [TYRE2] = { 0.04, 4 },
}
local GLOW = { [LIGHT] = true, [TAIL] = true }

-- Light one polygon with the game's sun: soft sky light from above, a little
-- green bounce from the grass underneath, the sun itself, and a shine
-- highlight (paint and chrome) that moves as the camera moves.
function model.light(poly, sun, cx, cy, cz)
  local c = poly.color
  if poly.smoke or poly.noCull or GLOW[c] then
    poly.r, poly.g, poly.b = c[1], c[2], c[3]
    return
  end
  local n = poly.normal
  local sky = 0.5 + 0.5 * n[2]
  local diffuse = n[1] * sun[1] + n[2] * sun[2] + n[3] * sun[3]
  if diffuse < 0 then diffuse = 0 end
  local light = 0.3 + 0.24 * sky + 0.62 * diffuse
  local bounce = (1 - sky) * 0.12
  local spec = 0
  local shine = SHINE[c]
  if shine and diffuse > 0 then
    local p1 = poly.points[1]
    local vx, vy, vz = cx - p1[1], cy - p1[2], cz - p1[3]
    local vl = math.sqrt(vx * vx + vy * vy + vz * vz)
    if vl > 1e-6 then
      local hx, hy, hz = sun[1] + vx / vl, sun[2] + vy / vl, sun[3] + vz / vl
      local hl = math.sqrt(hx * hx + hy * hy + hz * hz)
      local d = (n[1] * hx + n[2] * hy + n[3] * hz) / hl
      if d > 0 then spec = (d ^ shine[2]) * shine[1] * 255 end
    end
  end
  poly.r = math.min(255, c[1] * light + c[1] * bounce * 0.3 + spec)
  poly.g = math.min(255, c[2] * light + 60 * bounce + spec)
  poly.b = math.min(255, c[3] * light + c[3] * bounce * 0.3 + spec)
end

-- Shadow shapes on the ground: the box body (with its roof) and each tyre,
-- as lists of world points. The game projects them along the sun.
function model.shadowShapes(car)
  local right, up, forward = axes(car)
  local p = car.p
  local function world(x, y, z)
    return { car.x + right[1] * x + up[1] * y + forward[1] * z,
      car.y + right[2] * x + up[2] * y + forward[2] * z,
      car.z + right[3] * x + up[3] * y + forward[3] * z }
  end
  local body = {}
  for _, x in ipairs({ -W - TR, W + TR }) do
    for _, q in ipairs({ { 0, HZ }, { 0, RZ }, { LAMPY, HZ }, { TOP, RF }, { TOP, RB } }) do
      body[#body + 1] = world(x, q[1], q[2])
    end
  end
  local shapes = { { points = body, strength = 75 } }
  for _, wheel in ipairs(car.wheels) do
    local s = wheel.lx > 0 and 1 or -1
    local hubX, hubY = wheel.lx + s * 0.1, p.mountHeight - wheel.drop
    local width, r = 0.15, p.wheelRadius
    local pts = {}
    for _, dx in ipairs({ -width, width }) do
      for _, dz in ipairs({ -r, -r * 0.6, r * 0.6, r }) do
        pts[#pts + 1] = world(hubX + dx, hubY - r * (math.abs(dz) == r and 0.5 or 0.95), wheel.lz + dz)
      end
    end
    shapes[#shapes + 1] = { points = pts, strength = 120 }
  end
  return shapes
end

model.TOP = TOP
model.IDLE, model.REDLINE = IDLE, REDLINE
return model
