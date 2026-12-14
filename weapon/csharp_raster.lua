-- C# auto layering (a depth buffer) for the 3D engine.
--
-- Normally the game paints far things first and near things last, so a small
-- block can end up in the wrong order (vanish, or show through a wall).
-- We hand C# every world triangle with its depth, C# draws them on all CPU
-- cores and keeps the nearest surface for every pixel, and we show the
-- finished picture with SDL.
--
-- Where C# comes from:
--   * started by the C# host (csharp/run_game.sh): it gives us CSHARP_RASTER
--   * otherwise (luajit main.lua, the Mac app, the Windows game) we load
--     csharp/DepthRaster.dll ourselves: with Mono on a Mac, with the .NET
--     Framework that comes with Windows.
-- If neither works the game simply draws the old way.
-- Set LUA_NO_CSHARP_RASTER=1 to always draw the old way.

local ffi = require("ffi")

local M = { enabled = false, active = false }
local function nothing() return false end
M.init, M.beginFrame, M.endFrame, M.registerSurface = nothing, nothing, nothing, nothing
M.geometry, M.polygon, M.line, M.defer = nothing, nothing, nothing, nothing
M.deferRect, M.deferLine, M.setLayer, M.setScale = nothing, nothing, nothing, nothing
if os.getenv("LUA_NO_CSHARP_RASTER") == "1" then return M end

local here = (debug.getinfo(1, "S").source:sub(2):match("^(.*[/\\])") or "./")
local dllPath = here .. "../csharp/DepthRaster.dll"

local function addressText(pointer)
  return (tostring(ffi.cast("int64_t", ffi.cast("intptr_t", pointer))):gsub("LL$", ""))
end

-- Mac / Linux: start Mono inside this program and ask the DLL for its functions.
local function loadWithMono()
  pcall(ffi.cdef, [[
    void mono_set_dirs(const char *assembly_dir, const char *config_dir);
    void mono_config_parse(const char *filename);
    void *mono_jit_init_version(const char *domain_name, const char *runtime_version);
    void *mono_domain_assembly_open(void *domain, const char *name);
    void *mono_assembly_get_image(void *assembly);
    void *mono_class_from_name(void *image, const char *name_space, const char *name);
    void *mono_class_get_method_from_name(void *klass, const char *name, int param_count);
    void *mono_string_new(void *domain, const char *text);
    void *mono_runtime_invoke(void *method, void *obj, void **params, void **exc);
  ]])
  local lib, prefix
  for _, candidate in ipairs({
    os.getenv("LUA_MONO_LIBRARY") or "",
    "/opt/homebrew/lib/libmonosgen-2.0.dylib",
    "/usr/local/lib/libmonosgen-2.0.dylib",
    "/Library/Frameworks/Mono.framework/Versions/Current/lib/libmonosgen-2.0.dylib",
    "libmonosgen-2.0.so.1",
  }) do
    if candidate ~= "" then
      -- global: Mono's helper library looks up Mono's own functions by name
      local ok, loaded = pcall(ffi.load, candidate, true)
      if ok then lib, prefix = loaded, candidate:match("^(.*)/lib/[^/]+$") break end
    end
  end
  if not lib then return nil, "Mono not found" end
  if prefix then lib.mono_set_dirs(prefix .. "/lib", prefix .. "/etc") end
  lib.mono_config_parse(nil)
  local domain = lib.mono_jit_init_version("lua3d", "v4.0.30319")
  if domain == nil then return nil, "Mono did not start" end
  local assembly = lib.mono_domain_assembly_open(domain, dllPath)
  if assembly == nil then return nil, "could not open " .. dllPath end
  local class = lib.mono_class_from_name(lib.mono_assembly_get_image(assembly), "", "DepthRaster")
  local method = class ~= nil and lib.mono_class_get_method_from_name(class, "NativeInit", 1)
  if not method or method == nil then return nil, "DepthRaster.NativeInit missing" end
  local slots = ffi.new("int64_t[7]")
  local args = ffi.new("void*[1]")
  args[0] = lib.mono_string_new(domain, addressText(slots))
  local exception = ffi.new("void*[1]")
  lib.mono_runtime_invoke(method, nil, args, exception)
  if exception[0] ~= nil then return nil, "C# error in NativeInit" end
  M.keep = { lib, slots }
  return slots
