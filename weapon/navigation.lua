local navigation = {}

local gridMinimum = -40
local gridMaximum = 40
local gridWidth = gridMaximum - gridMinimum + 1
local neighborOffsets = {
  {-1, 0}, {1, 0}, {0, -1}, {0, 1},
  {-1, -1}, {-1, 1}, {1, -1}, {1, 1},
}

local function cellIndex(x, z)
  local gridX = math.floor(x - gridMinimum + 0.5) + 1
  local gridZ = math.floor(z - gridMinimum + 0.5) + 1
  if gridX < 1 or gridX > gridWidth or gridZ < 1 or gridZ > gridWidth then
    return nil
  end
  return gridX + (gridZ - 1) * gridWidth, gridX, gridZ
end

local function cellPosition(index)
  local gridZ = math.floor((index - 1) / gridWidth) + 1
  local gridX = index - (gridZ - 1) * gridWidth
  return gridMinimum + gridX - 1, gridMinimum + gridZ - 1, gridX, gridZ
end

local function cellIsClear(x, z, cubes, radius)
  if x < gridMinimum + radius or x > gridMaximum - radius or
    z < gridMinimum + radius or z > gridMaximum - radius then
    return false
  end

  -- the big hall's blocks only matter near the hall (fast path search)
  local box = cubes.buildingBox
  local nearBuilding = not box or (x > box[1] - radius and x < box[2] + radius and
    z > box[3] - radius and z < box[4] + radius)
  for _, cube in ipairs(cubes) do
    -- blocks high overhead (the hall's roof) don't block walking
    if (nearBuilding or not cube.building) and cube[2] - cube[4] * 0.5 < 2.2 then
      local half = cube[4] * 0.5 + radius
      if math.abs(x - cube[1]) < half and math.abs(z - cube[3]) < half then
        return false
      end
    end
  end
  return true
end

function navigation.findNextWaypoint(startX, startZ, targetX, targetZ, cubes, radius, stopDistance)
  local startIndex, startGridX, startGridZ = cellIndex(startX, startZ)
  if not startIndex then return nil end

  local startCellX, startCellZ = cellPosition(startIndex)
  if not cellIsClear(startCellX, startCellZ, cubes, radius) then
    -- Standing next to a cube can round onto a blocked cell: start from the
    -- nearest clear neighbouring cell instead of giving up.
    local bestIndex, bestDistance
    for _, offset in ipairs(neighborOffsets) do
      local x, z = startCellX + offset[1], startCellZ + offset[2]
      local index = cellIndex(x, z)
      if index and cellIsClear(x, z, cubes, radius) then
        local d = (x - startX) ^ 2 + (z - startZ) ^ 2
        if not bestDistance or d < bestDistance then bestIndex, bestDistance = index, d end
      end
    end
    if not bestIndex then return nil end
    startIndex = bestIndex
    startCellX, startCellZ = cellPosition(startIndex)
  end

  local queue = {startIndex}
  local queueHead = 1
  local previous = {[startIndex] = startIndex}
  local goalIndex
  local minimumRange = math.max(radius + 0.7, stopDistance - 0.75)
  local maximumRange = stopDistance + 0.75

  while queueHead <= #queue do
    local current = queue[queueHead]
    queueHead = queueHead + 1
    local x, z, gridX, gridZ = cellPosition(current)
    local dx, dz = x - targetX, z - targetZ
    local targetDistance = math.sqrt(dx * dx + dz * dz)
    if targetDistance >= minimumRange and targetDistance <= maximumRange then
      goalIndex = current
      break
    end

    for _, offset in ipairs(neighborOffsets) do
      local nextGridX = gridX + offset[1]
      local nextGridZ = gridZ + offset[2]
      if nextGridX >= 1 and nextGridX <= gridWidth and
        nextGridZ >= 1 and nextGridZ <= gridWidth then
        local nextIndex = nextGridX + (nextGridZ - 1) * gridWidth
        local nextX, nextZ = cellPosition(nextIndex)
        if not previous[nextIndex] and cellIsClear(nextX, nextZ, cubes, radius) then
          local diagonal = offset[1] ~= 0 and offset[2] ~= 0
          if not diagonal or
            (cellIsClear(x + offset[1], z, cubes, radius) and
              cellIsClear(x, z + offset[2], cubes, radius)) then
            previous[nextIndex] = current
            queue[#queue + 1] = nextIndex
          end
        end
      end
    end
  end

  if not goalIndex then return nil end
  if goalIndex == startIndex then
    if math.abs(startCellX - startX) + math.abs(startCellZ - startZ) > 0.05 then
      return startCellX, startCellZ
    end
    return nil
  end
  local waypoint = goalIndex
  while previous[waypoint] ~= startIndex do
    waypoint = previous[waypoint]
    if not waypoint or waypoint == startIndex then return nil end
  end
  return cellPosition(waypoint)
end

function navigation.moveToward(x, z, targetX, targetZ, distance, cubes, radius)
  local dx, dz = targetX - x, targetZ - z
  local length = math.sqrt(dx * dx + dz * dz)
  if length < 0.0001 then return x, z, true end

  local amount = math.min(distance, length)
  local stepX, stepZ = dx / length * amount, dz / length * amount
  local substeps = math.max(1, math.ceil(amount / 0.1))
  stepX, stepZ = stepX / substeps, stepZ / substeps

  for _ = 1, substeps do
    if cellIsClear(x + stepX, z, cubes, radius) then
      x = x + stepX
    elseif cellIsClear(x, z + stepZ, cubes, radius) then
      z = z + stepZ
    end

    if cellIsClear(x, z + stepZ, cubes, radius) then
      z = z + stepZ
    elseif cellIsClear(x + stepX, z, cubes, radius) then
      x = x + stepX
    end
  end
  return x, z, math.abs(stepX) < 0.0001 and math.abs(stepZ) < 0.0001
end

return navigation
