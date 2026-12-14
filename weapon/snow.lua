-- Snow: flakes falling around you, and tracks pressed flat into the snowy
-- ground where you walk (footprints) and where the buggy's wheels roll.
-- Tracks slowly fill in again with new snow (they fade away).

local ffi = require("ffi")

local M = {}

local env -- project(x,y,z) -> sx,sy,z ; focal() ; raster ; SDL ; renderer ; flush ; groundAt ; camera

-- ---------- falling flakes ----------
local FLAKES, FLAKES_LOW = 900, 300
local RANGE = 16          -- flakes fill a box this far around you (m)
local BELOW, ABOVE = 5, 10 -- and this far below / above your eyes
local flakes = {}

local function newFlake(f, cx, cy, cz, anywhereY)
  f.x = cx + (math.random() * 2 - 1) * RANGE
  f.z = cz + (math.random() * 2 - 1) * RANGE
  f.y = anywhereY and (cy - BELOW + math.random() * (BELOW + ABOVE)) or (cy + ABOVE)
  f.fall = 0.9 + math.random() * 0.9
  f.size = 0.03 + math.random() * 0.035
  f.phase = math.random() * 6.28
  f.sway = 0.2 + math.random() * 0.35
end

-- ---------- tracks ----------
local MAX_MARKS = 700
local FADE_AFTER, FADE_TIME = 60, 40 -- seconds: then they fill in with snow
local marks, markStart = {}, 1        -- ring of marks
local markCount = 0
local lastStep -- last footprint
local stepSide = 1
local lastWheels = {}
local clock = 0

local function addMark(mark)
  mark.born = clock
  local index
  if markCount < MAX_MARKS then
    markCount = markCount + 1
    index = (markStart + markCount - 2) % MAX_MARKS + 1
  else
    index = markStart
    markStart = markStart % MAX_MARKS + 1
  end
  marks[index] = mark
end

local function onFlatGround(x, z)
  local g = env.groundAt and env.groundAt(x, z) or 0
  return g < 0.03
end

-- a flat four-corner shape on the ground
local function footprint(x, z, dirX, dirZ)
  local fx, fz = dirX * 0.15, dirZ * 0.15   -- half length
  local rx, rz = dirZ * 0.065, -dirX * 0.065 -- half width
  return { kind = 1,
    x + fx + rx, z + fz + rz, x + fx - rx, z + fz - rz,
    x - fx - rx * 0.8, z - fz - rz * 0.8, x - fx + rx * 0.8, z - fz + rz * 0.8 }
end

local function tyreTrack(x1, z1, x2, z2, half)
  local dx, dz = x2 - x1, z2 - z1
  local length = math.sqrt(dx * dx + dz * dz)
  if length < 1e-4 then return nil end
  local rx, rz = dz / length * half, -dx / length * half
  return { kind = 2, x1 + rx, z1 + rz, x2 + rx, z2 + rz, x2 - rx, z2 - rz, x1 - rx, z1 - rz }
end