end

-- Windows: start the .NET Framework (part of Windows) inside this program.
local function loadWithDotNet()
  pcall(ffi.cdef, [[
    typedef struct { uint32_t a; uint16_t b, c; uint8_t d[8]; } CsharpGuid;
    typedef struct { void **vtbl; } CsharpCom;
    int CLRCreateInstance(const CsharpGuid *clsid, const CsharpGuid *riid, void **out);
    int MultiByteToWideChar(unsigned int cp, uint32_t flags, const char *s, int n, uint16_t *out, int outn);
    uint32_t GetFullPathNameA(const char *name, uint32_t size, char *buffer, char **file);
  ]])
  local function guid(text)
    local a, b, c, d, e = text:match("(%x+)-(%x+)-(%x+)-(%x+)-(%x+)")
    local g = ffi.new("CsharpGuid")
    g.a, g.b, g.c = tonumber(a, 16), tonumber(b, 16), tonumber(c, 16)
    local rest = d .. e
    for i = 0, 7 do g.d[i] = tonumber(rest:sub(i * 2 + 1, i * 2 + 2), 16) end
    return g
  end
  local function wide(text)
    local n = ffi.C.MultiByteToWideChar(0, 0, text, -1, nil, 0)
    local w = ffi.new("uint16_t[?]", n)
    ffi.C.MultiByteToWideChar(0, 0, text, -1, w, n)
    return w
  end
  local function call(object, index, signature, ...)
    local com = ffi.cast("CsharpCom*", object)
    return ffi.cast(signature, com.vtbl[index])(com, ...)
  end
  local full = ffi.new("char[1024]")
  if ffi.C.GetFullPathNameA(dllPath, 1024, full, nil) == 0 then return nil, "bad path" end
  local mscoree = ffi.load("mscoree")
  local out = ffi.new("void*[1]")
  if mscoree.CLRCreateInstance(guid("9280188d-0e8e-4867-b30c-7fa83884e8de"),
      guid("d332db9e-b9b3-4125-8207-a14884f53216"), out) ~= 0 then return nil, "no .NET" end
  local metaHost = out[0]
  if call(metaHost, 3, "int(*)(CsharpCom*, const uint16_t*, const CsharpGuid*, void**)",
      wide("v4.0.30319"), guid("bd39d1d2-ba2f-486a-89b0-b4b0cb466891"), out) ~= 0 then
    return nil, "no .NET 4"
  end
  local runtimeInfo = out[0]
  if call(runtimeInfo, 9, "int(*)(CsharpCom*, const CsharpGuid*, const CsharpGuid*, void**)",
      guid("90f1a06e-7712-4762-86b5-7a5eba6bdb02"), guid("90f1a06c-7712-4762-86b5-7a5eba6bdb02"), out) ~= 0 then
    return nil, "no .NET runtime host"
  end
  local runtimeHost = out[0]
  call(runtimeHost, 3, "int(*)(CsharpCom*)") -- Start
  local slots = ffi.new("int64_t[7]")
  local result = ffi.new("uint32_t[1]")
  local hr = call(runtimeHost, 11,
    "int(*)(CsharpCom*, const uint16_t*, const uint16_t*, const uint16_t*, const uint16_t*, uint32_t*)",
    wide(ffi.string(full)), wide("DepthRaster"), wide("NativeInit"), wide(addressText(slots)), result)
  if hr ~= 0 or result[0] ~= 1 then return nil, string.format(".NET could not run the DLL (0x%08x)", hr % 2^32) end
  M.keep = { mscoree, slots }
  return slots
end

