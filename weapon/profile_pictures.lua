-- Website profile pictures in the game (Tab scoreboard and the lobby).
--
-- Pictures come from the account server (supabase_game_pictures.sql) as small
-- JPEG "data:image/..." texts. They were AI-checked on the website before they
-- were saved. Only signed-in players can ask for them.
--
--   pics.init(SDL, IMG, renderer, serverList, csharpRaster)
--   pics.update()                         every frame (sends waiting requests)
--   pics.draw(name, cx, cy, radius)       a round picture with its frame;
--                                         returns false when there is none (yet)
--   pics.forget()                         after signing out / in as someone else

local ffi = require("ffi")
local bit = require("bit")

local M = {}
local SDL, IMG, renderer, serverList, raster
local cache = {}     -- lower-case username -> {texture=, frame=} or false (no picture)
local wanted = {}    -- lower-case username -> true (ask the server soon)
local asking = false
local nextAsk = 0
local signedInAs = nil

-- frame colours, the same names as on the website
local FRAMES = {
  orange = {232, 118, 28}, snow = {215, 232, 245}, lava = {214, 64, 24},
  night = {70, 82, 160}, gold = {230, 188, 60},
}

-- ---------- base64 ----------
local decodeTable = {}
do
  local letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
  for i = 1, #letters do decodeTable[letters:byte(i)] = i - 1 end
end
local function base64Decode(text)
  text = text:gsub("[^%w%+/]", "")
  local out, n = {}, 0
  for i = 1, #text - 3, 4 do
    local a, b, c, d = decodeTable[text:byte(i)], decodeTable[text:byte(i + 1)],
      decodeTable[text:byte(i + 2)], decodeTable[text:byte(i + 3)]
    local v = bit.bor(bit.lshift(a, 18), bit.lshift(b, 12), bit.lshift(c, 6), d)
    n = n + 1
    out[n] = string.char(bit.band(bit.rshift(v, 16), 255), bit.band(bit.rshift(v, 8), 255), bit.band(v, 255))
  end
  local rest = #text % 4
  if rest >= 2 then
    local i = #text - rest + 1
    local a, b = decodeTable[text:byte(i)], decodeTable[text:byte(i + 1)]
    local c = rest == 3 and decodeTable[text:byte(i + 2)] or 0
    local v = bit.bor(bit.lshift(a, 18), bit.lshift(b, 12), bit.lshift(c, 6))
    n = n + 1
    out[n] = string.char(bit.band(bit.rshift(v, 16), 255)) ..
      (rest == 3 and string.char(bit.band(bit.rshift(v, 8), 255)) or "")
  end
  return table.concat(out)
end
M.base64Decode = base64Decode

