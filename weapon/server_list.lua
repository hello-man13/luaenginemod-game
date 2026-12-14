-- Public server list through Supabase (see supabase_setup.sql).
-- Talks to Supabase with the system "curl" tool in the background, so the
-- game never freezes while waiting for the internet.
local serverList = {
  enabled = false,
  servers = {},      -- last downloaded list
  status = "",       -- short text for the menu
  settings = nil,    -- name / secret / server id (player_settings.txt)
}

local isWindows = package.config:sub(1, 1) == "\\"
local gameDirectory = ""
local config = {}

local function shellQuote(value)
  if isWindows then return '"' .. value:gsub('"', '') .. '"' end
  return "'" .. value:gsub("'", "'\\''") .. "'"
end

-- every running copy of the game gets its own tag, so two copies on one
-- computer never read (and delete) each other's answers
local runTag
local function temporaryPath(name)
  if not runTag then
    local file = io.open(isWindows and "NUL" or "/dev/urandom", "rb")
    local bytes = file and not isWindows and file:read(4) or nil
    if file then file:close() end
    runTag = bytes and (bytes:gsub(".", function(c) return string.format("%02x", c:byte()) end)) or
      string.format("%08x", math.floor((os.time() * 1000 + os.clock() * 1e6) % 4294967296))
  end
  local base = isWindows and (os.getenv("TEMP") or ".") or "/tmp"
  return base .. (isWindows and "\\" or "/") .. "lua3d_" .. runTag .. "_" .. name
end