local api = rawget(_G, "CSHARP_RASTER")
if not api then
  local file = io.open(dllPath, "rb")
  if not file then return M end
  file:close()
  local ok, slots, problem = pcall(ffi.os == "Windows" and loadWithDotNet or loadWithMono)
  if not ok or not slots then
    io.stderr:write("C# depth buffer not used (", tostring(ok and problem or slots), "); drawing the old way\n")
    return M
  end
  api = { triFloats = tonumber(slots[0]), begin = slots[1], draw = slots[2], finish = slots[3],
    texture = slots[4], stats = slots[5], wait = slots[6] }
end

for _, declaration in ipairs({
  "int SDL_UpdateTexture(SDL_Texture *texture, const void *rect, const void *pixels, int pitch);",
  "int SDL_RenderCopy(SDL_Renderer *renderer, SDL_Texture *texture, const void *srcrect, const void *dstrect);",
  "int SDL_SetTextureBlendMode(SDL_Texture *texture, int blendMode);",
  "int SDL_GetRenderDrawColor(SDL_Renderer *renderer, Uint8 *r, Uint8 *g, Uint8 *b, Uint8 *a);",
  "SDL_Surface *SDL_ConvertSurfaceFormat(SDL_Surface *src, Uint32 pixel_format, Uint32 flags);",
  "typedef struct { Uint32 flags; void *format; int w, h, pitch; void *pixels; } CsharpSurfaceView;",
}) do pcall(ffi.cdef, declaration) end

local ARGB8888 = 372645892
local beginFrame = ffi.cast("uint32_t*(*)(int, int)", api.begin)
local drawTriangles = ffi.cast("void(*)(float*, int)", api.draw)
local finishFrame = ffi.cast("void(*)(void)", api.finish)
local waitFrame = ffi.cast("uint32_t*(*)(int)", api.wait)
-- C# paints each picture in the background while Lua works on the next
-- frame; we show it one frame later (LUA_CSHARP_RASTER_SYNC=1: wait for it)
local sync = os.getenv("LUA_CSHARP_RASTER_SYNC") == "1"
local lastShown = 0
local previousDeferred
local sendTexture = ffi.cast("void(*)(int, uint32_t*, int, int, int)", api.texture)
local getStats = ffi.cast("void(*)(int*, double*)", api.stats)
local statTriangles, statMs = ffi.new("int[1]"), ffi.new("double[1]")
local N = api.triFloats -- floats per triangle

local CAP = 32768 -- triangles kept before handing them to C#
local buf = ffi.new("float[?]", CAP * N)
local count = 0
local SDL, renderer
local W, H, pixels, screenTexture
-- two screen textures used in turn: filling one never waits for the
-- graphics card to finish showing the other
local screenTextures, textureTurn = {}, 1
local textureIds, nextTextureId = {}, 1
local deferred = {}
local scale = 1 -- 0.5: the picture is made at half size (low graphics) and stretched
local layer = 0 -- 0 sky, 1 ground and things flat on it, 2 objects (see DepthRaster.cs)

M.enabled = true
M.triangles, M.ms = 0, 0

function M.init(sdl, rend)
  SDL, renderer = sdl, rend
end

local function keyOf(texture) return tonumber(ffi.cast("uintptr_t", texture)) end

local function flush()
  if count > 0 then
    drawTriangles(buf, count)
    count = 0
  end
end

-- Call before SDL_FreeSurface: C# keeps a copy of the texture's pixels.
function M.registerSurface(texture, surface)
  if texture == nil or surface == nil or not SDL then return end
  local converted = SDL.SDL_ConvertSurfaceFormat(surface, ARGB8888, 0)
  if converted == nil then return end
  local view = ffi.cast("CsharpSurfaceView*", converted)
  local id = nextTextureId
  nextTextureId = id + 1
  sendTexture(id, ffi.cast("uint32_t*", view.pixels), view.w, view.h, view.pitch)
  textureIds[keyOf(texture)] = id
  SDL.SDL_FreeSurface(converted)