-- data:image/jpeg;base64,.... -> SDL texture (or nil)
local function makeTexture(dataUrl)
  if type(dataUrl) ~= "string" then return nil end
  local encoded = dataUrl:match("^data:image/[%w%+%-%.]+;base64,(.+)$")
  if not encoded or #encoded > 120000 then return nil end
  local bytes = base64Decode(encoded)
  if #bytes < 16 then return nil end
  local memory = ffi.new("uint8_t[?]", #bytes)
  ffi.copy(memory, bytes, #bytes)
  local rw = SDL.SDL_RWFromConstMem(memory, #bytes)
  if rw == nil then return nil end
  local surface = IMG.IMG_Load_RW(rw, 1)
  if surface == nil then return nil end
  local texture = SDL.SDL_CreateTextureFromSurface(renderer, surface)
  SDL.SDL_FreeSurface(surface)
  if texture == nil then return nil end
  return texture
end
M.makeTexture = makeTexture

local function store(name, avatar, frame)
  local old = cache[name]
  if old and old.texture then SDL.SDL_DestroyTexture(old.texture) end
  local texture = makeTexture(avatar)
  cache[name] = texture and {texture = texture, frame = frame or "none"} or false
end

function M.init(sdl, img, rend, list, csharpRaster)
  SDL, IMG, renderer, serverList, raster = sdl, img, rend, list, csharpRaster
end

-- Put a picture in directly (the lobby uses it for your own; tests too).
function M.put(name, avatar, frame)
  if type(name) == "string" then store(name:lower(), avatar, frame) end
end

function M.forget()
  for _, entry in pairs(cache) do
    if entry and entry.texture then SDL.SDL_DestroyTexture(entry.texture) end
  end
  cache, wanted, asking = {}, {}, false
end

-- Every frame: one request at a time, at most every 2 seconds, up to 16 names.
function M.update()
  if not serverList or not serverList.enabled then return end
  local me = serverList.signedIn() and serverList.account.username or nil
  if me ~= signedInAs then
    M.forget()
    signedInAs = me
    if me then wanted[me:lower()] = true end
  end
  if not me or asking or os.clock() < nextAsk then return end
  local names = {}
  for name in pairs(wanted) do
    names[#names + 1] = name
    if #names == 16 then break end
  end
  if #names == 0 then return end
  for _, name in ipairs(names) do wanted[name] = nil end
  asking = true
  nextAsk = os.clock() + 2
  local sent = serverList.rpc("profile_pictures", {p_usernames = names}, function(result)
    asking = false
    if type(result) ~= "table" or result.code or result.message then
      -- no answer, or an error (offline, or the SQL is not run yet): try again in a minute
      nextAsk = os.clock() + 60
      for _, name in ipairs(names) do if cache[name] == nil then wanted[name] = true end end
      return
    end
    local got = {}
    for _, row in ipairs(result) do
      if type(row) == "table" and type(row.username) == "string" then
        local name = row.username:lower()
        got[name] = true
        store(name, row.avatar, row.frame)
      end
    end
    for _, name in ipairs(names) do if not got[name] then cache[name] = false end end
  end)
  if not sent then asking = false end
end

-- A filled circle (triangle fan), optionally with the picture on it.
local SEGMENTS = 28
local fanVertices -- (made on first use: main.lua defines SDL_Vertex)
local function fan(texture, cx, cy, radius, r, g, b, a)
  fanVertices = fanVertices or ffi.new("SDL_Vertex[?]", SEGMENTS * 3)
  local n = 0
  for i = 0, SEGMENTS - 1 do
    local a1, a2 = i / SEGMENTS * math.pi * 2, (i + 1) / SEGMENTS * math.pi * 2
    local points = {
      {cx, cy, 0.5, 0.5},
      {cx + math.cos(a1) * radius, cy + math.sin(a1) * radius, 0.5 + math.cos(a1) * 0.5, 0.5 + math.sin(a1) * 0.5},
      {cx + math.cos(a2) * radius, cy + math.sin(a2) * radius, 0.5 + math.cos(a2) * 0.5, 0.5 + math.sin(a2) * 0.5},
    }
    for _, p in ipairs(points) do
      local v = fanVertices[n]
      v.position.x, v.position.y = p[1], p[2]
      v.tex_coord.x, v.tex_coord.y = p[3], p[4]
      v.color.r, v.color.g, v.color.b, v.color.a = r, g, b, a
      n = n + 1
    end
  end
  -- (drawn over the C# picture like the menus, so it keeps its place in order)
  if not (raster and raster.defer(texture, fanVertices, n, nil, 0)) then
    SDL.SDL_RenderGeometry(renderer, texture, fanVertices, n, nil, 0)
  end
end
M.fan = fan

-- Draws the round picture. Returns false when this player has no picture (yet).
function M.draw(name, cx, cy, radius)
  if type(name) ~= "string" or name == "" then return false end
  local key = name:lower():gsub(" ", "_")
  local entry = cache[key]
  if entry == nil then
    if key:match("^[%w_]+$") and #key >= 3 and #key <= 16 then wanted[key] = true end
    return false
  end
  if not entry then return false end
  local ring = FRAMES[entry.frame]
  if ring then
    fan(nil, cx, cy, radius + math.max(2, radius * 0.16), ring[1], ring[2], ring[3], 255)
  end
  fan(entry.texture, cx, cy, radius, 255, 255, 255, 255)
  return true
end

return M
