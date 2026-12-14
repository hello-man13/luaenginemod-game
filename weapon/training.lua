-- GUN TRAINING (a map in the pause menu's MAPS): practice aiming and shooting,
-- made for CONTROLLER GUN MODE (point the controller to aim, swing to fire)
-- but it works with the mouse too. You can walk round while you train.
--
--   START     shoot the green target in front of you to begin
--   STAGE 1   still targets, one after another, in front of you
--   STAGE 2   targets sliding from side to side (follow them)
--   STAGE 3   targets all round you (arrows at the screen's edge show
--             which way to turn)
-- Each stage needs 8 hits. Shots that hit nothing are misses. At the end:
-- hits, misses, how accurate you were and the time; the START target comes
-- back for another go.
--
-- main.lua tells it about every shot (T.shot: where from, which way), draws
-- it after the world (T.draw) and its words on top (T.drawHud).

local T = {}
local env -- camera, fillPolygon, color, rect, text, player() -> x, y, z, puff(x,y,z), rumble()

local STAGES = {
  { name = "STILL TARGETS", count = 8 },
  { name = "MOVING TARGETS", count = 8 },
  { name = "TARGETS ALL AROUND YOU", count = 8 },
}
local RADIUS = 0.5     -- a target's size (metres)
local START = { 0, 1.7, 9 } -- the START target (ahead of where you begin)

local state = "ready"  -- ready, run, between (a pause between stages), done
local stage, hits, misses, shots = 1, 0, 0, 0
local clock, runTime, pause = 0, 0, 0
local target           -- the target up now: { x, y, z, moving = {...}, born }
local pops = {}        -- hit targets bursting: { x, y, z, t }
local shotNow, hitNow  -- (this frame's shot: a shotgun's pellets are one shot)
local last             -- the last round's result (for the end screen)

function T.init(options) env = options end

local function rnd(a, b) return a + (b - a) * math.random() end

-- a new target for the stage
local function newTarget()
  local px, _, pz = env.player()
  if stage == 1 then
    local a, d = rnd(-0.6, 0.6), rnd(9, 16)
    target = { math.sin(a) * d, rnd(0.8, 3.2), math.cos(a) * d + 2 }
  elseif stage == 2 then
    local a, d = rnd(-0.4, 0.4), rnd(10, 15)
    target = { math.sin(a) * d, rnd(1, 2.8), math.cos(a) * d + 2,
      moving = { x = math.sin(a) * d, amp = rnd(3, 6), speed = rnd(0.9, 1.7), phase = rnd(0, 6.28) } }
  else
    -- anywhere round you, never right where you look
    local cam = env.camera
    local a = cam.yaw + rnd(1.2, 5.1)
    local d = rnd(7, 13)
    target = { px + math.sin(a) * d, rnd(0.8, 3.4), pz + math.cos(a) * d }
  end
  target.born = clock
end

local function startStage(n)
  stage, hits = n, 0
  state = "run"
  newTarget()
end

-- where a ray meets a target's sphere (distance), or nil
local function rayHit(o, d, x, y, z, r)
  local ox, oy, oz = o[1] - x, o[2] - y, o[3] - z
  local b = ox * d[1] + oy * d[2] + oz * d[3]
  local c = ox * ox + oy * oy + oz * oz - r * r
  local h = b * b - c
  if h < 0 then return nil end
  local t = -b - math.sqrt(h)
  if t < 0 then return nil end
  return t
end

-- a shot (main.lua / the gadgets): from o, along d (unit)
function T.shot(o, d)
  shotNow = true
  if state == "run" and target and rayHit(o, d, target[1], target[2], target[3], RADIUS * 1.1) then
    hitNow = "target"
  elseif (state == "ready" or state == "done") and rayHit(o, d, START[1], START[2], START[3], RADIUS * 1.6) then
    hitNow = "start"
  end
end

function T.update(dt)
  clock = clock + dt
  if target and target.moving then
    local m = target.moving
    target[1] = m.x + math.sin(clock * m.speed + m.phase) * m.amp
  end
  for i = #pops, 1, -1 do
    pops[i].t = pops[i].t + dt
    if pops[i].t > 0.35 then table.remove(pops, i) end
  end
  if state == "run" or state == "between" then runTime = runTime + dt end
  -- this frame's shot
  if shotNow then
    if hitNow == "start" then
      shots, misses, runTime = 0, 0, 0
      pops[#pops + 1] = { START[1], START[2], START[3], t = 0 }
      if env.rumble then env.rumble() end
      startStage(1)
    elseif state == "run" then
      shots = shots + 1
      if hitNow == "target" then
        hits = hits + 1
        pops[#pops + 1] = { target[1], target[2], target[3], t = 0 }
        if env.puff then env.puff(target[1], target[2], target[3]) end
        if env.rumble then env.rumble() end
        if hits >= STAGES[stage].count then
          target = nil
          if stage < #STAGES then
            state, pause = "between", 2.5
          else
            state = "done"
            last = { hits = 8 * #STAGES, misses = misses, shots = shots, time = runTime }
          end
        else
          newTarget()
        end
      else
        misses = misses + 1
      end
    end
  end
  shotNow, hitNow = nil, nil
  if state == "between" then
    pause = pause - dt
    if pause <= 0 then startStage(stage + 1) end
  end
end

-- ---------------------------------------------------------------- drawing
local function cameraAxes()
  local cam = env.camera
  local cy, sy, cp, sp = math.cos(cam.yaw), math.sin(cam.yaw), math.cos(cam.pitch or 0), math.sin(cam.pitch or 0)
  return { cy, 0, -sy }, { -sy * sp, cp, -cy * sp }
end

-- a flat disc facing you
local function disc(x, y, z, r, red, green, blue, a)
  local R, U = cameraAxes()
  local pts = {}
  for i = 1, 16 do
    local ang = i / 16 * math.pi * 2
    local c, s = math.cos(ang) * r, math.sin(ang) * r
    pts[i] = { x + R[1] * c + U[1] * s, y + R[2] * c + U[2] * s, z + R[3] * c + U[3] * s }
  end
  env.fillPolygon(pts, red, green, blue, a)
end

-- a target: rings on a post
local function drawTarget(x, y, z, r, green)
  local R = cameraAxes()
  local w = 0.04
  env.fillPolygon({ { x - R[1] * w, 0, z - R[3] * w }, { x + R[1] * w, 0, z + R[3] * w },
    { x + R[1] * w, y, z + R[3] * w }, { x - R[1] * w, y, z - R[3] * w } }, 90, 80, 70)
  if green then
    disc(x, y, z, r, 30, 120, 50) disc(x, y, z, r * 0.78, 90, 220, 110) disc(x, y, z, r * 0.4, 240, 250, 240)
  else
    disc(x, y, z, r, 200, 30, 30) disc(x, y, z, r * 0.75, 245, 245, 240) disc(x, y, z, r * 0.5, 200, 30, 30)
    disc(x, y, z, r * 0.25, 245, 245, 240) disc(x, y, z, r * 0.1, 255, 210, 40)
  end
end

-- after the world (the map is GUN TRAINING)
function T.draw()
  if state == "ready" or state == "done" then drawTarget(START[1], START[2], START[3], RADIUS * 1.5, true) end
  if target then
    -- (it pops up: grows in for a moment)
    local grow = math.min(1, (clock - target.born) / 0.18)
    drawTarget(target[1], target[2], target[3], RADIUS * grow, false)
  end
  for _, p in ipairs(pops) do
    local f = p.t / 0.35
    disc(p[1], p[2], p[3], RADIUS * (1 + f * 1.5), 255, 230, 120, math.floor(200 * (1 - f)))
  end
end

local function centred(text, y, scale, r, g, b, width)
  env.text(text, width / 2 - (#text * 4 * scale - scale) / 2, y, scale, r, g, b)
end

-- the words on top: the stage, hits, misses, time (and arrows to a target
-- you are not looking at)
function T.drawHud(width, height)
  local top = 70
  if state == "ready" then
    centred("GUN TRAINING", top, 4, 255, 255, 255, width)
    centred("SHOOT THE GREEN TARGET TO START", top + 30, 2, 200, 240, 200, width)
    centred("CONTROLLER GUN MODE: POINT TO AIM, SWING TO SHOOT", top + 52, 2, 190, 200, 210, width)
    return
  end
  if state == "done" and last then
    local acc = last.shots > 0 and math.floor(last.hits / last.shots * 100 + 0.5) or 0
    centred("TRAINING DONE!", top, 4, 255, 230, 120, width)
    centred(string.format("HITS %d   MISSES %d   ACCURACY %d%%   TIME %.1f S", last.hits, last.misses, acc, last.time),
      top + 30, 2, 255, 255, 255, width)
    centred("SHOOT THE GREEN TARGET TO GO AGAIN", top + 52, 2, 200, 240, 200, width)
    return
  end
  local s = STAGES[stage]
  centred(string.format("STAGE %d/%d: %s", stage, #STAGES, s.name), top, 3, 255, 255, 255, width)
  if state == "between" then
    centred(string.format("STAGE %d DONE - NEXT IN %d", stage, math.ceil(pause)), top + 26, 2, 255, 230, 120, width)
  else
    centred(string.format("HITS %d/%d   MISSES %d   TIME %.1f", hits, s.count, misses, runTime), top + 26, 2,
      220, 225, 230, width)
  end
  -- a target off to the side or behind: an arrow at that edge
  if target then
    local cam = env.camera
    local want = math.atan2(target[1] - cam.x, target[3] - cam.z)
    local turn = (want - cam.yaw + math.pi) % (math.pi * 2) - math.pi
    if math.abs(turn) > 0.55 then
      local right = turn > 0
      local y = height / 2
      env.color(255, 220, 60, 230)
      for i = 0, 14 do
        local h = 15 - i
        local x = right and (width - 30 + i) or (30 - i)
        env.rect(x, y - h, 1, h * 2)
      end
      local word = math.abs(turn) > 2.4 and "BEHIND YOU" or (right and "TURN RIGHT" or "TURN LEFT")
      env.text(word, right and (width - 50 - #word * 8) or 50, y - 6, 2, 255, 220, 60)
    end
  end
end

function T.reset()
  state, target, pops, last = "ready", nil, {}, nil
end

return T