end

function M.setScale(s) scale = s end

function M.beginFrame(w, h)
  if not SDL then return end
  w, h = math.max(1, math.floor(w * scale)), math.max(1, math.floor(h * scale))
  if w ~= W or h ~= H or screenTextures[1] == nil then
    for k = 1, 2 do
      if screenTextures[k] ~= nil then SDL.SDL_DestroyTexture(screenTextures[k]) end
      local texture = SDL.SDL_CreateTexture(renderer, ARGB8888, 1, w, h) -- streaming
      if texture == nil then return end
      SDL.SDL_SetTextureBlendMode(texture, 1) -- empty pixels let the background show
      screenTextures[k] = texture
    end
    W, H = w, h
    lastShown = 0 -- new size: show this frame's own picture (same size)
  end
  textureTurn = 3 - textureTurn
  screenTexture = screenTextures[textureTurn]
  pixels = beginFrame(w, h)
  count = 0
  layer = 0
  M.active = true
end

-- Shows the picture C# made, then the few things it could not draw.
function M.endFrame()
  if not M.active then return end
  M.active = false
  flush()
  finishFrame()
  -- normally show last frame's picture (painted while we worked on this
  -- one); right after a pause (menu...) wait for this frame's instead
  local now = SDL.SDL_GetTicks()
  local fresh = sync or now - lastShown > 100 or previousDeferred == nil
  lastShown = now
  local current = deferred -- this frame's extras (health bars...)
  deferred = {}
  local shown, list
  if fresh then shown, list = waitFrame(0), current
  else shown, list = waitFrame(1), previousDeferred end
  previousDeferred = current
  if shown ~= nil then
    SDL.SDL_UpdateTexture(screenTexture, nil, shown, W * 4)
    SDL.SDL_RenderCopy(renderer, screenTexture, nil, nil)
  end
  for index = 1, #list do
    local d = list[index]
    if d.rect then
      SDL.SDL_SetRenderDrawColor(renderer, d[1], d[2], d[3], d[4])
      SDL.SDL_RenderFillRect(renderer, d.rect)
    elseif d.line then
      SDL.SDL_SetRenderDrawColor(renderer, d[1], d[2], d[3], d[4])
      local l = d.line
      SDL.SDL_RenderDrawLine(renderer, l[1], l[2], l[3], l[4])
    else
      SDL.SDL_RenderGeometry(renderer, d[1], d[2], d[3], d[4], d[5])
    end
  end
  getStats(statTriangles, statMs)
  M.triangles, M.ms = statTriangles[0], statMs[0]
end

local function put(o, x, y, z, u, v, r, g, b, a)
  buf[o], buf[o + 1], buf[o + 2] = x * scale, y * scale, z
  buf[o + 3], buf[o + 4] = u, v
  buf[o + 5], buf[o + 6], buf[o + 7], buf[o + 8] = r, g, b, a
end

function M.setLayer(n) layer = n end

-- A flat-coloured polygon of projected points {screen x, screen y, depth}.
function M.polygon(projected, r, g, b, a)
  local first = projected[1]
  for i = 2, #projected - 1 do
    if count == CAP then flush() end
    local p, q = projected[i], projected[i + 1]
    local o = count * N
    put(o, first[1], first[2], first[3], 0, 0, r, g, b, a)
    put(o + 9, p[1], p[2], p[3], 0, 0, r, g, b, a)
    put(o + 18, q[1], q[2], q[3], 0, 0, r, g, b, a)
    buf[o + 27], buf[o + 28] = 0, layer
    count = count + 1
  end
end

