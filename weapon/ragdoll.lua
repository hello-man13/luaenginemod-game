local ragdoll = {}

ragdoll.jointLayout = {
  { name = "pelvis", x = 0, y = 0.82, z = 0, radius = 0.08 },
  { name = "chest", x = 0, y = 1.22, z = 0, radius = 0.08 },
  { name = "neck", x = 0, y = 1.49, z = 0, radius = 0.06 },
  { name = "head", x = 0, y = 1.68, z = 0, radius = 0.11 },
  { name = "leftShoulder", x = -0.29, y = 1.29, z = 0, radius = 0.07 },
  { name = "leftElbow", x = -0.44, y = 1.02, z = 0, radius = 0.06 },
  { name = "leftHand", x = -0.49, y = 0.73, z = 0, radius = 0.05 },
  { name = "rightShoulder", x = 0.29, y = 1.29, z = 0, radius = 0.07 },
  { name = "rightElbow", x = 0.44, y = 1.02, z = 0, radius = 0.06 },
  { name = "rightHand", x = 0.49, y = 0.73, z = 0, radius = 0.05 },
  { name = "leftHip", x = -0.15, y = 0.69, z = 0, radius = 0.07 },
  { name = "leftKnee", x = -0.15, y = 0.39, z = 0, radius = 0.06 },
  { name = "leftFoot", x = -0.15, y = 0.09, z = 0.05, radius = 0.05 },
  { name = "rightHip", x = 0.15, y = 0.69, z = 0, radius = 0.07 },
  { name = "rightKnee", x = 0.15, y = 0.39, z = 0, radius = 0.06 },
  { name = "rightFoot", x = 0.15, y = 0.09, z = 0.05, radius = 0.05 },
}

ragdoll.segmentLayout = {
  { "pelvis", "chest", 0.20, 48, 78, 122 },
  { "chest", "neck", 0.14, 48, 135, 125 },
  { "neck", "head", 0.15, 204, 151, 111 },
  { "chest", "leftShoulder", 0.11, 48, 135, 125 },
  { "leftShoulder", "leftElbow", 0.095, 43, 117, 108 },
  { "leftElbow", "leftHand", 0.065, 190, 139, 101 },
  { "chest", "rightShoulder", 0.11, 48, 135, 125 },
  { "rightShoulder", "rightElbow", 0.095, 43, 117, 108 },
  { "rightElbow", "rightHand", 0.065, 190, 139, 101 },
  { "pelvis", "leftHip", 0.11, 48, 78, 122 },
  { "leftHip", "leftKnee", 0.105, 48, 78, 122 },
  { "leftKnee", "leftFoot", 0.085, 105, 63, 38 },
  { "pelvis", "rightHip", 0.11, 48, 78, 122 },
  { "rightHip", "rightKnee", 0.105, 48, 78, 122 },
  { "rightKnee", "rightFoot", 0.085, 105, 63, 38 },
}

local function rotateLocal(x, z, yaw)
  local cosine, sine = math.cos(yaw), math.sin(yaw)
  return x * cosine + z * sine, -x * sine + z * cosine
end

local function collideWithWorld(node, cubes, crushedBy, pinUnderCube)
  local radius = node.radius
  if node.y < radius then
    node.y = radius
    node.py = node.y + math.max(0, node.py - node.y) * 0.14
  end

  -- A crushed body stays pinned under the cube that crushed it.
  if crushedBy then
    local half = crushedBy[4] * 0.5
    if math.abs(node.x - crushedBy[1]) < half and math.abs(node.z - crushedBy[3]) < half then
      local ceiling = math.max(radius, crushedBy[2] - half)
      if node.y > ceiling then
        node.y = ceiling
        node.py = node.y
      end
      -- after the first splat, parts trapped under the cube can't slide out
      if pinUnderCube then
        if not node.pinX then node.pinX, node.pinZ = node.x, node.z end
        node.x, node.z = node.pinX, node.pinZ
        node.px, node.pz = node.x, node.z
      end
    end
  end

  for _, cube in ipairs(cubes) do
    if cube == crushedBy then goto continue end
    local half = cube[4] * 0.5
    local minX, maxX = cube[1] - half - radius, cube[1] + half + radius
    local minY, maxY = cube[2] - half - radius, cube[2] + half + radius
    local minZ, maxZ = cube[3] - half - radius, cube[3] + half + radius
    if node.x > minX and node.x < maxX and node.y > minY and node.y < maxY and
      node.z > minZ and node.z < maxZ then
      local distances = {
        node.x - minX, maxX - node.x,
        node.y - minY, maxY - node.y,
        node.z - minZ, maxZ - node.z,
      }
      local side = 1
      for index = 2, 6 do
        if distances[index] < distances[side] then side = index end
      end
      if side == 1 then node.x = minX
      elseif side == 2 then node.x = maxX
      elseif side == 3 then node.y = minY
      elseif side == 4 then node.y = maxY
      elseif side == 5 then node.z = minZ
      else node.z = maxZ end
      node.px, node.py, node.pz = node.x, node.y, node.z
    end
    ::continue::
  end
end

local function collideWithPlayer(node, playerBody)
  if not playerBody or node.y + node.radius < playerBody.y or
    node.y - node.radius > playerBody.y + playerBody.height then
    return
  end

  local dx, dz = node.x - playerBody.x, node.z - playerBody.z
  local minimumDistance = node.radius + playerBody.radius
  local distanceSquared = dx * dx + dz * dz
  if distanceSquared >= minimumDistance * minimumDistance then return end

  local distance = math.sqrt(distanceSquared)
  local normalX, normalZ
  if distance > 0.0001 then
    normalX, normalZ = dx / distance, dz / distance
  else
    normalX, normalZ = 1, 0
  end

  local push = minimumDistance - distance
  node.x = node.x + normalX * push
  node.z = node.z + normalZ * push
  node.px, node.pz = node.x, node.z
