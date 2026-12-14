-- Multiplayer host hand-over: the host left, the game goes on.
--   * The host picks the next host at random (someone in the game at least
--     5 seconds) and tells everyone (weapon/multiplayer.lua, "Q1").
--   * The host leaves (goodbye "X1") or goes quiet for 3 seconds:
--       - the next host starts hosting on its own computer, keeps the world
--         (its copies become the real thing) and goes on the server list
--         with the same hidden game id;
--       - everyone else connects to the next host (the address the old host
--         gave, then the server list by game id). Nobody sees an address.
--   * Nobody to take over (you were alone): you keep playing on your own.
local H = {}
local env
local st -- the hand-over going on: { started, successor, gameId, address, ... }

function H.init(options) env = options end

local function say(text) if env.say then env.say(text) end end

-- this computer is the host from now on
local function becomeHost(now)
  if now < (st.nextTry or 0) then return end
  st.nextTry = now + 1
  local old = env.network()
  local ok, net = pcall(env.factory, "host", nil, tostring(old.port or 27015))
  if not ok then
    -- (the port is still in use for a moment: try again)
    if now - st.started > 12 then H.alone("COULD NOT HOST: PLAYING ON YOUR OWN") end
    return
  end
  net.gameId = st.gameId or net.gameId
  net.portalsEnabled = old.portalsEnabled
  old:close()
  env.setNetwork(net)
  env.makeWorldReal()
  st = nil
  say("THE HOST LEFT: YOU ARE THE HOST NOW")
end

-- connect to the next host (keeping the world we have)
local function joinAt(address, now)
  local old = env.network()
  local ok, net = pcall(env.factory, "client", address, tostring(old.port or 27015))
  if not ok then return false end
  net.gameId = st.gameId
  net.successor = st.successor
  old:close()
  env.setNetwork(net)
  st.tried[address] = true
  st.joinedAt = now
  return true
end

-- nobody to take over: the world is yours, no network
function H.alone(text)
  local old = env.network()
  old:close()
  env.setNetwork(env.factory("off"))
  env.makeWorldReal()
  env.keepWorld()
  st = nil
  say(text or "THE HOST LEFT: PLAYING ON YOUR OWN")
end

-- every frame
function H.update(now)
  local net = env.network()
  if not net or net.role ~= "client" then
    if st and (not net or net.role ~= "client") then st = nil end
    return
  end
  if not st then
    if not net.hostLeft then return end
    st = { started = now, successor = net.successor, gameId = net.gameId, address = net.successorAddress,
      tried = {}, nextList = 0 }
    if net.successor == net.localId then
      say("THE HOST LEFT: TAKING OVER...")
    elseif net.successor then
      say("THE HOST LEFT: MOVING TO THE NEW HOST...")
    end
  end
  if st.successor == net.localId then return becomeHost(now) end
  if not st.successor then return H.alone() end
  -- joined the new host?
  if st.joinedAt and net.connected and not net.hostLeft then
    st = nil
    say("CONNECTED TO THE NEW HOST")
    return
  end
  -- 1. the address the old host gave (works on the same network, or when
  --    the new host's router lets players in)
  if not st.joinedAt and st.address then
    if joinAt(st.address, now) then return end
  end
  -- 2. still nothing after 5 s: the server list, by game id
  if now - st.started > 5 and env.serverList and env.serverList.enabled then
    if now >= st.nextList then
      st.nextList = now + 3
      env.serverList.refresh()
    end
    env.serverList.poll()
    local server = env.serverList.findGame(st.gameId)
    if server then
      local address = (type(server.local_address) == "string" and server.local_address:match("^%d+%.%d+%.%d+%.%d+$"))
        or tostring(server.address or "")
      if address:match("^%d+%.%d+%.%d+%.%d+$") and not st.tried[address] then joinAt(address, now) end
    end
  end
  if now - st.started > 30 then H.alone("COULD NOT REACH THE NEW HOST: PLAYING ON YOUR OWN") end
end

-- for the screen
function H.active() return st ~= nil end

return H
