-- Enemy brain: patrol -> notice player -> chase -> attack (strafe + shoot)
-- -> search last known position -> back to patrol.
-- Movement always goes through navigation.lua so the enemy walks around cubes.

local ai = {}

local SIGHT_RANGE = 26
local SIGHT_FOV_COS = math.cos(math.rad(70)) -- 140 degree view cone
local FEEL_RANGE = 1.5                       -- notices you this close even from behind
-- Footsteps: each step makes a noise (radius set by the game: run loud,
-- walk medium, crouch quiet). Boxes in the way muffle it to half the range.
local ATTACK_RANGE = 14
local PREFERRED_RANGE = 7
local PATROL_SPEED = 1.0
local CHASE_SPEED = 2.1
local STRAFE_SPEED = 1.3
local SEARCH_TIME = 4.0
-- navigation.findNextWaypoint needs a stop distance of at least ~1.3 to find a goal.
local ARRIVE_DISTANCE = 1.4

local function distance2D(ax, az, bx, bz)
  local dx, dz = bx - ax, bz - az
  return math.sqrt(dx * dx + dz * dz)
end

local function pointInsideCube(x, z, cubes, radius)
  for _, cube in ipairs(cubes) do
    local half = cube[4] * 0.5 + radius
    if math.abs(x - cube[1]) < half and math.abs(z - cube[3]) < half then
      return cube
    end
  end
  return nil
end

-- Push the enemy out of any cube it overlaps (e.g. after spawning inside one).
local function resolveCubeOverlap(enemy, cubes, radius)
  for _ = 1, 4 do
    local cube = pointInsideCube(enemy.x, enemy.z, cubes, radius)
    if not cube then return end
    local half = cube[4] * 0.5 + radius + 0.01
    local dx, dz = enemy.x - cube[1], enemy.z - cube[3]
    if half - math.abs(dx) < half - math.abs(dz) then
      enemy.x = cube[1] + (dx >= 0 and half or -half)
    else
      enemy.z = cube[3] + (dz >= 0 and half or -half)
    end
  end
end

local function faceToward(enemy, x, z, dt, turnRate)
  local dx, dz = x - enemy.x, z - enemy.z
  if dx * dx + dz * dz < 0.0001 then return end
  local target = math.atan2(dx, dz)
  local delta = math.atan2(math.sin(target - enemy.yaw), math.cos(target - enemy.yaw))
  enemy.yaw = enemy.yaw + delta * math.min(1, dt * (turnRate or 8))
end

-- Walk along the navigation grid toward (targetX, targetZ).
-- Returns true while it is still making progress.
local function travel(enemy, ctx, targetX, targetZ, stopDistance, speed, dt)
  local nav = enemy.navigation
  local radius = ctx.radius
  local waypointX, waypointZ = enemy.pathWaypointX, enemy.pathWaypointZ
  local waypointDistance = waypointX and distance2D(enemy.x, enemy.z, waypointX, waypointZ) or math.huge
  local targetShift = enemy.pathTargetX and
    distance2D(targetX, targetZ, enemy.pathTargetX, enemy.pathTargetZ) or math.huge

  if enemy.pathTimer <= 0 or waypointDistance < 0.35 or targetShift > 1 then
    waypointX, waypointZ = nav.findNextWaypoint(
      enemy.x, enemy.z, targetX, targetZ, ctx.cubes, radius, stopDistance)
    enemy.pathWaypointX, enemy.pathWaypointZ = waypointX, waypointZ
    enemy.pathTargetX, enemy.pathTargetZ = targetX, targetZ
    enemy.pathTimer = 0.45
  end

  if not waypointX then return false end
  faceToward(enemy, waypointX, waypointZ, dt, 10)
  enemy.x, enemy.z = nav.moveToward(enemy.x, enemy.z, waypointX, waypointZ,
    speed * dt, ctx.cubes, radius)
  enemy.walkCycle = enemy.walkCycle + dt * 7 * (speed / 1.15)
  enemy.moving = true
  return true
end