end

-- layout (optional): { [jointName] = { x=, y=, z=, radius= } } in body-local
-- metres, taken from a character model's real joints so the physics skeleton
-- lines up with the mesh. Missing joints fall back to jointLayout.
function ragdoll.create(x, y, z, yaw, layout)
  local nodes, indices = {}, {}
  for index, defaultTemplate in ipairs(ragdoll.jointLayout) do
    local template = defaultTemplate
    local custom = layout and layout[defaultTemplate.name]
    if custom then
      template = {
        name = defaultTemplate.name,
        x = custom.x, y = custom.y, z = custom.z,
        radius = custom.radius or defaultTemplate.radius,
      }
    end
    local offsetX, offsetZ = rotateLocal(template.x, template.z, yaw)
    local node = {
      name = template.name,
      x = x + offsetX,
      y = y + template.y,
      z = z + offsetZ,
      restX = x + offsetX,
      restY = y + template.y,
      restZ = z + offsetZ,
      radius = template.radius,
    }
    local spread = math.random() * 2 - 1
    local vx = math.sin(yaw) * 1.7 + spread * 1.8
    local vz = math.cos(yaw) * 1.7 + (math.random() * 2 - 1) * 1.8
    local vy = template.name == "chest" and 3.2 or
      template.name == "head" and 2.2 or 0.5 + math.random() * 1.8
    node.px, node.py, node.pz = node.x - vx / 60, node.y - vy / 60, node.z - vz / 60
    nodes[index] = node
    indices[template.name] = index
  end

  local constraints = {}
  local function addConstraint(first, second)
    local a, b = nodes[indices[first]], nodes[indices[second]]
    local dx, dy, dz = b.x - a.x, b.y - a.y, b.z - a.z
    constraints[#constraints + 1] = {
      a = a,
      b = b,
      length = math.sqrt(dx * dx + dy * dy + dz * dz),
    }
  end

  for _, segment in ipairs(ragdoll.segmentLayout) do
    addConstraint(segment[1], segment[2])
  end
  addConstraint("leftShoulder", "rightShoulder")
  addConstraint("leftHip", "rightHip")
  addConstraint("pelvis", "chest")
  -- Cross braces keep the chest and hips stiff (no folding torso).
  addConstraint("leftShoulder", "pelvis")
  addConstraint("rightShoulder", "pelvis")
  addConstraint("leftHip", "chest")
  addConstraint("rightHip", "chest")
  addConstraint("leftShoulder", "neck")
  addConstraint("rightShoulder", "neck")
  addConstraint("head", "chest")

  return {
    nodes = nodes,
    indices = indices,
    constraints = constraints,
    originX = x,
    originY = y,
    originZ = z,
    yaw = yaw,
  }
end

-- Crushed by a heavy prop: the bones break. Joints get thin, the body splats
-- outward and its parts can fold into each other (only stretching is limited),
-- so it lies flat and limp like it has no bones at all.
function ragdoll.crush(body, cube)
  body.crushed = true
  body.crushedBy = cube
  body.crushTime = 0
  for _, node in ipairs(body.nodes) do
    node.radius = 0.03
    local dx, dz = node.x - cube[1], node.z - cube[3]
    local distance = math.sqrt(dx * dx + dz * dz) + 0.001
    -- torso stays pinned; arms, legs and head get squeezed out from under it
    local name = node.name
    local splat = 0.5
    if name:find("Hand") or name:find("Foot") or name == "head" then
      splat = 4.5 + math.random() * 1.5
    elseif name:find("Elbow") or name:find("Knee") then
      splat = 3.0 + math.random()
    end
    node.px = node.x - dx / distance * splat / 60
    node.pz = node.z - dz / distance * splat / 60
    node.py = node.y + 6 / 60
  end
end

function ragdoll.update(body, dt, cubes, playerBody)
  dt = math.min(dt, 0.05)
  if body.crushed then body.crushTime = (body.crushTime or 0) + dt end
  local gravity = 15 * dt * dt
  for _, node in ipairs(body.nodes) do
    local x, y, z = node.x, node.y, node.z
    node.x = node.x + (node.x - node.px) * 0.985
    node.y = node.y + (node.y - node.py) * 0.985 - gravity
    node.z = node.z + (node.z - node.pz) * 0.985
    node.px, node.py, node.pz = x, y, z
  end

  for _ = 1, 7 do
    for _, constraint in ipairs(body.constraints) do
      local a, b = constraint.a, constraint.b
      local dx, dy, dz = b.x - a.x, b.y - a.y, b.z - a.z
      local distance = math.sqrt(dx * dx + dy * dy + dz * dz)
      local limit = body.crushed and constraint.length * 1.25 or nil
      if distance > 0.0001 and (not limit or distance > limit) then
        local target = limit or constraint.length
        local correction = (distance - target) / (distance * 2)
        dx, dy, dz = dx * correction, dy * correction, dz * correction
        a.x, a.y, a.z = a.x + dx, a.y + dy, a.z + dz
        b.x, b.y, b.z = b.x - dx, b.y - dy, b.z - dz
      end
    end
    for _, node in ipairs(body.nodes) do
      collideWithWorld(node, cubes, body.crushedBy,
        body.crushed and (body.crushTime or 0) > 0.3)
      collideWithPlayer(node, playerBody)
    end
  end
end

return ragdoll
