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
local pendingList = nil   -- file the list download is being written to

local function shellQuote(value)
  if isWindows then return '"' .. value:gsub('"', '') .. '"' end
  return "'" .. value:gsub("'", "'\\''") .. "'"
end

local function temporaryPath(name)
  local base = isWindows and (os.getenv("TEMP") or ".") or "/tmp"
  return base .. (isWindows and "\\" or "/") .. "lua3d_" .. name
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
  file:write("name=", s.name, "\n", "serverId=", s.serverId, "\n", "secret=", s.secret, "\n")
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

-- ---------- talking to Supabase ----------
local function call(functionName, payload, outputPath, wait)
  if not serverList.enabled then return false end
  local payloadPath = temporaryPath(functionName .. "_payload.json")
  local file = io.open(payloadPath, "w")
  if not file then return false end
  file:write(encode(payload))
  file:close()
  -- Old "anon" keys (eyJ...) also go in the Authorization header; the newer
  -- publishable keys (sb_publishable_...) must only be sent as "apikey".
  local authorization = ""
  if not config.anonKey:match("^sb_") then
    authorization = " -H " .. shellQuote("Authorization: Bearer " .. config.anonKey)
  end
  local command = "curl -4 -s -m 8 -X POST " ..
    shellQuote(config.url .. "/rest/v1/rpc/" .. functionName) ..
    " -H " .. shellQuote("apikey: " .. config.anonKey) .. authorization ..
    " -H " .. shellQuote("Content-Type: application/json") ..
    " --data-binary @" .. shellQuote(payloadPath)
  if outputPath then
    -- write to a .part file and rename when complete, so we never read half a list
    command = command .. " -o " .. shellQuote(outputPath .. ".part") ..
      (isWindows and " && move /y " or " && mv ") ..
      shellQuote(outputPath .. ".part") .. " " .. shellQuote(outputPath)
  else
    command = command .. (isWindows and " > NUL" or " > /dev/null")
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
end

-- Host: add/refresh our server on the public list (every ~20 s while hosting).
function serverList.announce(info)
  local s = serverList.settings
  return call("announce_server", {
    p_id = s.serverId, p_secret = s.secret, p_name = info.name,
    p_port = info.port or 27015, p_players = info.players or 1,
    p_max_players = info.maxPlayers or 12, p_portals = info.portals ~= false,
  })
end

-- Host: take our server off the list (wait=true when quitting).
function serverList.remove(wait)
  local s = serverList.settings
  return call("remove_server", { p_id = s.serverId, p_secret = s.secret }, nil, wait)
end

-- Everyone: start downloading the list (read it later with poll).
function serverList.refresh()
  if not serverList.enabled then return end
  pendingList = temporaryPath("server_list.json")
  os.remove(pendingList)
  serverList.status = "LOADING SERVERS"
  call("list_servers", {}, pendingList)
  serverList.requestedAt = os.time()
end

-- Everyone: pick up the downloaded list when it's ready.
function serverList.poll()
  if not pendingList then return end
  local file = io.open(pendingList, "r")
  if not file then
    if serverList.requestedAt and os.time() - serverList.requestedAt > 10 then
      serverList.status = "COULD NOT REACH THE SERVER LIST"
      pendingList = nil
    end
    return
  end
  local text = file:read("*a")
  file:close()
  os.remove(pendingList)
  pendingList = nil
  local ok, result = pcall(decode, text)
  if ok and type(result) == "table" and (result[1] ~= nil or next(result) == nil) then
    serverList.servers = result
    serverList.status = #result == 0 and "NO SERVERS ONLINE" or ""
  else
    serverList.servers = {}
    serverList.status = "SERVER LIST ERROR - CHECK SUPABASE SETUP"
  end
end

return serverList