local function pickPatrolPoint(enemy, ctx)
  local homeX, homeZ = enemy.homeX or enemy.x, enemy.homeZ or enemy.z
  for _ = 1, 12 do
    local angle = math.random() * math.pi * 2
    local reach = 3 + math.random() * 7
    local x, z = homeX + math.sin(angle) * reach, homeZ + math.cos(angle) * reach
    if math.abs(x) < 495 and math.abs(z) < 495 and
      not pointInsideCube(x, z, ctx.cubes, ctx.radius + 0.3) then
      return x, z
    end
  end
  return homeX, homeZ
end

local function setState(enemy, state)
  enemy.aiState = state
  enemy.aiTimer = 0
  enemy.pathWaypointX, enemy.pathWaypointZ = nil, nil
  enemy.pathTimer = 0
  if state == "attack" then
    -- Reaction time: don't fire the instant it spots you.
    enemy.attackCooldown = math.max(enemy.attackCooldown or 0, 0.45)
  end
end

-- ctx: { player=, cubes=, radius=, canSeePlayer=function()->bool, playerDead=bool }
-- Returns true when the enemy wants to shoot this frame (cooldown is handled by caller).
function ai.update(enemy, dt, ctx)
  local player = ctx.player
  enemy.moving = false
  enemy.aiTimer = (enemy.aiTimer or 0) + dt
  if not enemy.aiState then
    enemy.homeX, enemy.homeZ = enemy.x, enemy.z
    setState(enemy, "patrol")
  end
  resolveCubeOverlap(enemy, ctx.cubes, ctx.radius)

  local distance = distance2D(enemy.x, enemy.z, player.x, player.z)
  local canSee = false
  if not ctx.playerDead and distance <= SIGHT_RANGE and ctx.canSeePlayer() then
    local forwardX, forwardZ = math.sin(enemy.yaw), math.cos(enemy.yaw)
    local toX, toZ = (player.x - enemy.x) / math.max(distance, 0.001),
      (player.z - enemy.z) / math.max(distance, 0.001)
    local inCone = forwardX * toX + forwardZ * toZ >= SIGHT_FOV_COS
    local alerted = enemy.aiState == "chase" or enemy.aiState == "attack"
    canSee = inCone or distance <= FEEL_RANGE or alerted
  end
  -- Heard a footstep: go and check where it came from.
  local noise = ctx.noise
  if noise and noise.id ~= enemy.lastHeardId and not ctx.playerDead then
    enemy.lastHeardId = noise.id
    local reach = noise.radius
    if ctx.soundBlocked and ctx.soundBlocked(noise.x, noise.z) then reach = reach * 0.5 end
    if distance2D(enemy.x, enemy.z, noise.x, noise.z) <= reach and not canSee then
      enemy.heardTime = 0.8
      enemy.lastSeenX, enemy.lastSeenZ = noise.x, noise.z
      if enemy.aiState == "patrol" or enemy.aiState == "search" then
        setState(enemy, "search") -- walk to the sound, then look around
      end
    end
  end
  -- Getting shot always makes it notice you.
  if enemy.flashTime > 0 and not ctx.playerDead then
    enemy.lastSeenX, enemy.lastSeenZ = player.x, player.z
    if enemy.aiState == "patrol" or enemy.aiState == "search" then setState(enemy, "chase") end
  end
  if canSee then
    enemy.lastSeenX, enemy.lastSeenZ = player.x, player.z
  end

  local state = enemy.aiState
  local wantsToShoot = false
  -- Just heard something: turn toward it first.
  if enemy.heardTime and enemy.heardTime > 0 then
    enemy.heardTime = enemy.heardTime - dt
    if enemy.lastSeenX then faceToward(enemy, enemy.lastSeenX, enemy.lastSeenZ, dt, 6) end
  end

  if ctx.playerDead and (state == "chase" or state == "attack") then
    setState(enemy, "patrol")
    state = "patrol"
  end

  if state == "patrol" then
    if canSee then
      setState(enemy, "chase")
    else
      if not enemy.patrolX or enemy.aiTimer > 9 or
        distance2D(enemy.x, enemy.z, enemy.patrolX, enemy.patrolZ) < ARRIVE_DISTANCE + 0.9 then
        if enemy.aiTimer > 1.5 or not enemy.patrolX then -- short pause at each point
          enemy.patrolX, enemy.patrolZ = pickPatrolPoint(enemy, ctx)
          enemy.aiTimer = 0
        end
      elseif not travel(enemy, ctx, enemy.patrolX, enemy.patrolZ, ARRIVE_DISTANCE, PATROL_SPEED, dt) then
        enemy.patrolX = nil -- unreachable, pick another
      end
    end

  elseif state == "chase" then
    if canSee and distance <= ATTACK_RANGE then
      setState(enemy, "attack")
    elseif not canSee and enemy.aiTimer > 0.6 then
      setState(enemy, "search")
    else
      local targetX, targetZ = enemy.lastSeenX or player.x, enemy.lastSeenZ or player.z
      travel(enemy, ctx, targetX, targetZ, PREFERRED_RANGE, CHASE_SPEED, dt)
    end

  elseif state == "attack" then
    if not canSee then
      setState(enemy, "search")
    elseif distance > ATTACK_RANGE + 2 then
      setState(enemy, "chase")
    else
      faceToward(enemy, player.x, player.z, dt, 12)
      wantsToShoot = true
      -- Strafe sideways, switching direction every so often, and keep a fighting distance.
      enemy.strafeTimer = (enemy.strafeTimer or 0) - dt
      if enemy.strafeTimer <= 0 then
        enemy.strafeDir = (math.random() < 0.5) and -1 or 1
        enemy.strafeTimer = 0.9 + math.random() * 1.4
      end
      local toX, toZ = (player.x - enemy.x) / math.max(distance, 0.001),
        (player.z - enemy.z) / math.max(distance, 0.001)
      local sideX, sideZ = toZ * enemy.strafeDir, -toX * enemy.strafeDir
      local approach = 0
      if distance > PREFERRED_RANGE + 1.5 then approach = 1
      elseif distance < PREFERRED_RANGE - 2.5 then approach = -1 end
      local moveX = sideX + toX * approach
      local moveZ = sideZ + toZ * approach
      local beforeX, beforeZ = enemy.x, enemy.z
      enemy.x, enemy.z = enemy.navigation.moveToward(enemy.x, enemy.z,
        enemy.x + moveX, enemy.z + moveZ, STRAFE_SPEED * dt, ctx.cubes, ctx.radius)
      if distance2D(beforeX, beforeZ, enemy.x, enemy.z) < STRAFE_SPEED * dt * 0.3 then
        enemy.strafeDir = -(enemy.strafeDir or 1) -- bumped into a cube, go the other way
        enemy.strafeTimer = 1.0
      else
        enemy.moving = true
        enemy.walkCycle = enemy.walkCycle + dt * 6
      end
    end

  elseif state == "search" then
    if canSee then
      setState(enemy, "chase")
    elseif enemy.lastSeenX and
      distance2D(enemy.x, enemy.z, enemy.lastSeenX, enemy.lastSeenZ) > ARRIVE_DISTANCE + 0.9 and
      enemy.aiTimer < 8 and
      travel(enemy, ctx, enemy.lastSeenX, enemy.lastSeenZ, ARRIVE_DISTANCE, CHASE_SPEED * 0.8, dt) then
      -- walking to where it last saw you
    else
      -- Look around at the spot, then give up.
      if not enemy.searchStarted then enemy.searchStarted = enemy.aiTimer end
      enemy.yaw = enemy.yaw + math.sin((enemy.aiTimer - enemy.searchStarted) * 2.2) * dt * 2.5
      if enemy.aiTimer - enemy.searchStarted > SEARCH_TIME then
        enemy.searchStarted = nil
        enemy.homeX, enemy.homeZ = enemy.x, enemy.z
        setState(enemy, "patrol")
      end
    end
  end

  return wantsToShoot and canSee and distance <= ATTACK_RANGE
end

function ai.reset(enemy)
  enemy.aiState = nil
  enemy.aiTimer = 0
  enemy.patrolX, enemy.patrolZ = nil, nil
  enemy.lastSeenX, enemy.lastSeenZ = nil, nil
  enemy.searchStarted = nil
  enemy.pathWaypointX, enemy.pathWaypointZ = nil, nil
end

return ai
