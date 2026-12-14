-- DEATHMATCH (multiplayer): every player against every player.
--
-- The HOST turns it on in the lobby (DEATHMATCH checkbox, KILLS TO WIN) and
-- keeps the score. While it is on, for everyone in the game:
--   * the developer console can't be opened
--   * the cheats are off: SHIELD ME, INF HEALTH, INF ARMOR CAR (they come
--     back as they were when deathmatch ends or you leave)
--   * your shots hurt other players (pistol, revolver, shotgun, Desk VR guns);
--     a hit on the head does double
--   * you come back 5 s after dying, somewhere away from the others
--   * the first to KILLS TO WIN wins the round; 10 s later the scores reset
--
-- Network messages (through weapon/net_world.lua):
--   player -> host  "w:pvp|<target id>,<damage>"   I shot that player
--                   "w:died|<killer id or ->"       I died (last shot by)
--   host -> one     "H2|<damage>|<attacker id>"    you were shot
--   host -> all     "D1|..." twice a second: on/off, kills to win, the last
--                   kill, the winner, every player's kills / deaths / dead
local D = { on = false, goal = 20 }
local env

local GOALS = { 10, 20, 30, 50 }
local HEAD = 1.5          -- metres above the feet: a head shot
local BODY_HALF = 0.32    -- half width of a player's hit box
local BODY_HEIGHT = 1.8
local LAST_SHOT = 6       -- seconds a shot still counts as the killer
local DEAD_TIME = 5       -- seconds a player stays dead (the game's respawn)
local WIN_TIME = 10       -- seconds the winner is shown before a new round
D.DAMAGE = { pistol = 20 } -- (revolver and shotgun: their own numbers)

-- host: the score
local scores = {}         -- id -> { kills, deaths, deadUntil }
local feed = { seq = 0, killer = "", victim = "" }
local winner, winnerUntil = nil, 0
local lastSend = -10
-- everyone: what the host said last (players) / what we have (host)
local board = { on = false, goal = 20, rows = {}, feedSeq = 0, killer = "", victim = "", winner = nil, winLeft = 0, at = -10 }
D.board = board
local lastAttacker = nil  -- { id, at }
local feedShown = { seq = 0, text = "", untilTime = 0 }
local hitMark = 0
local wasActive = false

local function now() return env.seconds() end
local function role()
  local net = env.network()
  return net and net.role or "off"
end
local function clean(name) return (tostring(name or "PLAYER"):gsub("[^%w_]", ""):sub(1, 16)) end

-- the name of a player id (from the network's list)
local function nameOf(id)
  local net = env.network()
  if id == (net and net.localId) then return clean(env.myName()) end
  for _, p in ipairs(net and net.players or {}) do
    if p.id == id then return clean(p.name) end
  end
  return clean(id)
end

-- Is deathmatch on in the game this computer is in?
function D.active()
  local r = role()
  if r == "host" then return D.on end
  if r == "client" then return board.on and now() - board.at < 4 end
  return false
end

-- host: lobby settings
function D.setOn(on)
  if role() == "client" then return end
  D.on = on and true or false
  lastSend = -10
end
function D.nextGoal()
  if role() == "client" then return end
  for i, g in ipairs(GOALS) do
    if g == D.goal then D.goal = GOALS[i % #GOALS + 1] lastSend = -10 return end
  end
  D.goal = GOALS[1]
end
function D.goalShown()
  if role() == "client" then return board.goal end
  return D.goal
end

-- ---------- hitting players ----------
local function isDead(id)
  for _, row in ipairs(board.rows) do if row.id == id then return row.dead end end
  return false
end

-- the nearest other player a ray hits (before `limit` metres):
-- distance, the player, head shot?
function D.ray(origin, direction, limit)
  if not D.active() then return nil end
  local net = env.network()
  local best, bestD, bestHead = nil, limit or 45, false
  for _, p in ipairs(net.players or {}) do
    if p.id ~= net.localId and not isDead(p.id) and not env.inVehicle(p) then
      local lo = { p.x - BODY_HALF, p.y, p.z - BODY_HALF }
      local hi = { p.x + BODY_HALF, p.y + BODY_HEIGHT, p.z + BODY_HALF }
      local tNear, tFar = 0, bestD
      local hit = true
      for k = 1, 3 do
        local o, d = origin[k], direction[k]
        if math.abs(d) < 1e-9 then
          if o < lo[k] or o > hi[k] then hit = false break end
        else
          local t1, t2 = (lo[k] - o) / d, (hi[k] - o) / d
          if t1 > t2 then t1, t2 = t2, t1 end
          if t1 > tNear then tNear = t1 end
          if t2 < tFar then tFar = t2 end
          if tNear > tFar then hit = false break end
        end
      end
      if hit and tNear < bestD then
        best, bestD = p, tNear
        bestHead = origin[2] + direction[2] * tNear > p.y + HEAD
      end
    end
  end
  if best then return bestD, best, bestHead end
  return nil
end

-- the host: player `from` hurt player `to`
local function hostHurt(from, to, damage)
  local net = env.network()
  if isDead(to) then return end
  if to == net.localId then
    lastAttacker = { id = from, at = now() }
    env.damagePlayer(damage)
  else
    net:sendWorldTo(to, string.format("H2|%d|%s", damage, from))
  end
end

-- I shot a player (my hit test said so)
function D.hit(target, damage, head, x, y, z)
  if not D.active() or not target then return end
  damage = math.floor(math.max(1, math.min(100, damage * (head and 2 or 1))) + 0.5)
  hitMark = head and 0.3 or 0.18
  if x then env.blood(x, y, z) end
  local net = env.network()
  if net.role == "host" then hostHurt(net.localId, target.id, damage)
  else env.sendAction(string.format("w:pvp|%s,%d", target.id, damage)) end
end

-- ---------- deaths and the score (host) ----------
local function row(id)
  scores[id] = scores[id] or { kills = 0, deaths = 0, deadUntil = 0 }
  return scores[id]
end

local function hostDied(victim, killer)
  local v = row(victim)
  if now() < v.deadUntil then return end -- (the same death told twice)
  v.deaths = v.deaths + 1
  v.deadUntil = now() + DEAD_TIME
  feed.seq = feed.seq + 1
  feed.victim = nameOf(victim)
  if killer and killer ~= victim and killer ~= "-" then
    local k = row(killer)
    if not winner then k.kills = k.kills + 1 end
    feed.killer = nameOf(killer)
    if not winner and k.kills >= D.goal then
      winner, winnerUntil = nameOf(killer), now() + WIN_TIME
    end
  else
    feed.killer = ""
  end
  lastSend = -10
end

-- I died (from the game's death): who shot me last gets the kill
function D.died()
  if not D.active() then return end
  local killer = lastAttacker and now() - lastAttacker.at < LAST_SHOT and lastAttacker.id or "-"
  lastAttacker = nil
  local net = env.network()
  if net.role == "host" then hostDied(net.localId, killer)
  else env.sendAction("w:died|" .. killer) end
end

-- host: a player's deathmatch action (from net_world: "pvp|..." / "died|...")
function D.hostAction(from, text)
  if not D.on or role() ~= "host" then return true end
  local to, damage = text:match("^pvp|([%w%-]+),(%d+)$")
  damage = tonumber(damage)
  if to and damage and damage >= 1 and damage <= 200 then
    if to ~= from and not isDead(from) then hostHurt(from, to, damage) end
    return true
  end
  local killer = text:match("^died|([%w%-]+)$")
  if killer then hostDied(from, killer) return true end
  return false
end

-- a player: a message from the host ("D1|..." or "H2|...")
function D.packet(data)
  local kind = data:sub(1, 3)
  if kind == "H2|" then
    local damage, from = data:match("^H2|(%d+)|([%w%-]+)$")
    damage = tonumber(damage)
    if damage and damage >= 1 and damage <= 200 and D.active() then
      lastAttacker = { id = from, at = now() }
      env.damagePlayer(damage)
    end
  elseif kind == "D1|" then
    local f = {}
    for part in (data:sub(4) .. "|"):gmatch("([^|]*)|") do f[#f + 1] = part end
    board.on = f[1] == "1"
    board.at = now()
    if not board.on then board.rows = {} return end
    board.goal = tonumber(f[2]) or 20
    board.feedSeq, board.killer, board.victim = tonumber(f[3]) or 0, f[4] or "", f[5] or ""
    board.winner = (f[6] or "") ~= "" and f[6] or nil
    board.winLeft = tonumber(f[7]) or 0
    local rows = {}
    for rec in (f[8] or ""):gmatch("[^;]+") do
      local id, name, k, d, dead = rec:match("^([%w%-]+),([%w_]*),(%d+),(%d+),([01])$")
      if id then rows[#rows + 1] = { id = id, name = name, kills = tonumber(k), deaths = tonumber(d), dead = dead == "1" } end
    end
    board.rows = rows
  end
end

-- host: the scoreboard for everyone (and for this computer's own board)
local function hostBoard()
  local net = env.network()
  local t = now()
  local rows = {}
  local ids = { net.localId }
  for _, p in ipairs(net.players or {}) do if p.id ~= net.localId then ids[#ids + 1] = p.id end end
  for _, id in ipairs(ids) do
    local s = row(id)
    rows[#rows + 1] = { id = id, name = nameOf(id), kills = s.kills, deaths = s.deaths, dead = t < s.deadUntil }
  end
  board.on, board.goal, board.at, board.rows = D.on, D.goal, t, rows
  board.feedSeq, board.killer, board.victim = feed.seq, feed.killer, feed.victim
  board.winner, board.winLeft = winner, winner and math.max(0, winnerUntil - t) or 0
end

local function hostSend()
  local net = env.network()
  if not D.on then net:sendWorld("D1|0") return end
  local recs = {}
  for _, r in ipairs(board.rows) do
    recs[#recs + 1] = string.format("%s,%s,%d,%d,%d", r.id, r.name, r.kills, r.deaths, r.dead and 1 or 0)
  end
  net:sendWorld(string.format("D1|1|%d|%d|%s|%s|%s|%.0f|%s", D.goal, feed.seq, feed.killer, feed.victim,
    winner or "", board.winLeft, table.concat(recs, ";")))
end

-- every frame
function D.update(dt)
  local t = now()
  hitMark = math.max(0, hitMark - dt)
  local r = role()
  if r == "host" then
    if winner and t >= winnerUntil then
      winner = nil
      scores = {}
      feed = { seq = feed.seq + 1, killer = "", victim = "NEW ROUND" }
      lastSend = -10
    end
    hostBoard()
    if t - lastSend >= 0.5 then lastSend = t hostSend() end
  elseif r == "off" then
    board.on, board.rows = false, {}
    scores, winner = {}, nil
  end
  if not D.on and r == "host" then scores, winner = {}, nil end
  -- the kill feed line
  if board.feedSeq ~= feedShown.seq then
    feedShown.seq = board.feedSeq
    local text
    if board.victim == "NEW ROUND" then text = "NEW ROUND - SCORES RESET"
    elseif board.killer ~= "" then text = board.killer .. " KILLED " .. board.victim
    elseif board.victim ~= "" then text = board.victim .. " DIED" end
    if text then feedShown.text, feedShown.untilTime = text, t + 5 end
  end
  local active = D.active()
  if active ~= wasActive then
    wasActive = active
    if env.changed then env.changed(active) end
  end
end

-- ---------- on screen ----------
function D.drawHud(width, height)
  if not D.active() then return end
  local t = now()
  local net = env.network()
  local me = net and net.localId
  -- sorted: most kills first
  local rows = {}
  for _, r in ipairs(board.rows) do rows[#rows + 1] = r end
  table.sort(rows, function(a, b)
    if a.kills ~= b.kills then return a.kills > b.kills end
    return a.deaths < b.deaths
  end)
  local x, y = width - 250, 16
  env.color(10, 16, 20)
  env.rect(x - 8, y - 6, 242, 30 + math.min(8, #rows) * 18)
  env.text("DEATHMATCH  TO " .. board.goal, x, y, 2, 255, 120, 90)
  y = y + 22
  for i, r in ipairs(rows) do
    if i > 8 then break end
    local mine = r.id == me
    local name = (r.name ~= "" and r.name or r.id):sub(1, 12)
    local line = string.format("%-12s %3d %3d", name, r.kills, r.deaths)
    if r.dead then env.text(line, x, y, 2, 130, 130, 130)
    elseif mine then env.text(line, x, y, 2, 255, 230, 120)
    else env.text(line, x, y, 2, 230, 235, 230) end
    y = y + 18
  end
  -- the kill feed
  if t < feedShown.untilTime then
    env.text(feedShown.text, width * 0.5 - #feedShown.text * 4, 60, 2, 255, 200, 150)
  end
  -- the round's winner
  if board.winner then
    local text = board.winner .. " WINS THE ROUND"
    env.text(text, width * 0.5 - #text * 6, height * 0.3, 3, 255, 220, 90)
    local sub = string.format("NEW ROUND IN %d", math.ceil(board.winLeft))
    env.text(sub, width * 0.5 - #sub * 4, height * 0.3 + 36, 2, 230, 235, 230)
  end
  -- a hit: a small X in the middle
  if hitMark > 0 then
    local cx, cy = width * 0.5, height * 0.5
    env.color(255, hitMark > 0.2 and 60 or 255, hitMark > 0.2 and 60 or 255)
    for k = 4, 9 do
      env.rect(cx - k, cy - k, 2, 2) env.rect(cx + k, cy - k, 2, 2)
      env.rect(cx - k, cy + k, 2, 2) env.rect(cx + k, cy + k, 2, 2)
    end
  end
end

-- the deathmatch respawn spot: the free place farthest from everyone
-- (candidates around the map's start; free(x, z) says a spot isn't in a wall)
function D.spawnSpot(cx, cz, free)
  local net = env.network()
  local best, bestScore = nil, -1
  for _ = 1, 24 do
    local a, r = math.random() * math.pi * 2, 4 + math.random() * 22
    local x, z = cx + math.cos(a) * r, cz + math.sin(a) * r
    if free(x, z) then
      local nearest = 1e9
      for _, p in ipairs(net and net.players or {}) do
        if p.id ~= net.localId then nearest = math.min(nearest, (p.x - x) ^ 2 + (p.z - z) ^ 2) end
      end
      if nearest > bestScore then best, bestScore = { x, z }, nearest end
    end
  end
  return best
end

-- env: network(), seconds(), myName(), damagePlayer(n), sendAction(text),
-- inVehicle(player), blood(x,y,z), changed(active), color, rect, text
function D.init(e) env = e end

return D
