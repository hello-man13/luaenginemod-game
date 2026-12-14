-- Pause menu (Esc): a menu panel on the left, and on the right the game as it
-- was when you paused (a frozen picture of the last frame).
--
-- SETTINGS page (saved in player_settings.txt):
--   VOLUME        0 - 100 %   (all game sounds)
--   BRIGHTNESS    50 - 150 %  (the game picture; 100 = normal)
--   DISPLAY       WINDOW / FULLSCREEN
--   SMOOTH FONTS  ON / OFF    (letters drawn as smooth lines instead of
--                              square pixels)
--   FONT SIZE     70 - 150 %  (only with smooth fonts)

local ffi = require("ffi")

for _, declaration in ipairs({
  "int SDL_RenderReadPixels(SDL_Renderer *renderer, const SDL_Rect *rect, uint32_t format, void *pixels, int pitch);",
  "int SDL_GetRendererOutputSize(SDL_Renderer *renderer, int *w, int *h);",
  "int SDL_UpdateTexture(SDL_Texture *texture, const SDL_Rect *rect, const void *pixels, int pitch);",
  "int SDL_RenderCopy(SDL_Renderer *renderer, SDL_Texture *texture, const SDL_Rect *srcrect, const SDL_Rect *dstrect);",
  "int SDL_SetTextureBlendMode(SDL_Texture *texture, int blendMode);",
  "int SDL_SetWindowFullscreen(SDL_Window *window, uint32_t flags);",
  "int Mix_MasterVolume(int volume);",
  "int SDL_ComposeCustomBlendMode(int srcColorFactor, int dstColorFactor, int colorOperation, int srcAlphaFactor, int dstAlphaFactor, int alphaOperation);",
  "int SDL_RenderFillRect(SDL_Renderer *renderer, const SDL_Rect *rect);",
}) do pcall(ffi.cdef, declaration) end

local ARGB8888 = 372645892
local FULLSCREEN_DESKTOP = 0x1001