-- A 3D line between projected points {x, y, depth}: a thin strip a pixel
-- wide, pulled a hair nearer so edge lines drawn on a face stay visible.
function M.line(a, b, r, g, bl)
  local dx, dy = b[1] - a[1], b[2] - a[2]
  local length = math.sqrt(dx * dx + dy * dy)
  if length < 1e-6 then return end
  local nx, ny = -dy / length * 0.6, dx / length * 0.6
  local za, zb = a[3] * 0.995, b[3] * 0.995
  if count + 2 > CAP then flush() end
  local o = count * N
  put(o, a[1] + nx, a[2] + ny, za, 0, 0, r, g, bl, 255)
  put(o + 9, b[1] + nx, b[2] + ny, zb, 0, 0, r, g, bl, 255)
  put(o + 18, b[1] - nx, b[2] - ny, zb, 0, 0, r, g, bl, 255)
  buf[o + 27], buf[o + 28] = 0, layer
  o = o + N
  put(o, a[1] + nx, a[2] + ny, za, 0, 0, r, g, bl, 255)
  put(o + 9, b[1] - nx, b[2] - ny, zb, 0, 0, r, g, bl, 255)
  put(o + 18, a[1] - nx, a[2] - ny, za, 0, 0, r, g, bl, 255)
  buf[o + 27], buf[o + 28] = 0, layer
  count = count + 2
end

-- Flat 2D rectangles and lines drawn during the world (health bars...):
-- SDL draws them on top of the C# picture, in the colour set right now.
local drawColor = ffi.new("Uint8[4]")
local function currentColor()
  SDL.SDL_GetRenderDrawColor(renderer, drawColor, drawColor + 1, drawColor + 2, drawColor + 3)
  return drawColor[0], drawColor[1], drawColor[2], drawColor[3]
end
function M.deferRect(rect)
  if not M.active then return false end
  local r, g, b, a = currentColor()
  deferred[#deferred + 1] = { r, g, b, a, rect = ffi.new("SDL_Rect", rect) }
  return true
end
function M.deferLine(x1, y1, x2, y2)
  if not M.active then return false end
  local r, g, b, a = currentColor()
  deferred[#deferred + 1] = { r, g, b, a, line = { x1, y1, x2, y2 } }
  return true
end

-- Something without depth: SDL draws it on top of the C# picture (so it
-- can never end up hidden under it).
function M.defer(texture, vertices, vertexCount, indices, indexCount)
  if not M.active then return false end
  local copy = ffi.new("SDL_Vertex[?]", vertexCount)
  ffi.copy(copy, vertices, ffi.sizeof("SDL_Vertex") * vertexCount)
  local indexCopy
  if indices ~= nil and indexCount > 0 then
    indexCopy = ffi.new("int[?]", indexCount)
    ffi.copy(indexCopy, indices, 4 * indexCount)
  end
  deferred[#deferred + 1] = { texture, copy, vertexCount, indexCopy, indexCopy and indexCount or 0 }
  return true
end

-- Same arguments as SDL_RenderGeometry, plus zs: the depth of every vertex.
-- Returns true when it took the triangles.
function M.geometry(texture, vertices, zs, vertexCount, indices, indexCount)
  if not M.active then return false end
  local textureId = 0
  if texture ~= nil then
    textureId = textureIds[keyOf(texture)]
    -- a texture C# has no copy of (the portal view): SDL draws it afterwards
    if not textureId then return M.defer(texture, vertices, vertexCount, indices, indexCount) end
  end
  if zs == nil then return M.defer(texture, vertices, vertexCount, indices, indexCount) end
  local useIndices = indices ~= nil and indexCount > 0
  local triangles = useIndices and math.floor(indexCount / 3) or math.floor(vertexCount / 3)
  for t = 0, triangles - 1 do
    if count == CAP then flush() end
    local o = count * N
    for k = 0, 2 do
      local vi = useIndices and indices[t * 3 + k] or t * 3 + k
      local vt = vertices[vi]
      local c = vt.color
      put(o + k * 9, vt.position.x, vt.position.y, zs[vi],
        vt.tex_coord.x, vt.tex_coord.y, c.r, c.g, c.b, c.a)
    end
    buf[o + 27], buf[o + 28] = textureId, layer
    count = count + 1
  end
  return true
end

return M
