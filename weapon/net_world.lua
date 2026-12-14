-- Multiplayer: everyone plays in the HOST's world.
--   map   : the host's map is loaded by every player ("G1|<map id>", each second)
--   props : the host sends every prop (weapon/sandbox.lua M.netSnapshot):
--           the ones that moved 20 times a second, all of them twice a second
--           ("E1|<list number>|<part>|<parts>|prop;prop;..."; list 0 = only
--           what moved). Ropes and wires as lines ("L1|...").
--   player actions (spawn, physgun, toolgun, undo, E) go to the host
--           ("A1|..."), sent 3 times (UDP can lose one); the host does them
--           and answers with a message ("T1|text").
local W = {}
local env
local lastDelta, lastFull, lastLines, lastMap = -10, -10, -10, -10
local fullSeq = 0
local sent = {}          -- host: prop id -> the text last sent
local mode = "off"       -- off / host / client (what we were last frame)
local outbox = {}        -- player: actions still to send again
local actionSeq = 0
local seen = {}          -- host: player id -> { [action number] = true }
local list = { seq = 0, parts = 0, got = {}, ids = {} } -- player: the full list coming in

local MAX_PACKET = 1150
-- cubes (weapon/cube_physics.lua) and the enemy, the same way
local lastCubes, lastCubesFull, lastEnemy = -10, -10, -10
local cubeSeq = 0
local wasAwake = {}      -- host: cube index -> it moved last time
local cubeGoal = {}      -- player: cube index -> where it is going
local enemyState = { hostActive = nil, health = nil, deadFor = 0, flash = 0 }
local targets = {}       -- host: player id -> the enemy's view of that player

function W.init(options) env = options end