local M = {
  page = "main",     -- "main", "settings", "maps" or "vr" (Desk VR's two mice)
  pending = false,   -- Esc pressed: open after this frame is drawn
  smooth = false,    -- smooth fonts
  volume = 100,
  fullscreen = false,
  brightness = 100,
  fontSize = 100,
}

-- the sliders on the SETTINGS page: setting, label, lowest, highest, step
local sliders = {
  { key = "volume", label = "VOLUME", low = 0, high = 100, step = 10 },
  { key = "brightness", label = "BRIGHTNESS", low = 50, high = 150, step = 10 },
  { key = "fontSize", label = "FONT SIZE", low = 70, high = 150, step = 10, smoothOnly = true },
}

local SDL, MIX, renderer, window
local env -- color, rect, text(text,x,y,scale,r,g,b), flush, defer, settings, save, glyphs
local shot, shotW, shotH = nil, 0, 0
local dotTexture

-- ---------- saved settings ----------
local function store(key, value)
  local s = env.settings and env.settings()
  if s then
    s[key] = value
    env.save()
  end
end

local function applyVolume()
  if MIX then pcall(function() MIX.Mix_MasterVolume(math.floor(128 * M.volume / 100 + 0.5)) end) end
end

local function applyFullscreen()
  pcall(function() SDL.SDL_SetWindowFullscreen(window, M.fullscreen and FULLSCREEN_DESKTOP or 0) end)
end

function M.setVolume(v)
  v = math.max(0, math.min(100, math.floor(v + 0.5)))
  if v == M.volume then return end
  M.volume = v
  applyVolume()
  store("volume", tostring(v))
end

function M.setFullscreen(on)
  M.fullscreen = on
  applyFullscreen()
  store("fullscreen", on and "1" or "0")
end

function M.setBrightness(v)
  v = math.max(50, math.min(150, math.floor(v + 0.5)))
  if v == M.brightness then return end
  M.brightness = v
  store("brightness", tostring(v))
end

function M.setFontSize(v)
  v = math.max(70, math.min(150, math.floor(v + 0.5)))
  if v == M.fontSize then return end
  M.fontSize = v
  store("fontSize", tostring(v))
end

local setters = { volume = M.setVolume, brightness = M.setBrightness, fontSize = M.setFontSize }

-- Brightness over a part of the screen: darker = black see-through layer,
-- brighter = every pixel multiplied by up to 1.5.
local brightBlend
local brightRect = ffi.new("SDL_Rect")
function M.brighten(x, y, w, h)
  local b = M.brightness
  if b == 100 then return end
  env.flush()
  brightRect.x, brightRect.y, brightRect.w, brightRect.h = math.floor(x), math.floor(y), math.ceil(w), math.ceil(h)
  if b < 100 then
    SDL.SDL_SetRenderDrawColor(renderer, 0, 0, 0, math.floor((100 - b) / 100 * 255))
    SDL.SDL_RenderFillRect(renderer, brightRect)
    return
  end
  if brightBlend == nil then
    -- result = picture * (1 + drawn colour)
    local ok, mode = pcall(SDL.SDL_ComposeCustomBlendMode, 7, 2, 1, 1, 2, 1)
    brightBlend = ok and mode or false
  end
  if not brightBlend then return end
  local g = math.floor((b - 100) / 100 * 255)
  SDL.SDL_SetRenderDrawBlendMode(renderer, brightBlend)
  SDL.SDL_SetRenderDrawColor(renderer, g, g, g, 255)
  SDL.SDL_RenderFillRect(renderer, brightRect)
  SDL.SDL_SetRenderDrawBlendMode(renderer, 1)
end

function M.setSmooth(on)
  M.smooth = on and dotTexture ~= nil
  store("smoothFonts", on and "1" or "0")
end

-- ---------- smooth fonts ----------
-- Each pixel letter (3 x 5 cells) becomes lines between its neighbouring
-- cells, drawn with a soft round brush so the edges are smooth.
-- Hand-drawn line letters on the same 3 x 5 grid (x 0-2, y 0-4). Each entry
-- is a list of lines {x1,y1, x2,y2, ...}; a line with one point is a dot.
local O = { 0.5,0, 1.5,0, 2,0.5, 2,3.5, 1.5,4, 0.5,4, 0,3.5, 0,0.5, 0.5,0 }
local P = { 0,4, 0,0, 1.5,0, 2,0.5, 2,1.5, 1.5,2, 0,2 }
local lineFont = {
  A = { { 0,4, 0,1, 1,0, 2,1, 2,4 }, { 0,2.3, 2,2.3 } },
  B = { { 0,2, 0,0, 1.4,0, 2,0.5, 2,1.5, 1.4,2, 0,2, 0,4, 1.4,4, 2,3.5, 2,2.5, 1.4,2 } },
  C = { { 2,0.3, 1.6,0, 0.5,0, 0,0.5, 0,3.5, 0.5,4, 1.6,4, 2,3.7 } },
  D = { { 0,0, 0,4, 1.1,4, 2,3.1, 2,0.9, 1.1,0, 0,0 } },
  E = { { 2,0, 0,0, 0,4, 2,4 }, { 0,2, 1.5,2 } },
  F = { { 2,0, 0,0, 0,4 }, { 0,2, 1.5,2 } },
  G = { { 2,0.5, 1.5,0, 0.5,0, 0,0.5, 0,3.5, 0.5,4, 1.5,4, 2,3.5, 2,2.2, 1.1,2.2 } },
  H = { { 0,0, 0,4 }, { 2,0, 2,4 }, { 0,2, 2,2 } },
  I = { { 0.2,0, 1.8,0 }, { 1,0, 1,4 }, { 0.2,4, 1.8,4 } },
  J = { { 2,0, 2,3.5, 1.5,4, 0.5,4, 0,3.5 } },
  K = { { 0,0, 0,4 }, { 2,0, 0,2.2 }, { 0.7,1.5, 2,4 } },
  L = { { 0,0, 0,4, 2,4 } },
  M = { { 0,4, 0,0, 1,2, 2,0, 2,4 } },
  N = { { 0,4, 0,0, 2,4, 2,0 } },
  O = { O },
  P = { P },
  Q = { O, { 1.2,3.1, 2.1,4.2 } },
  R = { P, { 1,2, 2,4 } },
  S = { { 2,0.5, 1.5,0, 0.5,0, 0,0.5, 0,1.5, 0.5,2, 1.5,2, 2,2.5, 2,3.5, 1.5,4, 0.5,4, 0,3.5 } },
  T = { { 0,0, 2,0 }, { 1,0, 1,4 } },
  U = { { 0,0, 0,3.5, 0.5,4, 1.5,4, 2,3.5, 2,0 } },
  V = { { 0,0, 1,4, 2,0 } },
  W = { { 0,0, 0.4,4, 1,2, 1.6,4, 2,0 } },
  X = { { 0,0, 2,4 }, { 2,0, 0,4 } },
  Y = { { 0,0, 1,2, 2,0 }, { 1,2, 1,4 } },
  Z = { { 0,0, 2,0, 0,4, 2,4 } },
  ["0"] = { O, { 1.8,0.8, 0.2,3.2 } },
  ["1"] = { { 0.3,0.8, 1,0, 1,4 }, { 0.3,4, 1.7,4 } },
  ["2"] = { { 0,0.5, 0.5,0, 1.5,0, 2,0.5, 2,1.5, 0,4, 2,4 } },
  ["3"] = { { 0,0, 2,0, 1,1.8, 1.5,1.8, 2,2.3, 2,3.5, 1.5,4, 0.5,4, 0,3.5 } },
  ["4"] = { { 1.6,4, 1.6,0, 0,2.8, 2,2.8 } },
  ["5"] = { { 2,0, 0,0, 0,1.8, 1.5,1.8, 2,2.3, 2,3.5, 1.5,4, 0,4 } },
  ["6"] = { { 1.8,0, 0.8,0, 0,1, 0,3.5, 0.5,4, 1.5,4, 2,3.5, 2,2.5, 1.5,2, 0,2 } },
  ["7"] = { { 0,0, 2,0, 0.8,4 } },
  ["8"] = { { 0.5,2, 0,1.5, 0,0.5, 0.5,0, 1.5,0, 2,0.5, 2,1.5, 1.5,2, 0.5,2, 0,2.5, 0,3.5,
    0.5,4, 1.5,4, 2,3.5, 2,2.5, 1.5,2 } },
  ["9"] = { { 2,2, 0.5,2, 0,1.5, 0,0.5, 0.5,0, 1.5,0, 2,0.5, 2,3, 1.2,4, 0.2,4 } },
  ["-"] = { { 0,2, 2,2 } },
  ["+"] = { { 0,2, 2,2 }, { 1,1, 1,3 } },
  ["="] = { { 0,1.3, 2,1.3 }, { 0,2.7, 2,2.7 } },
  ["_"] = { { 0,4, 2,4 } },
  ["/"] = { { 2,0, 0,4 } },
  ["."] = { { 1,4 } },
  [","] = { { 1,3.6, 0.6,4.5 } },
  [":"] = { { 1,1 }, { 1,3 } },
  ["!"] = { { 1,0, 1,2.7 }, { 1,4 } },
  ["?"] = { { 0,0.5, 0.5,0, 1.5,0, 2,0.5, 2,1.2, 1,2, 1,2.7 }, { 1,4 } },
  ["%"] = { { 0,4, 2,0 }, { 0.1,0.5 }, { 1.9,3.5 } },
  ["("] = { { 1.5,0, 0.8,1, 0.8,3, 1.5,4 } },
  [")"] = { { 0.5,0, 1.2,1, 1.2,3, 0.5,4 } },
  ["<"] = { { 2,0.5, 0,2, 2,3.5 } },
  [">"] = { { 0,0.5, 2,2, 0,3.5 } },
  ["*"] = { { 0,1, 2,3 }, { 2,1, 0,3 }, { 1,0.6, 1,3.4 } },
}

local strokeCache = {}
local function strokesOf(character, glyph)
  local cached = strokeCache[character]
  if cached then return cached end
  local dots, segments = {}, {}
  local lines = lineFont[character]
  if lines then
    for _, l in ipairs(lines) do
      for k = 1, #l, 2 do
        dots[#dots + 1] = { l[k], l[k + 1] }
        if k + 3 <= #l then segments[#segments + 1] = { l[k], l[k + 1], l[k + 2], l[k + 3] } end
      end
    end
  else
    -- any other sign: lines between the neighbouring cells of the pixel letter
    local function on(r, c)
      local row = glyph[r]
      return row ~= nil and c >= 1 and c <= #row and row:sub(c, c) == "1"
    end
    for r = 1, #glyph do
      for c = 1, #glyph[r] do
        if on(r, c) then
          local x, y = c - 1, r - 1
          dots[#dots + 1] = { x, y }
          if on(r, c + 1) then segments[#segments + 1] = { x, y, x + 1, y } end
          if on(r + 1, c) then segments[#segments + 1] = { x, y, x, y + 1 } end
          if on(r + 1, c + 1) and not on(r, c + 1) and not on(r + 1, c) then
            segments[#segments + 1] = { x, y, x + 1, y + 1 }
          end
          if on(r + 1, c - 1) and not on(r, c - 1) and not on(r + 1, c) then
            segments[#segments + 1] = { x, y, x - 1, y + 1 }
          end
        end
      end
    end
  end
  cached = { dots = dots, segments = segments }
  strokeCache[character] = cached
  return cached
end

local maxQuads = 2048
local vertices, indices

local function makeDotTexture()
  local size = 32
  local texture = SDL.SDL_CreateTexture(renderer, ARGB8888, 0, size, size)
  if texture == nil then return nil end
  local pixels = ffi.new("uint32_t[?]", size * size)
  local radius = size * 0.5 - 1
  for y = 0, size - 1 do
    for x = 0, size - 1 do
      local dx, dy = x + 0.5 - size * 0.5, y + 0.5 - size * 0.5
      local d = math.sqrt(dx * dx + dy * dy)
      local alpha = math.max(0, math.min(1, (radius - d) / 2.5 + 0.5))
      pixels[y * size + x] = require("bit").bor(require("bit").lshift(math.floor(alpha * 255), 24), 0xFFFFFF)
    end
  end
  SDL.SDL_UpdateTexture(texture, nil, pixels, size * 4)
  SDL.SDL_SetTextureBlendMode(texture, 1)
  vertices = ffi.new("SDL_Vertex[?]", maxQuads * 4)
  indices = ffi.new("int[?]", maxQuads * 6)
  for q = 0, maxQuads - 1 do
    local v, i = q * 4, q * 6
    indices[i], indices[i + 1], indices[i + 2] = v, v + 1, v + 2
    indices[i + 3], indices[i + 4], indices[i + 5] = v, v + 2, v + 3
  end
  return texture
end

function M.text(text, x, y, scale, red, green, blue)
  env.flush()
  if M.fontSize ~= 100 then
    -- bigger or smaller around the middle of the text, kept on the screen
    local newScale = scale * M.fontSize / 100
    local oldW, newW = #text * 4 * scale - scale, #text * 4 * newScale - newScale
    x = x + (oldW - newW) * 0.5
    y = y + (scale - newScale) * 2.5
    local screenW = env.width and env.width() or 100000
    x = math.max(2, math.min(x, screenW - newW - 2))
    y = math.max(2, y)
    scale = newScale
  end
  local glyphs = env.glyphs
  local thick = math.max(1.8, scale * 0.75)
  local half = thick * 0.5
  local quads = 0
  local function vertex(index, px, py, u, v)
    local vert = vertices[index]
    vert.position.x, vert.position.y = px, py
    vert.color.r, vert.color.g, vert.color.b, vert.color.a = red, green, blue, 255
    vert.tex_coord.x, vert.tex_coord.y = u, v
  end
  for characterIndex = 1, #text do
    local character = text:sub(characterIndex, characterIndex):upper()
    local glyph = glyphs[character]
    if glyph then
      local strokes = strokesOf(character, glyph)
      local left = x + (characterIndex - 1) * 4 * scale + scale * 0.5
      local top = y + scale * 0.5
      if quads + #strokes.dots + #strokes.segments > maxQuads then break end
      for _, s in ipairs(strokes.segments) do
        local x1, y1 = left + s[1] * scale, top + s[2] * scale
        local x2, y2 = left + s[3] * scale, top + s[4] * scale
        local dx, dy = x2 - x1, y2 - y1
        local length = math.sqrt(dx * dx + dy * dy)
        local nx, ny = -dy / length * half, dx / length * half
        local v = quads * 4
        vertex(v, x1 + nx, y1 + ny, 0.5, 0)
        vertex(v + 1, x2 + nx, y2 + ny, 0.5, 0)
        vertex(v + 2, x2 - nx, y2 - ny, 0.5, 1)
        vertex(v + 3, x1 - nx, y1 - ny, 0.5, 1)
        quads = quads + 1
      end
      for _, d in ipairs(strokes.dots) do
        local cx, cy = left + d[1] * scale, top + d[2] * scale
        local v = quads * 4
        vertex(v, cx - half, cy - half, 0, 0)
        vertex(v + 1, cx + half, cy - half, 1, 0)
        vertex(v + 2, cx + half, cy + half, 1, 1)
        vertex(v + 3, cx - half, cy + half, 0, 1)
        quads = quads + 1
      end
    end
  end
  if quads == 0 then return end
  -- inside the C# world picture: drawn on top of it afterwards
  if env.defer and env.defer(dotTexture, vertices, quads * 4, indices, quads * 6) then return end
  SDL.SDL_RenderGeometry(renderer, dotTexture, vertices, quads * 4, indices, quads * 6)
end

-- ---------- frozen picture of the game ----------
-- Call after the game frame is drawn, before it is shown.
function M.capture()
  local w, h = ffi.new("int[1]"), ffi.new("int[1]")
  if SDL.SDL_GetRendererOutputSize(renderer, w, h) ~= 0 then return end
  w, h = w[0], h[0]
  if w <= 0 or h <= 0 then return end
  if shot == nil or w ~= shotW or h ~= shotH then
    if shot ~= nil then SDL.SDL_DestroyTexture(shot) end
    shot = SDL.SDL_CreateTexture(renderer, ARGB8888, 0, w, h)
    shotW, shotH = w, h
    if shot == nil then return end
  end
  local pixels = ffi.new("uint8_t[?]", w * h * 4)
  if SDL.SDL_RenderReadPixels(renderer, nil, ARGB8888, pixels, w * 4) == 0 then
    SDL.SDL_UpdateTexture(shot, nil, pixels, w * 4)
  end
end

-- ---------- layout ----------
local function textWidth(text, scale) return #text * 4 * scale - scale end

local function layout(width, height)
  local panelW = math.floor(math.max(300, math.min(440, width * 0.3)))
  local headerH = math.floor(math.max(110, height * 0.2))
  local L = { panelW = panelW, headerH = headerH }
  local x, w = 24, panelW - 48
  if M.page == "main" then
    local y = math.floor(math.max(headerH + 40, height * 0.45))
    y = math.min(y, height - 372)
    L.resume = { x = x, y = y, w = w, h = 56 }
    L.settings = { x = x, y = y + 72, w = w, h = 56 }
    L.maps = { x = x, y = y + 144, w = w, h = 56 }
    L.vr = { x = x, y = y + 216, w = w, h = 56 }
    L.leave = { x = x, y = y + 288, w = w, h = 56 }
    L.quit = { x = x, y = y + 360, w = w, h = 56 }
  elseif M.page == "vr" then
    -- Desk VR: the two mouse icons, grab mode, back
    local y = headerH + 56
    L.vrPanel = { x = x, y = y, w = w }
    L.vrGrab = { x = x, y = y + 262, w = w, h = 46 }
    L.back = { x = x, y = y + 320, w = w, h = 46 }
  elseif M.page == "maps" then
    -- one big card per map
    local y = headerH + 56
    L.cards = {}
    local list = (env.maps and env.maps.list) or {}
    local cardH = math.max(64, math.min(96, math.floor((height - y - 110) / math.max(1, #list)) - 12))
    for index, map in ipairs(list) do
      L.cards[index] = { x = x, y = y + (index - 1) * (cardH + 12), w = w, h = cardH, map = map }
    end
    L.back = { x = x, y = y + #list * (cardH + 12) + 8, w = w, h = 46 }
  else
    local y = headerH + 56
    -- each row: label, then the control 20 px below; rows 58 px apart
    local function row(index) return y + (index - 1) * 58 end
    L.sliders = {}
    for index, slider in ipairs(sliders) do
      local rowIndex = ({ volume = 1, brightness = 2, fontSize = 5 })[slider.key]
      local top = row(rowIndex)
      L.sliders[index] = {
        slider = slider, labelY = top,
        minus = { x = x, y = top + 20, w = 34, h = 30 },
        plus = { x = x + w - 34, y = top + 20, w = 34, h = 30 },
        bar = { x = x + 44, y = top + 20, w = w - 88, h = 30 },
      }
    end
    L.display = { x = x, y = row(3) + 20, w = w, h = 30 }
    L.smooth = { x = x, y = row(4) + 20, w = w, h = 30 }
    L.back = { x = x, y = row(6) + 12, w = w, h = 46 }
  end
  return L
end

local function inside(px, py, r)
  return r and px >= r.x and px <= r.x + r.w and py >= r.y and py <= r.y + r.h
end

-- ---------- drawing ----------
local function button(r, label, scale, mx, my, hoverR, hoverG, hoverB)
  if inside(mx, my, r) then env.color(hoverR, hoverG, hoverB) else env.color(30, 45, 49) end
  env.rect(r.x, r.y, r.w, r.h)
  env.text(label, r.x + (r.w - textWidth(label, scale)) * 0.5,
    r.y + (r.h - 5 * scale) * 0.5, scale, 245, 245, 238)
end

local function toggle(r, label, value, onText, offText, mx, my)
  env.text(label, r.x, r.y - 20, 2, 170, 213, 201)
  local on = value
  if inside(mx, my, r) then env.color(52, 82, 86) else env.color(30, 45, 49) end
  env.rect(r.x, r.y, r.w, r.h)
  local text = on and onText or offText
  local red, green, blue = 245, 245, 238
  if onText == "ON" then
    if on then red, green, blue = 120, 230, 150 else red, green, blue = 235, 120, 100 end
  end
  env.text(text, r.x + (r.w - textWidth(text, 3)) * 0.5, r.y + (r.h - 15) * 0.5, 3, red, green, blue)
end

local function sliderUsable(slider) return not slider.smoothOnly or M.smooth end

local function drawSlider(S, mx, my)
  local slider = S.slider
  local usable = sliderUsable(slider)
  local value = M[slider.key]
  env.text(slider.label, S.minus.x, S.labelY, 2, 170, 213, 201)
  local right = S.plus.x + S.plus.w
  if usable then
    local percent = tostring(value) .. "%"
    env.text(percent, right - textWidth(percent, 2), S.labelY, 2, 245, 245, 238)
    button(S.minus, "-", 3, mx, my, 52, 82, 86)
    button(S.plus, "+", 3, mx, my, 52, 82, 86)
  else
    env.text("SMOOTH FONTS ONLY", right - textWidth("SMOOTH FONTS ONLY", 2), S.labelY, 2, 120, 130, 130)
    env.color(24, 32, 36)
    env.rect(S.minus.x, S.minus.y, S.minus.w, S.minus.h)
    env.rect(S.plus.x, S.plus.y, S.plus.w, S.plus.h)
  end
  env.color(30, 45, 49)
  env.rect(S.bar.x, S.bar.y, S.bar.w, S.bar.h)
  if usable then env.color(66, 133, 117) else env.color(50, 62, 64) end
  local fill = (value - slider.low) / (slider.high - slider.low)
  env.rect(S.bar.x + 3, S.bar.y + 3, math.floor((S.bar.w - 6) * fill), S.bar.h - 6)
  if slider.key ~= "volume" then
    -- mark where 100% (normal) is
    env.color(235, 240, 230, 150)
    local mark = S.bar.x + 3 + math.floor((S.bar.w - 6) * (100 - slider.low) / (slider.high - slider.low))
    env.rect(mark - 1, S.bar.y + 2, 2, S.bar.h - 4)
  end
end

function M.draw(width, height, mx, my)
  env.flush()
  env.color(0, 0, 0)
  SDL.SDL_RenderClear(renderer)
  -- the game, frozen where you left it (with the brightness setting)
  if shot ~= nil then SDL.SDL_RenderCopy(renderer, shot, nil, nil) end
  M.brighten(0, 0, width, height)
  local L = layout(width, height)
  -- small PAUSED tag over the game
  env.color(10, 14, 18, 200)
  env.rect(width - 132, height - 52, 112, 32)
  env.text("PAUSED", width - 132 + (112 - textWidth("PAUSED", 3)) * 0.5, height - 44, 3, 245, 215, 120)

  -- menu panel
  env.color(13, 20, 25)
  env.rect(0, 0, L.panelW, height)
  env.color(25, 49, 54)
  env.rect(0, 0, L.panelW, L.headerH)
  env.color(8, 12, 15, 160)
  env.rect(L.panelW, 0, 6, height)
  local title = "LUA 3D ENGINE"
  local scale = math.max(2, math.min(5, math.floor((L.panelW - 56) / (#title * 4))))
  local boxH = scale * 5 + 36
  local boxY = math.floor((L.headerH - boxH) * 0.5)
  env.color(12, 18, 22)
  env.rect(16, boxY, L.panelW - 32, boxH)
  env.text(title, (L.panelW - textWidth(title, scale)) * 0.5, boxY + 18, scale, 235, 240, 230)

  if M.page == "main" then
    button(L.resume, "RESUME", 4, mx, my, 66, 133, 117)
    button(L.settings, "SETTINGS", 4, mx, my, 70, 110, 150)
    button(L.maps, "MAPS", 4, mx, my, 150, 110, 60)
    button(L.vr, "DESK VR", 4, mx, my, 90, 110, 160)
    button(L.leave, "LEAVE GAME", 4, mx, my, 120, 96, 60)
    button(L.quit, "QUIT", 4, mx, my, 155, 76, 61)
  elseif M.page == "maps" then
    env.text("MAPS", 24, L.headerH + 20, 3, 245, 215, 120)
    local current = env.maps and env.maps.current
    for _, card in ipairs(L.cards) do
      local map = card.map
      local here = current == map
      if inside(mx, my, card) then env.color(52, 82, 86) else env.color(30, 45, 49) end
      env.rect(card.x, card.y, card.w, card.h)
      -- a colour swatch of the map, a stripe when it is the one you are on
      local sw = map.swatch or { 120, 120, 120 }
      env.color(sw[1], sw[2], sw[3])
      env.rect(card.x + 10, card.y + 10, card.h - 20, card.h - 20)
      if here then
        env.color(120, 230, 150)
        env.rect(card.x, card.y, 5, card.h)
      end
      local tx = card.x + card.h + 4
      -- (M.text grows text round its middle: here it stays left-aligned)
      local fs = (M.fontSize or 100) / 100
      local function leftText(t, x, y, scale, r, g, b)
        local oldW, newW = #t * 4 * scale - scale, #t * 4 * scale * fs - scale * fs
        env.text(t, x + (newW - oldW) * 0.5, y, scale, r, g, b)
      end
      leftText(map.label, tx, card.y + 14, 3, 245, 245, 238)
      local info = map.info or ""
      local maxChars = math.max(8, math.floor((card.x + card.w - tx - 8) / (8 * fs)))
      -- two lines, broken at a space
      local first, rest = info, ""
      if #info > maxChars then
        local cut = maxChars
        while cut > 1 and info:sub(cut + 1, cut + 1) ~= " " do cut = cut - 1 end
        if cut <= 1 then cut = maxChars end
        first, rest = info:sub(1, cut), info:sub(cut + 1):gsub("^ +", "")
      end
      local line = math.floor(14 * fs + 0.5)
      leftText(first, tx, card.y + 26 + 14 * fs, 2, 170, 213, 201)
      if here then
        leftText("YOU ARE HERE", tx, card.y + 26 + 14 * fs + line, 2, 120, 230, 150)
      elseif rest ~= "" then
        leftText(rest:sub(1, maxChars), tx, card.y + 26 + 14 * fs + line, 2, 170, 213, 201)
      end
    end
    button(L.back, "BACK", 3, mx, my, 66, 133, 117)
  elseif M.page == "vr" and env.vr then
    local vr = env.vr
    local now = env.now()
    vr.update(0, false, now) -- (read the mice: their lights and buttons show)
    env.text("DESK VR - YOUR TWO MICE", 24, L.headerH + 20, 3, 245, 215, 120)
    env.flush()
    vr.drawMicePanel(L.vrPanel.x, L.vrPanel.y, L.vrPanel.w, mx, my, now)
    button(L.vrGrab, vr.grabHold and "GRAB: HOLD BUTTON" or "GRAB: CLICK TOGGLE", 2, mx, my, 70, 110, 150)
    button(L.back, "BACK", 3, mx, my, 66, 133, 117)
  else
    env.text("SETTINGS", 24, L.headerH + 20, 3, 245, 215, 120)
    for _, S in ipairs(L.sliders) do drawSlider(S, mx, my) end
    toggle(L.display, "DISPLAY", M.fullscreen, "FULLSCREEN", "WINDOW", mx, my)
    toggle(L.smooth, "SMOOTH FONTS", M.smooth, "ON", "OFF", mx, my)
    button(L.back, "BACK", 3, mx, my, 66, 133, 117)
  end
  env.flush()
end

-- Mouse click while paused: returns "resume", "leave", "quit", "map:<id>" or nil.
function M.click(px, py, width, height)
  local L = layout(width, height)
  if M.page == "main" then
    if inside(px, py, L.resume) then M.page = "main" return "resume" end
    if inside(px, py, L.settings) then M.page = "settings" return nil end
    if inside(px, py, L.maps) then M.page = "maps" return nil end
    if inside(px, py, L.vr) and env.vr then M.page = "vr" env.vr.rescan() return nil end
    if inside(px, py, L.leave) then return "leave" end
    if inside(px, py, L.quit) then return "quit" end
    return nil
  end
  if M.page == "vr" then
    if env.vr and env.vr.panelClick(px, py) then return nil end
    if inside(px, py, L.vrGrab) and env.vr then env.vr.setGrabHold(not env.vr.grabHold) return nil end
    if inside(px, py, L.back) then M.page = "main" if env.vr then env.vr.listen = nil end end
    return nil
  end
  if M.page == "maps" then
    for _, card in ipairs(L.cards) do
      if inside(px, py, card) then M.page = "main" return "map:" .. card.map.id end
    end
    if inside(px, py, L.back) then M.page = "main" end
    return nil
  end
  for _, S in ipairs(L.sliders) do
    local slider = S.slider
    if sliderUsable(slider) then
      local set, value = setters[slider.key], M[slider.key]
      if inside(px, py, S.minus) then set(value - slider.step) return nil end
      if inside(px, py, S.plus) then set(value + slider.step) return nil end
      if inside(px, py, S.bar) then
        set(slider.low + (px - S.bar.x) / S.bar.w * (slider.high - slider.low)) return nil
      end
    end
  end
  if inside(px, py, L.display) then M.setFullscreen(not M.fullscreen)
  elseif inside(px, py, L.smooth) then M.setSmooth(not M.smooth)
  elseif inside(px, py, L.back) then M.page = "main" end
  return nil
end

-- Every paused frame: dragging a slider bar.
function M.hold(px, py, leftDown, width, height)
  if M.page ~= "settings" or not leftDown then return end
  local L = layout(width, height)
  for _, S in ipairs(L.sliders) do
    local slider, bar = S.slider, S.bar
    if sliderUsable(slider) and py >= bar.y and py <= bar.y + bar.h and
      px >= bar.x - 10 and px <= bar.x + bar.w + 10 then
      setters[slider.key](slider.low + (px - bar.x) / bar.w * (slider.high - slider.low))
    end
  end
end

function M.init(options)
  env = options
  SDL, MIX, renderer, window = options.SDL, options.MIX, options.renderer, options.window
  dotTexture = makeDotTexture()
  if env.glyphs and not env.glyphs["%"] then env.glyphs["%"] = { "101", "001", "010", "100", "101" } end
  local s = (env.settings and env.settings()) or {}
  M.volume = tonumber(s.volume) or 100
  M.brightness = math.max(50, math.min(150, tonumber(s.brightness) or 100))
  M.fontSize = math.max(70, math.min(150, tonumber(s.fontSize) or 100))
  M.fullscreen = s.fullscreen == "1"
  M.smooth = s.smoothFonts == "1" and dotTexture ~= nil
  if M.volume ~= 100 then applyVolume() end
  -- (TWO PLAYERS on one screen: player 2's window is a half, never fullscreen)
  if M.fullscreen and os.getenv("LUA_WINDOWED") ~= "1" then applyFullscreen() end
end

return M