function M.update(dt, player, car, low)
  clock = clock + dt
  local cam = env.camera
  -- flakes
  local want = low and FLAKES_LOW or FLAKES
  while #flakes < want do
    local f = {}
    newFlake(f, cam.x, cam.y, cam.z, true)
    flakes[#flakes + 1] = f
  end
  while #flakes > want do flakes[#flakes] = nil end
  local windX, windZ = 0.35, 0.12
  for i = 1, #flakes do
    local f = flakes[i]
    f.phase = f.phase + dt * 1.3
    f.y = f.y - f.fall * dt
    f.x = f.x + (windX + math.sin(f.phase) * f.sway) * dt
    f.z = f.z + (windZ + math.cos(f.phase * 0.8) * f.sway) * dt
    -- stay around the camera: wrap at the sides, start again at the top
    local dx, dz = f.x - cam.x, f.z - cam.z
    if dx > RANGE then f.x = f.x - 2 * RANGE elseif dx < -RANGE then f.x = f.x + 2 * RANGE end
    if dz > RANGE then f.z = f.z - 2 * RANGE elseif dz < -RANGE then f.z = f.z + 2 * RANGE end
    if f.y < cam.y - BELOW or f.y < -0.05 or f.y > cam.y + ABOVE + 2 then
      newFlake(f, cam.x, cam.y, cam.z, false) -- start again at the top
    end
  end

  -- footprints: one every 0.6 m while walking on the ground
  local walking = player and player.grounded and not player.dead and
    not (player.inVehicle and player.inVehicle()) and (player.y or 0) < 0.05
  if walking then
    if not lastStep then
      lastStep = { player.x, player.z }
    else
      local dx, dz = player.x - lastStep[1], player.z - lastStep[2]
      local d = math.sqrt(dx * dx + dz * dz)
      if d > 2.5 then
        lastStep = { player.x, player.z } -- teleported
      elseif d >= 0.6 then
        local ux, uz = dx / d, dz / d
        stepSide = -stepSide
        local x, z = player.x + uz * 0.12 * stepSide, player.z - ux * 0.12 * stepSide
        if onFlatGround(x, z) then addMark(footprint(x, z, ux, uz)) end
        lastStep = { player.x, player.z }
      end
    end
  else
    lastStep = nil
  end

  -- tyre tracks from each wheel touching the ground
  if car and car.wheels and not car.exploded then
    local fx, fz = math.sin(car.yaw), math.cos(car.yaw)
    local rx, rz = math.cos(car.yaw), -math.sin(car.yaw)
    for index, wheel in ipairs(car.wheels) do
      local x = car.x + rx * wheel.lx + fx * wheel.lz
      local z = car.z + rz * wheel.lx + fz * wheel.lz
      local last = lastWheels[index]
      if wheel.contact and onFlatGround(x, z) then
        if not last then
          lastWheels[index] = { x, z }
        else
          local dx, dz = x - last[1], z - last[2]
          local d = dx * dx + dz * dz
          if d > 9 then
            lastWheels[index] = { x, z }
          elseif d >= 0.16 then
            local mark = tyreTrack(last[1], last[2], x, z, 0.16)
            if mark then addMark(mark) end
            lastWheels[index] = { x, z }
          end
        end
      else
        lastWheels[index] = nil
      end
    end
  end
end

-- ---------- drawing (one batch each) ----------
local maxVerts = 4 * math.max(MAX_MARKS, FLAKES)
local vertices = ffi.new("SDL_Vertex[?]", maxVerts)
local depths = ffi.new("float[?]", maxVerts)
local indices = ffi.new("int[?]", maxVerts / 4 * 6)
for q = 0, maxVerts / 4 - 1 do
  local v, i = q * 4, q * 6
  indices[i], indices[i + 1], indices[i + 2] = v, v + 1, v + 2
  indices[i + 3], indices[i + 4], indices[i + 5] = v, v + 2, v + 3
end

local function vertex(index, sx, sy, z, r, g, b, a)
  local vert = vertices[index]
  vert.position.x, vert.position.y = sx, sy
  vert.color.r, vert.color.g, vert.color.b, vert.color.a = r, g, b, a
  vert.tex_coord.x, vert.tex_coord.y = 0, 0
  depths[index] = z
end

local function submit(quads)
  if quads == 0 then return end
  env.flush()
  local raster = env.raster
  if raster.active and raster.geometry(nil, vertices, depths, quads * 4, indices, quads * 6) then return end
  env.SDL.SDL_RenderGeometry(env.renderer, nil, vertices, quads * 4, indices, quads * 6)
end

-- Pressed-down snow: a little grey-blue, drawn just above the ground.
function M.drawMarks()
  if markCount == 0 then return end
  local project, cam = env.project, env.camera
  local quads = 0
  local reach = 45 * 45
  for n = 0, markCount - 1 do
    local mark = marks[(markStart + n - 1) % MAX_MARKS + 1]
    local dx, dz = mark[1] - cam.x, mark[2] - cam.z
    if dx * dx + dz * dz < reach then
      local age = clock - mark.born
      local fade = age < FADE_AFTER and 1 or math.max(0, 1 - (age - FADE_AFTER) / FADE_TIME)
      if fade > 0 then
        local alpha = math.floor((mark.kind == 2 and 150 or 130) * fade)
        local v = quads * 4
        local ok = true
        for k = 0, 3 do
          local sx, sy, z = project(mark[k * 2 + 1], 0.013, mark[k * 2 + 2])
          if not sx or z < 0.15 then ok = false break end
          vertex(v + k, sx, sy, z, 150, 165, 185, alpha)
        end
        if ok then quads = quads + 1 end
      end
    end
  end
  submit(quads)
end

-- Flakes: small white squares, smaller further away.
function M.drawFlakes()
  local project, cam = env.project, env.camera
  local focal = env.focal()
  local quads = 0
  for i = 1, #flakes do
    local f = flakes[i]
    if f.y > 0 then
      local sx, sy, z = project(f.x, f.y, f.z)
      if sx and z > 0.6 then
        local half = math.max(0.8, math.min(3.5, f.size * focal / z))
        local alpha = z > 11 and math.floor(240 * math.max(0, 1 - (z - 11) / 6)) or 240
        if alpha > 10 then
          local v = quads * 4
          vertex(v, sx - half, sy - half, z, 255, 255, 255, alpha)
          vertex(v + 1, sx + half, sy - half, z, 255, 255, 255, alpha)
          vertex(v + 2, sx + half, sy + half, z, 255, 255, 255, alpha)
          vertex(v + 3, sx - half, sy + half, z, 255, 255, 255, alpha)
          quads = quads + 1
        end
      end
    end
  end
  submit(quads)
end

function M.init(options)
  env = options
end

return M