-- host: send these prop lines, as few packets as fit
local function sendProps(net, texts, seq)
  local packets, current = {}, {}
  local size = 0
  for _, t in ipairs(texts) do
    if size + #t + 1 > MAX_PACKET and #current > 0 then
      packets[#packets + 1] = current
      current, size = {}, 0
    end
    current[#current + 1] = t
    size = size + #t + 1
  end
  if #current > 0 or seq > 0 then packets[#packets + 1] = current end
  for i, p in ipairs(packets) do
    net:sendWorld(string.format("E1|%d|%d|%d|%s", seq, seq > 0 and i or 0, seq > 0 and #packets or 0,
      table.concat(p, ";")))
  end
end

local function host(net, sb, now)
  sb.netClient = nil
  -- players' actions
  local inbox = net.actionInbox
  net.actionInbox = {}
  for _, a in ipairs(inbox) do
    local number, text = a.text:match("^(%d+)|(.+)$")
    number = tonumber(number)
    if number then
      seen[a.id] = seen[a.id] or {}
      local s = seen[a.id]
      if number == 0 or not s[number] then
        if number > 0 then
          s[number] = true
          s[number - 200] = nil
        end
        if text:sub(1, 2) == "w:" then
          W.hostAction(a.id, text:sub(3))
        else
          local reply = sb.netRun(a.id, text, env.playerAt and env.playerAt(a.id))
          if reply then net:sendWorldTo(a.id, "T1|" .. reply:sub(1, 120)) end
        end
      end
    end
  end
  sb.netForget(now)
  env.hostVehicles()
  if not net.peerIds or #net.peerIds() == 0 then return end
  if now - (W.lastVehicles or -10) >= 0.1 then
    W.lastVehicles = now
    net:sendWorld(env.vehicleText())
  end
  -- the props
  if now - lastDelta >= 0.05 then
    lastDelta = now
    local props, lines = sb.netSnapshot()
    local full = now - lastFull >= 0.5
    local texts = {}
    local alive = {}
    for _, p in ipairs(props) do
      alive[p.id] = true
      if full or sent[p.id] ~= p.text then texts[#texts + 1] = p.text end
      sent[p.id] = p.text
    end
    for id in pairs(sent) do if not alive[id] then sent[id] = nil end end
    if full then
      lastFull = now
      fullSeq = fullSeq % 1000000 + 1
      sendProps(net, texts, fullSeq)
    elseif #texts > 0 then
      sendProps(net, texts, 0)
    end
    if now - lastLines >= 0.1 then
      lastLines = now
      local text, size = {}, 0
      for _, l in ipairs(lines) do
        if size + #l + 1 > MAX_PACKET then break end
        text[#text + 1] = l
        size = size + #l + 1
      end
      net:sendWorld("L1|" .. table.concat(text, ";"))
    end
  end
  if now - lastMap >= 1 then
    lastMap = now
    net:sendWorld("G1|" .. env.mapId())
  end
  W.hostCubes(net, now)
  W.hostEnemy(net, now)
end

-- host: a player's action that is not about props
function W.hostAction(id, text)
  -- deathmatch: "pvp|<target>,<damage>" / "died|<killer>" (weapon/deathmatch.lua)
  if env.deathmatchAction and (text:sub(1, 4) == "pvp|" or text:sub(1, 5) == "died|") then
    env.deathmatchAction(id, text)
    return
  end
  local action, a, b, c, d = text:match("^(%a+)|([^,]*),?([^,]*),?([^,]*),?([^,]*)$")
  a, b, c, d = tonumber(a), tonumber(b), tonumber(c), tonumber(d)
  if action == "hurt" and a and a > 0 and a <= 200 then
    -- they hit the enemy
    env.hurtEnemy(a)
  elseif action == "wreck" and (a == 1 or a == 2) then
    env.wreckVehicle(a)
  elseif action == "vhurt" and (a == 1 or a == 2) and b and b > 0 and b <= 1000 then
    env.hurtVehicle(a, b)
  elseif action == "cubes" and a and b and c and d then
    local at = env.playerAt and env.playerAt(id)
    if at and (a - at[1]) ^ 2 + (c - at[3]) ^ 2 < 36 then env.dropCubes(a, b, c, d) end
  end
end

local function cubeText(i, cube)
  return string.format("%d,%.2f,%.2f,%.2f,%.3f,%.3f,%.3f,%.3f,%.2f,%02x%02x%02x", i, cube.x, cube.y, cube.z,
    cube.qw, cube.qx, cube.qy, cube.qz, cube.h * 2, cube.r, cube.g, cube.b)
end

-- host: the cubes that move (10 times a second), all of them every 3 s
function W.hostCubes(net, now)
  if now - lastCubes < 0.1 then return end
  lastCubes = now
  local P = env.cubes()
  local full = now - lastCubesFull >= 3
  local texts = {}
  for i = 0, P.count - 1 do
    local cube = P.bodies[i]
    local awake = cube.asleep == 0
    if full or awake or wasAwake[i] then texts[#texts + 1] = cubeText(i, cube) end
    wasAwake[i] = awake or nil
  end
  for i in pairs(wasAwake) do if i >= P.count then wasAwake[i] = nil end end
  if not full and #texts == 0 then
    if W.lastCount ~= P.count then net:sendWorld(string.format("C1|%d|0|0|0|", P.count)) end
    W.lastCount = P.count
    return
  end
  W.lastCount = P.count
  if full then
    lastCubesFull = now
    cubeSeq = cubeSeq % 1000000 + 1
  end
  local packets, current, size = {}, {}, 0
  for _, t in ipairs(texts) do
    if size + #t + 1 > MAX_PACKET and #current > 0 then
      packets[#packets + 1] = current
      current, size = {}, 0
    end
    current[#current + 1] = t
    size = size + #t + 1
  end
  packets[#packets + 1] = current
  for k, p in ipairs(packets) do
    net:sendWorld(string.format("C1|%d|%d|%d|%d|%s", P.count, full and cubeSeq or 0, k, #packets, table.concat(p, ";")))
  end
end

-- host: the enemy, 20 times a second
function W.hostEnemy(net, now)
  if now - lastEnemy < 0.05 then return end
  lastEnemy = now
  local e = env.enemy
  net:sendWorld(string.format("N1|%.2f,%.2f,%.2f,%.3f,%.1f,%d,%d,%.3f,%.3f,%.3f,%.3f,%s", e.x, e.y, e.z, e.yaw or 0,
    e.health or 0, e.active and 1 or 0, e.moving and 1 or 0, e.walkCycle or 0, e.shotFlash or 0, e.flashTime or 0,
    e.aimBlend or 0, tostring(e.aiState or "-"):gsub("[^%w_]", "")))
end

-- host: who the enemy goes for: the nearest player (you, or a joined one)
function W.enemyTarget(me)
  local net = env.network()
  if not net or net.role ~= "host" then return me end
  local e = env.enemy
  local best, bestD = (not me.dead) and me or nil, nil
  if best then bestD = (me.x - e.x) ^ 2 + (me.z - e.z) ^ 2 end
  for _, p in ipairs(net.players or {}) do
    if p.id ~= "HOST" then
      local d = (p.x - e.x) ^ 2 + (p.z - e.z) ^ 2
      if not bestD or d < bestD then
        local t = targets[p.id]
        if not t then
          local id = p.id
          t = setmetatable({ dead = false, noise = false, crouching = false,
            damage = function(amount) net:sendWorldTo(id, "H1|" .. math.floor(amount)) end }, { __index = me })
          targets[id] = t
        end
        t.x, t.y, t.z = p.x, p.y, p.z
        best, bestD = t, d
      end
    end
  end
  return best or me
end

local function client(net, sb, now, dt)
  if mode ~= "client" then
    -- joined: your own props go, the host's come
    sb.clearAll()
    sb.mirror = {}
    outbox, list = {}, { seq = 0, parts = 0, got = {}, ids = {} }
    env.cubes().clear()
    cubeGoal = {}
    enemyState = { hostActive = nil, health = nil, deadFor = 0 }
  end
  sb.netClient = function(text)
    if text:match("^hold|") then
      net:sendAction("0|" .. text)
    else
      actionSeq = actionSeq + 1
      outbox[#outbox + 1] = { text = actionSeq .. "|" .. text, left = 3, next = 0 }
    end
  end
  for i = #outbox, 1, -1 do
    local o = outbox[i]
    if now >= o.next then
      net:sendAction(o.text)
      o.left, o.next = o.left - 1, now + 0.06
      if o.left <= 0 then table.remove(outbox, i) end
    end
  end
  -- you hit the enemy since last frame: tell the host (its enemy is the real
  -- one). (Before the host's news below, which puts its health back.)
  local e = env.enemy
  if enemyState.health and e.health < enemyState.health - 0.01 then
    W.sendAction("w:hurt|" .. string.format("%.1f", math.min(200, enemyState.health - e.health)))
  end
  enemyState.health = e.health
  local inbox = net.worldInbox
  net.worldInbox = {}
  for _, data in ipairs(inbox) do
    local kind = data:sub(1, 3)
    if kind == "G1|" then
      local id = data:sub(4)
      if id:match("^[%w_]+$") and id ~= env.mapId() then
        env.loadMap(id)
        sb.mirror = {}
      end
    elseif kind == "L1|" then
      sb.netSetLines(data:sub(4))
    elseif kind == "T1|" then
      sb.netSay(data:sub(4, 123))
    elseif kind == "C1|" then
      W.clientCubes(data)
    elseif kind == "V2|" then
      env.applyVehicles(data)
    elseif kind == "N1|" then
      W.clientEnemy(data)
    elseif kind == "D1|" or kind == "H2|" then
      if env.deathmatchPacket then env.deathmatchPacket(data) end
    elseif kind == "H1|" then
      local amount = tonumber(data:sub(4))
      if amount and amount > 0 and amount <= 200 then env.damagePlayer(amount) end
    elseif kind == "E1|" then
      local seq, part, parts, body = data:match("^E1|(%d+)|(%d+)|(%d+)|(.*)$")
      seq, part, parts = tonumber(seq), tonumber(part), tonumber(parts)
      if seq then
        for rec in body:gmatch("[^;]+") do sb.netApply(rec) end
        if seq > 0 and parts > 0 and parts < 100 then
          if seq ~= list.seq then list = { seq = seq, parts = parts, got = {}, ids = {}, count = 0 } end
          if not list.got[part] then
            list.got[part] = true
            list.count = list.count + 1
            for id in body:gmatch("(%d+),[^;]*") do list.ids[tonumber(id)] = true end
            if list.count == list.parts then sb.netKeepOnly(list.ids) end
          end
        end
      end
    end
  end
  sb.netSmooth(dt)
  W.smoothCubes(dt)
  env.syncVehicles(dt)
  local e = env.enemy
  if not e.active and enemyState.hostActive then
    enemyState.deadFor = enemyState.deadFor + dt
    if enemyState.deadFor > 2 then env.respawnEnemy(e.x, e.y, e.z) end
  else
    enemyState.deadFor = 0
  end
end

-- player: cube lines from the host
function W.clientCubes(data)
  local count, seq, rest = data:match("^C1|(%d+)|(%d+)|%d+|%d+|(.*)$")
  count = tonumber(count)
  if not count then return end
  local P = env.cubes()
  P.setCount(count)
  for rec in rest:gmatch("[^;]+") do
    local f = {}
    for part in rec:gmatch("[^,]+") do f[#f + 1] = part end
    local i = tonumber(f[1])
    if i and i < count and #f == 10 and #f[10] == 6 then
      local v = {}
      for k = 2, 9 do v[k] = tonumber(f[k]) end
      if v[2] and v[3] and v[4] and v[5] and v[6] and v[7] and v[8] and v[9] then
        local c = f[10]
        local r, g, b = tonumber(c:sub(1, 2), 16), tonumber(c:sub(3, 4), 16), tonumber(c:sub(5, 6), 16)
        if i >= P.count then
          P.setPose(i, v[2], v[3], v[4], v[5], v[6], v[7], v[8], v[9], r, g, b)
        else
          cubeGoal[i] = { v[2], v[3], v[4], v[5], v[6], v[7], v[8], v[9], r, g, b }
        end
      end
    end
  end
end

-- player: cubes glide to where the host has them
function W.smoothCubes(dt)
  local P = env.cubes()
  local k = math.min(1, dt * 15)
  for i, t in pairs(cubeGoal) do
    if i >= P.count then
      cubeGoal[i] = nil
    else
      local b = P.bodies[i]
      local dx, dy, dz = t[1] - b.x, t[2] - b.y, t[3] - b.z
      local far = dx * dx + dy * dy + dz * dz
      local s = (b.qw * t[4] + b.qx * t[5] + b.qy * t[6] + b.qz * t[7]) < 0 and -1 or 1
      local kk = (far > 4 or math.abs(b.h * 2 - t[8]) > 0.01) and 1 or k
      P.setPose(i, b.x + dx * kk, b.y + dy * kk, b.z + dz * kk, b.qw + (t[4] * s - b.qw) * kk,
        b.qx + (t[5] * s - b.qx) * kk, b.qy + (t[6] * s - b.qy) * kk, b.qz + (t[7] * s - b.qz) * kk, t[8], t[9], t[10],
        t[11])
      local dot = math.abs(b.qw * t[4] + b.qx * t[5] + b.qy * t[6] + b.qz * t[7])
      if kk == 1 or (far < 1e-6 and dot > 0.99999) then cubeGoal[i] = nil end
    end
  end
  P.refresh()
end

-- player: the host's enemy
function W.clientEnemy(data)
  local f = {}
  for part in data:sub(4):gmatch("[^,]+") do f[#f + 1] = part end
  if #f < 11 then return end
  local n = {}
  for k = 1, 11 do n[k] = tonumber(f[k]) if not n[k] then return end end
  local e = env.enemy
  local active = n[6] == 1
  if enemyState.hostActive ~= nil and active ~= enemyState.hostActive then
    if active then env.respawnEnemy(n[1], n[2], n[3])
    elseif e.active then env.killEnemy() end
  elseif enemyState.hostActive == nil and active ~= e.active then
    if active then env.respawnEnemy(n[1], n[2], n[3]) else env.killEnemy() end
  end
  enemyState.hostActive = active
  if e.active then
    e.netTo = { n[1], n[2], n[3] }
    local dx, dz = n[1] - e.x, n[3] - e.z
    if dx * dx + dz * dz > 9 then e.x, e.y, e.z = n[1], n[2], n[3] end
    e.yaw, e.moving, e.walkCycle = n[4], n[7] == 1, n[8]
    if n[9] > 0.05 and (e.shotFlash or 0) <= 0.01 and env.enemyShot then env.enemyShot() end
    e.shotFlash, e.flashTime, e.aimBlend = n[9], n[10], n[11]
    e.aiState = f[12] ~= "-" and f[12] or e.aiState
  end
  e.health = n[5]
  enemyState.health = n[5]
end

-- player: the enemy glides to where the host has it (every frame)
function W.mirrorEnemy(dt)
  local e = env.enemy
  local t = e.netTo
  if not t or not e.active then return end
  local k = math.min(1, dt * 12)
  e.x, e.y, e.z = e.x + (t[1] - e.x) * k, e.y + (t[2] - e.y) * k, e.z + (t[3] - e.z) * k
end

-- is this computer a player in someone else's world? (then the host runs
-- the enemy and the cubes)
function W.mirrored()
  local net = env.network()
  return net and net.role == "client" or false
end

-- player: send a world action (3 times, the host keeps one)
function W.sendAction(text)
  local net = env.network()
  if not net or net.role ~= "client" then return end
  actionSeq = actionSeq + 1
  outbox[#outbox + 1] = { text = actionSeq .. "|" .. text, left = 3, next = 0 }
end

-- every frame (while playing or in the lobby)
function W.update(dt)
  local net, sb = env.network(), env.sandbox
  local now = env.seconds()
  local role = net and net.role or "off"
  if role == "host" then
    host(net, sb, now)
  elseif role == "client" then
    client(net, sb, now, dt)
  elseif mode == "client" then
    sb.netLeave()
    env.resetVehicles()
  elseif mode == "host" then
    env.resetVehicles()
  end
  if role ~= "host" then sent, seen, wasAwake, targets = {}, {}, {}, {} end
  if role ~= "host" then W.lastCount = nil end
  mode = role
end

-- host hand-over: this computer keeps the world it has (no clearing)
function W.keepWorld()
  mode = "off"
  cubeGoal = {}
  enemyState = { hostActive = nil, health = nil, deadFor = 0 }
  env.resetVehicles()
end

-- host hand-over: this player is the host now (player-only state goes)
function W.becameHost()
  cubeGoal = {}
  enemyState = { hostActive = nil, health = nil, deadFor = 0 }
  lastFull, lastCubesFull = -10, -10
  env.resetVehicles()
end

-- can this player change the world's map? (only the host or alone)
function W.canChangeMap()
  local net = env.network()
  return not net or net.role ~= "client"
end

return W