-- ---------- tiny JSON (enough for the server list) ----------
local function encode(value)
  local kind = type(value)
  if kind == "string" then
    return '"' .. value:gsub('[%c"\\]', function(c)
      return string.format("\\u%04x", c:byte())
    end) .. '"'
  elseif kind == "number" then
    return string.format("%.17g", value)
  elseif kind == "boolean" then
    return value and "true" or "false"
  elseif kind == "table" then
    local parts = {}
    for key, item in pairs(value) do
      parts[#parts + 1] = encode(tostring(key)) .. ":" .. encode(item)
    end
    return "{" .. table.concat(parts, ",") .. "}"
  end
  return "null"
end

local function decode(text)
  local index = 1
  local function skip() index = text:find("[^%s]", index) or #text + 1 end
  local parseValue
  local function parseString()
    local result, i = {}, index + 1
    while i <= #text do
      local c = text:sub(i, i)
      if c == '"' then index = i + 1 return table.concat(result) end
      if c == "\\" then
        local n = text:sub(i + 1, i + 1)
        if n == "u" then
          local code = tonumber(text:sub(i + 2, i + 5), 16) or 63
          result[#result + 1] = code < 128 and string.char(code) or "?"
          i = i + 6
        else
          result[#result + 1] = ({n = "\n", t = "\t", r = "\r", b = "", f = ""})[n] or n
          i = i + 2
        end
      else
        result[#result + 1] = c
        i = i + 1
      end
    end
    error("unfinished string")
  end
  function parseValue()
    skip()
    local c = text:sub(index, index)
    if c == "{" then
      local object = {}
      index = index + 1
      skip()
      if text:sub(index, index) == "}" then index = index + 1 return object end
      while true do
        skip()
        local key = parseString()
        skip()
        index = index + 1 -- ':'
        object[key] = parseValue()
        skip()
        local separator = text:sub(index, index)
        index = index + 1
        if separator == "}" then return object end
      end
    elseif c == "[" then
      local array = {}
      index = index + 1
      skip()
      if text:sub(index, index) == "]" then index = index + 1 return array end
      while true do
        array[#array + 1] = parseValue()
        skip()
        local separator = text:sub(index, index)
        index = index + 1
        if separator == "]" then return array end
      end
    elseif c == '"' then
      return parseString()
    elseif text:sub(index, index + 3) == "true" then index = index + 4 return true
    elseif text:sub(index, index + 4) == "false" then index = index + 5 return false
    elseif text:sub(index, index + 3) == "null" then index = index + 4 return nil
    else
      local number = text:match("^-?%d+%.?%d*[eE]?[-+]?%d*", index)
      if not number or number == "" then error("bad json") end
      index = index + #number
      return tonumber(number)
    end
  end
  return parseValue()
end
serverList.decode = decode
serverList.encode = encode

-- ---------- settings: name, server id, owner secret ----------
local function randomHex(bytes)
  local file = io.open("/dev/urandom", "rb")
  local data = file and file:read(bytes)
  if file then file:close() end
  if not data or #data < bytes then
    local parts = {}
    for i = 1, bytes do parts[i] = string.char(math.random(0, 255)) end
    data = table.concat(parts)
  end
  return (data:gsub(".", function(c) return string.format("%02x", c:byte()) end))
end

local function settingsPath() return gameDirectory .. "player_settings.txt" end

function serverList.saveSettings()
  local s = serverList.settings
  local file = io.open(settingsPath(), "w")
  if not file then return end
  -- refresh = login ticket (keeps you signed in; never your password)
  file:write("name=", s.name, "\n", "serverId=", s.serverId, "\n", "secret=", s.secret, "\n",
    "account=", s.account or "", "\n", "refresh=", s.refresh or "", "\n")
  -- pause menu checkboxes (1 = on, 0 = off)
  for _, key in ipairs({ "parachute", "fuel", "noExplode", "infHealth", "carArmor", "padGun" }) do
    if s[key] == "1" or s[key] == "0" then file:write(key, "=", s[key], "\n") end
  end
  -- pause menu SETTINGS page (numbers only)
  for _, key in ipairs({ "volume", "brightness", "fullscreen", "smoothFonts", "fontSize" }) do
    if type(s[key]) == "string" and s[key]:match("^%d+$") then file:write(key, "=", s[key], "\n") end
  end
  -- controller gun mode: the learned aim, "x,y,z" (weapon/controller.lua)
  if type(s.padAim) == "string" and s.padAim:match("^[%-%d%.,]+$") then file:write("padAim=", s.padAim, "\n") end
  -- DESK VR (weapon/vr_desk.lua): on / off, grab toggle or hold, which mouse is each hand
  -- TWO PLAYERS (weapon/two_players.lua): off / one / two, each player's mouse, player 1's arm
  for _, key in ipairs({ "vr", "vrGrab", "vrLeft", "vrRight", "tp", "tpP1", "tpP2", "tpArm", "tpOne" }) do
    if type(s[key]) == "string" and s[key]:match("^[%w]*$") then file:write(key, "=", s[key], "\n") end
  end
  file:close()
end

local function loadSettings()
  local s = {}
  local file = io.open(settingsPath(), "r")
  if file then
    for line in file:lines() do
      local key, value = line:match("^(%w+)=(.*)$")
      if key then s[key] = value end
    end
    file:close()
  end
  local changed = false
  if not s.name or s.name == "" then s.name = "Player" .. math.random(100, 999); changed = true end
  if not s.secret or #s.secret < 32 then s.secret = randomHex(24); changed = true end
  if not s.serverId or not s.serverId:match("^%x+%-%x+%-%x+%-%x+%-%x+$") then
    local h = randomHex(16)
    s.serverId = h:sub(1, 8) .. "-" .. h:sub(9, 12) .. "-4" .. h:sub(14, 16) .. "-a" ..
      h:sub(18, 20) .. "-" .. h:sub(21, 32)
    changed = true
  end
  serverList.settings = s
  if changed then serverList.saveSettings() end
end

-- ---------- talking to Supabase (always in the background) ----------
-- Files that may hold a password are readable only by you, and deleted as soon
-- as the request is done.
local function privateFiles()
  if isWindows then return end
  local ok, ffi = pcall(require, "ffi")
  if ok then
    pcall(ffi.cdef, "unsigned short umask(unsigned short mask);")
    pcall(function() ffi.C.umask(tonumber("077", 8)) end)
  end
end

local jobs = {}        -- running requests: name -> {path, started, done}
local jobCounter = 0

-- path: "/rest/v1/rpc/name" or "/auth/v1/..."; token: signed-in ticket or nil.
-- done(result, rawText) runs later from serverList.update(); nil done = fire and forget.
local function request(path, payload, token, done, wait)
  if not serverList.enabled then return false end
  jobCounter = jobCounter + 1
  local id = tostring(jobCounter)
  local payloadPath = temporaryPath("request_" .. id .. ".json")
  local outputPath = temporaryPath("answer_" .. id .. ".json")
  os.remove(outputPath) -- (never read an old answer)
  local file = io.open(payloadPath, "w")
  if not file then return false end
  file:write(encode(payload))
  file:close()
  local headers = " -H " .. shellQuote("apikey: " .. config.anonKey) ..
    " -H " .. shellQuote("Content-Type: application/json")
  -- signed in: send the login ticket. Not signed in: old "anon" keys (eyJ...)
  -- also go here; the newer publishable keys must only be sent as "apikey".
  if token then
    headers = headers .. " -H " .. shellQuote("Authorization: Bearer " .. token)
  elseif not config.anonKey:match("^sb_") then
    headers = headers .. " -H " .. shellQuote("Authorization: Bearer " .. config.anonKey)
  end
  local command = "curl -4 -s -m 10 -X POST " .. shellQuote(config.url .. path) .. headers ..
    " --data-binary @" .. shellQuote(payloadPath)
  local remove = isWindows and (" & del /q " .. shellQuote(payloadPath)) or
    ("; rm -f " .. shellQuote(payloadPath))
  if done then
    -- write to a .part file and rename when complete, so we never read half an answer
    command = command .. " -o " .. shellQuote(outputPath .. ".part") ..
      (isWindows and " & move /y " or "; mv ") ..
      shellQuote(outputPath .. ".part") .. " " .. shellQuote(outputPath) .. remove
    jobs[id] = {path = outputPath, started = os.time(), done = done}
  else
    command = command .. (isWindows and " > NUL" or " > /dev/null") .. remove
  end
  if wait then
    os.execute(command)
  elseif isWindows then
    os.execute('start "" /b cmd /c "' .. command .. '"')
  else
    os.execute("(" .. command .. ") > /dev/null 2>&1 &")
  end
  return true
end

-- Call every frame: picks up finished answers.
function serverList.update()
  for id, job in pairs(jobs) do
    local file = io.open(job.path, "r")
    if file then
      local text = file:read("*a")
      file:close()
      os.remove(job.path)
      jobs[id] = nil
      local ok, result = pcall(decode, text)
      job.done(ok and result or nil, text)
    elseif os.time() - job.started > 12 then
      jobs[id] = nil
      job.done(nil, nil) -- no answer (offline / unreachable)
    end
  end
  -- keep the login ticket fresh (it lasts about an hour)
  local account = serverList.account
  if account.accessToken and account.expiresAt and os.time() > account.expiresAt - 300 and
    not account.refreshing then
    serverList.refreshLogin()
  end
  if account.accessToken and os.time() >= (account.nextCheck or 0) then
    serverList.checkAccount()
  end
end

-- ---------- accounts ----------
-- Supabase accounts need an email: the username becomes a made-up address.
-- No real email is used or sent (turn OFF "Confirm email" in Supabase).
local emailDomain = "players.lua3d.example"
serverList.account = {}      -- username, accessToken, expiresAt (+ refresh in settings)
serverList.authStatus = ""

function serverList.validUsername(name)
  return type(name) == "string" and name:match("^[%w_]+$") ~= nil and #name >= 3 and #name <= 16
end

-- "Was my account removed?" Asked after signing in and every minute.
function serverList.checkAccount()
  local token = serverList.account.accessToken
  if not token then return end
  serverList.account.nextCheck = os.time() + 60
  request("/rest/v1/rpc/my_account_status", {}, token, function(result, raw)
    if type(result) == "string" and result ~= "" then
      local reason = result:upper():gsub("[^%w ]", ""):sub(1, 40)
      serverList.signOut()
      serverList.removedReason = reason
      serverList.authStatus = "ACCOUNT REMOVED - " .. reason
    end
  end)
end

local function storeLogin(result)
  local account = serverList.account
  account.accessToken = result.access_token
  account.expiresAt = result.expires_at or (os.time() + (tonumber(result.expires_in) or 3600))
  local email = result.user and result.user.email or ""
  account.username = (email:match("^([^@]+)@") or account.username or "player"):upper()
  local s = serverList.settings
  s.account = account.username
  s.refresh = result.refresh_token or s.refresh
  s.name = account.username
  serverList.saveSettings()
  serverList.removedReason = nil
  serverList.checkAccount()
end

local function authMessage(result, raw)
  if not raw then return "COULD NOT REACH THE ACCOUNT SERVER" end
  local text = type(result) == "table" and
    (result.msg or result.error_description or result.message or result.error) or ""
  text = tostring(text):lower()
  if text:find("already") then return "THAT USERNAME IS TAKEN" end
  if text:find("invalid login") or text:find("invalid_credentials") then
    return "WRONG USERNAME OR PASSWORD"
  end
  if text:find("password") then return "PASSWORD MUST BE AT LEAST 6 CHARACTERS" end
  if text:find("signup") and text:find("disabled") then return "NEW ACCOUNTS ARE TURNED OFF IN SUPABASE" end
  if text:find("rate") or text:find("too many") then return "TOO MANY TRIES - WAIT A MINUTE" end
  if text:find("email") or text:find("confirm") then return "TURN OFF CONFIRM EMAIL IN SUPABASE" end
  return "ACCOUNT ERROR - CHECK SUPABASE SETUP"
end

-- Create an account. finished(true/false) is called when done.
function serverList.signUp(username, password, finished)
  if not serverList.validUsername(username) then
    serverList.authStatus = "USERNAME: 3 TO 16 LETTERS, NUMBERS OR _"
    return
  end
  if #password < 6 then serverList.authStatus = "PASSWORD MUST BE AT LEAST 6 CHARACTERS" return end
  serverList.authStatus = "CREATING ACCOUNT..."
  privateFiles()
  request("/auth/v1/signup", {
    email = username:lower() .. "@" .. emailDomain,
    password = password,
    data = {username = username, display_name = username},
  }, nil, function(result, raw)
    if type(result) == "table" and result.access_token then
      storeLogin(result)
      serverList.authStatus = "WELCOME, " .. serverList.account.username
      if finished then finished(true) end
    elseif type(result) == "table" and result.id and not result.access_token then
      serverList.authStatus = "TURN OFF CONFIRM EMAIL IN SUPABASE, THEN SIGN IN"
      if finished then finished(false) end
    else
      serverList.authStatus = authMessage(result, raw)
      if finished then finished(false) end
    end
  end)
end

-- Sign in to an existing account.
function serverList.signIn(username, password, finished)
  if not serverList.validUsername(username) then
    serverList.authStatus = "USERNAME: 3 TO 16 LETTERS, NUMBERS OR _"
    return
  end
  serverList.authStatus = "SIGNING IN..."
  privateFiles()
  request("/auth/v1/token?grant_type=password", {
    email = username:lower() .. "@" .. emailDomain,
    password = password,
  }, nil, function(result, raw)
    if type(result) == "table" and result.access_token then
      storeLogin(result)
      serverList.authStatus = "SIGNED IN AS " .. serverList.account.username
      if finished then finished(true) end
    else
      serverList.authStatus = authMessage(result, raw)
      if finished then finished(false) end
    end
  end)
end

-- Use the saved login ticket (on start, and before it runs out).
function serverList.refreshLogin(finished)
  local s = serverList.settings
  if not serverList.enabled or not s.refresh or s.refresh == "" then return end
  serverList.account.refreshing = true
  serverList.account.username = serverList.account.username or (s.account ~= "" and s.account) or nil
  request("/auth/v1/token?grant_type=refresh_token", {refresh_token = s.refresh}, nil,
    function(result, raw)
      serverList.account.refreshing = false
      if type(result) == "table" and result.access_token then
        storeLogin(result)
        if finished then finished(true) end
      elseif raw then
        -- ticket no longer valid: signed out
        serverList.signOut()
        if finished then finished(false) end
      end
    end)
end

function serverList.signedIn()
  return serverList.account.accessToken ~= nil
end

-- A signed-in call to an account-server function (done(result, raw) comes
-- later from serverList.update()). Returns false when not signed in.
function serverList.rpc(name, payload, done)
  local token = serverList.account.accessToken
  if not token then return false end
  return request("/rest/v1/rpc/" .. name, payload or {}, token, done)
end

function serverList.signOut()
  local s = serverList.settings
  if serverList.account.accessToken then serverList.remove(false) end
  serverList.account = {}
  s.refresh = ""
  s.account = ""
  serverList.saveSettings()
  serverList.authStatus = "SIGNED OUT"
end

-- ---------- the server list ----------
function serverList.load(directory)
  gameDirectory = directory or ""
  loadSettings()
  local ok, loaded = pcall(dofile, gameDirectory .. "supabase_config.lua")
  config = ok and type(loaded) == "table" and loaded or {}
  local url, key = config.url or "", config.anonKey or ""
  url = url:gsub("/+$", "")
  config.url = url
  serverList.enabled = url:match("^https://[%w%-%.]+$") ~= nil and key:match("^[%w%-_%.]+$") ~= nil
  serverList.status = serverList.enabled and "" or "PUBLIC LIST OFF - SEE SUPABASE_SETUP.MD"
  if serverList.enabled then serverList.refreshLogin() end
end

-- Host (signed in): add/refresh MY server (every ~20 s while hosting).
function serverList.announce(info)
  local token = serverList.account.accessToken
  if not token then return false end
  -- what came back is shown in the host's lobby (PUBLIC LIST: ...)
  return request("/rest/v1/rpc/announce_my_server", {
    p_port = info.port or 27015, p_players = info.players or 1,
    p_max_players = info.maxPlayers or 12, p_portals = info.portals ~= false,
    p_local_address = info.localAddress, -- (home network; the list hands it only to players on it)
    -- the hidden game id (host hand-over: players find the game again by it).
    -- Left out if the Supabase script for it was not run yet.
    p_game_id = not serverList.noGameId and info.gameId or nil,
  }, token, function(result, raw)
    if type(result) == "table" and tostring(result.code) == "PGRST202" and not serverList.noGameId then
      serverList.noGameId = true -- (old database: announce again without it)
      serverList.announceStatus = "SENDING..."
      serverList.retryAnnounce = true
      return
    end
    if result == true then
      serverList.announceStatus = "ON THE PUBLIC LIST"
    elseif result == false then
      serverList.announceStatus = "REFUSED (ACCOUNT REMOVED OR NO IP SEEN)"
    elseif not raw then
      serverList.announceStatus = "COULD NOT REACH THE SERVER LIST"
    else
      local why = type(result) == "table" and (result.message or result.msg or result.error) or tostring(raw)
      serverList.announceStatus = "ERROR: " .. tostring(why):upper():sub(1, 40)
    end
  end)
end

-- Host hand-over: the listed server of this game (by its hidden id), or nil
function serverList.findGame(gameId)
  for _, s in ipairs(serverList.servers or {}) do
    if gameId and s.game_id == gameId then return s end
  end
end

-- Host: take MY server off the list (wait=true when quitting).
function serverList.remove(wait)
  local token = serverList.account.accessToken
  if not token then return false end
  return request("/rest/v1/rpc/remove_my_server", {}, token, nil, wait)
end

-- Everyone: download the list (shown when it arrives).
function serverList.refresh()
  if not serverList.enabled then return end
  serverList.status = "LOADING SERVERS"
  request("/rest/v1/rpc/list_servers", {}, serverList.account.accessToken, function(result, raw)
    if not raw then
      serverList.status = "COULD NOT REACH THE SERVER LIST"
    elseif type(result) == "table" and (result[1] ~= nil or next(result) == nil) then
      serverList.servers = result
      serverList.status = #result == 0 and "NO SERVERS ONLINE" or ""
    else
      serverList.servers = {}
      serverList.status = "SERVER LIST ERROR - CHECK SUPABASE SETUP"
    end
  end)
end

-- (kept for older callers) the list now arrives through serverList.update()
function serverList.poll() serverList.update() end

return serverList
