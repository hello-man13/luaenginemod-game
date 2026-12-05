-- LuaJIT + SDL2 software 3D demo (no Love2D and no LuaSDL2 binding)
-- Run with: luajit main.lua

local ffi = require("ffi")
local scriptPath = debug.getinfo(1, "S").source:sub(2)
local scriptDirectory = scriptPath:match("^(.*[/\\])") or ""
local weaponAnimation = dofile(scriptDirectory .. "weapon/animation.lua")
local characterAnimation = dofile(scriptDirectory .. "weapon/animation_character.lua")
local ragdollPhysics = dofile(scriptDirectory .. "weapon/ragdoll.lua")

local function assetPath(name)
  return scriptDirectory .. "assets/" .. name
end

local function shellQuote(value)
  return "'" .. value:gsub("'", "'\\''") .. "'"
end

ffi.cdef[[
typedef uint32_t Uint32;
typedef uint16_t Uint16;
typedef uint8_t Uint8;
typedef int32_t Sint32;
typedef struct SDL_Window SDL_Window;
typedef struct SDL_Renderer SDL_Renderer;
typedef struct SDL_RWops SDL_RWops;
typedef struct SDL_Surface SDL_Surface;
typedef struct SDL_Texture SDL_Texture;
typedef struct { float x, y; } SDL_FPoint;
typedef struct { Uint8 r, g, b, a; } SDL_Color;
typedef struct { SDL_FPoint position; SDL_Color color; SDL_FPoint tex_coord; } SDL_Vertex;
typedef struct {
  const char *name;
  Uint32 flags;
  Uint32 texture_formats[16];
  int num_texture_formats;
  int max_texture_width;
  int max_texture_height;
} SDL_RendererInfo;

int SDL_Init(Uint32 flags);
void SDL_Quit(void);
SDL_Window *SDL_CreateWindow(const char *title, int x, int y, int w, int h, Uint32 flags);
void SDL_DestroyWindow(SDL_Window *window);
void SDL_SetWindowTitle(SDL_Window *window, const char *title);
int SDL_SetHint(const char *name, const char *value);
SDL_Renderer *SDL_CreateRenderer(SDL_Window *window, int index, Uint32 flags);
void SDL_DestroyRenderer(SDL_Renderer *renderer);
int SDL_GetRendererInfo(SDL_Renderer *renderer, SDL_RendererInfo *info);
void SDL_SetWindowSize(SDL_Window *window, int w, int h);
void SDL_GetWindowSize(SDL_Window *window, int *w, int *h);
int SDL_PollEvent(void *event);
int SDL_RenderSetLogicalSize(SDL_Renderer *renderer, int w, int h);
void SDL_RenderPresent(SDL_Renderer *renderer);
int SDL_SetRenderDrawColor(SDL_Renderer *renderer, Uint8 r, Uint8 g, Uint8 b, Uint8 a);
int SDL_SetRenderDrawBlendMode(SDL_Renderer *renderer, int blendMode);
int SDL_RenderClear(SDL_Renderer *renderer);
int SDL_RenderFillRect(SDL_Renderer *renderer, const void *rect);
int SDL_RenderDrawLine(SDL_Renderer *renderer, int x1, int y1, int x2, int y2);
int SDL_RenderDrawPoint(SDL_Renderer *renderer, int x, int y);
int SDL_RenderGeometry(SDL_Renderer *renderer, SDL_Texture *texture, const SDL_Vertex *vertices, int num_vertices, const int *indices, int num_indices);
SDL_RWops *SDL_RWFromConstMem(const void *mem, int size);
SDL_RWops *SDL_RWFromFile(const char *file, const char *mode);
SDL_Texture *SDL_CreateTextureFromSurface(SDL_Renderer *renderer, SDL_Surface *surface);
SDL_Texture *SDL_CreateTexture(SDL_Renderer *renderer, Uint32 format, int access, int w, int h);
int SDL_SetRenderTarget(SDL_Renderer *renderer, SDL_Texture *texture);
int SDL_RenderSetScale(SDL_Renderer *renderer, float scaleX, float scaleY);
void SDL_FreeSurface(SDL_Surface *surface);
void SDL_DestroyTexture(SDL_Texture *texture);
const char *SDL_GetError(void);
int SDL_SetRelativeMouseMode(int enabled);
int SDL_ShowCursor(int toggle);
Uint32 SDL_GetMouseState(int *x, int *y);
void SDL_StopTextInput(void);
void SDL_StartTextInput(void);
Uint32 SDL_GetTicks(void);
const Uint8 *SDL_GetKeyboardState(int *numkeys);

typedef struct { int x, y, w, h; } SDL_Rect;
typedef struct { Uint32 type; Uint8 padding[52]; } SDL_Event;
typedef struct {
  Uint32 type; Uint32 timestamp; Uint32 windowID; Uint8 event;
  Uint8 padding1; Uint8 padding2; Uint8 padding3;
  Sint32 data1; Sint32 data2;
} SDL_WindowEvent;
typedef struct {
  Uint32 type; Uint32 timestamp; Uint32 windowID; Uint32 which; Uint32 state;
  Sint32 x; Sint32 y; Sint32 xrel; Sint32 yrel;
} SDL_MouseMotionEvent;
typedef struct {
  Uint32 type; Uint32 timestamp; Uint32 windowID; Uint32 which; Uint8 button; Uint8 state;
  Uint8 clicks; Uint8 padding1; Sint32 x; Sint32 y;
} SDL_MouseButtonEvent;
typedef struct {
  Uint32 type; Uint32 timestamp; Uint32 windowID; Uint8 state; Uint8 repeat;
  Uint8 padding2; Uint8 padding3;
  Sint32 scancode; Sint32 sym; Uint16 mod; Uint32 unused;
} SDL_KeyboardEvent;
typedef struct {
  Uint32 type; Uint32 timestamp; Uint32 windowID; char text[32];
} SDL_TextInputEvent;

int IMG_Init(int flags);
SDL_Surface *IMG_Load_RW(SDL_RWops *src, int freesrc);
void IMG_Quit(void);

typedef struct Mix_Chunk Mix_Chunk;
int Mix_Init(int flags);
int Mix_OpenAudio(int frequency, Uint16 format, int channels, int chunksize);
int Mix_Volume(int channel, int volume);
Mix_Chunk *Mix_LoadWAV_RW(SDL_RWops *src, int freesrc);
int Mix_AllocateChannels(int num);
int Mix_PlayChannelTimed(int channel, Mix_Chunk *chunk, int loops, int ticks);
void Mix_FreeChunk(Mix_Chunk *chunk);
void Mix_CloseAudio(void);
void Mix_Quit(void);
]]

local home = os.getenv("HOME") or os.getenv("USERPROFILE") or ""
local isWindows = package.config:sub(1,1) == "\\"

local function loadNativeLibrary(label, environmentName, candidates)
  local tried = {}
  local override = os.getenv(environmentName)
  if override and override ~= "" then
    local ok, library = pcall(ffi.load, override)
    if ok then return library end
    tried[#tried+1] = override .. ": " .. tostring(library)
  end

  for _,candidate in ipairs(candidates) do
    local ok, library = pcall(ffi.load, candidate)
    if ok then return library end
    tried[#tried+1] = candidate .. ": " .. tostring(library)
  end

  error("Unable to load " .. label .. ". Install the SDL2 runtime DLLs/shared libraries " ..
    "or set " .. environmentName .. " to its path.\nTried: " .. table.concat(tried, "\n"), 0)
end

local SDL = loadNativeLibrary("SDL2", "LUA_SDL2_LIBRARY", isWindows and {
  "SDL2.dll", "SDL2",
} or {
  home .. "/.homebrew/lib/libSDL2.dylib", "SDL2",
})
local IMG = loadNativeLibrary("SDL2_image", "LUA_SDL2_IMAGE_LIBRARY", isWindows and {
  "SDL2_image.dll", "SDL2_image",
} or {
  home .. "/.homebrew/lib/libSDL2_image.dylib", "SDL2_image",
})
local MIX = loadNativeLibrary("SDL2_mixer", "LUA_SDL2_MIXER_LIBRARY", isWindows and {
  "SDL2_mixer.dll", "SDL2_mixer",
} or {
  home .. "/.homebrew/lib/libSDL2_mixer.dylib", "SDL2_mixer",
})

local SDL_INIT_VIDEO = 0x00000020
local SDL_INIT_AUDIO = 0x00000010
local SDL_WINDOW_SHOWN = 0x00000004
local SDL_WINDOW_RESIZABLE = 0x00000020
local SDL_RENDERER_ACCELERATED = 0x00000002
local SDL_QUIT = 0x100
local SDL_WINDOWEVENT = 0x200
local SDL_MOUSEMOTION = 0x400
local SDL_WINDOWEVENT_RESIZED = 5
local SDL_WINDOWEVENT_SIZE_CHANGED = 6
local SDL_MOUSEBUTTONDOWN = 1025
local SDL_MOUSEBUTTONUP = 1026
local SDL_LEFT_MOUSE_BUTTON = 1

if SDL.SDL_Init(SDL_INIT_VIDEO + SDL_INIT_AUDIO) ~= 0 then
  io.stderr:write("SDL_Init failed\n")
  return
end
IMG.IMG_Init(3)

local window = SDL.SDL_CreateWindow("Lua 3D Engine" ..
  (os.getenv("LUA_GAME_INSTANCE") and (" - Game " .. os.getenv("LUA_GAME_INSTANCE")) or ""),
  0x2FFF0000, 0x2FFF0000,
  1280, 720, SDL_WINDOW_SHOWN + SDL_WINDOW_RESIZABLE)
if window == nil then
  io.stderr:write("SDL_CreateWindow failed\n")
  SDL.SDL_Quit()
  return
end

if SDL.SDL_SetHint("SDL_RENDER_DRIVER", "opengl") == 0 then
  io.stderr:write("Unable to select the OpenGL renderer: ",
    ffi.string(SDL.SDL_GetError()), "\n")
  SDL.SDL_DestroyWindow(window)
  SDL.SDL_Quit()
  return
end

-- Linear (smooth) texture filtering on the GPU instead of blocky nearest-pixel.
SDL.SDL_SetHint("SDL_RENDER_SCALE_QUALITY", "1")
local renderer = SDL.SDL_CreateRenderer(window, -1, SDL_RENDERER_ACCELERATED)
if renderer == nil then
  io.stderr:write("SDL_CreateRenderer (OpenGL) failed: ",
    ffi.string(SDL.SDL_GetError()), "\n")
  SDL.SDL_DestroyWindow(window)
  SDL.SDL_Quit()
  return
end
-- Alpha blending so shadows can be see-through.
SDL.SDL_SetRenderDrawBlendMode(renderer, 1)
do
  local rendererInfo = ffi.new("SDL_RendererInfo[1]")
  if SDL.SDL_GetRendererInfo(renderer, rendererInfo) ~= 0 or
    ffi.string(rendererInfo[0].name) ~= "opengl" then
    local rendererName = rendererInfo[0].name ~= nil and
      ffi.string(rendererInfo[0].name) or "unknown"
    io.stderr:write("Expected SDL OpenGL renderer, got ", rendererName, "\n")
    SDL.SDL_DestroyRenderer(renderer)
    SDL.SDL_DestroyWindow(window)
    SDL.SDL_Quit()
    return
  end
  io.stdout:write("OpenGL renderer ready: ", ffi.string(rendererInfo[0].name), "\n")
end

MIX.Mix_Init(0)
local audioReady = false
if MIX.Mix_OpenAudio(44100,0x8010,2,1024)==0 then
  audioReady=true
  MIX.Mix_AllocateChannels(32)
  MIX.Mix_Volume(-1,128)
  io.stdout:write("Game audio ready (SDL_mixer)\n")
else
  io.stderr:write("SDL_mixer audio open failed: ",ffi.string(SDL.SDL_GetError()),"\n")
end

SDL.SDL_StopTextInput()

local width, height = 1280, 720
local fov = math.rad(70)
local camera = { x = 0, y = 1.7, z = -8, yaw = 0, pitch = 0 }

local player = {
  x = os.getenv("LUA_GAME_ROLE") == "client" and 2 or 0,
  y = 0,
  z = -8,
  networkFactory = dofile(scriptDirectory .. "weapon/multiplayer.lua"),
  network = nil,
  enemyModel = {},
  menu = {
    open=(not os.getenv("LUA_GAME_ROLE") or os.getenv("LUA_GAME_ROLE")==""),
    page="main",
    selection=1,
    mouseX=0,
    mouseY=0,
    joinAddress="",
    networkMessage="",
    multiplayerAvailable=false,
    nextNetworkCheck=0,
  },
  spawnX = os.getenv("LUA_GAME_ROLE") == "client" and 2 or 0,
  spawnY = 0,
  spawnZ = -8,
  dead = false,
  deathSoundPending = false,
  respawnTimer = 0,
  ragdoll = nil,
  footstepTimer = 0,
  nextFootstep = "footstep1",
  deathYaw = 0,
  radius = 0.35,
  height = 1.8,
  standingHeight = 1.8,
  crouchingHeight = 1.1,
  jumpVelocity = 7.8,
  -- Bonus jump: jump, then hold crouch while still going up -> the jump
  -- becomes this many times as high (no second jump press needed).
  bonusJumpMultiplier = 1.5,
  bonusJumpUsed = false,
  jumpStartY = 0,
  eyeHeight = 1.7, -- eases down/up when crouching
  crouchSpeed = 2.2, -- crouched you can't sprint
  crouching = false,
  velocityY = 0,
  grounded = true,
  wallContact = false,
}
player.network=player.networkFactory(
  os.getenv("LUA_GAME_ROLE"),os.getenv("LUA_GAME_HOST"),os.getenv("LUA_GAME_PORT")
)
-- Public server list (Supabase) + your name / server id (player_settings.txt)
player.serverList=dofile(scriptDirectory.."weapon/server_list.lua")
player.serverList.load(scriptDirectory)

local jumpPressed = false
local onePressed = false
local twoPressed = false
local threePressed = false
local freeCamera = {
  active = false,
  f1Pressed = false,
  playerYaw = 0,
}
local cubes = {
  {0, 1, 4, 2},
  {-5, 0.75, 7, 1.5},
  {6, 1.25, 10, 2.5}
}

local enemy = {
  x = 3.2,
  y = 0.9,
  z = 9,
  size = 1.8,
  health = 100,
  active = true,
  attackCooldown = 0,
  contactCooldown = 0,
  shotFlash = 0,
  flashTime = 0,
  yaw = 0,
  animationTime = 0,
  walkCycle = 0,
  moving = false,
  ragdoll = nil,
  pathTimer = 0,
  pathWaypointX = nil,
  pathWaypointZ = nil,
  pathTargetX = nil,
  pathTargetZ = nil,
  navigation = dofile(scriptDirectory .. "weapon/navigation.lua"),
  brain = dofile(scriptDirectory .. "weapon/enemy_ai.lua"),
  deathSoundPending = false,
}
function player.killEnemy()
  if not enemy.active then return end
  enemy.active=false
  enemy.health=0
  enemy.deathSoundPending=true
  enemy.pathWaypointX=nil
  enemy.pathWaypointZ=nil
  enemy.ragdoll=ragdollPhysics.create(
    enemy.x,enemy.y-enemy.size*0.5,enemy.z,enemy.yaw,player.combineRagdollLayout()
  )
end

local playerHealth = 100
player.healthStation = { active=false,x=0,y=0,z=0,yaw=0,charge=100 }

local inventory = {
  slots = { "Crowbar", "Pistol", "Crossbow", "Portal Gun" },
  selected = 1,
}

local weapon = {
  name = "Crowbar",
  mode = "crowbar",
  damageByMode = { crowbar=2,pistol=2,crossbow=34 },
  equipped = false,
  swingTime = 0,
  swinging = false,
  swingAnimation = nil,
  attackHeld = false,
  attackPressed = false,
  attackCooldown = 0,
  attackBox = nil,
  muzzleFlash = 0,
  ammo = 20,
  magazineSize = 20,
  reserveAmmo = 140,
  reserveCapacity = 140,
  reloadStage = 0,
  reloadTime = 0,
  reload1Duration = 0.82,
  reload2Duration = 1.0,
  emptyMagazineDropped = false,
  equipAnimationTime = 0,
  walkSwayX = 0,
  walkSwayY = 0,
  walkSwayZ = 0,
  walkSwayPhase = 0,
}

local function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

local function normalizeAmmoCount(value, maximum, label)
  if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
    io.stderr:write("Invalid ",label," ammo count; resetting to 0\n")
    return 0
  end
  local normalized=clamp(math.floor(value),0,maximum)
  if normalized~=value then
    io.stderr:write("Out-of-range ",label," ammo count; clamped to ",normalized,"\n")
  end
  return normalized
end

local function color(r, g, b, a)
  SDL.SDL_SetRenderDrawColor(renderer, r, g, b, a or 255)
end

do
  local maxBatchVertices = 6144
  local vertices = ffi.new("SDL_Vertex[?]", maxBatchVertices)
  local vertexCount = 0
  local batchTexture
  local batchRed, batchGreen, batchBlue, batchAlpha

  player.flushModelBatch = function()
    if vertexCount == 0 then return end
    local result = SDL.SDL_RenderGeometry(
      renderer, batchTexture, vertices, vertexCount, nil, 0
    )
    if result ~= 0 then
      io.stderr:write("Model geometry batch failed: ",
        ffi.string(SDL.SDL_GetError()), "\n")
    end
    vertexCount = 0
    batchTexture = nil
  end

  player.queueModelTriangle = function(points, triangle, texture, red, green, blue, alpha)
    if vertexCount + 3 > maxBatchVertices or
      (vertexCount > 0 and
        (texture ~= batchTexture or red ~= batchRed or green ~= batchGreen or
          blue ~= batchBlue or alpha ~= batchAlpha)) then
      player.flushModelBatch()
    end
    if vertexCount == 0 then
      batchTexture = texture
      batchRed, batchGreen, batchBlue, batchAlpha = red, green, blue, alpha
    end
    for vertexIndex = 1, 3 do
      local vertex = vertices[vertexCount]
      local uv = triangle[vertexIndex + 4]
      vertex.position.x = points[vertexIndex][1]
      vertex.position.y = points[vertexIndex][2]
      vertex.color.r, vertex.color.g = red, green
      vertex.color.b, vertex.color.a = blue, alpha
      vertex.tex_coord.x = uv and uv[1] or 0
      vertex.tex_coord.y = uv and uv[2] or 0
      vertexCount = vertexCount + 1
    end
  end
end

local function rect(x, y, w, h)
  player.flushModelBatch()
  local r = ffi.new("SDL_Rect", math.floor(x), math.floor(y), math.max(1, math.ceil(w)), math.max(1, math.ceil(h)))
  SDL.SDL_RenderFillRect(renderer, r)
end

local function line(x1, y1, x2, y2)
  player.flushModelBatch()
  SDL.SDL_RenderDrawLine(renderer, math.floor(x1), math.floor(y1), math.floor(x2), math.floor(y2))
end

local function rotatePoint(x, y, z)
  local cy, sy = math.cos(camera.yaw), math.sin(camera.yaw)
  local cp, sp = math.cos(camera.pitch), math.sin(camera.pitch)
  local rx, ry, rz = x - camera.x, y - camera.y, z - camera.z
  local xYaw = cy * rx - sy * rz
  local zYaw = sy * rx + cy * rz
  local yPitch = cp * ry - sp * zYaw
  local zPitch = sp * ry + cp * zYaw
  return xYaw, yPitch, zPitch
end

local function project(x, y, z)
  x, y, z = rotatePoint(x, y, z)
  if z <= 0.05 then return nil end
  local focal = height * 0.5 / math.tan(fov * 0.5)
  return width * 0.5 + x / z * focal,
         height * 0.5 - y / z * focal,
         z
end

local nearClipDistance = 0.05

local function projectCameraPoint(point)
  local focal = height * 0.5 / math.tan(fov * 0.5)
  return {
    width * 0.5 + point[1] / point[3] * focal,
    height * 0.5 - point[2] / point[3] * focal,
    point[3],
  }
end

local function clipWorldPolygon(points)
  if #points < 2 then return {} end
  local cameraPoints = {}
  for _,point in ipairs(points) do
    cameraPoints[#cameraPoints+1]={rotatePoint(point[1],point[2],point[3])}
  end

  local clipped = {}
  local previous = cameraPoints[#cameraPoints]
  local previousInside = previous[3] >= nearClipDistance
  for _,current in ipairs(cameraPoints) do
    local currentInside = current[3] >= nearClipDistance
    if currentInside ~= previousInside then
      local t=(nearClipDistance-previous[3])/(current[3]-previous[3])
      clipped[#clipped+1]={
        previous[1]+(current[1]-previous[1])*t,
        previous[2]+(current[2]-previous[2])*t,
        nearClipDistance,
      }
    end
    if currentInside then clipped[#clipped+1]=current end
    previous,previousInside=current,currentInside
  end

  local projected={}
  for _,point in ipairs(clipped) do
    projected[#projected+1]=projectCameraPoint(point)
  end
  return projected
end

local function line3D(a, b, r, g, b2)
  local first={rotatePoint(a[1],a[2],a[3])}
  local second={rotatePoint(b[1],b[2],b[3])}
  if first[3]<nearClipDistance and second[3]<nearClipDistance then return end
  if first[3]<nearClipDistance or second[3]<nearClipDistance then
    local t=(nearClipDistance-first[3])/(second[3]-first[3])
    local intersection={
      first[1]+(second[1]-first[1])*t,
      first[2]+(second[2]-first[2])*t,
      nearClipDistance,
    }
    if first[3]<nearClipDistance then first=intersection else second=intersection end
  end
  local projectedA,projectedB=projectCameraPoint(first),projectCameraPoint(second)
  color(r, g, b2)
  line(projectedA[1],projectedA[2],projectedB[1],projectedB[2])
end

local function fillProjectedPolygon(projected, r, g, b, a)
  if #projected < 3 then return end
  a = a or 255
  player.flushModelBatch()
  local vertexCount = #projected
  local vertices = ffi.new("SDL_Vertex[?]", vertexCount)
  for index, point in ipairs(projected) do
    local vertex = vertices[index - 1]
    vertex.position.x, vertex.position.y = point[1], point[2]
    vertex.color.r, vertex.color.g, vertex.color.b, vertex.color.a = r, g, b, a
    vertex.tex_coord.x, vertex.tex_coord.y = 0, 0
  end
  local indexCount = (vertexCount - 2) * 3
  local indices = ffi.new("int[?]", indexCount)
  local index = 0
  for triangle = 1, vertexCount - 2 do
    indices[index], indices[index + 1], indices[index + 2] =
      0, triangle, triangle + 1
    index = index + 3
  end
  if SDL.SDL_RenderGeometry(renderer, nil, vertices, vertexCount, indices, indexCount) == 0 then
    return
  end

  io.stderr:write("Polygon geometry failed; using scanline fallback: ",
    ffi.string(SDL.SDL_GetError()), "\n")
  color(r, g, b)
  local count = #projected
  local intersections = {}
  local intersectionCount = 0
  local yMin = math.floor(projected[1][2])
  local yMax = math.floor(projected[1][2])
  for _, point in ipairs(projected) do
    yMin = math.min(yMin, math.floor(point[2]))
    yMax = math.max(yMax, math.floor(point[2]))
  end

  yMin = math.max(0, yMin)
  yMax = math.min(height - 1, yMax)
  for y = yMin, yMax do
    for i = 1, intersectionCount do intersections[i] = nil end
    intersectionCount = 0
    for i = 1, count do
      local j = i % count + 1
      local ax, ay = projected[i][1], projected[i][2]
      local bx, by = projected[j][1], projected[j][2]
      if (ay <= y and by > y) or (by <= y and ay > y) then
        intersectionCount = intersectionCount + 1
        intersections[intersectionCount] = ax + (y - ay) * (bx - ax) / (by - ay)
      end
    end

    table.sort(intersections)
    for i = 1, intersectionCount - 1, 2 do
      local x1 = math.max(0, math.floor(intersections[i]))
      local x2 = math.min(width - 1, math.ceil(intersections[i + 1]))
      if x2 >= x1 then
        rect(x1, y, x2 - x1 + 1, 1)
      end
    end
  end
end

local function fillPolygon(points, r, g, b, a)
  local projected=clipWorldPolygon(points)
  fillProjectedPolygon(projected, r, g, b, a)
end

-- Direction toward the sun (normalized). Used for cube lighting and shadows.
-- (stored on player: main.lua is at the 200 top-level local limit)
player.lighting = { sun = { 0.36, 0.72, 0.6 } }
do
  local l = math.sqrt(player.lighting.sun[1]^2 + player.lighting.sun[2]^2 + player.lighting.sun[3]^2)
  player.lighting.sun[1], player.lighting.sun[2], player.lighting.sun[3] =
    player.lighting.sun[1] / l, player.lighting.sun[2] / l, player.lighting.sun[3] / l
end

-- Project a world point onto the ground along the sun direction.
function player.lighting.shadowPoint(x, y, z, groundY)
  local drop = math.max(0, y - groundY) / player.lighting.sun[2]
  return { x - player.lighting.sun[1] * drop, groundY, z - player.lighting.sun[3] * drop }
end

-- Convex hull (x/z plane) of points, returned in order. Monotone chain.
function player.lighting.groundHull(points)
  table.sort(points, function(a, b)
    if a[1] == b[1] then return a[3] < b[3] end
    return a[1] < b[1]
  end)
  local function cross(o, a, b)
    return (a[1] - o[1]) * (b[3] - o[3]) - (a[3] - o[3]) * (b[1] - o[1])
  end
  local lower, upper = {}, {}
  for _, p in ipairs(points) do
    while #lower >= 2 and cross(lower[#lower - 1], lower[#lower], p) <= 0 do
      lower[#lower] = nil
    end
    lower[#lower + 1] = p
  end
  for i = #points, 1, -1 do
    local p = points[i]
    while #upper >= 2 and cross(upper[#upper - 1], upper[#upper], p) <= 0 do
      upper[#upper] = nil
    end
    upper[#upper + 1] = p
  end
  lower[#lower] = nil
  upper[#upper] = nil
  for _, p in ipairs(upper) do lower[#lower + 1] = p end
  return lower
end

-- Real shadow of a box cast onto the ground by the sun.
function player.lighting.drawCubeShadow(cx, cy, cz, size, strength)
  local h = size * 0.5
  local corners = {}
  for _, dx in ipairs({ -h, h }) do
    for _, dy in ipairs({ -h, h }) do
      for _, dz in ipairs({ -h, h }) do
        corners[#corners + 1] = player.lighting.shadowPoint(cx + dx, cy + dy, cz + dz, 0.02)
      end
    end
  end
  local hull = player.lighting.groundHull(corners)
  if #hull >= 3 then fillPolygon(hull, 0, 10, 0, strength or 105) end
end

local function drawBackground()
  local radius = 120
  local rings, segments = 6, 24
  for ring = 0, rings - 1 do
    local lowerElevation = ring / rings * math.pi * 0.5
    local upperElevation = (ring + 1) / rings * math.pi * 0.5
    local blend = (ring + 0.5) / rings
    local red = math.floor(126 - blend * 89)
    local green = math.floor(188 - blend * 91)
    local blue = math.floor(222 - blend * 43)
    for segment = 0, segments - 1 do
      local firstAngle = segment * math.pi * 2 / segments
      local secondAngle = (segment + 1) * math.pi * 2 / segments
      local function skyPoint(angle, elevation)
        local horizontal = math.cos(elevation) * radius
        return {
          camera.x + math.cos(angle) * horizontal,
          math.sin(elevation) * radius,
          camera.z + math.sin(angle) * horizontal,
        }
      end
      fillPolygon({
        skyPoint(firstAngle, lowerElevation),
        skyPoint(secondAngle, lowerElevation),
        skyPoint(secondAngle, upperElevation),
        skyPoint(firstAngle, upperElevation),
      }, red, green, blue)
    end
  end

  local sunX = camera.x + player.lighting.sun[1] * 96
  local sunY = player.lighting.sun[2] * 96
  local sunZ = camera.z + player.lighting.sun[3] * 96
  local sunRadius = 4
  local rightX, rightZ = math.cos(camera.yaw), -math.sin(camera.yaw)
  local upX = -math.sin(camera.yaw) * math.sin(camera.pitch)
  local upY = math.cos(camera.pitch)
  local upZ = -math.cos(camera.yaw) * math.sin(camera.pitch)
  local sun = {}
  for index = 0, 31 do
    local angle = index * math.pi * 2 / 32
    local right = math.cos(angle) * sunRadius
    local up = math.sin(angle) * sunRadius
    sun[#sun + 1] = {
      sunX + rightX * right + upX * up,
      sunY + upY * up,
      sunZ + rightZ * right + upZ * up,
    }
  end
  fillPolygon(sun, 255, 224, 153)
end

local function drawGround()
  fillPolygon({{-40, 0, -40}, {40, 0, -40}, {40, 0, 40}, {-40, 0, 40}}, 55, 145, 65)

  local tileSize = 10
  local tileIndexX = 0
  for x = -40, 40 - tileSize, tileSize do
    local tileIndexZ = 0
    for z = -40, 40 - tileSize, tileSize do
      local alternate = (tileIndexX + tileIndexZ) % 2 == 0
      local red = alternate and 62 or 48
      local green = alternate and 150 or 137
      local blue = alternate and 68 or 58
      fillPolygon({
        {x, 0.01, z},
        {x + tileSize, 0.01, z},
        {x + tileSize, 0.01, z + tileSize},
        {x, 0.01, z + tileSize}
      }, red, green, blue)
      tileIndexZ = tileIndexZ + 1
    end

    tileIndexX = tileIndexX + 1
  end
end

player.drawGroundShadow = function(x, z, size)
  -- Soft edge: three see-through layers, the centre ends up darkest.
  local offsetX = -player.lighting.sun[1] / player.lighting.sun[2] * size * 0.25
  local offsetZ = -player.lighting.sun[3] / player.lighting.sun[2] * size * 0.25
  for layer = 1, 3 do
    local scale = 1.35 - (layer - 1) * 0.25
    local points = {}
    for index = 0, 19 do
      local angle = index * math.pi * 2 / 20
      points[#points + 1] = {
        x + offsetX + math.cos(angle) * size * 0.38 * scale,
        0.018 + layer * 0.001,
        z + offsetZ + math.sin(angle) * size * 0.52 * scale,
      }
    end
    fillPolygon(points, 0, 10, 0, 45)
  end
end

local function faceVisible(a, b, c, cubeCenter)
  local abx, aby, abz = b[1]-a[1], b[2]-a[2], b[3]-a[3]
  local acx, acy, acz = c[1]-a[1], c[2]-a[2], c[3]-a[3]
  local nx = aby*acz - abz*acy
  local ny = abz*acx - abx*acz
  local nz = abx*acy - aby*acx

  local fx = (a[1]+b[1]+c[1])/3
  local fy = (a[2]+b[2]+c[2])/3
  local fz = (a[3]+b[3]+c[3])/3

  local outwardX = fx-cubeCenter[1]
  local outwardY = fy-cubeCenter[2]
  local outwardZ = fz-cubeCenter[3]
  if nx*outwardX + ny*outwardY + nz*outwardZ < 0 then
    nx, ny, nz = -nx, -ny, -nz
  end

  local viewX = camera.x-fx
  local viewY = camera.y-fy
  local viewZ = camera.z-fz
  return nx*viewX + ny*viewY + nz*viewZ > 0
end

local function drawCube(cx, cy, cz, size, palette)
  local h = size * 0.5
  local p = {
    {cx-h, cy-h, cz-h}, {cx+h, cy-h, cz-h},
    {cx+h, cy+h, cz-h}, {cx-h, cy+h, cz-h},
    {cx-h, cy-h, cz+h}, {cx+h, cy-h, cz+h},
    {cx+h, cy+h, cz+h}, {cx-h, cy+h, cz+h}
  }
  local faceCorners={{1,2,3,4},{5,8,7,6},{1,5,6,2},{4,3,7,8},{1,4,8,5},{2,6,7,3}}
  -- Face normals in faceCorners order: -z, +z, -y, +y, -x, +x.
  local normals={{0,0,-1},{0,0,1},{0,-1,0},{0,1,0},{-1,0,0},{1,0,0}}
  local shades={}
  for index,n in ipairs(normals) do
    local lit=n[1]*player.lighting.sun[1]+n[2]*player.lighting.sun[2]+n[3]*player.lighting.sun[3]
    shades[index]=0.5+0.62*math.max(0,lit)
  end
  local base=palette or {235,180,70}
  local faces={}
  for index,corners in ipairs(faceCorners) do
    local shade=shades[index]
    faces[index]={corners,{
      math.min(255,math.floor(base[1]*shade)),
      math.min(255,math.floor(base[2]*shade)),
      math.min(255,math.floor(base[3]*shade)),
    }}
  end

  local visibleFaces = {}
  for _, face in ipairs(faces) do
    local i1, i2, i3 = face[1][1], face[1][2], face[1][3]
    if faceVisible(p[i1], p[i2], p[i3], {cx, cy, cz}) then
      visibleFaces[#visibleFaces + 1] = face
    end
  end

  table.sort(visibleFaces, function(a, b)
    local az, bz = 0, 0
    for _, index in ipairs(a[1]) do
      local _, _, z = rotatePoint(p[index][1], p[index][2], p[index][3])
      az = az + z
    end
    for _, index in ipairs(b[1]) do
      local _, _, z = rotatePoint(p[index][1], p[index][2], p[index][3])
      bz = bz + z
    end
    return az / 4 > bz / 4
  end)

  local drawnEdges = {}
  for _, face in ipairs(visibleFaces) do
    local vertices = {}
    for _, index in ipairs(face[1]) do vertices[#vertices + 1] = p[index] end
    fillPolygon(vertices, face[2][1], face[2][2], face[2][3])

    for edgeIndex = 1, #face[1] do
      local i1 = face[1][edgeIndex]
      local i2 = face[1][edgeIndex % #face[1] + 1]
      local key = i1 < i2 and (i1 .. ":" .. i2) or (i2 .. ":" .. i1)
      if not drawnEdges[key] then
        drawnEdges[key] = true
        line3D(p[i1], p[i2], math.floor(base[1]*0.42), math.floor(base[2]*0.42), math.floor(base[3]*0.42))
      end
    end
  end
end

local function drawEnemy()
  if not enemy.active then return end
  if player.enemyModel.mesh and player.drawCombineEnemy then
    player.drawCombineEnemy()
  else
    local palette=enemy.flashTime>0 and {255,220,210} or {205,48,42}
    drawCube(enemy.x,enemy.y,enemy.z,enemy.size,palette)
    drawCube(enemy.x+enemy.size*0.48,enemy.y+0.12,enemy.z-enemy.size*0.18,0.34,{48,53,58})
    drawCube(enemy.x+enemy.size*0.48,enemy.y+0.23,enemy.z-enemy.size*0.43,0.22,{70,76,80})
  end
  if enemy.shotFlash>0 then
    drawCube(enemy.x,enemy.y+1.1,enemy.z+enemy.size*0.5,0.12,{255,210,65})
  end

  local sx,sy,depth=project(enemy.x,enemy.y+enemy.size*0.78,enemy.z)
  if sx and depth>0 then
    local barWidth=math.max(12,math.min(70,120/depth))
    local barHeight=math.max(3,math.min(8,14/depth))
    local x=sx-barWidth*0.5
    local y=sy-barHeight-5
    color(24,22,22)
    rect(x-1,y-1,barWidth+2,barHeight+2)
    color(195,52,45)
    rect(x,y,barWidth*clamp(enemy.health,0,100)/100,barHeight)
  end
end

function player.healthStationSpawn()
  local station=player.healthStation
  station.yaw=camera.yaw
  local forwardX,forwardZ=math.sin(station.yaw),math.cos(station.yaw)
  station.x=player.x+forwardX*3
  station.y=0.65
  station.z=player.z+forwardZ*3
  station.charge=100
  station.active=true
end

function player.updateHealthStation(dt)
  local station=player.healthStation
  if not station.active or player.dead or playerHealth>=100 then return end
  local dx,dz=player.x-station.x,player.z-station.z
  if dx*dx+dz*dz>1.8*1.8 then return end

  local restored=math.min(100-playerHealth,station.charge,30*dt)
  playerHealth=playerHealth+restored
  station.charge=station.charge-restored
  if station.charge<=0.001 then
    station.charge=0
    station.active=false
  end
end

function player.drawCrushButton()
  local button=player.crushButton
  drawCube(button.x,0.25,button.z,0.5,{70,74,80})
  drawCube(button.x,0.7,button.z,0.4,{88,92,98})
  local press=button.pressedTime>0 and 0.08 or 0
  drawCube(button.x,0.97-press,button.z,0.22,{215,40,35})
end

-- Blood: droplets fly with gravity and leave splats where they land; pools
-- spread on the ground under bodies.
player.blood={particles={},pools={}}

-- count droplets from (x,y,z); speed in m/s; dirX/dirZ (optional) bias the spray.
function player.spawnBlood(x,y,z,count,speed,dirX,dirZ,upward)
  local particles=player.blood.particles
  for _=1,count do
    if #particles>=700 then table.remove(particles,1) end
    local angle=math.random()*math.pi*2
    local spread=speed*(0.35+math.random()*0.65)
    local vx,vz=math.cos(angle)*spread,math.sin(angle)*spread
    if dirX then vx,vz=vx*0.45+dirX*speed,vz*0.45+dirZ*speed end
    particles[#particles+1]={
      x=x,y=y,z=z,vx=vx,vz=vz,
      vy=(upward or 1.5)+math.random()*speed*0.6,
      size=0.025+math.random()*0.03,
    }
  end
end

-- A pool that grows from 0 to radius over growTime seconds.
function player.addBloodPool(x,y,z,radius,growTime)
  local pools=player.blood.pools
  if #pools>=260 then
    -- drop the oldest small splat first so big body pools stay
    local removed=false
    for index,pool in ipairs(pools) do
      if pool.radius<0.3 and not pool.keep then table.remove(pools,index) removed=true break end
    end
    if not removed then table.remove(pools,1) end
  end
  local shape={}
  for index=1,12 do shape[index]=0.75+math.random()*0.4 end
  local pool={x=x,y=y,z=z,radius=radius,growTime=growTime or 0,age=0,shape=shape,
    angle=math.random()*math.pi*2}
  pools[#pools+1]=pool
  return pool
end

-- A dead body bleeds from its chest and hips onto whatever is under it:
-- a trail while the ragdoll slides, a spreading pool once it lies still,
-- until its blood runs out.
function player.updateBleeding(body,dt)
  if not body then return end
  if body.bloodLeft==nil then body.bloodLeft=1 end
  if body.bloodLeft<=0 then return end
  local drainTime=body.crushed and 6 or 10
  body.bloodLeft=math.max(0,body.bloodLeft-dt/drainTime)
  local chest=body.nodes[body.indices.chest]
  local pelvis=body.nodes[body.indices.pelvis]
  local x,z=(chest.x+pelvis.x)*0.5,(chest.z+pelvis.z)*0.5
  local bodyY=math.min(chest.y,pelvis.y)
  -- surface under the body: the ground, or the top of a cube it lies on
  local groundY=0
  for _,cube in ipairs(cubes) do
    local h=cube[4]*0.5
    local top=cube[2]+h
    if math.abs(x-cube[1])<h and math.abs(z-cube[3])<h and bodyY>=top-0.15 then
      groundY=math.max(groundY,top)
    end
  end
  local pool=body.bleedPool
  local maxRadius=body.crushed and 0.9 or 1.15
  if pool and pool.y==groundY then
    local dx,dz=x-pool.x,z-pool.z
    if dx*dx+dz*dz>(pool.radius*0.55)^2+0.01 then pool=nil end
  else
    pool=nil
  end
  if not pool then
    -- body moved away from its pool: start a new one here (this makes the trail)
    pool=player.addBloodPool(x,groundY,z,0.1,0)
    pool.keep=true
    body.bleedPool=pool
  end
  -- spreads fast at first, slower as the blood runs out
  pool.radius=math.min(maxRadius,pool.radius+dt*0.32*body.bloodLeft)
  -- occasional drips from the wound
  body.dripTimer=(body.dripTimer or 0)-dt
  if body.dripTimer<=0 and body.bloodLeft>0.25 then
    body.dripTimer=0.2+math.random()*0.3
    player.spawnBlood(x,bodyY+0.1,z,2,0.6,nil,nil,0.3)
  end
end

function player.updateBlood(dt)
  local particles=player.blood.particles
  for index=#particles,1,-1 do
    local p=particles[index]
    local oldY=p.y
    p.vy=p.vy-18*dt
    p.x,p.y,p.z=p.x+p.vx*dt,p.y+p.vy*dt,p.z+p.vz*dt
    local landedY
    if p.y<=0.02 then landedY=0 end
    for _,cube in ipairs(cubes) do
      local h=cube[4]*0.5
      if math.abs(p.x-cube[1])<h and math.abs(p.z-cube[3])<h and
        p.y<cube[2]+h and p.y>cube[2]-h then
        landedY=(oldY>=cube[2]+h-0.05) and cube[2]+h or -1
        break
      end
    end
    if landedY then
      if landedY>=0 then
        player.addBloodPool(p.x,landedY,p.z,0.05+math.random()*0.1,0)
      end
      table.remove(particles,index)
    end
  end
  for _,pool in ipairs(player.blood.pools) do pool.age=pool.age+dt end
  player.updateBleeding(enemy.ragdoll,dt)
  player.updateBleeding(player.ragdoll,dt)
end

function player.drawBloodPools()
  for _,pool in ipairs(player.blood.pools) do
    local grow=pool.growTime>0 and math.min(1,pool.age/pool.growTime) or 1
    grow=1-(1-grow)*(1-grow)
    local radius=pool.radius*grow
    if radius>0.01 then
      local points={}
      for index=1,12 do
        local angle=pool.angle+index/12*math.pi*2
        local r=radius*pool.shape[index]
        points[index]={pool.x+math.cos(angle)*r,pool.y+0.018,pool.z+math.sin(angle)*r}
      end
      fillPolygon(points,95,6,8,225)
    end
  end
end

function player.drawBloodParticles()
  local focal=height*0.5/math.tan(fov*0.5)
  color(150,10,14)
  for _,p in ipairs(player.blood.particles) do
    local sx,sy,depth=project(p.x,p.y,p.z)
    if sx then
      local size=clamp(p.size*focal/depth,1.5,9)
      rect(sx-size*0.5,sy-size*0.5,size,size)
    end
  end
end

-- Yellow/black square on the ground where the crush cube lands.
function player.drawDropZone()
  local zone=player.dropZone
  local half=zone.size*0.5
  local y=0.016
  fillPolygon({{zone.x-half,y,zone.z-half},{zone.x+half,y,zone.z-half},
    {zone.x+half,y,zone.z+half},{zone.x-half,y,zone.z+half}},60,58,40)
  local stripes=6
  for index=0,stripes-1 do
    local t0,t1=index/stripes,(index+0.5)/stripes
    for _,side in ipairs({
      {-1,-1,1,-1},{1,-1,1,1},{1,1,-1,1},{-1,1,-1,-1},
    }) do
      local ax,az=zone.x+side[1]*half,zone.z+side[2]*half
      local bx,bz=zone.x+side[3]*half,zone.z+side[4]*half
      local inX,inZ=(zone.x-ax)*0.12,(zone.z-az)*0.12
      local inBX,inBZ=(zone.x-bx)*0.12,(zone.z-bz)*0.12
      local p0x,p0z=ax+(bx-ax)*t0,az+(bz-az)*t0
      local p1x,p1z=ax+(bx-ax)*t1,az+(bz-az)*t1
      fillPolygon({{p0x,y+0.001,p0z},{p1x,y+0.001,p1z},
        {p1x+inX+(inBX-inX)*t1,y+0.001,p1z+inZ+(inBZ-inZ)*t1},
        {p0x+inX+(inBX-inX)*t0,y+0.001,p0z+inZ+(inBZ-inZ)*t0}},235,195,40)
    end
  end
end

function player.drawHealthStation()
  local station=player.healthStation
  drawCube(station.x,0.7,station.z,1.1,{44,145,102})
  local forwardX,forwardZ=math.sin(station.yaw),math.cos(station.yaw)
  local rightX,rightZ=math.cos(station.yaw),-math.sin(station.yaw)
  local faceX=station.x-forwardX*0.57
  local faceZ=station.z-forwardZ*0.57
  line3D(
    {faceX,0.43,faceZ},
    {faceX,0.97,faceZ},225,245,230
  )
  line3D(
    {faceX-rightX*0.27,0.7,faceZ-rightZ*0.27},
    {faceX+rightX*0.27,0.7,faceZ+rightZ*0.27},225,245,230
  )
end

local drawModelTriangle
local pistolMesh,pistolBounds,pistolTextures
local magazineMesh,magazineBounds,magazineTextures

local ammoBlock
do
  local ok, AmmoBlock = pcall(dofile, scriptDirectory .. "weapon/ammo_block.lua")
  if ok and type(AmmoBlock) == "table" then
    ammoBlock = AmmoBlock.new({
      camera = camera,
      cubes = cubes,
      project = project,
      fill = fillProjectedPolygon,
    })
    print("ammo block loaded")
  else
    print("AMMO BLOCK FAILED: " .. tostring(AmmoBlock))
    ammoBlock = {
      dropped = {},
      spawn = function() end,
      update = function() end,
      drawDropped = function() end,
      drawOnGun = function() end,
      setModel = function() return false end,
    }
  end
end

local function drawPistol(swing, animation)
  local cfg = weaponAnimation.pistol
  animation = animation or cfg.recoil
  local function samplePistolStages(sequence, elapsed, startRotation)
    local stage1, wait, stage2 = sequence.stage1, sequence.wait, sequence.stage2
    local function interpolate(from, to, amount)
      return {
        x = from.x + (to.x - from.x) * amount,
        y = from.y + (to.y - from.y) * amount,
        z = from.z + (to.z - from.z) * amount,
      }
    end
    local startPosition = { x = 0, y = 0, z = 0 }
    startRotation = startRotation or { x = 0, y = 0, z = 0 }
    local stage1Position = stage1.position or startPosition
    local stage1Rotation = stage1.rotation or startRotation
    local stage2Position = stage2.position or stage1Position
    local stage2Rotation = stage2.rotation or stage1Rotation
    local stage1Duration = math.max(stage1.duration or 0, 0)
    local waitDuration = math.max(wait.duration or 0, 0)
    local stage2Duration = math.max(stage2.duration or 0, 0)
    local move, rotation
    if elapsed < stage1Duration and stage1Duration > 0 then
      local amount = elapsed / stage1Duration
      move = interpolate(startPosition, stage1Position, amount)
      rotation = interpolate(startRotation, stage1Rotation, amount)
    elseif elapsed < stage1Duration + waitDuration then
      move, rotation = stage1Position, stage1Rotation
    elseif stage2Duration > 0 then
      local amount = clamp(
        (elapsed - stage1Duration - waitDuration) / stage2Duration, 0, 1
      )
      move = interpolate(stage1Position, stage2Position, amount)
      rotation = interpolate(stage1Rotation, stage2Rotation, amount)
    else
      move, rotation = stage2Position, stage2Rotation
    end
    return { move = move, rotation = rotation }
  end

  if weapon.reloadStage > 0 then
    local reloadElapsed = weapon.reloadStage == 1 and weapon.reloadTime or
      weapon.reload1Duration + weapon.reloadTime
    animation = samplePistolStages(cfg.reloadAnimation,reloadElapsed)
    swing = 1
  elseif animation.stage1 and animation.wait and animation.stage2 and weapon.swinging then
    animation = samplePistolStages(animation,weapon.swingTime,{x=0,y=0,z=0})
    swing = 1
  elseif animation.stage1 and animation.wait and animation.stage2 then
    animation = {
      move = { x = 0, y = 0, z = 0 },
      rotation = { x = 0, y = 0, z = 0 },
    }
  end
  swing = weapon.reloadStage > 0 and 1 or swing
  local debugMuzzle = false  -- true = flash stays on + magenta tip marker
  do
    local f5 = SDL.SDL_GetKeyboardState(nil)[62] ~= 0
    if f5 and not cfg._f5Held then
      local ok, fresh = pcall(dofile, scriptDirectory .. "weapon/animation.lua")
      if ok and fresh.pistol then
        weaponAnimation.pistol = fresh.pistol
        cfg = weaponAnimation.pistol
        cfg._f5Held = true
        print("pistol animation reloaded")
      else
        print("reload failed: " .. tostring(fresh))
      end
    end
    cfg._f5Held = f5
  end
  local x = width*cfg.anchor.x + cfg.position.x + animation.move.x*swing
  local y = height*cfg.anchor.y + cfg.position.y + animation.move.y*swing
  local walkDepth=math.max(0.5,1.8+cfg.position.z)
  local focal=height*0.5/math.tan(fov*0.5)
  x=x+weapon.walkSwayX*focal/walkDepth
  y=y-weapon.walkSwayY*focal/walkDepth
  local depthOffset = cfg.position.z + animation.move.z*swing+weapon.walkSwayZ

  if pistolMesh and pistolBounds then
    local b = pistolBounds
    local cx,cy,cz = (b.minX+b.maxX)*0.5,(b.minY+b.maxY)*0.5,(b.minZ+b.maxZ)*0.5
    local unit = height*cfg.scale
    local scale = unit/math.max(b.maxX-b.minX,b.maxY-b.minY,b.maxZ-b.minZ)
    local rad = math.pi/180
    local ax = (cfg.rotation.x + animation.rotation.x*swing)*rad
    local ay = (cfg.rotation.y + animation.rotation.y*swing)*rad
    local az = (cfg.rotation.z + animation.rotation.z*swing)*rad
    local cosX,sinX = math.cos(ax),math.sin(ax)
    local cosY,sinY = math.cos(ay),math.sin(ay)
    local cosZ,sinZ = math.cos(az),math.sin(az)
    local focal = height*0.5/math.tan(fov*0.5)

    local function xf(vx,vy,vz)
      local ry1 = vy*cosX - vz*sinX
      local rz1 = vy*sinX + vz*cosX
      local rx2 = vx*cosY + rz1*sinY
      local rz2 = -vx*sinY + rz1*cosY
      local rx3 = rx2*cosZ - ry1*sinZ
      local ry3 = rx2*sinZ + ry1*cosZ
      local d = rz2 + depthOffset
      local persp = focal/math.max(1, focal-d)
      return x + rx3*persp, y - ry3*persp, d
    end

    if magazineMesh and magazineBounds and weapon.reloadStage>0 then
      local mb = magazineBounds
      local mcx,mcy,mcz=(mb.minX+mb.maxX)*0.5,(mb.minY+mb.maxY)*0.5,(mb.minZ+mb.maxZ)*0.5
      local mr={mb.maxX-mb.minX,mb.maxY-mb.minY,mb.maxZ-mb.minZ}
      local mg=cfg.magazine or {}
      local magScale=(height*cfg.scale*(mg.height or 0.16)*(mg.scale or 1))/math.max(mr[1],mr[2],mr[3])
      local magTriangles={}
      for _,triangle in ipairs(magazineMesh) do
        local points,depth={},0
        for i=1,3 do
          local v=triangle[i]
          local sx,sy,d=xf(
            (v[1]-mcx)*magScale-(mg.side or 0)*unit,
            (v[2]-mcy)*magScale-(mg.down or 0.02)*unit,
            (v[3]-mcz)*magScale+(mg.back or 0.12)*unit
          )
          points[i]={sx,sy}
          depth=depth+d
        end
        local area=(points[2][1]-points[1][1])*(points[3][2]-points[1][2])-
          (points[2][2]-points[1][2])*(points[3][1]-points[1][1])
        if math.abs(area)>0.15 then
          magTriangles[#magTriangles+1]={points=points,depth=depth/3,source=triangle}
        end
      end
      table.sort(magTriangles,function(a,b) return a.depth>b.depth end)
      for _,mt in ipairs(magTriangles) do
        drawModelTriangle(mt.points,mt.source,magazineTextures)
      end
    end


    local triangles = {}
    for _,triangle in ipairs(pistolMesh) do
      local points, depth = {}, 0
      for i=1,3 do
        local v = triangle[i]
        local sx,sy,d = xf((v[1]-cx)*scale,(v[2]-cy)*scale,(v[3]-cz)*scale)
        points[i] = { sx, sy }
        depth = depth + d
      end
      triangles[#triangles+1] = { points=points, depth=depth/3, source=triangle }
    end
    table.sort(triangles, function(a,b) return a.depth<b.depth end)
    for _,t in ipairs(triangles) do
      drawModelTriangle(t.points, t.source, pistolTextures)
    end

    if weapon.muzzleFlash>0 or debugMuzzle then
      local m = cfg.muzzle or {}
      local sign = m.sign or 1
      local off  = m.offset or { x = 0, y = 0.5, z = -1.5 }
      local bend = m.bend   or { x = 0, y = 1, z = -5 }
      local length, width2 = m.length or 0.3, m.width or 0.08

      local ranges = {b.maxX-b.minX, b.maxY-b.minY, b.maxZ-b.minZ}
      local ai = ({x=1,y=2,z=3})[m.axis or ""]
      if not ai then
        ai = 1
        if ranges[2] > ranges[ai] then ai = 2 end
        if ranges[3] > ranges[ai] then ai = 3 end
      end

      local key = ai..":"..sign
      if cfg._tipKey ~= key then
        local best = -math.huge
        for _,t in ipairs(pistolMesh) do
          for i=1,3 do
            local v = t[i][ai]*sign
            if v > best then best = v end
          end
        end
        local sum, n = {0,0,0}, 0
        for _,t in ipairs(pistolMesh) do
          for i=1,3 do
            local v = t[i]
            if v[ai]*sign >= best - 0.04*ranges[ai] then
              sum[1], sum[2], sum[3] = sum[1]+v[1], sum[2]+v[2], sum[3]+v[3]
              n = n + 1
            end
          end
        end
        cfg._tip = { sum[1]/n, sum[2]/n, sum[3]/n }
        cfg._tipKey = key
      end

      local tip = cfg._tip
      local tx = (tip[1]-cx)*scale + off.x*unit
      local ty = (tip[2]-cy)*scale + off.y*unit
      local tz = (tip[3]-cz)*scale + off.z*unit

      local fade = debugMuzzle and 1 or math.min(1, weapon.muzzleFlash/0.07)
      local size = (0.3 + 0.7*fade) * (weapon.flashSize or 1)

      local sides = {}
      for i=1,3 do if i~=ai then sides[#sides+1]=i end end

      local function point(along, sideIndex, sideAmount)
        local p = {
          tx + along*bend.x*unit,
          ty + along*bend.y*unit,
          tz + along*bend.z*unit,
        }
        p[ai] = p[ai] + along*sign*unit
        if sideIndex then p[sideIndex] = p[sideIndex] + sideAmount*unit end
        return p
      end

      local function diamond(k, r,g,bl)
        for _,s in ipairs(sides) do
          local L,W = length*k, width2*k
          local pts = { point(0), point(L*0.5,s,W), point(L), point(L*0.5,s,-W) }
          local screen = {}
          for i,p in ipairs(pts) do
            local sx,sy = xf(p[1],p[2],p[3])
            screen[i] = { sx, sy }
          end
          fillProjectedPolygon(screen, r,g,bl)
        end
      end
      diamond(size, 255,208,74)
      diamond(0.55*size, 255,245,177)

      if debugMuzzle then
        local mx,my = xf(tx,ty,tz)
        color(255,0,255)
        rect(mx-6,my-6,12,12)
      end
    end
  end

end
local function drawPlayerHealth()
  color(18,25,29)
  rect(12,height-30,164,18)
  color(57,184,105)
  rect(16,height-26,math.max(0,156*playerHealth/100),10)
end

local event = ffi.new("SDL_Event")
local keyCount = ffi.new("int[1]")
local menuMouseX = ffi.new("int[1]")
local menuMouseY = ffi.new("int[1]")
SDL.SDL_SetRelativeMouseMode(player.menu.open and 0 or 1)
SDL.SDL_ShowCursor(player.menu.open and 1 or 0)
if player.menu.open then SDL.SDL_GetMouseState(menuMouseX,menuMouseY) end

local last = SDL.SDL_GetTicks()
local running = true

local function playerTouchesCube(x, feetY, z)
  for _, cube in ipairs(cubes) do
    if player.inPortalHole and player.inPortalHole(cube,x,feetY,z) then goto nextCube end
    local cx, cy, cz, size = cube[1], cube[2], cube[3], cube[4]
    local h = size * 0.5

    local overlapsX = x + player.radius > cx-h and x - player.radius < cx+h
    local overlapsZ = z + player.radius > cz-h and z - player.radius < cz+h
    local overlapsY = feetY + player.height > cy-h and feetY < cy+h

    if overlapsX and overlapsZ and overlapsY then
      return true
    end
    ::nextCube::
  end
  return false
end

local function headRoomFits(feetY)
  for _, cube in ipairs(cubes) do
    local cx, cy, cz, size = cube[1], cube[2], cube[3], cube[4]
    local h = size * 0.5
    local inX = player.x + player.radius > cx-h and player.x - player.radius < cx+h
    local inZ = player.z + player.radius > cz-h and player.z - player.radius < cz+h
    local top = cy+h
    if inX and inZ and top > feetY and top < feetY + player.standingHeight then
      return false
    end
  end
  return true
end

local function supportHeight(x, z)
  -- standing over a floor portal opening: there is no ground there
  local highest = (player.overGroundPortal and player.overGroundPortal(x,z)) and -100 or 0
  for _, cube in ipairs(cubes) do
    local cx, cy, cz, size = cube[1], cube[2], cube[3], cube[4]
    local h = size * 0.5
    local insideX = x + player.radius > cx-h and x - player.radius < cx+h
    local insideZ = z + player.radius > cz-h and z - player.radius < cz+h
    if insideX and insideZ and
      not (player.inPortalHole and player.inPortalHole(cube,x,player.y,z)) then
      highest = math.max(highest, cy+h)
    end
  end
  return highest
end

local function ceilingHeight(x, z)
  local lowest = math.huge
  for _, cube in ipairs(cubes) do
    local cx, cy, cz, size = cube[1], cube[2], cube[3], cube[4]
    local h = size * 0.5
    local bottom = cy-h
    local insideX = x + player.radius > cx-h and x - player.radius < cx+h
    local insideZ = z + player.radius > cz-h and z - player.radius < cz+h
    if insideX and insideZ and bottom > player.y then
      lowest = math.min(lowest, bottom)
    end
  end
  if lowest == math.huge then return nil end
  return lowest
end

local function updatePlayerVertical(dt)
  if not player.grounded then
    player.velocityY = player.velocityY - 18 * dt
  end

  local previousFeet = player.y
  local playerHeight = player.crouching and player.crouchingHeight or player.standingHeight
  local previousHead = previousFeet + playerHeight

  player.y = player.y + player.velocityY * dt
  local nextHead = player.y + playerHeight

  local floor = supportHeight(player.x, player.z)
  if player.velocityY <= 0 and previousFeet >= floor and player.y <= floor then
    player.y = floor
    player.velocityY = 0
    player.grounded = true
  end

  local ceiling = ceilingHeight(player.x, player.z)
  if ceiling ~= nil and player.velocityY > 0 and previousHead <= ceiling and nextHead >= ceiling then
    player.y = ceiling - playerHeight
    player.velocityY = 0
  end

  if player.y < 0 and not player.overGroundPortal(player.x,player.z) then
    player.y = 0
    player.velocityY = 0
    player.grounded = true
  end
end

local function parseJson(text)
  local index = 1
  local function skip()
    while index <= #text do
      local c = text:sub(index, index)
      if c == " " or c == "\n" or c == "\r" or c == "\t" then index = index + 1 else break end
    end
  end
  local function parseString()
    index = index + 1
    local result = {}
    while index <= #text do
      local c = text:sub(index, index)
      if c == '"' then index = index + 1 return table.concat(result) end
      if c == "\\" then
        index = index + 1
        local escaped = text:sub(index, index)
        if escaped == "n" then result[#result+1] = "\n"
        elseif escaped == "r" then result[#result+1] = "\r"
        elseif escaped == "t" then result[#result+1] = "\t"
        elseif escaped == "b" then result[#result+1] = "\b"
        elseif escaped == "f" then result[#result+1] = "\f"
        elseif escaped == '"' or escaped == "\\" or escaped == "/" then result[#result+1] = escaped
        elseif escaped == "u" then
          index = index + 4
        end
      else
        result[#result+1] = c
      end
      index = index + 1
    end
  end
  local function parseNumber()
    local start = index
    while index <= #text do
      local c = text:sub(index, index)
      if c:match("[0-9%.eE%+%-]") then index = index + 1 else break end
    end
    local number = tonumber(text:sub(start, index-1))
    return number
  end
  local parseValue
  local function parseArray()
    local result = {}
    index = index + 1
    skip()
    if text:sub(index,index) == "]" then index=index+1 return result end
    while true do
      result[#result+1] = parseValue()
      skip()
      if text:sub(index,index) == "," then index=index+1 skip()
      elseif text:sub(index,index) == "]" then index=index+1 return result end
    end
  end
  local function parseObject()
    local result = {}
    index=index+1
    skip()
    if text:sub(index,index)=="}" then index=index+1 return result end
    while true do
      skip()
      local key=parseString()
      skip(); index=index+1
      skip()
      result[key]=parseValue()
      skip()
      if text:sub(index,index)=="," then index=index+1
      elseif text:sub(index,index)=="}" then index=index+1 return result end
    end
  end
  parseValue=function()
    skip()
    local c=text:sub(index,index)
    if c=='"' then return parseString()
    elseif c=='{' then return parseObject()
    elseif c=='[' then return parseArray()
    elseif text:sub(index,index+3)=="true" then index=index+4 return true
    elseif text:sub(index,index+4)=="false" then index=index+5 return false
    elseif text:sub(index,index+3)=="null" then index=index+4 return nil
    else return parseNumber() end
  end
  skip()
  return parseValue()
end

local crowbarMesh = nil
local crowbarBounds = nil
local crowbarTextures = nil
local crossbowMesh = nil
local crossbowBounds = nil
local crossbowTextures = nil
local bowMesh = nil
local bowBounds = nil
local bowTextures = nil
local crossbowBow = { state="attached", reloadTime=0, projectile=nil }
local characterMesh,characterBounds,characterTextures,characterRig
local characterAnimationClock=0
local characterMovement=0

local function loadGLBModel(path,label,applyNodeTransforms,includeSkinning)
  local file=io.open(path,"rb")
  if not file then return nil end
  local glb=file:read("*a"); file:close()

  local function readU32(offset)
    local b1,b2,b3,b4=glb:byte(offset,offset+3)
    if not b1 then return nil end
    return b1+(b2*256)+(b3*65536)+(b4*16777216)
  end

  local magic=readU32(1)
  local totalLength=readU32(9)
  local jsonLength=readU32(13)
  local jsonStart=21
  local jsonText=glb:sub(jsonStart,jsonStart+jsonLength-1):gsub("%z"," ")
  local document=parseJson(jsonText)
  if type(document) ~= "table" then
    io.stderr:write("Invalid GLB JSON: ", path, "\n")
    return nil
  end

  local identityMatrix={1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1}
  local function multiplyMatrices(a,b)
    local result={}
    for column=0,3 do
      for row=0,3 do
        local value=0
        for index=0,3 do
          value=value+a[index*4+row+1]*b[column*4+index+1]
        end
        result[column*4+row+1]=value
      end
    end
    return result
  end

  local meshTransforms={}
  if applyNodeTransforms then
    local function nodeTransform(node)
      if node.matrix then return node.matrix end
      local translation=node.translation or {0,0,0}
      local rotation=node.rotation or {0,0,0,1}
      local scale=node.scale or {1,1,1}
      local x,y,z,w=rotation[1],rotation[2],rotation[3],rotation[4]
      local xx,yy,zz=x*x,y*y,z*z
      local xy,xz,yz=x*y,x*z,y*z
      local wx,wy,wz=w*x,w*y,w*z
      return {
        (1-2*(yy+zz))*scale[1], 2*(xy+wz)*scale[1], 2*(xz-wy)*scale[1], 0,
        2*(xy-wz)*scale[2], (1-2*(xx+zz))*scale[2], 2*(yz+wx)*scale[2], 0,
        2*(xz+wy)*scale[3], 2*(yz-wx)*scale[3], (1-2*(xx+yy))*scale[3], 0,
        translation[1],translation[2],translation[3],1,
      }
    end
    local function visitNode(nodeIndex,parentMatrix)
      local node=document.nodes[nodeIndex+1]
      if not node then return end
      local localMatrix=nodeTransform(node)
      local worldMatrix=multiplyMatrices(parentMatrix,localMatrix)
      if node.mesh~=nil then
        meshTransforms[node.mesh]=meshTransforms[node.mesh] or {}
        meshTransforms[node.mesh][#meshTransforms[node.mesh]+1]=worldMatrix
      end
      for _,childIndex in ipairs(node.children or {}) do
        visitNode(childIndex,worldMatrix)
      end
    end

    local scene=document.scenes and document.scenes[(document.scene or 0)+1]
    for _,rootIndex in ipairs((scene and scene.nodes) or {}) do
      visitNode(rootIndex,identityMatrix)
    end
  end

  local binHeader=20+jsonLength
  while binHeader+8 <= #glb do
    local chunkLength=readU32(binHeader+1)
    local chunkType=readU32(binHeader+5)
    if chunkType==0x004E4942 then
      local bin=glb:sub(binHeader+9,binHeader+8+chunkLength)
      local data=ffi.new("uint8_t[?]",#bin)
      ffi.copy(data,bin,#bin)

      local modelTextures={}
      local function makeTexture(surface, materialIndex)
        if surface == nil then return nil end
        local texture=SDL.SDL_CreateTextureFromSurface(renderer,surface)
        SDL.SDL_FreeSurface(surface)
        if texture == nil then
          io.stderr:write("Could not create SDL texture for GLB material ",materialIndex,"\n")
        end
        return texture
      end
      for materialIndex,material in ipairs(document.materials or {}) do
        local pbr=material.pbrMetallicRoughness
        local specularGlossiness=material.extensions and
          material.extensions.KHR_materials_pbrSpecularGlossiness
        local textureInfo=(pbr and pbr.baseColorTexture) or
          (specularGlossiness and specularGlossiness.diffuseTexture)
        local gltfTexture=textureInfo and document.textures[textureInfo.index+1]
        local image=gltfTexture and document.images[gltfTexture.source+1]
        local imageView=image and image.bufferView and document.bufferViews[image.bufferView+1]
        if imageView then
          local imageOffset=imageView.byteOffset or 0
          local imageBytes=bin:sub(imageOffset+1,imageOffset+imageView.byteLength)
          local imageMemory=ffi.new("uint8_t[?]",#imageBytes)
          ffi.copy(imageMemory,imageBytes,#imageBytes)
          local rw=SDL.SDL_RWFromConstMem(imageMemory,#imageBytes)
          if rw ~= nil then
            local surface=IMG.IMG_Load_RW(rw,1)
            if surface ~= nil then
              modelTextures[materialIndex-1]=makeTexture(surface,materialIndex-1)
            else
              io.stderr:write("Could not decode GLB base-color image for material ", materialIndex-1, "\n")
            end
          end
        elseif image and image.uri then
          local directory=path:match("^(.*[/\\])") or ""
          local surface=IMG.IMG_Load(directory..image.uri)
          if surface ~= nil then
            modelTextures[materialIndex-1]=makeTexture(surface,materialIndex-1)
          else
            io.stderr:write("Could not load GLB base-color image ",directory..image.uri,"\n")
          end
        end
      end
      local textureCount=0
      for _ in pairs(modelTextures) do textureCount=textureCount+1 end
      io.stdout:write("Loaded ", textureCount, " ",label or "GLB"," base-color textures\n")

      local modelMesh={}
      local rigData
      if includeSkinning then
        local meshNodeIndex,skinIndex
        for nodeIndex,node in ipairs(document.nodes or {}) do
          if node.mesh~=nil and node.skin~=nil then
            meshNodeIndex=nodeIndex-1
            skinIndex=node.skin
            break
          end
        end
        local skin=skinIndex~=nil and document.skins[skinIndex+1]
        if not skin or meshNodeIndex==nil then
          io.stderr:write("Skinned GLB has no mesh skin: ",path,"\n")
          return nil
        end
        rigData={
          nodes=document.nodes,
          joints=skin.joints,
          meshNodeIndex=meshNodeIndex,
          inverseBindMatrices={},
          nodeByName={},
          sceneRoots=(document.scenes and document.scenes[(document.scene or 0)+1] and
            document.scenes[(document.scene or 0)+1].nodes) or {},
        }
        for nodeIndex,node in ipairs(document.nodes or {}) do
          if node.name then rigData.nodeByName[node.name]=nodeIndex-1 end
        end
        local accessor=document.accessors[skin.inverseBindMatrices+1]
        local view=document.bufferViews[accessor.bufferView+1]
        local offset=(view.byteOffset or 0)+(accessor.byteOffset or 0)
        local stride=view.byteStride or 64
        local matrices=ffi.cast("float *",ffi.cast("uint8_t *",data)+offset)
        for matrixIndex=0,accessor.count-1 do
          local matrix={}
          for component=0,15 do
            matrix[component+1]=matrices[matrixIndex*stride/4+component]
          end
          rigData.inverseBindMatrices[matrixIndex+1]=matrix
        end
      end
      local minX,minY,minZ=math.huge,math.huge,math.huge
      local maxX,maxY,maxZ=-math.huge,-math.huge,-math.huge

      for meshIndex,mesh in ipairs(document.meshes or {}) do
        for _,primitive in ipairs(mesh.primitives or {}) do
          local position=document.accessors[primitive.attributes.POSITION+1]
          local positionView=document.bufferViews[position.bufferView+1]
          local positionOffset=(positionView.byteOffset or 0)+(position.byteOffset or 0)
          local floatPtr=ffi.cast("float *",ffi.cast("uint8_t *",data)+positionOffset)
          local vertices={}

          local uvAccessorIndex=primitive.attributes.TEXCOORD_0
          local uvAccessor=uvAccessorIndex and document.accessors[uvAccessorIndex+1]
          local uvs={}
          if uvAccessor then
            local uvView=document.bufferViews[uvAccessor.bufferView+1]
            local uvOffset=(uvView.byteOffset or 0)+(uvAccessor.byteOffset or 0)
            local uvStride=uvView.byteStride or 8
            local uvPtr=ffi.cast("float *",ffi.cast("uint8_t *",data)+uvOffset)
            for vertexIndex=0,uvAccessor.count-1 do
              uvs[vertexIndex+1]={uvPtr[vertexIndex*uvStride/4],uvPtr[vertexIndex*uvStride/4+1]}
            end
          end
          local jointAccessorIndex=includeSkinning and primitive.attributes.JOINTS_0
          local weightAccessorIndex=includeSkinning and primitive.attributes.WEIGHTS_0
          local jointAccessor=jointAccessorIndex and document.accessors[jointAccessorIndex+1]
          local weightAccessor=weightAccessorIndex and document.accessors[weightAccessorIndex+1]
          local jointPtr,jointOffset,jointStride
          if jointAccessor then
            local jointView=document.bufferViews[jointAccessor.bufferView+1]
            jointOffset=(jointView.byteOffset or 0)+(jointAccessor.byteOffset or 0)
            jointStride=jointView.byteStride or 8
            jointPtr=ffi.cast(jointAccessor.componentType==5121 and "uint8_t *" or "uint16_t *",
              ffi.cast("uint8_t *",data)+jointOffset)
          end
          local weightPtr,weightOffset,weightStride
          if weightAccessor then
            local weightView=document.bufferViews[weightAccessor.bufferView+1]
            weightOffset=(weightView.byteOffset or 0)+(weightAccessor.byteOffset or 0)
            weightStride=weightView.byteStride or 16
            weightPtr=ffi.cast("float *",ffi.cast("uint8_t *",data)+weightOffset)
          end

          for vertexIndex=0,position.count-1 do
            local x=floatPtr[vertexIndex*3]
            local y=floatPtr[vertexIndex*3+1]
            local z=floatPtr[vertexIndex*3+2]
            local vertex={x,y,z}
            if jointPtr and weightPtr then
              local joints,weights={},{}
              local jointBase=vertexIndex*jointStride/(jointAccessor.componentType==5121 and 1 or 2)
              local weightBase=vertexIndex*weightStride/4
              local weightTotal=0
              for component=0,3 do
                joints[component+1]=jointPtr[jointBase+component]
                weights[component+1]=weightPtr[weightBase+component]
                weightTotal=weightTotal+weights[component+1]
              end
              if weightTotal>0 then
                for component=1,4 do weights[component]=weights[component]/weightTotal end
              end
              vertex[4],vertex[5]=joints,weights
            end
            vertices[vertexIndex+1]=vertex
            minX,maxX=math.min(minX,x),math.max(maxX,x)
            minY,maxY=math.min(minY,y),math.max(maxY,y)
            minZ,maxZ=math.min(minZ,z),math.max(maxZ,z)
          end

          local indices=document.accessors[primitive.indices+1]
          local indexView=document.bufferViews[indices.bufferView+1]
          local indexOffset=(indexView.byteOffset or 0)+(indices.byteOffset or 0)
          local triangles={}
          local materialIndex=primitive.material or -1
          local material=document.materials[materialIndex+1]
          local pbr=material and material.pbrMetallicRoughness
          local specularGlossiness=material and material.extensions and
            material.extensions.KHR_materials_pbrSpecularGlossiness
          local baseColorFactor=(pbr and pbr.baseColorFactor) or
            (specularGlossiness and specularGlossiness.diffuseFactor) or {1,1,1,1}
          local function addTriangle(a,b,c)
            triangles[#triangles+1]={
              vertices[a+1],vertices[b+1],vertices[c+1],materialIndex,
              uvs[a+1] or {0,0},uvs[b+1] or {0,0},uvs[c+1] or {0,0},meshIndex-1,
              baseColorFactor,
            }
          end

          if indices.componentType==5123 then
            local ptr=ffi.cast("uint16_t *",ffi.cast("uint8_t *",data)+indexOffset)
            for i=0,indices.count-3,3 do
              addTriangle(ptr[i],ptr[i+1],ptr[i+2])
            end
          elseif indices.componentType==5125 then
            local ptr=ffi.cast("uint32_t *",ffi.cast("uint8_t *",data)+indexOffset)
            for i=0,indices.count-3,3 do
              addTriangle(ptr[i],ptr[i+1],ptr[i+2])
            end
          end

          for _,triangle in ipairs(triangles) do modelMesh[#modelMesh+1]=triangle end
        end
      end

      if applyNodeTransforms and not includeSkinning then
        local transformedMesh={}
        minX,minY,minZ=math.huge,math.huge,math.huge
        maxX,maxY,maxZ=-math.huge,-math.huge,-math.huge
        for _,triangle in ipairs(modelMesh) do
          local transforms=meshTransforms[triangle[8]] or {identityMatrix}
          for _,matrix in ipairs(transforms) do
            local transformedTriangle={}
            for vertexIndex=1,3 do
              local vertex=triangle[vertexIndex]
              local x=matrix[1]*vertex[1]+matrix[5]*vertex[2]+matrix[9]*vertex[3]+matrix[13]
              local y=matrix[2]*vertex[1]+matrix[6]*vertex[2]+matrix[10]*vertex[3]+matrix[14]
              local z=matrix[3]*vertex[1]+matrix[7]*vertex[2]+matrix[11]*vertex[3]+matrix[15]
              transformedTriangle[vertexIndex]={x,y,z}
              minX,maxX=math.min(minX,x),math.max(maxX,x)
              minY,maxY=math.min(minY,y),math.max(maxY,y)
              minZ,maxZ=math.min(minZ,z),math.max(maxZ,z)
            end
            transformedTriangle[4]=triangle[4]
            transformedTriangle[5]=triangle[5]
            transformedTriangle[6]=triangle[6]
            transformedTriangle[7]=triangle[7]
            transformedTriangle[9]=triangle[9]
            transformedMesh[#transformedMesh+1]=transformedTriangle
          end
        end
        modelMesh=transformedMesh
      end
      local modelBounds={minX=minX,minY=minY,minZ=minZ,maxX=maxX,maxY=maxY,maxZ=maxZ}
      if rigData then
        local function localNodeMatrix(node)
          if node.matrix then return node.matrix end
          local translation=node.translation or {0,0,0}
          local rotation=node.rotation or {0,0,0,1}
          local scale=node.scale or {1,1,1}
          local x,y,z,w=rotation[1],rotation[2],rotation[3],rotation[4]
          local xx,yy,zz=x*x,y*y,z*z
          local xy,xz,yz=x*y,x*z,y*z
          local wx,wy,wz=w*x,w*y,w*z
          return {
            (1-2*(yy+zz))*scale[1],2*(xy+wz)*scale[1],2*(xz-wy)*scale[1],0,
            2*(xy-wz)*scale[2],(1-2*(xx+zz))*scale[2],2*(yz+wx)*scale[2],0,
            2*(xz+wy)*scale[3],2*(yz-wx)*scale[3],(1-2*(xx+yy))*scale[3],0,
            translation[1],translation[2],translation[3],1,
          }
        end
        local globals={}
        local function visit(nodeIndex,parentMatrix)
          local node=document.nodes[nodeIndex+1]
          if not node then return end
          local localMatrix=localNodeMatrix(node)
          local worldMatrix=parentMatrix and multiplyMatrices(parentMatrix,localMatrix) or localMatrix
          globals[nodeIndex+1]=worldMatrix
          for _,child in ipairs(node.children or {}) do visit(child,worldMatrix) end
        end
        for _,root in ipairs(rigData.sceneRoots) do visit(root,nil) end
        local joints={}
        for paletteIndex,nodeIndex in ipairs(rigData.joints) do
          local world=globals[nodeIndex+1]
          if world then
            joints[paletteIndex]=multiplyMatrices(world,rigData.inverseBindMatrices[paletteIndex])
          end
        end
        local vertexCache={}
        local bounds={minX=math.huge,minY=math.huge,minZ=math.huge,
          maxX=-math.huge,maxY=-math.huge,maxZ=-math.huge}
        for _,triangle in ipairs(modelMesh) do
          for vertexIndex=1,3 do
            local vertex=triangle[vertexIndex]
            local point=vertexCache[vertex]
            if not point then
              local x,y,z=0,0,0
              for component=1,4 do
                local weight=vertex[5] and vertex[5][component] or 0
                local matrix=joints[vertex[4] and vertex[4][component]+1]
                if weight>0 and matrix then
                  x=x+weight*(matrix[1]*vertex[1]+matrix[5]*vertex[2]+matrix[9]*vertex[3]+matrix[13])
                  y=y+weight*(matrix[2]*vertex[1]+matrix[6]*vertex[2]+matrix[10]*vertex[3]+matrix[14])
                  z=z+weight*(matrix[3]*vertex[1]+matrix[7]*vertex[2]+matrix[11]*vertex[3]+matrix[15])
                end
              end
              point={x,y,z}
              vertexCache[vertex]=point
            end
            bounds.minX,bounds.maxX=math.min(bounds.minX,point[1]),math.max(bounds.maxX,point[1])
            bounds.minY,bounds.maxY=math.min(bounds.minY,point[2]),math.max(bounds.maxY,point[2])
            bounds.minZ,bounds.maxZ=math.min(bounds.minZ,point[3]),math.max(bounds.maxZ,point[3])
          end
        end
        rigData.bindBounds=bounds
      end
      return modelMesh,modelBounds,modelTextures,rigData
    end
    binHeader=binHeader+8+chunkLength
  end
end

crowbarMesh,crowbarBounds,crowbarTextures=loadGLBModel(assetPath("model/orginal/crowbar.glb"),"crowbar")
pistolMesh,pistolBounds,pistolTextures=loadGLBModel(assetPath("model/orginal/half_life_1_pistol.glb"),"pistol",true)
magazineMesh,magazineBounds,magazineTextures=loadGLBModel(assetPath("model/orginal/g19_magazine.glb"),"magazine",true)
crossbowMesh,crossbowBounds,crossbowTextures=loadGLBModel(assetPath("model/orginal/crossbow.glb"),"crossbow",true)
if crossbowMesh and #crossbowMesh>0 then
  print("Crossbow model ready: "..#crossbowMesh.." triangles")
else
  crossbowMesh,crossbowBounds,crossbowTextures=nil,nil,nil
  io.stderr:write("Crossbow model could not be loaded from ",assetPath("model/orginal/crossbow.glb"),"\n")
end
bowMesh,bowBounds,bowTextures=loadGLBModel(assetPath("model/orginal/Bow.glb"),"bow",true)
if bowMesh and #bowMesh>0 then
  print("Crossbow bow model ready: "..#bowMesh.." triangles")
else
  bowMesh,bowBounds,bowTextures=nil,nil,nil
  io.stderr:write("Crossbow bow model could not be loaded from ",assetPath("model/orginal/Bow.glb"),"\n")
end
-- Portal gun. Its handles are painted in the model: blue (Cube.004, material 8)
-- and orange (Cube.005, material 9). The white glowing parts (claws and barrel
-- ring) share one colour that turns blue/orange with the last shot.
player.portalGun={glow={0.85,0.92,1,1}}
player.portalGun.mesh,player.portalGun.bounds,player.portalGun.textures=
  loadGLBModel(assetPath("model/portal/portalgun.glb"),"portal gun",true)
if player.portalGun.mesh and #player.portalGun.mesh>0 then
  local glowMaterials={[2]=true,[4]=true,[5]=true,[6]=true}
  for _,triangle in ipairs(player.portalGun.mesh) do
    if glowMaterials[triangle[4]] then triangle[9]=player.portalGun.glow end
  end
  local sums={[8]={0,0,0,0},[9]={0,0,0,0}}
  for _,triangle in ipairs(player.portalGun.mesh) do
    local sum=sums[triangle[4]]
    if sum then
      for vertexIndex=1,3 do
        local v=triangle[vertexIndex]
        sum[1],sum[2],sum[3],sum[4]=sum[1]+v[1],sum[2]+v[2],sum[3]+v[3],sum[4]+1
      end
    end
  end
  if sums[8][4]>0 and sums[9][4]>0 then
    player.portalGun.blueHandle={sums[8][1]/sums[8][4],sums[8][2]/sums[8][4],sums[8][3]/sums[8][4]}
    player.portalGun.orangeHandle={sums[9][1]/sums[9][4],sums[9][2]/sums[9][4],sums[9][3]/sums[9][4]}
  end
  print("Portal gun model ready: "..#player.portalGun.mesh.." triangles")
else
  player.portalGun.mesh=nil
  io.stderr:write("Portal gun model could not be loaded from ",assetPath("model/portal/portalgun.glb"),"\n")
end
player.enemyModel.mesh,player.enemyModel.bounds,player.enemyModel.textures,
  player.enemyModel.rig=loadGLBModel(
    assetPath("character/combine_soldier.glb"),"Combine soldier",false,true
  )
if player.enemyModel.mesh and #player.enemyModel.mesh>0 and player.enemyModel.rig then
  print("Combine soldier model ready: "..#player.enemyModel.mesh.." triangles")
else
  player.enemyModel.mesh,player.enemyModel.bounds,player.enemyModel.textures,
    player.enemyModel.rig=nil,nil,nil,nil
  io.stderr:write("Combine soldier model could not be loaded from ",
    assetPath("character/combine_soldier.glb"),"\n")
end
characterMesh,characterBounds,characterTextures,characterRig=
  loadGLBModel(
    assetPath("character/male_07_garrys_mod_rig.glb"),"male_07 character",false,true
  )
if characterMesh and #characterMesh>0 and characterRig then
  local armJointSide,handJointSide={},{}
  for paletteIndex,nodeIndex in ipairs(characterRig.joints) do
    local name=characterRig.nodes[nodeIndex+1].name or ""
    local isArmBone=name:match("^shoulder") or name:match("^arm_") or
      name:match("^forearm_") or name:match("^hand")
    if isArmBone then
      if name:find(".l_",1,true) then
        armJointSide[paletteIndex]="left"
        if name:match("^hand") then handJointSide[paletteIndex]="left" end
      elseif name:find(".r_",1,true) then
        armJointSide[paletteIndex]="right"
        if name:match("^hand") then handJointSide[paletteIndex]="right" end
      end
    end
  end
  characterRig.firstPersonArmTriangles={left={},right={}}
  for _,triangle in ipairs(characterMesh) do
    local leftWeight,rightWeight=0,0
    local leftHandWeight,rightHandWeight=0,0
    for vertexIndex=1,3 do
      local vertex=triangle[vertexIndex]
      for component=1,4 do
        local jointIndex=(vertex[4] and vertex[4][component] or -1)+1
        local side=armJointSide[jointIndex]
        local weight=vertex[5] and vertex[5][component] or 0
        if side=="left" then leftWeight=leftWeight+weight/3 end
        if side=="right" then rightWeight=rightWeight+weight/3 end
        if handJointSide[jointIndex]=="left" then leftHandWeight=leftHandWeight+weight/3 end
        if handJointSide[jointIndex]=="right" then rightHandWeight=rightHandWeight+weight/3 end
      end
    end
    if (leftWeight>0.4 or leftHandWeight>0.02) and leftWeight>rightWeight then
      characterRig.firstPersonArmTriangles.left[#characterRig.firstPersonArmTriangles.left+1]=triangle
    elseif rightWeight>0.4 or rightHandWeight>0.02 then
      characterRig.firstPersonArmTriangles.right[#characterRig.firstPersonArmTriangles.right+1]=triangle
    end
  end
  -- Vertices bound mostly to the left hand (used to hold two-handed weapons).
  characterRig.leftHandAnchors={}
  for _,triangle in ipairs(characterRig.firstPersonArmTriangles.left) do
    for vertexIndex=1,3 do
      local vertex=triangle[vertexIndex]
      local handWeight=0
      for component=1,4 do
        local jointIndex=(vertex[4] and vertex[4][component] or -1)+1
        if handJointSide[jointIndex]=="left" then
          handWeight=handWeight+(vertex[5] and vertex[5][component] or 0)
        end
      end
      if handWeight>0.6 and #characterRig.leftHandAnchors<12 then
        characterRig.leftHandAnchors[#characterRig.leftHandAnchors+1]=vertex
      end
    end
  end
  -- Vertices bound mostly to the right hand: the weapon follows these while walking.
  characterRig.rightHandAnchors={}
  for _,triangle in ipairs(characterRig.firstPersonArmTriangles.right) do
    for vertexIndex=1,3 do
      local vertex=triangle[vertexIndex]
      local handWeight=0
      for component=1,4 do
        local jointIndex=(vertex[4] and vertex[4][component] or -1)+1
        if handJointSide[jointIndex]=="right" then
          handWeight=handWeight+(vertex[5] and vertex[5][component] or 0)
        end
      end
      if handWeight>0.6 and #characterRig.rightHandAnchors<12 then
        characterRig.rightHandAnchors[#characterRig.rightHandAnchors+1]=vertex
      end
    end
  end
  local bindHeight=characterRig.bindBounds.maxY-characterRig.bindBounds.minY
  print("Male_07 rig ready: "..#characterMesh.." triangles, "..#characterRig.joints..
    " joints, "..#characterRig.firstPersonArmTriangles.left.." left-arm triangles, "..
    #characterRig.firstPersonArmTriangles.right.." right-arm triangles, bind height "..
    string.format("%.2f",bindHeight))
else
  characterMesh,characterBounds,characterTextures,characterRig=nil,nil,nil,nil
  io.stderr:write("Male_07 rig could not be loaded from ",
    assetPath("character/male_07_garrys_mod_rig.glb"),"\n")
end

if magazineMesh and #magazineMesh > 0 then
  ammoBlock:setModel(magazineMesh,magazineBounds,magazineTextures,function(p,t,tx) drawModelTriangle(p,t,tx) end)
  ammoBlock:setScale(weaponAnimation.pistol.magazine.scale or 1)
  ammoBlock:spawnAt(true,2.0,0.08,-5.0)
  print("Magazine model ready: " .. #magazineMesh .. " triangles")
else
  print("MAGAZINE MODEL ERROR: GLB loaded no triangle geometry")
end

if crowbarMesh and #crowbarMesh == 0 then
  crowbarMesh = nil
end

drawModelTriangle=function(points,triangle,textures,preserveTextureBrightness,materialGamma)
  local texture=textures and textures[triangle[4]]
  local materialColor=triangle[9] or {1,1,1,1}
  if preserveTextureBrightness then materialColor={1,1,1,1} end
  if materialGamma and not texture and not preserveTextureBrightness then
    materialColor={
      (materialColor[1] or 1)^materialGamma,
      (materialColor[2] or 1)^materialGamma,
      (materialColor[3] or 1)^materialGamma,
      materialColor[4] or 1,
    }
  end
  local red=math.floor(clamp(materialColor[1] or 1,0,1)*255+0.5)
  local green=math.floor(clamp(materialColor[2] or 1,0,1)*255+0.5)
  local blue=math.floor(clamp(materialColor[3] or 1,0,1)*255+0.5)
  local alpha=math.floor(clamp(materialColor[4] or 1,0,1)*255+0.5)
  if preserveTextureBrightness then
    red,green,blue=255,255,255
  elseif not triangle[9] then
    red,green,blue=156,96,38
    if triangle[4]==1 then red,green,blue=92,96,102 end
  end
  local first,second,third=triangle[1],triangle[2],triangle[3]
  if first and second and third then
    local abx,aby,abz=second[1]-first[1],second[2]-first[2],second[3]-first[3]
    local acx,acy,acz=third[1]-first[1],third[2]-first[2],third[3]-first[3]
    local nx,ny,nz=aby*acz-abz*acy,abz*acx-abx*acz,abx*acy-aby*acx
    local normalLength=math.sqrt(nx*nx+ny*ny+nz*nz)
    if normalLength>0.0001 then
      local light=0.58+0.42*math.abs(
        (nx*0.34+ny*0.88+nz*0.33)/normalLength
      )
      red,green,blue=math.floor(red*light),math.floor(green*light),math.floor(blue*light)
    end
  end
  player.queueModelTriangle(points,triangle,texture,red,green,blue,alpha)
end

local function drawCrowbarTriangle(points,triangle)
  drawModelTriangle(points,triangle,crowbarTextures,true)
end

local function drawWeaponModel(mesh,bounds,textures,config,swing,animation,preserveTextureBrightness)
  if not mesh or not bounds then return end
  animation=animation or weaponAnimation.swing1

  local centerX=(bounds.minX+bounds.maxX)*0.5
  local centerY=(bounds.minY+bounds.maxY)*0.5
  local centerZ=(bounds.minZ+bounds.maxZ)*0.5
  local sizeX=bounds.maxX-bounds.minX
  local sizeY=bounds.maxY-bounds.minY
  local sizeZ=bounds.maxZ-bounds.minZ
  local scale=(height*config.scale)/math.max(sizeX,sizeY,sizeZ)
  local pose=config.rotation
  local swingPose=animation.rotation
  local radians=math.pi/180
  local angleX=(pose.x+swingPose.x*swing)*radians
  local angleY=(pose.y+swingPose.y*swing)*radians
  local angleZ=(pose.z+swingPose.z*swing)*radians
  local swingMove=animation.move
  local cosX,sinX=math.cos(angleX),math.sin(angleX)
  local cosY,sinY=math.cos(angleY),math.sin(angleY)
  local cosZ,sinZ=math.cos(angleZ),math.sin(angleZ)
  local focal=height*0.5/math.tan(fov*0.5)
  local walkDepth=math.max(0.5,1.8+config.position.z)
  local screenCenterX=width*config.anchor.x+config.position.x+
    swingMove.x*swing+weapon.walkSwayX*focal/walkDepth
  local screenCenterY=height*config.anchor.y+config.position.y+
    swingMove.y*swing-weapon.walkSwayY*focal/walkDepth
  local depthOffset=config.position.z+swingMove.z*swing+weapon.walkSwayZ

  -- Draw far triangles first so the near side of the model hides the back
  -- (otherwise thick models like the portal gun look see-through).
  local sorted={}
  for _,triangle in ipairs(mesh) do
    local projected={}
    local nearness=0
    for vertexIndex=1,3 do
      local vertex=triangle[vertexIndex]
      local x=(vertex[1]-centerX)*scale
      local y=(vertex[2]-centerY)*scale
      local z=(vertex[3]-centerZ)*scale

      local rotatedY=y*cosX-z*sinX
      local rotatedZ=y*sinX+z*cosX
      local rotatedX2=x*cosY+rotatedZ*sinY
      local rotatedZ2=-x*sinY+rotatedZ*cosY
      local rotatedX=rotatedX2*cosZ-rotatedY*sinZ
      local rotatedY2=rotatedX2*sinZ+rotatedY*cosZ
      local depth=rotatedZ2+depthOffset
      local perspective=focal/math.max(1,focal-depth)
      projected[vertexIndex]={screenCenterX+rotatedX*perspective,screenCenterY-rotatedY2*perspective}
      nearness=nearness+depth -- larger depth = closer to the camera here
    end
    sorted[#sorted+1]={points=projected,source=triangle,nearness=nearness}
  end
  table.sort(sorted,function(a,b) return a.nearness<b.nearness end)
  for _,entry in ipairs(sorted) do
    drawModelTriangle(entry.points,entry.source,textures,preserveTextureBrightness)
  end
end

local function drawCrowbarModel(swing,animation)
  drawWeaponModel(crowbarMesh,crowbarBounds,crowbarTextures,weaponAnimation,
    swing,animation,true)
end

local function drawCrossbowModel()
  if not crossbowMesh or not crossbowBounds then return end

  local config=weaponAnimation.crossbow
  local modelSize=math.max(
    crossbowBounds.maxX-crossbowBounds.minX,
    crossbowBounds.maxY-crossbowBounds.minY,
    crossbowBounds.maxZ-crossbowBounds.minZ
  )

  local viewDepth=math.max(0.2,1.8+config.position.z)
  local focal=height*0.5/math.tan(fov*0.5)
  local screenOffsetX=(config.anchor.x-0.5)*width+config.position.x
  local screenOffsetY=(0.5-config.anchor.y)*height-config.position.y
  local localCenterX=screenOffsetX*viewDepth/focal+weapon.walkSwayX
  local localCenterY=screenOffsetY*viewDepth/focal+weapon.walkSwayY
  viewDepth=viewDepth+weapon.walkSwayZ
  local modelScale=config.scale*height*viewDepth/(focal*modelSize)
  local cameraRightX,cameraRightZ=math.cos(camera.yaw),-math.sin(camera.yaw)
  local cameraUpX=-math.sin(camera.yaw)*math.sin(camera.pitch)
  local cameraUpY=math.cos(camera.pitch)
  local cameraUpZ=-math.cos(camera.yaw)*math.sin(camera.pitch)
  local cameraForwardX=math.sin(camera.yaw)*math.cos(camera.pitch)
  local cameraForwardY=math.sin(camera.pitch)
  local cameraForwardZ=math.cos(camera.yaw)*math.cos(camera.pitch)
  local visibleTriangles={}
  local radians=math.pi/180
  local angleX=config.rotation.x*radians
  local angleY=config.rotation.y*radians
  local angleZ=config.rotation.z*radians
  local cosX,sinX=math.cos(angleX),math.sin(angleX)
  local cosY,sinY=math.cos(angleY),math.sin(angleY)
  local cosZ,sinZ=math.cos(angleZ),math.sin(angleZ)

  local function appendModel(mesh,bounds,textures,part)
    if not mesh or not bounds then return end
    part=part or {scale=1,position={x=0,y=0,z=0},rotation={x=0,y=0,z=0}}
    local centerX=(bounds.minX+bounds.maxX)*0.5
    local centerY=(bounds.minY+bounds.maxY)*0.5
    local centerZ=(bounds.minZ+bounds.maxZ)*0.5
    local partScale=part.scale or 1
    local partPosition=part.position or {x=0,y=0,z=0}
    local partRotation=part.rotation or {x=0,y=0,z=0}
    local partX,partY,partZ=
      partRotation.x*radians,partRotation.y*radians,partRotation.z*radians
    local partCosX,partSinX=math.cos(partX),math.sin(partX)
    local partCosY,partSinY=math.cos(partY),math.sin(partY)
    local partCosZ,partSinZ=math.cos(partZ),math.sin(partZ)

    for _,triangle in ipairs(mesh) do
      local points,depth={},0
      local visible=true
      for vertexIndex=1,3 do
        local vertex=triangle[vertexIndex]
        local x=(vertex[1]-centerX)*partScale
        local y=(vertex[2]-centerY)*partScale
        local z=(vertex[3]-centerZ)*partScale
        local partRotatedY=y*partCosX-z*partSinX
        local partRotatedZ=y*partSinX+z*partCosX
        local partRotatedX2=x*partCosY+partRotatedZ*partSinY
        local partRotatedZ2=-x*partSinY+partRotatedZ*partCosY
        local partRotatedX=partRotatedX2*partCosZ-partRotatedY*partSinZ
        local partRotatedY2=partRotatedX2*partSinZ+partRotatedY*partCosZ
        x=(partRotatedX+partPosition.x)*modelScale
        y=(partRotatedY2+partPosition.y)*modelScale
        z=(partRotatedZ2+partPosition.z)*modelScale

        local rotatedY=y*cosX-z*sinX
        local rotatedZ=y*sinX+z*cosX
        local rotatedX2=x*cosY+rotatedZ*sinY
        local rotatedZ2=-x*sinY+rotatedZ*cosY
        local rotatedX=rotatedX2*cosZ-rotatedY*sinZ
        local rotatedY2=rotatedX2*sinZ+rotatedY*cosZ

        local worldX=camera.x+
          cameraRightX*(localCenterX+rotatedX)+
          cameraUpX*(localCenterY+rotatedY2)+
          cameraForwardX*(viewDepth+rotatedZ2)
        local worldY=camera.y+
          cameraUpY*(localCenterY+rotatedY2)+
          cameraForwardY*(viewDepth+rotatedZ2)
        local worldZ=camera.z+
          cameraRightZ*(localCenterX+rotatedX)+
          cameraUpZ*(localCenterY+rotatedY2)+
          cameraForwardZ*(viewDepth+rotatedZ2)
        local screenX,screenY,screenDepth=project(worldX,worldY,worldZ)
        if not screenX then
          visible=false
          break
        end
        points[vertexIndex]={screenX,screenY}
        depth=depth+screenDepth
      end
      if visible then
        visibleTriangles[#visibleTriangles+1]={
          points=points,
          depth=depth/3,
          source=triangle,
          textures=textures,
          materialGamma=part.materialGamma or config.materialGamma,
        }
      end
    end
  end

  appendModel(crossbowMesh,crossbowBounds,crossbowTextures)
  if bowMesh and bowBounds and crossbowBow.state~="projectile" and
    crossbowBow.state~="empty" then
    local bowPose={
      scale=config.bow.scale,
      materialGamma=config.bow.materialGamma,
      position={x=config.bow.position.x,y=config.bow.position.y,z=config.bow.position.z},
      rotation={x=config.bow.rotation.x,y=config.bow.rotation.y,z=config.bow.rotation.z},
    }
    if crossbowBow.state=="reloading" then
      local reload=clamp(crossbowBow.reloadTime/(config.bow.reloadDuration or 0.8),0,1)
      local eased=reload*reload*(3-2*reload)
      local pocketPosition=config.bow.pocketPosition or {x=2,y=-5,z=0}
      local pocketRotation=config.bow.pocketRotation or {x=-35,y=0,z=65}
      for _,axis in ipairs({"x","y","z"}) do
        bowPose.position[axis]=pocketPosition[axis]+
          (config.bow.position[axis]-pocketPosition[axis])*eased
        bowPose.rotation[axis]=pocketRotation[axis]+
          (config.bow.rotation[axis]-pocketRotation[axis])*eased
      end
    end
    appendModel(bowMesh,bowBounds,bowTextures,bowPose)
  end
  table.sort(visibleTriangles,function(a,b) return a.depth>b.depth end)
  for _,entry in ipairs(visibleTriangles) do
    drawModelTriangle(entry.points,entry.source,entry.textures,false,entry.materialGamma)
  end
end

local crossbowRope = {
  points=nil,
  previous=nil,
  restLengths=nil,
  tension=0,
  action=nil,
  actionTime=0,
  actionStart=0,
}

local function transformCrossbowRopePoint(point, config)
  local radians=math.pi/180
  local angleX,angleY,angleZ=
    config.rotation.x*radians,config.rotation.y*radians,config.rotation.z*radians
  local cosX,sinX=math.cos(angleX),math.sin(angleX)
  local cosY,sinY=math.cos(angleY),math.sin(angleY)
  local cosZ,sinZ=math.cos(angleZ),math.sin(angleZ)
  local x,y,z=point.x*config.scale,point.y*config.scale,point.z*config.scale
  local rotatedY=y*cosX-z*sinX
  local rotatedZ=y*sinX+z*cosX
  local rotatedX2=x*cosY+rotatedZ*sinY
  local rotatedZ2=-x*sinY+rotatedZ*cosY
  local rotatedX=rotatedX2*cosZ-rotatedY*sinZ
  local rotatedY2=rotatedX2*sinZ+rotatedY*cosZ
  return {
    x=rotatedX+config.position.x,
    y=rotatedY2+config.position.y,
    z=rotatedZ2+config.position.z,
  }
end

local function crossbowPointToWorld(point)
  local config=weaponAnimation.crossbow
  local modelSize=math.max(
    crossbowBounds.maxX-crossbowBounds.minX,
    crossbowBounds.maxY-crossbowBounds.minY,
    crossbowBounds.maxZ-crossbowBounds.minZ
  )
  local focal=height*0.5/math.tan(fov*0.5)
  local viewDepth=math.max(0.2,1.8+config.position.z)
  -- Same walk offset as drawCrossbowModel so the rope stays on the crossbow.
  local localCenterX=((config.anchor.x-0.5)*width+config.position.x)*viewDepth/focal+weapon.walkSwayX
  local localCenterY=((0.5-config.anchor.y)*height-config.position.y)*viewDepth/focal+weapon.walkSwayY
  viewDepth=viewDepth+weapon.walkSwayZ
  local modelScale=config.scale*height*viewDepth/(focal*modelSize)
  local radians=math.pi/180
  local angleX,angleY,angleZ=
    config.rotation.x*radians,config.rotation.y*radians,config.rotation.z*radians
  local cosX,sinX=math.cos(angleX),math.sin(angleX)
  local cosY,sinY=math.cos(angleY),math.sin(angleY)
  local cosZ,sinZ=math.cos(angleZ),math.sin(angleZ)
  local x,y,z=point.x*modelSize,point.y*modelSize,point.z*modelSize
  local rotatedY=y*cosX-z*sinX
  local rotatedZ=y*sinX+z*cosX
  local rotatedX2=x*cosY+rotatedZ*sinY
  local rotatedZ2=-x*sinY+rotatedZ*cosY
  local rotatedX=rotatedX2*cosZ-rotatedY*sinZ
  local rotatedY2=rotatedX2*sinZ+rotatedY*cosZ
  local cameraRightX,cameraRightZ=math.cos(camera.yaw),-math.sin(camera.yaw)
  local cameraUpX=-math.sin(camera.yaw)*math.sin(camera.pitch)
  local cameraUpY=math.cos(camera.pitch)
  local cameraUpZ=-math.cos(camera.yaw)*math.sin(camera.pitch)
  local cameraForwardX=math.sin(camera.yaw)*math.cos(camera.pitch)
  local cameraForwardY=math.sin(camera.pitch)
  local cameraForwardZ=math.cos(camera.yaw)*math.cos(camera.pitch)
  local forwardDistance=viewDepth+rotatedZ2*modelScale
  return {
    x=camera.x+cameraRightX*(localCenterX+rotatedX*modelScale)+cameraUpX*(localCenterY+rotatedY2*modelScale)+cameraForwardX*forwardDistance,
    y=camera.y+cameraUpY*(localCenterY+rotatedY2*modelScale)+cameraForwardY*forwardDistance,
    z=camera.z+cameraRightZ*(localCenterX+rotatedX*modelScale)+cameraUpZ*(localCenterY+rotatedY2*modelScale)+cameraForwardZ*forwardDistance,
  }
end

local function crossbowRopeTarget(t, tension, config)
  local point={
    x=config.left.x+(config.right.x-config.left.x)*t,
    y=config.left.y+(config.right.y-config.left.y)*t-math.sin(math.pi*t)*config.sag,
    z=config.left.z+(config.right.z-config.left.z)*t+
      math.sin(math.pi*t)*config.drawBack*tension,
  }
  return transformCrossbowRopePoint(point,config)
end

local function startCrossbowRopeDraw()
  local bowMounted=crossbowBow.state=="attached" or crossbowBow.state=="settling"
  if not bowMounted or crossbowRope.action=="draw" or crossbowRope.tension>=1 then return end
  crossbowRope.action="draw"
  crossbowRope.actionTime=0
  crossbowRope.actionStart=crossbowRope.tension
end

local function startCrossbowReload()
  if crossbowBow.state=="empty" then
    crossbowBow.state="reloading"
    crossbowBow.reloadTime=0
    return
  end
  startCrossbowRopeDraw()
end

local function updateCrossbowBow(dt)
  if crossbowBow.state=="reloading" then
    crossbowBow.reloadTime=crossbowBow.reloadTime+math.min(dt,0.05)
    if crossbowBow.reloadTime>=(weaponAnimation.crossbow.bow.reloadDuration or 0.8) then
      crossbowBow.state="settling"
      crossbowBow.reloadTime=0
      startCrossbowRopeDraw()
    end
  elseif crossbowBow.state=="settling" then
    crossbowBow.reloadTime=crossbowBow.reloadTime+math.min(dt,0.05)
    if crossbowBow.reloadTime>=(weaponAnimation.crossbow.leftArm.returnDuration or 0.28) then
      crossbowBow.state="attached"
      crossbowBow.reloadTime=0
    end
  end
end

local function updateCrossbowRope(dt, pluck)
  if not crossbowMesh or not crossbowBounds then return end
  local config=weaponAnimation.crossbow.string
  local left=transformCrossbowRopePoint(config.left,config)
  local right=transformCrossbowRopePoint(config.right,config)
  local segmentCount=10

  if pluck then
    crossbowRope.action="release"
    crossbowRope.actionTime=0
    crossbowRope.actionStart=math.max(crossbowRope.tension,1)
  end

  if crossbowRope.action then
    crossbowRope.actionTime=crossbowRope.actionTime+math.min(dt,0.05)
    local duration=crossbowRope.action=="draw" and config.drawDuration or config.releaseDuration
    local phase=clamp(crossbowRope.actionTime/math.max(duration,0.001),0,1)
    local eased=phase*phase*(3-2*phase)
    if crossbowRope.action=="draw" then
      crossbowRope.tension=crossbowRope.actionStart+(1-crossbowRope.actionStart)*eased
    else
      crossbowRope.tension=crossbowRope.actionStart*(1-eased)
    end
    if phase>=1 then
      crossbowRope.tension=crossbowRope.action=="draw" and 1 or 0
      crossbowRope.action=nil
      crossbowRope.actionTime=0
    end
  end

  if not crossbowRope.points then
    crossbowRope.points={}
    crossbowRope.previous={}
    crossbowRope.restLengths={}
    for i=0,segmentCount do
      local t=i/segmentCount
      local point=crossbowRopeTarget(t,crossbowRope.tension,config)
      crossbowRope.points[i+1]={x=point.x,y=point.y,z=point.z}
      crossbowRope.previous[i+1]={x=point.x,y=point.y,z=point.z}
      if i>0 then
        local previous=crossbowRope.points[i]
        local dx,dy,dz=point.x-previous.x,point.y-previous.y,point.z-previous.z
        crossbowRope.restLengths[i]=math.sqrt(dx*dx+dy*dy+dz*dz)
      end
    end
  end

  local points,previous=crossbowRope.points,crossbowRope.previous
  points[1].x,points[1].y,points[1].z=left.x,left.y,left.z
  points[#points].x,points[#points].y,points[#points].z=right.x,right.y,right.z
  previous[1].x,previous[1].y,previous[1].z=left.x,left.y,left.z
  previous[#previous].x,previous[#previous].y,previous[#previous].z=right.x,right.y,right.z

  if pluck then
    for i=2,segmentCount do
      local weight=math.sin(math.pi*(i-1)/segmentCount)
      previous[i].z=points[i].z+config.pluckSpeed*weight*math.min(dt,0.05)
    end
  end

  local step=math.min(dt,0.05)
  for i=2,segmentCount do
    local point,old=points[i],previous[i]
    local x,y,z=point.x,point.y,point.z
    point.x=point.x+(point.x-old.x)*0.985
    point.y=point.y+(point.y-old.y)*0.985+config.gravity*step*step
    point.z=point.z+(point.z-old.z)*0.985
    local target=crossbowRopeTarget((i-1)/segmentCount,crossbowRope.tension,config)
    local follow=math.min(1,step*18)
    point.x=point.x+(target.x-point.x)*follow
    point.y=point.y+(target.y-point.y)*follow
    point.z=point.z+(target.z-point.z)*follow
    old.x,old.y,old.z=x,y,z
  end

  for i=1,segmentCount do
    local a=crossbowRopeTarget((i-1)/segmentCount,crossbowRope.tension,config)
    local b=crossbowRopeTarget(i/segmentCount,crossbowRope.tension,config)
    local dx,dy,dz=b.x-a.x,b.y-a.y,b.z-a.z
    crossbowRope.restLengths[i]=math.sqrt(dx*dx+dy*dy+dz*dz)
  end

  for _=1,6 do
    points[1].x,points[1].y,points[1].z=left.x,left.y,left.z
    points[#points].x,points[#points].y,points[#points].z=right.x,right.y,right.z
    for i=1,segmentCount do
      local a,b=points[i],points[i+1]
      local dx,dy,dz=b.x-a.x,b.y-a.y,b.z-a.z
      local distance=math.sqrt(dx*dx+dy*dy+dz*dz)
      if distance>0 then
        local correction=(distance-crossbowRope.restLengths[i])/distance
        if i==1 then
          b.x=b.x-dx*correction
          b.y=b.y-dy*correction
          b.z=b.z-dz*correction
        elseif i==segmentCount then
          a.x=a.x+dx*correction
          a.y=a.y+dy*correction
          a.z=a.z+dz*correction
        else
          local half=correction*0.5
          a.x=a.x+dx*half
          a.y=a.y+dy*half
          a.z=a.z+dz*half
          b.x=b.x-dx*half
          b.y=b.y-dy*half
          b.z=b.z-dz*half
        end
      end
    end
  end
end

local function drawCrossbowRope()
  if not crossbowRope.points then return end
  local projected={}
  for _,point in ipairs(crossbowRope.points) do
    local world=crossbowPointToWorld(point)
    local x,y=project(world.x,world.y,world.z)
    if not x then return end
    projected[#projected+1]={x,y}
  end

  color(32,27,24)
  for i=1,#projected-1 do
    line(projected[i][1],projected[i][2],projected[i+1][1],projected[i+1][2])
  end
  color(186,174,145)
  for i=1,#projected-1 do
    line(projected[i][1],projected[i][2]-1,projected[i+1][1],projected[i+1][2]-1)
  end
end

local function fillScreenEllipse(centerX,centerY,radiusX,radiusY,angle,red,green,blue)
  local points={}
  local cosA,sinA=math.cos(angle),math.sin(angle)
  for segment=0,15 do
    local theta=2*math.pi*segment/16
    local x=math.cos(theta)*radiusX
    local y=math.sin(theta)*radiusY
    points[#points+1]={centerX+x*cosA-y*sinA,centerY+x*sinA+y*cosA}
  end
  fillProjectedPolygon(points,red,green,blue)
end

local function screenAngle(y,x)
  if x>0 then return math.atan(y/x) end
  if x<0 then
    local angle=math.atan(y/x)
    return y>=0 and angle+math.pi or angle-math.pi
  end
  if y>0 then return math.pi*0.5 end
  if y<0 then return -math.pi*0.5 end
  return 0
end

local function drawScreenCapsule(x1,y1,x2,y2,radius,red,green,blue)
  local dx,dy=x2-x1,y2-y1
  local length=math.sqrt(dx*dx+dy*dy)
  fillScreenEllipse((x1+x2)*0.5,(y1+y2)*0.5,length*0.5+radius,radius,
    screenAngle(dy,dx),red,green,blue)
end

function player.beginDeath()
  if player.dead then return end
  player.dead=true
  player.deathSoundPending=true
  player.respawnTimer=5
  player.ragdoll=ragdollPhysics.create(player.x,player.y,player.z,camera.yaw,
    player.male07RagdollLayout())
  player.deathYaw=camera.yaw
  player.velocityY=0
  weapon.attackHeld=false
  weapon.attackPressed=false
  weapon.swinging=false
  weapon.attackBox=nil
  weapon.reloadStage=0
  freeCamera.active=false
  SDL.SDL_SetRelativeMouseMode(1)
  player.updateDeathCamera()
end

function player.updateDeathCamera(dt, keys)
  if not player.ragdoll then return end
  if not dt then
    local pelvis=player.ragdoll.nodes[player.ragdoll.indices.pelvis]
    local forwardX,forwardZ=math.sin(player.deathYaw),math.cos(player.deathYaw)
    camera.x=pelvis.x-forwardX*3.2
    camera.y=pelvis.y+2.2
    camera.z=pelvis.z-forwardZ*3.2
    local targetY=pelvis.y+0.45
    local dx,dz=pelvis.x-camera.x,pelvis.z-camera.z
    local horizontalDistance=math.sqrt(dx*dx+dz*dz)
    camera.yaw=math.atan2(dx,dz)
    camera.pitch=math.atan2(targetY-camera.y,horizontalDistance)
    return
  end

  local forward=(keys[26]~=0 and 1 or 0)-(keys[22]~=0 and 1 or 0)
  local sideways=(keys[7]~=0 and 1 or 0)-(keys[4]~=0 and 1 or 0)
  local length=math.sqrt(forward*forward+sideways*sideways)
  if length>0 then
    local speed=keys[225]~=0 and 8 or 4
    local move= speed*dt/length
    camera.x=camera.x+(math.sin(camera.yaw)*forward+math.cos(camera.yaw)*sideways)*move
    camera.z=camera.z+(math.cos(camera.yaw)*forward-math.sin(camera.yaw)*sideways)*move
  end
  local vertical=(keys[44]~=0 and 1 or 0)-(keys[224]~=0 and 1 or 0)
  camera.y=camera.y+vertical*(keys[225]~=0 and 8 or 4)*dt
end

function player.damage(amount)
  if player.dead then return end
  if amount<1000 then player.spawnBlood(player.x,player.y+1.2,player.z,10,2) end
  playerHealth=math.max(0,playerHealth-amount)
  if playerHealth==0 then player.beginDeath() end
end

function player.updateRagdoll(dt)
  if not player.dead then return end
  ragdollPhysics.update(player.ragdoll,dt,cubes)
  player.respawnTimer=math.max(0,player.respawnTimer-dt)
  if player.respawnTimer>0 then return end

  player.dead=false
  player.ragdoll=nil
  player.x,player.y,player.z=player.spawnX,player.spawnY,player.spawnZ
  player.velocityY=0
  player.grounded=true
  player.crouching=false
  player.height=player.standingHeight
  player.wallContact=false
  playerHealth=100
  freeCamera.playerYaw=0
  camera.x,camera.y,camera.z=player.x,player.y+1.7,player.z
  camera.yaw,camera.pitch=0,0
  weapon.attackHeld=false
  weapon.attackPressed=false
  weapon.swinging=false
  weapon.reloadStage=0
  weapon.attackCooldown=0
  enemy.attackCooldown=1.5
  enemy.contactCooldown=0.8
  SDL.SDL_SetRelativeMouseMode(1)
end

function player.drawRagdoll(body)
  if not body then return end
  if player.drawMale07Ragdoll then
    player.drawMale07Ragdoll(body)
    return
  end
  local visibleParts={}
  local focal=height*0.5/math.tan(fov*0.5)
  for _,segment in ipairs(ragdollPhysics.segmentLayout) do
    local first=body.nodes[body.indices[segment[1]]]
    local second=body.nodes[body.indices[segment[2]]]
    local x1,y1,depth1=project(first.x,first.y,first.z)
    local x2,y2,depth2=project(second.x,second.y,second.z)
    if x1 and x2 then
      visibleParts[#visibleParts+1]={
        x1=x1,y1=y1,x2=x2,y2=y2,
        radius=clamp(segment[3]*focal/((depth1+depth2)*0.5),2,90),
        red=segment[4],green=segment[5],blue=segment[6],
        depth=(depth1+depth2)*0.5,
      }
    end
  end

  local head=body.nodes[body.indices.head]
  local headX,headY,headDepth=project(head.x,head.y,head.z)
  if headX then
    visibleParts[#visibleParts+1]={
      head=true,x=headX,y=headY,
      radius=clamp(head.radius*focal/headDepth,3,70),
      depth=headDepth,
    }
  end

  table.sort(visibleParts,function(a,b) return a.depth>b.depth end)
  for _,part in ipairs(visibleParts) do
    if part.head then
      fillScreenEllipse(part.x,part.y,part.radius,part.radius*1.12,0,204,151,111)
    else
      drawScreenCapsule(part.x1,part.y1,part.x2,part.y2,part.radius,
        part.red,part.green,part.blue)
    end
  end
end

local function drawRightArm(swing,animation)
  animation=animation or weaponAnimation.swing1
  if weapon.mode=="pistol" and weapon.reloadStage>0 then swing=0 end
  local move=animation.move
  local wristX=width*weaponAnimation.anchor.x+weaponAnimation.position.x+
    width*0.06+move.x*swing
  local wristY=height*weaponAnimation.anchor.y+weaponAnimation.position.y+
    height*0.08+move.y*swing
  local elbowShiftX=move.x*swing*0.45
  local elbowShiftY=move.y*swing*0.45
  local shoulderX,shoulderY=width*1.08,height*1.12
  local elbowX,elbowY=width*0.94+elbowShiftX,height*0.94+elbowShiftY
  drawScreenCapsule(shoulderX,shoulderY,elbowX,elbowY,58,43,117,108)
  drawScreenCapsule(elbowX,elbowY,wristX,wristY,34,190,139,101)
  fillScreenEllipse(wristX,wristY,39,26,screenAngle(wristY-elbowY,wristX-elbowX),
    211,158,118)
end

local function drawLeftReloadArm()
  if weapon.mode~="pistol" or weapon.reloadStage==0 then return end

  local wristX,wristY,holdingMagazine,magazineAngle
  if weapon.reloadStage==1 then
    local phase=clamp(weapon.reloadTime/weapon.reload1Duration,0,1)
    if phase<0.18 then
      local t=phase/0.18
      wristX=width*(0.24+0.43*t)
      wristY=height*(1.12-0.17*t)
    elseif phase<0.58 then
      wristX=width*0.67
      wristY=height*0.95
      holdingMagazine=true
      magazineAngle=0.12
    else
      local t=(phase-0.58)/0.42
      wristX=width*(0.67-0.39*t)
      wristY=height*(0.95+0.18*t)
    end
  else
    local phase=clamp(weapon.reloadTime/weapon.reload2Duration,0,1)
    if phase<0.32 then
      local t=phase/0.32
      wristX=width*(0.28-0.08*t)
      wristY=height*(1.13-0.02*t)
    elseif phase<0.68 then
      local t=(phase-0.32)/0.36
      wristX=width*(0.20+0.48*t)
      wristY=height*(1.11-0.16*t)
      holdingMagazine=true
      magazineAngle=-0.16
    else
      local t=(phase-0.68)/0.32
      wristX=width*(0.68-0.35*t)
      wristY=height*(0.95+0.14*t)
      holdingMagazine=phase<0.88
      magazineAngle=-0.16
    end
  end

  if holdingMagazine then
    local cx,cy=wristX+2,wristY+16
    local angle=magazineAngle or 0
    local dx,dy=math.sin(angle),math.cos(angle)
    local px,py=math.cos(angle),-math.sin(angle)
    local length,halfWidth=38,7
    local function magPoint(along,side)
      return {cx+dx*along+px*side,cy+dy*along+py*side}
    end
    fillProjectedPolygon({
      magPoint(-length*0.5,-halfWidth),magPoint(length*0.5,-halfWidth),
      magPoint(length*0.5,halfWidth),magPoint(-length*0.5,halfWidth),
    },55,61,68)
    fillProjectedPolygon({
      magPoint(-length*0.5,-halfWidth),magPoint(-length*0.5,halfWidth),
      magPoint(-length*0.30,halfWidth),magPoint(-length*0.30,-halfWidth),
    },155,160,164)
  end

  local shoulderX,shoulderY=width*-0.08,height*1.15
  local elbowX,elbowY=(shoulderX+wristX)*0.55,(shoulderY+wristY)*0.52
  drawScreenCapsule(shoulderX,shoulderY,elbowX,elbowY,54,43,117,108)
  drawScreenCapsule(elbowX,elbowY,wristX,wristY,32,190,139,101)
  fillScreenEllipse(wristX,wristY,35,25,screenAngle(wristY-elbowY,wristX-elbowX),
    211,158,118)
end

local function drawLeftCrossbowArm()
  local config=weaponAnimation.crossbow.leftArm
  local grip=config.grip
  local wristX,wristY=width*grip.x,height*grip.y
  local elbow=config.elbow
  local elbowTargetX,elbowTargetY=width*elbow.x,height*elbow.y
  local state=crossbowBow.state
  if state=="reloading" then
    local duration=weaponAnimation.crossbow.bow.reloadDuration
    local phase=clamp(crossbowBow.reloadTime/duration,0,1)
    local eased=phase*phase*(3-2*phase)
    local pocket=config.pocket
    local contact=config.bowContact
    local extended=config.extendedElbow
    wristX=width*(pocket.x+(contact.x-pocket.x)*eased)
    wristY=height*(pocket.y+(contact.y-pocket.y)*eased)
    elbowTargetX=width*(elbow.x+(extended.x-elbow.x)*eased)
    elbowTargetY=height*(elbow.y+(extended.y-elbow.y)*eased)
  elseif state=="settling" then
    local duration=config.returnDuration or 0.28
    local phase=clamp(crossbowBow.reloadTime/duration,0,1)
    local eased=phase*phase*(3-2*phase)
    local contact=config.bowContact
    local extended=config.extendedElbow
    wristX=width*(contact.x+(grip.x-contact.x)*eased)
    wristY=height*(contact.y+(grip.y-contact.y)*eased)
    elbowTargetX=width*(extended.x+(elbow.x-extended.x)*eased)
    elbowTargetY=height*(extended.y+(elbow.y-extended.y)*eased)
  elseif state=="projectile" then
    wristX=wristX-width*0.025
    wristY=wristY+height*0.015
  end

  local shoulderX,shoulderY=width*0.02,height*1.14
  local elbowX,elbowY=elbowTargetX,elbowTargetY
  local sleeve=config.sleeve
  local skin=config.skin
  local hand=config.hand
  drawScreenCapsule(shoulderX,shoulderY,elbowX,elbowY,53,sleeve.x,sleeve.y,sleeve.z)
  drawScreenCapsule(elbowX,elbowY,wristX,wristY,31,skin.x,skin.y,skin.z)
  drawScreenCapsule(wristX-width*0.035,wristY+height*0.012,
    wristX+width*0.018,wristY-height*0.012,13,skin.x,skin.y,skin.z)
  fillScreenEllipse(wristX,wristY,34,23,
    screenAngle(wristY-elbowY,wristX-elbowX),hand.x,hand.y,hand.z)
end

local function drawProceduralPlayerCharacter(state)
  local characterTriangles={}
  local character=state or player
  local playerCosYaw=math.cos(character.yaw or freeCamera.playerYaw)
  local playerSinYaw=math.sin(character.yaw or freeCamera.playerYaw)
  local segments,rings=8,5

  local function addEllipsoid(centerX,centerY,centerZ,radiusX,radiusY,radiusZ,red,green,blue,tilt)
    local points={}
    local cosTilt,sinTilt=math.cos(tilt or 0),math.sin(tilt or 0)
    for ring=0,rings do
      local latitude=-math.pi*0.5+math.pi*ring/rings
      local ringRadius=math.cos(latitude)
      for segment=0,segments do
        local longitude=2*math.pi*segment/segments
        local localX=ringRadius*math.cos(longitude)*radiusX
        local localY=math.sin(latitude)*radiusY
        local localZ=ringRadius*math.sin(longitude)*radiusZ
        local tiltedX=localX*cosTilt-localY*sinTilt
        local tiltedY=localX*sinTilt+localY*cosTilt
        points[#points+1]={
          character.x+tiltedX*playerCosYaw+localZ*playerSinYaw,
          character.y+centerY+tiltedY,
          character.z-tiltedX*playerSinYaw+localZ*playerCosYaw,
        }
      end
    end

    for ring=0,rings-1 do
      for segment=0,segments-1 do
        local first=ring*(segments+1)+segment+1
        local second=first+segments+1
        local third=second+1
        local fourth=first+1
        characterTriangles[#characterTriangles+1]={points[first],points[second],points[third],red,green,blue}
        characterTriangles[#characterTriangles+1]={points[first],points[third],points[fourth],red,green,blue}
      end
    end
  end

  addEllipsoid(0,0.68,0,0.27,0.20,0.19,48,78,122)
  addEllipsoid(0,1.08,0,0.32,0.40,0.20,48,135,125)
  addEllipsoid(0,1.45,0,0.10,0.14,0.10,191,137,98)
  addEllipsoid(0,1.70,0,0.19,0.23,0.17,204,151,111)
  addEllipsoid(0,1.86,-0.015,0.20,0.105,0.18,54,38,31)
  addEllipsoid(-0.20,1.70,0,0.045,0.075,0.05,204,151,111)
  addEllipsoid(0.20,1.70,0,0.045,0.075,0.05,204,151,111)
  addEllipsoid(-0.07,1.73,0.153,0.025,0.027,0.021,35,30,27)
  addEllipsoid(0.07,1.73,0.153,0.025,0.027,0.021,35,30,27)
  addEllipsoid(0,1.67,0.17,0.035,0.045,0.035,193,128,91)
  addEllipsoid(0,1.60,0.164,0.055,0.014,0.018,104,55,48)
  addEllipsoid(-0.37,1.12,0,0.13,0.31,0.13,48,135,125,0.20)
  addEllipsoid(0.37,1.12,0,0.13,0.31,0.13,48,135,125,-0.20)
  addEllipsoid(-0.43,0.76,0,0.105,0.22,0.11,190,133,96,0.08)
  addEllipsoid(0.43,0.76,0,0.105,0.22,0.11,190,133,96,-0.08)
  addEllipsoid(-0.44,0.53,0,0.09,0.09,0.09,204,151,111)
  addEllipsoid(0.44,0.53,0,0.09,0.09,0.09,204,151,111)
  addEllipsoid(-0.15,0.39,0,0.14,0.29,0.15,48,78,122,0.05)
  addEllipsoid(0.15,0.39,0,0.14,0.29,0.15,48,78,122,-0.05)
  addEllipsoid(-0.15,0.15,0,0.12,0.20,0.13,43,69,108)
  addEllipsoid(0.15,0.15,0,0.12,0.20,0.13,43,69,108)
  addEllipsoid(-0.15,0.065,0.055,0.14,0.09,0.22,105,63,38)
  addEllipsoid(0.15,0.065,0.055,0.14,0.09,0.22,105,63,38)

  local visibleTriangles={}
  for _,triangle in ipairs(characterTriangles) do
    local projected={}
    local depth=0
    local minX,minY,maxX,maxY=math.huge,math.huge,-math.huge,-math.huge
    local visible=true
    for vertexIndex=1,3 do
      local screenX,screenY,screenZ=project(triangle[vertexIndex][1],triangle[vertexIndex][2],triangle[vertexIndex][3])
      if not screenX then
        visible=false
        break
      end
      projected[vertexIndex]={screenX,screenY}
      minX,minY=math.min(minX,screenX),math.min(minY,screenY)
      maxX,maxY=math.max(maxX,screenX),math.max(maxY,screenY)
      depth=depth+screenZ
    end
    if visible and maxX>=0 and minX<width and maxY>=0 and minY<height and
      maxX-minX>=0.5 and maxY-minY>=0.5 then
      visibleTriangles[#visibleTriangles+1]={points=projected,depth=depth/3,source=triangle}
    end
  end

  table.sort(visibleTriangles,function(a,b) return a.depth>b.depth end)
  for _,entry in ipairs(visibleTriangles) do
    local triangle=entry.source
    local first,second,third=triangle[1],triangle[2],triangle[3]
    local edge1X,edge1Y,edge1Z=second[1]-first[1],second[2]-first[2],second[3]-first[3]
    local edge2X,edge2Y,edge2Z=third[1]-first[1],third[2]-first[2],third[3]-first[3]
    local normalX=edge1Y*edge2Z-edge1Z*edge2Y
    local normalY=edge1Z*edge2X-edge1X*edge2Z
    local normalZ=edge1X*edge2Y-edge1Y*edge2X
    local normalLength=math.sqrt(normalX*normalX+normalY*normalY+normalZ*normalZ)
    local light=0.68
    if normalLength>0 then
      local lightAmount=math.max(0,(-normalX*0.3+normalY*0.7+normalZ*0.6)/normalLength)
      light=light+0.32*lightAmount
    end
    fillProjectedPolygon(entry.points,
      math.floor(triangle[4]*light),
      math.floor(triangle[5]*light),
      math.floor(triangle[6]*light))
  end
end

local function multiplyMatrix4(a,b)
  local result={}
  for column=0,3 do
    for row=0,3 do
      local value=0
      for index=0,3 do
        value=value+a[index*4+row+1]*b[column*4+index+1]
      end
      result[column*4+row+1]=value
    end
  end
  return result
end

local function multiplyQuaternions(a,b)
  return {
    a[4]*b[1]+a[1]*b[4]+a[2]*b[3]-a[3]*b[2],
    a[4]*b[2]-a[1]*b[3]+a[2]*b[4]+a[3]*b[1],
    a[4]*b[3]+a[1]*b[2]-a[2]*b[1]+a[3]*b[4],
    a[4]*b[4]-a[1]*b[1]-a[2]*b[2]-a[3]*b[3],
  }
end

local function eulerQuaternion(rotation)
  local halfX,halfY,halfZ=rotation.x*math.pi/360,rotation.y*math.pi/360,rotation.z*math.pi/360
  local sx,cx=math.sin(halfX),math.cos(halfX)
  local sy,cy=math.sin(halfY),math.cos(halfY)
  local sz,cz=math.sin(halfZ),math.cos(halfZ)
  return {
    sx*cy*cz-cx*sy*sz,
    cx*sy*cz+sx*cy*sz,
    cx*cy*sz-sx*sy*cz,
    cx*cy*cz+sx*sy*sz,
  }
end

local function characterNodeMatrix(node,rotationOverride,positionOffset)
  if node.matrix and not rotationOverride and not positionOffset then return node.matrix end
  local translation=node.translation or {0,0,0}
  if positionOffset then
    translation={
      translation[1]+(positionOffset.x or 0),
      translation[2]+(positionOffset.y or 0),
      translation[3]+(positionOffset.z or 0),
    }
  end
  local rotation=rotationOverride or node.rotation or {0,0,0,1}
  local scale=node.scale or {1,1,1}
  local x,y,z,w=rotation[1],rotation[2],rotation[3],rotation[4]
  local xx,yy,zz=x*x,y*y,z*z
  local xy,xz,yz=x*y,x*z,y*z
  local wx,wy,wz=w*x,w*y,w*z
  return {
    (1-2*(yy+zz))*scale[1],2*(xy+wz)*scale[1],2*(xz-wy)*scale[1],0,
    2*(xy-wz)*scale[2],(1-2*(xx+zz))*scale[2],2*(yz+wx)*scale[2],0,
    2*(xz+wy)*scale[3],2*(yz-wx)*scale[3],(1-2*(xx+yy))*scale[3],0,
    translation[1],translation[2],translation[3],1,
  }
end

local function calculateCharacterJointMatrices(rig,poses,positionOffsets)
  local globalMatrices={}
  local function visit(nodeIndex,parentMatrix)
    local node=rig.nodes[nodeIndex+1]
    if not node then return end
    local baseRotation=node.rotation or {0,0,0,1}
    local delta=poses[nodeIndex+1]
    local rotation=delta and multiplyQuaternions(baseRotation,delta) or nil
    local localMatrix=characterNodeMatrix(node,rotation,
      positionOffsets and positionOffsets[nodeIndex+1])
    local worldMatrix=parentMatrix and multiplyMatrix4(parentMatrix,localMatrix) or localMatrix
    globalMatrices[nodeIndex+1]=worldMatrix
    for _,child in ipairs(node.children or {}) do visit(child,worldMatrix) end
  end
  for _,root in ipairs(rig.sceneRoots) do visit(root,nil) end

  local jointMatrices={}
  for paletteIndex,nodeIndex in ipairs(rig.joints) do
    local jointWorld=globalMatrices[nodeIndex+1]
    if jointWorld then
      jointMatrices[paletteIndex]=multiplyMatrix4(jointWorld,rig.inverseBindMatrices[paletteIndex])
    end
  end
  return jointMatrices,globalMatrices
end

-- Ragdoll skinning: each body part turns (not just slides) with the two
-- physics joints at its ends, so arms and legs bend at the joints.
-- part = { start joint, end joint, reference direction used for twist }
player.ragdollParts={
  pelvis={"pelvis","chest","pelvisRight"},
  chest={"chest","neck","shoulderRight"},
  head={"neck","head","shoulderRight"},
  leftUpperArm={"leftShoulder","leftElbow","chestForward"},
  leftForearm={"leftElbow","leftHand","chestForward"},
  rightUpperArm={"rightShoulder","rightElbow","chestForward"},
  rightForearm={"rightElbow","rightHand","chestForward"},
  leftThigh={"leftHip","leftKnee","pelvisRight"},
  leftShin={"leftKnee","leftFoot","pelvisRight"},
  rightThigh={"rightHip","rightKnee","pelvisRight"},
  rightShin={"rightKnee","rightFoot","pelvisRight"},
}

function player.ragdollTransforms(body)
  local function joint(name,rest)
    local node=body.nodes[body.indices[name]]
    if rest then return {node.restX,node.restY,node.restZ} end
    return {node.x,node.y,node.z}
  end
  local function sub(a,b) return {a[1]-b[1],a[2]-b[2],a[3]-b[3]} end
  local function dot(a,b) return a[1]*b[1]+a[2]*b[2]+a[3]*b[3] end
  local function cross(a,b)
    return {a[2]*b[3]-a[3]*b[2],a[3]*b[1]-a[1]*b[3],a[1]*b[2]-a[2]*b[1]}
  end
  local function normalize(a)
    local l=math.sqrt(dot(a,a))
    if l<1e-6 then return nil end
    return {a[1]/l,a[2]/l,a[3]/l}
  end
  local function references(rest)
    local pelvisRight=sub(joint("rightHip",rest),joint("leftHip",rest))
    local shoulderRight=sub(joint("rightShoulder",rest),joint("leftShoulder",rest))
    local chestUp=sub(joint("neck",rest),joint("chest",rest))
    return {
      pelvisRight=pelvisRight,
      shoulderRight=shoulderRight,
      chestForward=cross(chestUp,shoulderRight),
    }
  end
  -- Orthonormal frame: y along the bone, x from the reference direction.
  local function frame(direction,reference)
    local y=normalize(direction) or {0,1,0}
    local candidates={reference,{1,0,0},{0,0,1}}
    for _,candidate in ipairs(candidates) do
      local x=normalize(sub(candidate,{y[1]*dot(candidate,y),y[2]*dot(candidate,y),y[3]*dot(candidate,y)}))
      if x then return x,y,cross(x,y) end
    end
    return {1,0,0},y,{0,0,1}
  end
  local restReferences,nowReferences=references(true),references(false)
  local transforms={}
  for name,part in pairs(player.ragdollParts) do
    local restStart,restEnd=joint(part[1],true),joint(part[2],true)
    local nowStart,nowEnd=joint(part[1],false),joint(part[2],false)
    local rx,ry,rz=frame(sub(restEnd,restStart),restReferences[part[3]])
    local nx,ny,nz=frame(sub(nowEnd,nowStart),nowReferences[part[3]])
    transforms[name]={rest=restStart,now=nowStart,rx=rx,ry=ry,rz=rz,nx=nx,ny=ny,nz=nz}
  end
  return transforms
end

-- Move a point of the resting body (world space) along with one body part.
function player.ragdollMovePoint(t,x,y,z)
  local px,py,pz=x-t.rest[1],y-t.rest[2],z-t.rest[3]
  local a=t.rx[1]*px+t.rx[2]*py+t.rx[3]*pz
  local b=t.ry[1]*px+t.ry[2]*py+t.ry[3]*pz
  local c=t.rz[1]*px+t.rz[2]*py+t.rz[3]*pz
  return t.now[1]+t.nx[1]*a+t.ny[1]*b+t.nz[1]*c,
    t.now[2]+t.nx[2]*a+t.ny[2]*b+t.nz[2]*c,
    t.now[3]+t.nx[3]*a+t.ny[3]*b+t.nz[3]*c
end

-- Ragdoll joint layout from a model's real joints (bind pose), in body-local
-- metres. names: ragdoll joint -> model joint name. place(x,y,z) converts a
-- model-space point to body-local. headUp lifts the head joint to the head's middle.
function player.ragdollLayoutFromRig(rig,names,place,headUp)
  if not rig then return nil end
  local _,globals=calculateCharacterJointMatrices(rig,{},nil)
  local layout={}
  for ragdollName,modelName in pairs(names) do
    local nodeIndex=rig.nodeByName[modelName]
    local matrix=nodeIndex and globals[nodeIndex+1]
    if matrix then
      local x,y,z=place(matrix[13],matrix[14],matrix[15])
      if ragdollName=="head" then y=y+(headUp or 0) end
      layout[ragdollName]={x=x,y=y,z=z}
      if ragdollName=="leftFoot" or ragdollName=="rightFoot" then layout[ragdollName].radius=0.08 end
    end
  end
  return layout
end

-- Body-local joint layout of the Combine enemy model, for its ragdoll.
function player.combineRagdollLayout()
  local model=player.enemyModel
  local rig,bounds=model.rig,model.bounds
  if not rig or not bounds then return nil end
  if not rig.ragdollLayout then
    local bindBounds=rig.bindBounds or bounds
    local scale=enemy.size/math.max(0.001,bindBounds.maxY-bindBounds.minY)
    local centerX=(bindBounds.minX+bindBounds.maxX)*0.5
    local centerZ=(bindBounds.minZ+bindBounds.maxZ)*0.5
    local b="ValveBiped.Bip01_"
    rig.ragdollLayout=player.ragdollLayoutFromRig(rig,{
      pelvis=b.."Pelvis_01",chest=b.."Spine4_013",neck=b.."Neck1_014",head=b.."Head1_015",
      leftShoulder=b.."L_UpperArm_016",leftElbow=b.."L_Forearm_017",leftHand=b.."L_Hand_018",
      rightShoulder=b.."R_UpperArm_030",rightElbow=b.."R_Forearm_031",rightHand=b.."R_Hand_032",
      leftHip=b.."L_Thigh_02",leftKnee=b.."L_Calf_03",leftFoot=b.."L_Foot_04",
      rightHip=b.."R_Thigh_06",rightKnee=b.."R_Calf_07",rightFoot=b.."R_Foot_08",
    },function(x,y,z)
      return (x-centerX)*scale,(y-bindBounds.minY)*scale,(z-centerZ)*scale
    end,0.12)
  end
  return rig.ragdollLayout
end

function player.drawCombineEnemy(ragdollBody)
  local cullSign=not ragdollBody and player.enemyCullSign or nil
  local model=player.enemyModel
  local mesh,bounds,rig=model.mesh,model.bounds,model.rig
  if not mesh or not bounds or not rig then return end

  local bindBounds=rig.bindBounds or bounds
  local modelHeight=math.max(0.001,bindBounds.maxY-bindBounds.minY)
  local scale=enemy.size/modelHeight
  local centerX=(bindBounds.minX+bindBounds.maxX)*0.5
  local centerZ=(bindBounds.minZ+bindBounds.maxZ)*0.5
  local yaw=ragdollBody and ragdollBody.yaw or enemy.yaw
  local originX=ragdollBody and ragdollBody.originX or enemy.x
  local gait
  if not ragdollBody then
    enemy.gaitTracker=enemy.gaitTracker or {}
    gait=player.gaitAngles(player.trackGait(enemy.gaitTracker,enemy.x,enemy.z))
  end
  local originY=ragdollBody and ragdollBody.originY or enemy.y-enemy.size*0.5+gait.bob
  local originZ=ragdollBody and ragdollBody.originZ or enemy.z
  local cosine,sine=math.cos(yaw),math.sin(yaw)
  local poses={}
  local function setPose(name,rotation)
    local nodeIndex=rig.nodeByName[name]
    if nodeIndex~=nil then poses[nodeIndex+1]=eulerQuaternion(rotation) end
  end
  if not ragdollBody then
    local recoil=enemy.shotFlash>0 and
      math.sin(math.min(1,enemy.shotFlash/0.1)*math.pi) or 0
    -- Walk/run cycle. Combine axes: thigh -z = forward, calf +z bends the knee.
    setPose("ValveBiped.Bip01_L_Thigh_02",{x=0,y=0,z=-gait.leftThigh})
    setPose("ValveBiped.Bip01_R_Thigh_06",{x=0,y=0,z=-gait.rightThigh})
    setPose("ValveBiped.Bip01_L_Calf_03",{x=0,y=0,z=gait.leftKnee})
    setPose("ValveBiped.Bip01_R_Calf_07",{x=0,y=0,z=gait.rightKnee})
    setPose("ValveBiped.Bip01_L_UpperArm_016",{x=-43,y=0,z=16})
    setPose("ValveBiped.Bip01_R_UpperArm_030",{x=-48-recoil*8,y=0,z=-9})
    setPose("ValveBiped.Bip01_L_Forearm_017",{x=-74,y=0,z=-12})
    setPose("ValveBiped.Bip01_R_Forearm_031",{x=-62+recoil*14,y=0,z=0})
    setPose("ValveBiped.Bip01_Spine1_011",{
      x=enemy.moving and -3 or 0,y=math.sin(enemy.animationTime*0.8)*1.5,z=0,
    })
  end
  local jointMatrices,globalMatrices=calculateCharacterJointMatrices(rig,poses,nil)
  local vertexCache={}
  local visibleTriangles={}

  -- Ragdoll: every bone's vertices turn with their body part.
  local transforms=ragdollBody and player.ragdollTransforms(ragdollBody)
  local function partForJoint(name)
    local side=name:find("_L_",1,true) and "left" or
      name:find("_R_",1,true) and "right"
    if name:find("Neck",1,true) or name:find("Head",1,true) then return "head" end
    if name:find("Spine4",1,true) or name:find("Clavicle",1,true) then return "chest" end
    if not side then return "pelvis" end
    if name:find("UpperArm",1,true) then return side.."UpperArm" end
    if name:find("Forearm",1,true) or name:find("Hand",1,true) or name:find("Finger",1,true) or
      name:find("Anim_Attachment",1,true) then return side.."Forearm" end
    if name:find("Thigh",1,true) then return side.."Thigh" end
    if name:find("Calf",1,true) or name:find("Foot",1,true) or name:find("Toe",1,true) then
      return side.."Shin"
    end
    return "pelvis"
  end
  local partByJoint={}
  local function transformForJoint(index)
    local cached=partByJoint[index]
    if cached then return cached end
    local node=rig.nodes[rig.joints[index]+1]
    cached=transforms[partForJoint(node.name or "")] or transforms.pelvis
    partByJoint[index]=cached
    return cached
  end

  local function worldVertex(vertex)
    local cached=vertexCache[vertex]
    if cached then return cached end
    local outX,outY,outZ=0,0,0
    local joints,weights=vertex[4],vertex[5]
    local function place(x,y,z)
      local localX=(x-centerX)*scale
      local localY=(y-bindBounds.minY)*scale
      local localZ=(z-centerZ)*scale
      return originX+localX*cosine+localZ*sine,originY+localY,originZ-localX*sine+localZ*cosine
    end
    if joints and weights then
      for component=1,4 do
        local weight=weights[component]
        local matrix=jointMatrices[joints[component]+1]
        if weight>0 and matrix then
          local wx,wy,wz=place(
            matrix[1]*vertex[1]+matrix[5]*vertex[2]+matrix[9]*vertex[3]+matrix[13],
            matrix[2]*vertex[1]+matrix[6]*vertex[2]+matrix[10]*vertex[3]+matrix[14],
            matrix[3]*vertex[1]+matrix[7]*vertex[2]+matrix[11]*vertex[3]+matrix[15])
          if transforms then
            wx,wy,wz=player.ragdollMovePoint(transformForJoint(joints[component]+1),wx,wy,wz)
          end
          outX,outY,outZ=outX+weight*wx,outY+weight*wy,outZ+weight*wz
        end
      end
    else
      outX,outY,outZ=place(vertex[1],vertex[2],vertex[3])
      if transforms then outX,outY,outZ=player.ragdollMovePoint(transforms.pelvis,outX,outY,outZ) end
    end
    if ragdollBody and ragdollBody.crushed then
      local amount=math.min(1,(ragdollBody.crushTime or 0)/0.1)
      outY=0.02+(outY-0.02)*(1-0.92*amount)
    end
    cached={outX,outY,outZ}
    vertexCache[vertex]=cached
    return cached
  end

  for _,triangle in ipairs(mesh) do
    local projected,depth={},0
    local visible=true
    local minX,minY,maxX,maxY=math.huge,math.huge,-math.huge,-math.huge
    for vertexIndex=1,3 do
      local world=worldVertex(triangle[vertexIndex])
      local x,y,z=project(world[1],world[2],world[3])
      if not x then
        visible=false
        break
      end
      projected[vertexIndex]={x,y}
      minX,minY=math.min(minX,x),math.min(minY,y)
      maxX,maxY=math.max(maxX,x),math.max(maxY,y)
      depth=depth+z
    end
    if visible and cullSign then
      -- skip triangles facing away from the camera (about half of the model)
      local p1,p2,p3=projected[1],projected[2],projected[3]
      local area=(p2[1]-p1[1])*(p3[2]-p1[2])-(p2[2]-p1[2])*(p3[1]-p1[1])
      if area*cullSign<=0 then visible=false end
    end
    if visible and maxX>=0 and minX<width and maxY>=0 and minY<height and
      maxX-minX>=0.5 and maxY-minY>=0.5 then
      visibleTriangles[#visibleTriangles+1]={
        points=projected,depth=depth/3,source=triangle,
      }
    end
  end

  table.sort(visibleTriangles,function(a,b) return a.depth>b.depth end)
  for _,entry in ipairs(visibleTriangles) do
    drawModelTriangle(entry.points,entry.source,model.textures,false,0.8)
  end

  if not ragdollBody and pistolMesh and pistolBounds then
    local handNodeIndex
    for name,nodeIndex in pairs(rig.nodeByName) do
      if name:find("R_Hand",1,true) then
        handNodeIndex=nodeIndex
        break
      end
    end
    local handX,handY,handZ=0.30,1.08,0.18
    local handMatrix=handNodeIndex and globalMatrices[handNodeIndex+1]
    if handMatrix then
      local localX=(handMatrix[13]-centerX)*scale
      local localY=(handMatrix[14]-bindBounds.minY)*scale
      local localZ=(handMatrix[15]-centerZ)*scale
      handX=localX*cosine+localZ*sine
      handY=localY
      handZ=-localX*sine+localZ*cosine
    end

    local config=weaponAnimation.pistol
    local boundsSize={
      pistolBounds.maxX-pistolBounds.minX,
      pistolBounds.maxY-pistolBounds.minY,
      pistolBounds.maxZ-pistolBounds.minZ,
    }
    local centerGunX=(pistolBounds.minX+pistolBounds.maxX)*0.5
    local centerGunY=(pistolBounds.minY+pistolBounds.maxY)*0.5
    local centerGunZ=(pistolBounds.minZ+pistolBounds.maxZ)*0.5
    local maxGunDimension=math.max(boundsSize[1],boundsSize[2],boundsSize[3])
    local gunScale=enemy.size*0.19/math.max(0.001,maxGunDimension)
    local rotation=config.rotation or {x=0,y=0,z=0}
    local radians=math.pi/180
    local ax,ay,az=(rotation.x or 0)*radians,
      (rotation.y or 0)*radians,(rotation.z or 0)*radians
    local cosX,sinX=math.cos(ax),math.sin(ax)
    local cosY,sinY=math.cos(ay),math.sin(ay)
    local cosZ,sinZ=math.cos(az),math.sin(az)
    local gunOffsetZ=enemy.size*0.08
    local function transformGunVertex(vertex)
      local vx,vy,vz=(vertex[1]-centerGunX)*gunScale,
        (vertex[2]-centerGunY)*gunScale,(vertex[3]-centerGunZ)*gunScale
      local ry=vy*cosX-vz*sinX
      local rz=vy*sinX+vz*cosX
      local rx2=vx*cosY+rz*sinY
      local rz2=-vx*sinY+rz*cosY
      local rx=rx2*cosZ-ry*sinZ
      local finalY=rx2*sinZ+ry*cosZ
      local finalX=originX+handX+cosine*rx+sine*(rz2+gunOffsetZ)
      local finalZ=originZ+handZ-sine*rx+cosine*(rz2+gunOffsetZ)
      return {finalX,originY+handY+finalY,finalZ}
    end

    local gunTriangles={}
    for _,triangle in ipairs(pistolMesh) do
      local points,depth,visible={},0,true
      for vertexIndex=1,3 do
        local world=transformGunVertex(triangle[vertexIndex])
        local screenX,screenY,screenDepth=project(world[1],world[2],world[3])
        if not screenX then
          visible=false
          break
        end
        points[vertexIndex]={screenX,screenY}
        depth=depth+screenDepth
      end
      if visible then
        gunTriangles[#gunTriangles+1]={
          points=points,depth=depth/3,source=triangle,
        }
      end
    end
    table.sort(gunTriangles,function(a,b) return a.depth>b.depth end)
    for _,entry in ipairs(gunTriangles) do
      drawModelTriangle(entry.points,entry.source,pistolTextures)
    end

    if enemy.shotFlash>0 then
      local muzzleDistance=enemy.size*0.24
      local muzzleX=originX+handX+math.sin(yaw)*muzzleDistance
      local muzzleY=originY+handY+0.02
      local muzzleZ=originZ+handZ+math.cos(yaw)*muzzleDistance
      drawCube(muzzleX,muzzleY,muzzleZ,0.09,{255,218,87})
    end
  end
end

-- Body-local placement of the male_07 model (mirrored like the freecam body).
function player.male07Placement()
  local rig=characterRig
  local bounds=rig.bindBounds or characterBounds
  local scale=player.standingHeight/math.max(0.001,bounds.maxY-bounds.minY)
  local centerX=(bounds.minX+bounds.maxX)*0.5
  local centerZ=(bounds.minZ+bounds.maxZ)*0.5
  return function(x,y,z)
    return -(x-centerX)*scale,(y-bounds.minY)*scale,(z-centerZ)*scale
  end
end

function player.male07RagdollLayout()
  if not characterRig or not characterBounds then return nil end
  if not characterRig.ragdollLayout then
    characterRig.ragdollLayout=player.ragdollLayoutFromRig(characterRig,{
      pelvis="root.x_01",chest="spine_03.x_04",neck="neck.x_05",head="head.x_06",
      leftShoulder="arm_stretch.l_033",leftElbow="forearm_stretch.l_035",leftHand="hand.l_037",
      rightShoulder="arm_stretch.r_08",rightElbow="forearm_stretch.r_010",rightHand="hand.r_012",
      leftHip="thigh_stretch.l_056",leftKnee="leg_stretch.l_058",leftFoot="foot.l_059",
      rightHip="thigh_stretch.r_062",rightKnee="leg_stretch.r_064",rightFoot="foot.r_065",
    },player.male07Placement(),0.12)
  end
  return characterRig.ragdollLayout
end

function player.drawMale07Ragdoll(body)
  if not characterMesh or not characterRig or not characterBounds then return end
  local rig=characterRig
  local jointMatrices=calculateCharacterJointMatrices(rig,{},nil)
  local place=player.male07Placement()
  local cosine,sine=math.cos(body.yaw),math.sin(body.yaw)
  local transforms=player.ragdollTransforms(body)

  local function partForJoint(name)
    local side=name:find(".l_",1,true) and "left" or
      name:find(".r_",1,true) and "right"
    if name:match("^head") or name:match("^neck") then return "head" end
    if name:match("^spine_03") or name:match("^shoulder") then return "chest" end
    if not side then return "pelvis" end
    if name:match("^arm_") then return side.."UpperArm" end
    if name:match("^forearm") or name:match("^hand") or name:match("^index") or
      name:match("^middle") or name:match("^ring") or name:match("^pinky") or
      name:match("^thumb") then return side.."Forearm" end
    if name:match("^thigh") then return side.."Thigh" end
    if name:match("^leg_") or name:match("^foot") or name:match("^toes") then return side.."Shin" end
    return "pelvis"
  end
  local partByPalette={}
  local function transformForPalette(paletteIndex)
    local cached=partByPalette[paletteIndex]
    if cached then return cached end
    local node=rig.nodes[rig.joints[paletteIndex]+1]
    cached=transforms[partForJoint(node.name or "")] or transforms.pelvis
    partByPalette[paletteIndex]=cached
    return cached
  end

  local vertexCache={}
  local function worldVertex(vertex)
    local cached=vertexCache[vertex]
    if cached then return cached end
    local outX,outY,outZ=0,0,0
    local joints,weights=vertex[4],vertex[5]
    if joints and weights then
      for component=1,4 do
        local weight=weights[component]
        local paletteIndex=joints[component]+1
        local matrix=jointMatrices[paletteIndex]
        if weight>0 and matrix then
          -- resting (bind pose) position of this vertex in the world
          local x=matrix[1]*vertex[1]+matrix[5]*vertex[2]+matrix[9]*vertex[3]+matrix[13]
          local y=matrix[2]*vertex[1]+matrix[6]*vertex[2]+matrix[10]*vertex[3]+matrix[14]
          local z=matrix[3]*vertex[1]+matrix[7]*vertex[2]+matrix[11]*vertex[3]+matrix[15]
          local localX,localY,localZ=place(x,y,z)
          local restX=body.originX+localX*cosine+localZ*sine
          local restY=body.originY+localY
          local restZ=body.originZ-localX*sine+localZ*cosine
          -- then carried along by that bone's body part
          local wx,wy,wz=player.ragdollMovePoint(transformForPalette(paletteIndex),restX,restY,restZ)
          outX,outY,outZ=outX+weight*wx,outY+weight*wy,outZ+weight*wz
        end
      end
    else
      local localX,localY,localZ=place(vertex[1],vertex[2],vertex[3])
      outX,outY,outZ=player.ragdollMovePoint(transforms.pelvis,
        body.originX+localX*cosine+localZ*sine,body.originY+localY,
        body.originZ-localX*sine+localZ*cosine)
    end
    if body.crushed then
      -- crushed: squash the body flat against the ground
      local amount=math.min(1,(body.crushTime or 0)/0.1)
      outY=0.02+(outY-0.02)*(1-0.92*amount)
    end
    cached={outX,outY,outZ}
    vertexCache[vertex]=cached
    return cached
  end

  local visibleTriangles={}
  for _,triangle in ipairs(characterMesh) do
    local projected,depth={},0
    local visible=true
    for vertexIndex=1,3 do
      local world=worldVertex(triangle[vertexIndex])
      local screenX,screenY,screenDepth=project(world[1],world[2],world[3])
      if not screenX then
        visible=false
        break
      end
      projected[vertexIndex]={screenX,screenY}
      depth=depth+screenDepth
    end
    if visible then
      visibleTriangles[#visibleTriangles+1]={
        points=projected,depth=depth/3,source=triangle,
      }
    end
  end

  table.sort(visibleTriangles,function(a,b) return a.depth>b.depth end)
  for _,entry in ipairs(visibleTriangles) do
    drawModelTriangle(entry.points,entry.source,characterTextures,false,0.8)
  end
end

local characterArmAnimation={}

function characterArmAnimation.blendArmPose(fromPose,toPose,amount)
  local function blendJoint(fromJoint,toJoint)
    return {
      x=fromJoint.x+(toJoint.x-fromJoint.x)*amount,
      y=fromJoint.y+(toJoint.y-fromJoint.y)*amount,
      z=fromJoint.z+(toJoint.z-fromJoint.z)*amount,
    }
  end
  return {
    upper=blendJoint(fromPose.upper,toPose.upper),
    forearm=blendJoint(fromPose.forearm,toPose.forearm),
  }
end

function characterArmAnimation.sampleArmPose(frames,phase)
  if phase<=frames[1].at then
    return {upper=frames[1].upper,forearm=frames[1].forearm}
  end
  for index=2,#frames do
    local previous,current=frames[index-1],frames[index]
    if phase<=current.at then
      local amount=(phase-previous.at)/math.max(0.001,current.at-previous.at)
      return characterArmAnimation.blendArmPose(previous,current,amount)
    end
  end
  local last=frames[#frames]
  return {upper=last.upper,forearm=last.forearm}
end

-- heldWeapon/heldBow default to the local player; freecam/multiplayer bodies pass their own.
function characterArmAnimation.getWeaponPoses(config,swingPhase,heldWeapon,heldBow)
  local w=heldWeapon or weapon
  local bow=heldBow or crossbowBow
  local neutral={upper={x=0,y=0,z=0},forearm={x=0,y=0,z=0}}
  local right={upper=neutral.upper,forearm=neutral.forearm}
  local left={upper=neutral.upper,forearm=neutral.forearm}
  local reloading=false

  if not w.equipped then
    return right,left
  elseif w.mode=="crowbar" then
    right=config.weaponHold.crowbar.right
    if w.swinging and swingPhase then
      right=characterArmAnimation.sampleArmPose(config.crowbarSwing,swingPhase)
    end
  elseif w.mode=="pistol" then
    right=config.weaponHold.pistol.right
  elseif w.mode=="portalgun" then
    -- two hands: left on the blue handle, right on the orange handle
    local hold=config.weaponHold.portalgun or config.weaponHold.pistol
    right=hold.right
    if hold.left then left=hold.left end
    if w.reloadStage>0 then
      reloading=true
      local stage=w.reloadStage==1 and "stage1" or "stage2"
      local duration=w.reloadStage==1 and w.reload1Duration or w.reload2Duration
      left=characterArmAnimation.sampleArmPose(config.pistolReload[stage],
        clamp(w.reloadTime/math.max(duration,0.001),0,1))
    end
  elseif w.mode=="crossbow" then
    right=config.weaponHold.crossbow.right
    left=config.weaponHold.crossbow.left
    if bow.state=="reloading" then
      reloading=true
      left=characterArmAnimation.sampleArmPose(config.crossbowReload,
        clamp(bow.reloadTime/
          math.max(weaponAnimation.crossbow.bow.reloadDuration,0.001),0,1))
    elseif bow.state=="projectile" or bow.state=="empty" then
      left=config.weaponHold.crossbowEmpty.left
    end
  end

  local equip=config.equip
  if w.equipped and not reloading and w.equipAnimationTime<equip.duration then
    local progress=clamp(w.equipAnimationTime/math.max(equip.duration,0.001),0,1)
    progress=progress*progress*(3-2*progress)
    right=characterArmAnimation.blendArmPose(equip.right,right,progress)
    left=characterArmAnimation.blendArmPose(equip.left,left,progress)
  end
  return right,left
end

-- Walk / run cycle driven by how far a body really moved, so feet don't slide.
-- tracker: any table kept per body (stores last position, phase, speed).
function player.trackGait(tracker,x,z)
  local now=SDL.SDL_GetTicks()/1000
  local dt=tracker.time and (now-tracker.time) or 0
  tracker.time=now
  tracker.lastDt=(dt>0 and dt<=0.25) and dt or 0
  if dt<=0 or dt>0.25 or not tracker.x then
    tracker.x,tracker.z=x,z
    return tracker
  end
  local dx,dz=x-tracker.x,z-tracker.z
  tracker.x,tracker.z=x,z
  local distance=math.sqrt(dx*dx+dz*dz)
  if distance>1 then distance=0 end -- teleported (respawn, spawn command)
  local ease=math.min(1,dt*10)
  tracker.speed=(tracker.speed or 0)+(distance/dt-(tracker.speed or 0))*ease
  local speed=tracker.speed
  local targetAmount=speed<0.15 and 0 or math.min(1,speed/1.2)
  local targetRun=clamp((speed-4.5)/2.5,0,1)
  tracker.amount=(tracker.amount or 0)+(targetAmount-(tracker.amount or 0))*math.min(1,dt*8)
  tracker.run=(tracker.run or 0)+(targetRun-(tracker.run or 0))*math.min(1,dt*6)
  local stride=1.5+0.9*tracker.run -- metres per full cycle (two steps)
  tracker.phase=((tracker.phase or 0)+distance/stride*math.pi*2)%(math.pi*2)
  return tracker
end

-- Joint angles (degrees, "forward"/"bend" positive) for the current cycle.
function player.gaitAngles(tracker)
  local phase,amount,run=tracker.phase or 0,tracker.amount or 0,tracker.run or 0
  local thighSwing=(32+20*run)*amount
  local kneeSwing=(32+48*run)*amount
  local kneeBase=4*amount+8*run
  local armSwing=(16+24*run)*amount
  local function leg(p)
    -- the knee bends while that leg swings forward
    return thighSwing*math.sin(p),kneeSwing*math.max(0,math.cos(p))+kneeBase
  end
  local leftThigh,leftKnee=leg(phase)
  local rightThigh,rightKnee=leg(phase+math.pi)
  return {
    leftThigh=leftThigh,leftKnee=leftKnee,rightThigh=rightThigh,rightKnee=rightKnee,
    leftArm=-armSwing*math.sin(phase),rightArm=armSwing*math.sin(phase),
    elbow=(10+65*run)*amount,
    bob=0, -- no up-and-down bounce while walking/running
    amountRun=run*amount,
  }
end

local function drawRiggedPlayerCharacter(state)
  local cullSign=player.playerCullSign -- which way front faces wind on screen
  if not characterMesh or not characterBounds or not characterRig then
    drawProceduralPlayerCharacter(state)
    return
  end

  local rig=characterRig
  local config=characterAnimation
  local poses={}
  local positionOffsets={}
  local function pose(jointName,rotation)
    local nodeIndex=rig.nodeByName[jointName]
    if nodeIndex~=nil then poses[nodeIndex+1]=eulerQuaternion(rotation) end
  end
  local function position(jointName,offset)
    local nodeIndex=rig.nodeByName[jointName]
    if nodeIndex~=nil and offset then positionOffsets[nodeIndex+1]=offset end
  end
  -- Walk/run cycle. male_07 axes: left thigh -z = forward, right thigh +z =
  -- forward; left knee +z bends, right knee -z bends.
  local tracker
  if state then
    player.remoteGait=player.remoteGait or {}
    tracker=player.remoteGait[state.id or "remote"] or {}
    player.remoteGait[state.id or "remote"]=tracker
  else
    player.gaitTracker=player.gaitTracker or {}
    tracker=player.gaitTracker
  end
  player.trackGait(tracker,(state and state.x) or player.x,(state and state.z) or player.z)
  if not state and player.footstepInterval and player.footstepCount then
    -- Lock the legs to the footstep sounds: a foot lands exactly when a step
    -- plays (footstep1 = left foot, footstep2 = right foot).
    local progress=clamp(1-player.footstepTimer/math.max(player.footstepInterval,0.01),0,1)
    tracker.phase=math.pi*0.5+math.pi*((player.footstepCount-1)+progress)
  end
  local gait=player.gaitAngles(tracker)

  -- Crouch and jump blend on top of the walk cycle (nothing freezes: you can
  -- crouch-walk, and legs tuck in the air). Other players: jump is detected
  -- from their height above the ground; crouch isn't sent over the network.
  local crouching,airborne
  if state then
    crouching=false
    airborne=(state.y or 0)-supportHeight(state.x,state.z)>0.08
  else
    crouching=player.crouching and true or false
    airborne=not player.grounded
  end
  local blendDt=tracker.lastDt or 0
  tracker.crouch=(tracker.crouch or 0)+((crouching and 1 or 0)-(tracker.crouch or 0))*math.min(1,blendDt*10)
  tracker.air=(tracker.air or 0)+((airborne and 1 or 0)-(tracker.air or 0))*math.min(1,blendDt*12)
  local crouch,air=tracker.crouch,tracker.air
  local walk=1-air
  local standJump=air*(1-crouch)
  -- Crouch: deep knees, left foot a little ahead, upper body leans forward.
  -- Jump: legs mostly straight, right leg a bit ahead. A running jump keeps
  -- the running stride (the walk swing is not removed in the air).
  local leftThigh=gait.leftThigh*(1-0.4*crouch)+84*crouch+8*standJump
  local rightThigh=gait.rightThigh*(1-0.4*crouch)+76*crouch+24*standJump
  local leftKnee=gait.leftKnee*(1-0.5*air)+108*crouch+18*standJump
  local rightKnee=gait.rightKnee*(1-0.5*air)+112*crouch+40*standJump
  -- male_07 axes: left thigh -z = forward, right thigh +z = forward;
  -- left knee +z bends, right knee -z bends; spine_01 +x leans forward.
  pose("thigh_stretch.l_056",{x=0,y=0,z=-math.min(100,leftThigh)})
  pose("thigh_stretch.r_062",{x=0,y=0,z=math.min(100,rightThigh)})
  pose("leg_stretch.l_058",{x=0,y=0,z=math.min(135,leftKnee)})
  pose("leg_stretch.r_064",{x=0,y=0,z=-math.min(135,rightKnee)})
  pose("spine_01.x_02",{x=28*crouch+8*gait.amountRun,y=0,z=0})
  local bodyOffsetY=0 -- the crouch drop is added once the feet are measured

  local bodyArms=config.bodyArms
  local rightBodyRotation=bodyArms.rotation.right
  local leftBodyRotation=bodyArms.rotation.left
  -- Whose weapon this body holds: the local player, or a multiplayer player's
  -- weapon from the network (hold pose only, no swing/reload for them yet).
  local heldWeapon,heldBow=weapon,crossbowBow
  if state then
    local mode=state.weapon or "none"
    heldWeapon={equipped=mode~="none",mode=mode,swinging=false,reloadStage=0,
      reloadTime=0,reload1Duration=1,reload2Duration=1,equipAnimationTime=99}
    heldBow={state="attached",reloadTime=0}
  end
  local characterSwing
  if not state and weapon.swinging then
    local animation=weapon.swingAnimation or weaponAnimation.swing1
    characterSwing=math.sin(clamp(weapon.swingTime/math.max(animation.duration,0.001),0,1)*math.pi)
  end
  -- Freecam has its own arm poses (forward-bending); first person keeps weaponHold etc.
  local rightPose,leftPose=characterArmAnimation.getWeaponPoses(config.freecamPoses or config,characterSwing,
    heldWeapon,heldBow)
  -- A free (empty) arm hangs relaxed at the side (not the model's A-pose:
  -- x -38 lowers it) and swings opposite to the legs. Left arm -z = forward,
  -- right arm +z = forward; forearms bend the same way. In the air the arms
  -- lift out for balance; crouching brings them forward a little.
  local function isFree(armPose)
    local u,f=armPose.upper,armPose.forearm
    return u.x==0 and u.y==0 and u.z==0 and f.x==0 and f.y==0 and f.z==0
  end
  local idleArmX=-38+28*air
  local armForward=15*crouch
  local elbowBend=gait.elbow*walk+8+20*crouch
  if isFree(rightPose) then
    rightPose={upper={x=idleArmX,y=0,z=gait.rightArm*walk+armForward},
      forearm={x=0,y=0,z=elbowBend}}
  end
  if isFree(leftPose) then
    leftPose={upper={x=idleArmX,y=0,z=-(gait.leftArm*walk+armForward)},
      forearm={x=0,y=0,z=-elbowBend}}
  end
  pose("arm_stretch.r_08",{
    x=rightPose.upper.x+(rightBodyRotation.x or 0),
    y=rightPose.upper.y+(rightBodyRotation.y or 0),
    z=rightPose.upper.z+(rightBodyRotation.z or 0),
  })
  position("arm_stretch.r_08",bodyArms.position.right)
  pose("forearm_stretch.r_010",rightPose.forearm)
  pose("arm_stretch.l_033",{
    x=leftPose.upper.x+(leftBodyRotation.x or 0),
    y=leftPose.upper.y+(leftBodyRotation.y or 0),
    z=leftPose.upper.z+(leftBodyRotation.z or 0),
  })
  position("arm_stretch.l_033",bodyArms.position.left)
  pose("forearm_stretch.l_035",leftPose.forearm)
  local jointMatrices,globalMatrices=calculateCharacterJointMatrices(rig,poses,positionOffsets)
  -- Bent legs are shorter: drop the body by the lower foot's rise so the
  -- feet stay planted (not while in the air).
  -- Measured once from the still crouch pose (not every frame, so walking
  -- never moves the body up and down), then blended by how crouched we are.
  if not rig.crouchDrop then
    local function footY(list)
      local crouchPoses={}
      for name,rotation in pairs(list) do
        crouchPoses[rig.nodeByName[name]+1]=eulerQuaternion(rotation)
      end
      local _,globals=calculateCharacterJointMatrices(rig,crouchPoses,nil)
      return globals[rig.nodeByName["foot.l_059"]+1][14],globals[rig.nodeByName["foot.r_065"]+1][14]
    end
    local bindLeft,bindRight=footY({})
    local crouchLeft,crouchRight=footY({
      ["thigh_stretch.l_056"]={x=0,y=0,z=-84},["thigh_stretch.r_062"]={x=0,y=0,z=76},
      ["leg_stretch.l_058"]={x=0,y=0,z=108},["leg_stretch.r_064"]={x=0,y=0,z=-112},
    })
    rig.crouchDrop=math.max(0,math.min(crouchLeft-bindLeft,crouchRight-bindRight))
  end
  do
    local bounds=rig.bindBounds or characterBounds
    local footScale=((state and state.height) or player.standingHeight or 1.8)/
      math.max(0.001,bounds.maxY-bounds.minY)
    bodyOffsetY=bodyOffsetY-rig.crouchDrop*footScale*crouch*(1-air)
  end

  local bindBounds=rig.bindBounds or characterBounds
  local minY=bindBounds.minY
  local centerX=(bindBounds.minX+bindBounds.maxX)*0.5
  local centerZ=(bindBounds.minZ+bindBounds.maxZ)*0.5
  local modelHeight=math.max(0.001,bindBounds.maxY-bindBounds.minY)
  local scale=((state and state.height) or player.standingHeight or 1.8)/modelHeight
  local yaw=(state and state.yaw) or freeCamera.playerYaw
  local cosYaw,sinYaw=math.cos(yaw),math.sin(yaw)
  local vertexCache={}
  local visibleTriangles={}
  local function skinnedWorldVertex(vertex)
    local cached=vertexCache[vertex]
    if cached then return cached end
    local x,y,z=0,0,0
    local joints,weights=vertex[4],vertex[5]
    if joints and weights then
      for component=1,4 do
        local weight=weights[component]
        local matrix=jointMatrices[joints[component]+1]
        if weight>0 and matrix then
          x=x+weight*(matrix[1]*vertex[1]+matrix[5]*vertex[2]+matrix[9]*vertex[3]+matrix[13])
          y=y+weight*(matrix[2]*vertex[1]+matrix[6]*vertex[2]+matrix[10]*vertex[3]+matrix[14])
          z=z+weight*(matrix[3]*vertex[1]+matrix[7]*vertex[2]+matrix[11]*vertex[3]+matrix[15])
        end
      end
    else
      x,y,z=vertex[1],vertex[2],vertex[3]
    end
    -- Mirror X: the model file is right-handed, the engine left-handed, so without
    -- this the body is mirrored (right arm on the left side).
    local localX=-(x-centerX)*scale
    local localY=(y-minY)*scale
    local localZ=(z-centerZ)*scale
    cached={
      (state and state.x or player.x)+localX*cosYaw+localZ*sinYaw,
      (state and state.y or player.y)+localY+bodyOffsetY,
      (state and state.z or player.z)-localX*sinYaw+localZ*cosYaw,
    }
    vertexCache[vertex]=cached
    return cached
  end

  for _,triangle in ipairs(characterMesh) do
    local projected,depth={},0
    local minX,minY,maxX,maxY=math.huge,math.huge,-math.huge,-math.huge
    local visible=true
    for vertexIndex=1,3 do
      local world=skinnedWorldVertex(triangle[vertexIndex])
      local x,y,z=project(world[1],world[2],world[3])
      if not x then
        visible=false
        break
      end
      projected[vertexIndex]={x,y}
      minX,minY=math.min(minX,x),math.min(minY,y)
      maxX,maxY=math.max(maxX,x),math.max(maxY,y)
      depth=depth+z
    end
    if visible and cullSign then
      -- skip triangles facing away from the camera (about half of the model)
      local p1,p2,p3=projected[1],projected[2],projected[3]
      local area=(p2[1]-p1[1])*(p3[2]-p1[2])-(p2[2]-p1[2])*(p3[1]-p1[1])
      if area*cullSign<=0 then visible=false end
    end
    if visible and maxX>=0 and minX<width and maxY>=0 and minY<height and
      maxX-minX>=0.5 and maxY-minY>=0.5 then
      visibleTriangles[#visibleTriangles+1]={
        points=projected,
        depth=depth/3,
        source=triangle,
      }
    end
  end
  -- Held weapon in the right hand.
  local grips=config.freecamPoses and config.freecamPoses.weapons
  local grip=grips and heldWeapon.equipped and grips[heldWeapon.mode]
  local handNode=rig.nodeByName["hand.r_012"]
  if grip and handNode and globalMatrices[handNode+1] and
    rig.rightHandAnchors and #rig.rightHandAnchors>0 then
    local parts={}
    if heldWeapon.mode=="crowbar" then
      parts[1]={mesh=crowbarMesh,bounds=crowbarBounds,textures=crowbarTextures,preserve=true}
    elseif heldWeapon.mode=="pistol" then
      parts[1]={mesh=pistolMesh,bounds=pistolBounds,textures=pistolTextures}
    elseif heldWeapon.mode=="portalgun" then
      parts[1]={mesh=player.portalGun.mesh,bounds=player.portalGun.bounds,
        textures=player.portalGun.textures}
    elseif heldWeapon.mode=="crossbow" then
      local crossbowConfig=weaponAnimation.crossbow
      parts[1]={mesh=crossbowMesh,bounds=crossbowBounds,textures=crossbowTextures,
        gamma=crossbowConfig.materialGamma}
      if heldBow.state~="projectile" and heldBow.state~="empty" and heldBow.state~="reloading" then
        parts[2]={mesh=bowMesh,bounds=bowBounds,textures=bowTextures,part=crossbowConfig.bow,
          gamma=crossbowConfig.bow.materialGamma or crossbowConfig.materialGamma}
      end
    end
    local mainPart=parts[1]
    if mainPart and mainPart.mesh and mainPart.bounds then
      local b=mainPart.bounds
      local centerWX,centerWY,centerWZ=(b.minX+b.maxX)*0.5,(b.minY+b.maxY)*0.5,(b.minZ+b.maxZ)*0.5
      local unit=grip.length/math.max(b.maxX-b.minX,b.maxY-b.minY,b.maxZ-b.minZ)
      -- Palm position in the world.
      local handX,handY,handZ=0,0,0
      for _,vertex in ipairs(rig.rightHandAnchors) do
        local p=skinnedWorldVertex(vertex)
        handX,handY,handZ=handX+p[1],handY+p[2],handZ+p[3]
      end
      local anchorCount=#rig.rightHandAnchors
      handX,handY,handZ=handX/anchorCount,handY/anchorCount,handZ/anchorCount
      -- Hand rotation now vs. in its hold pose: the weapon turns with the hand.
      local function basis(m)
        local function unitVector(a,b2,c)
          local l=math.sqrt(a*a+b2*b2+c*c)
          if l<1e-9 then l=1 end
          return {a/l,b2/l,c/l}
        end
        return {unitVector(m[1],m[2],m[3]),unitVector(m[5],m[6],m[7]),unitVector(m[9],m[10],m[11])}
      end
      local nowBasis=basis(globalMatrices[handNode+1])
      rig.freecamHoldBasis=rig.freecamHoldBasis or {}
      local holdBasis=rig.freecamHoldBasis[heldWeapon.mode]
      if not holdBasis then
        local holdPose=(config.freecamPoses.weaponHold[heldWeapon.mode] or
          config.freecamPoses.weaponHold.pistol).right
        local holdPoses,holdOffsets={},{}
        local armNode=rig.nodeByName["arm_stretch.r_08"]
        local forearmNode=rig.nodeByName["forearm_stretch.r_010"]
        if armNode then
          holdPoses[armNode+1]=eulerQuaternion({
            x=holdPose.upper.x+(rightBodyRotation.x or 0),
            y=holdPose.upper.y+(rightBodyRotation.y or 0),
            z=holdPose.upper.z+(rightBodyRotation.z or 0),
          })
          holdOffsets[armNode+1]=bodyArms.position.right
        end
        if forearmNode then holdPoses[forearmNode+1]=eulerQuaternion(holdPose.forearm) end
        local _,holdGlobals=calculateCharacterJointMatrices(rig,holdPoses,holdOffsets)
        holdBasis=basis(holdGlobals[handNode+1])
        rig.freecamHoldBasis[heldWeapon.mode]=holdBasis
      end
      local radians=math.pi/180
      local function rotator(rotation)
        local ax,ay,az=rotation.x*radians,rotation.y*radians,rotation.z*radians
        local cX,sX,cY,sY,cZ,sZ=math.cos(ax),math.sin(ax),math.cos(ay),math.sin(ay),math.cos(az),math.sin(az)
        return function(x,y,z)
          local ry=y*cX-z*sX
          local rz=y*sX+z*cX
          local rx2=x*cY+rz*sY
          local rz2=-x*sY+rz*cY
          return rx2*cZ-ry*sZ,rx2*sZ+ry*cZ,rz2
        end
      end
      local rotateWeapon=rotator(grip.rotation)
      local gripX,gripY,gripZ=grip.grip.x*grip.length,grip.grip.y*grip.length,grip.grip.z*grip.length
      local function weaponPointToWorld(x,y,z)
        local rx,ry,rz=rotateWeapon(x*unit,y*unit,z*unit)
        if grip.flipZ then rz=-rz end
        local px,py,pz=rx-gripX,ry-gripY,rz-gripZ
        -- weapon frame (x right, y up, z forward) -> world, facing the body's way
        local ux=cosYaw*px+sinYaw*pz
        local uz=-sinYaw*px+cosYaw*pz
        -- world -> model space (undo yaw, undo mirror)
        local lx=ux*cosYaw-uz*sinYaw
        local lz=ux*sinYaw+uz*cosYaw
        local mx,my,mz=-lx,py,lz
        -- apply hand rotation change: now * hold^T
        local h1,h2,h3=holdBasis[1],holdBasis[2],holdBasis[3]
        local a1=h1[1]*mx+h1[2]*my+h1[3]*mz
        local a2=h2[1]*mx+h2[2]*my+h2[3]*mz
        local a3=h3[1]*mx+h3[2]*my+h3[3]*mz
        local n1,n2,n3=nowBasis[1],nowBasis[2],nowBasis[3]
        local vx=n1[1]*a1+n2[1]*a2+n3[1]*a3
        local vy=n1[2]*a1+n2[2]*a2+n3[2]*a3
        local vz=n1[3]*a1+n2[3]*a2+n3[3]*a3
        -- model space -> world (mirror, yaw) and place at the palm
        return handX-vx*cosYaw+vz*sinYaw,handY+vy,handZ+vx*sinYaw+vz*cosYaw
      end
      -- Portal gun: held with both hands like in first person. The blue handle
      -- sits in the left palm, the orange one in the right palm, barrel forward.
      local gun=player.portalGun
      if heldWeapon.mode=="portalgun" and gun.blueHandle and rig.leftHandAnchors and
        #rig.leftHandAnchors>0 then
        local leftX,leftY,leftZ=0,0,0
        for _,vertex in ipairs(rig.leftHandAnchors) do
          local p=skinnedWorldVertex(vertex)
          leftX,leftY,leftZ=leftX+p[1],leftY+p[2],leftZ+p[3]
        end
        local leftCount=#rig.leftHandAnchors
        leftX,leftY,leftZ=leftX/leftCount,leftY/leftCount,leftZ/leftCount
        local function normalize(x,y,z)
          local l=math.sqrt(x*x+y*y+z*z)
          if l<1e-6 then return 0,0,0,0 end
          return x/l,y/l,z/l,l
        end
        local function cross(ax,ay,az,bx,by,bz) return ay*bz-az*by,az*bx-ax*bz,ax*by-ay*bx end
        local blue,orange=gun.blueHandle,gun.orangeHandle
        -- gun model axes: handle line (blue -> orange), barrel (-x), and up
        local e1x,e1y,e1z,modelGap=normalize(orange[1]-blue[1],orange[2]-blue[2],orange[3]-blue[3])
        local d=-e1x
        local e2x,e2y,e2z=normalize(-1-d*e1x,-d*e1y,-d*e1z)
        local e3x,e3y,e3z=cross(e1x,e1y,e1z,e2x,e2y,e2z)
        -- world axes: left palm -> right palm, body forward, and up
        local E1x,E1y,E1z,handGap=normalize(handX-leftX,handY-leftY,handZ-leftZ)
        local fx,fz=sinYaw,cosYaw
        local df=fx*E1x+fz*E1z
        local E2x,E2y,E2z=normalize(fx-df*E1x,-df*E1y,fz-df*E1z)
        -- (world "up" is E2 x E1: the engine shows models mirrored, see mirrorX)
        local E3x,E3y,E3z=cross(E2x,E2y,E2z,E1x,E1y,E1z)
        local gunScale=handGap/math.max(modelGap,1e-6)
        if handGap>0.05 and modelGap>0 then
          weaponPointToWorld=function(x,y,z)
            local mx,my,mz=x+centerWX-blue[1],y+centerWY-blue[2],z+centerWZ-blue[3]
            local a=(mx*e1x+my*e1y+mz*e1z)*gunScale
            local b=(mx*e2x+my*e2y+mz*e2z)*gunScale
            local c=(mx*e3x+my*e3y+mz*e3z)*gunScale
            return leftX+E1x*a+E2x*b+E3x*c,leftY+E1y*a+E2y*b+E3y*c,leftZ+E1z*a+E2z*b+E3z*c
          end
        end
      end
      for _,part in ipairs(parts) do
        if part.mesh and part.bounds then
          local pb=part.bounds
          local partCX,partCY,partCZ=(pb.minX+pb.maxX)*0.5,(pb.minY+pb.maxY)*0.5,(pb.minZ+pb.maxZ)*0.5
          local partConfig=part.part
          local rotatePart=partConfig and rotator(partConfig.rotation or {x=0,y=0,z=0})
          local partScale=partConfig and (partConfig.scale or 1) or 1
          for _,triangle in ipairs(part.mesh) do
            local projected,depth,visible={},0,true
            for vertexIndex=1,3 do
              local vertex=triangle[vertexIndex]
              local x,y,z
              if partConfig then
                x,y,z=rotatePart((vertex[1]-partCX)*partScale,(vertex[2]-partCY)*partScale,
                  (vertex[3]-partCZ)*partScale)
                x,y,z=x+partConfig.position.x,y+partConfig.position.y,z+partConfig.position.z
              else
                x,y,z=vertex[1]-centerWX,vertex[2]-centerWY,vertex[3]-centerWZ
              end
              local wx,wy,wz=weaponPointToWorld(x,y,z)
              local sx,sy,sz=project(wx,wy,wz)
              if not sx then
                visible=false
                break
              end
              projected[vertexIndex]={sx,sy}
              depth=depth+sz
            end
            if visible then
              visibleTriangles[#visibleTriangles+1]={
                points=projected,depth=depth/3,source=triangle,
                weapon=true,textures=part.textures,preserve=part.preserve,gamma=part.gamma,
              }
            end
          end
        end
      end
    end
  end

  table.sort(visibleTriangles,function(a,b) return a.depth>b.depth end)
  for _,entry in ipairs(visibleTriangles) do
    if entry.weapon then
      drawModelTriangle(entry.points,entry.source,entry.textures,entry.preserve or false,entry.gamma)
    else
      drawModelTriangle(entry.points,entry.source,characterTextures,false,0.8)
    end
  end
end

local function prepareFirstPersonMale07Arms(swingPhase,animation)
  if not characterMesh or not characterRig or not characterBounds or
    not characterRig.firstPersonArmTriangles then
    return nil
  end

  local rig=characterRig
  local config=characterAnimation
  local poses={}
  local positionOffsets={}
  local function pose(jointName,rotation)
    local nodeIndex=rig.nodeByName[jointName]
    if nodeIndex~=nil then poses[nodeIndex+1]=eulerQuaternion(rotation) end
  end
  local function position(jointName,offset)
    local nodeIndex=rig.nodeByName[jointName]
    if nodeIndex~=nil and offset then positionOffsets[nodeIndex+1]=offset end
  end

  local walkConfig=(config.firstPerson and config.firstPerson.walk) or {}
  local walkPhase=characterAnimationClock*config.walkRate
  local stride=math.sin(walkPhase)*characterMovement
  local gait=(walkConfig.armSwing or config.armSwing)*stride
  local forearmGait=(walkConfig.forearmSwing or 0)*stride
  local rightPose,leftPose=characterArmAnimation.getWeaponPoses(config,swingPhase)

  local function buildArmPoses(gait,forearmGait)
  poses={}
  positionOffsets={}
  pose("arm_stretch.r_08",{
    x=rightPose.upper.x-gait+
      ((config.armRotation and config.armRotation.right and config.armRotation.right.x) or 0),
    y=rightPose.upper.y+((config.armRotation and config.armRotation.right and config.armRotation.right.y) or 0),
    z=rightPose.upper.z+((config.armRotation and config.armRotation.right and config.armRotation.right.z) or 0),
  })
  position("arm_stretch.r_08",config.armPosition and config.armPosition.right)
  pose("forearm_stretch.r_010",{
    x=rightPose.forearm.x-forearmGait,
    y=rightPose.forearm.y,z=rightPose.forearm.z,
  })
  pose("arm_stretch.l_033",{
    x=leftPose.upper.x+gait+
      ((config.armRotation and config.armRotation.left and config.armRotation.left.x) or 0),
    y=leftPose.upper.y+((config.armRotation and config.armRotation.left and config.armRotation.left.y) or 0),
    z=leftPose.upper.z+((config.armRotation and config.armRotation.left and config.armRotation.left.z) or 0),
  })
  position("arm_stretch.l_033",config.armPosition and config.armPosition.left)
  pose("forearm_stretch.l_035",{
    x=leftPose.forearm.x+forearmGait,
    y=leftPose.forearm.y,z=leftPose.forearm.z,
  })
  return calculateCharacterJointMatrices(rig,poses,positionOffsets)
  end

  local jointMatrices=buildArmPoses(gait,forearmGait)
  local restJointMatrices=rig.rightHandAnchors and #rig.rightHandAnchors>0 and
    characterMovement>0 and buildArmPoses(0,0) or nil
  local bounds=rig.bindBounds or characterBounds
  local modelHeight=math.max(0.001,bounds.maxY-bounds.minY)
  local viewConfig=config.firstPerson or {}
  local scale=(player.standingHeight or 1.8)/modelHeight*(viewConfig.scale or 1.15)
  local depth=viewConfig.depth or 1.35
  local vertical=(viewConfig.vertical or -1.55)+math.abs(stride)*(walkConfig.bob or 0.006)
  local sway=viewConfig.walk and viewConfig.walk.sway or {}
  local swayX=math.cos(walkPhase)*characterMovement*(sway.x or 0)
  local swayY=math.abs(stride)*(sway.y or 0)
  local swayZ=math.cos(walkPhase)*(sway.z or 0)*characterMovement
  local centerX=(bounds.minX+bounds.maxX)*0.5
  local centerZ=(bounds.minZ+bounds.maxZ)*0.5
  local bodyPosition=viewConfig.bodyPosition or {x=0,y=0,z=0}
  local bodyRotation=viewConfig.bodyRotation or {x=0,y=0,z=0}
  local weaponPoses=viewConfig.weaponPoses or {}
  local weaponPose
  if weapon.mode=="crowbar" then
    weaponPose=weaponPoses.crowbar
  elseif weapon.mode=="pistol" then
    weaponPose=weaponPoses.pistol
  elseif weapon.mode=="portalgun" then
    weaponPose=weaponPoses.portalgun or weaponPoses.pistol
  elseif weapon.mode=="crossbow" then
    if crossbowBow.state=="reloading" then
      weaponPose=weaponPoses.crossbowReload
    elseif crossbowBow.state=="projectile" or crossbowBow.state=="empty" then
      weaponPose=weaponPoses.bow
    else
      weaponPose=weaponPoses.crossbow
    end
  end
  local posePosition=weaponPose and weaponPose.position or {}
  local poseRotation=weaponPose and weaponPose.rotation or {}
  local pivotY=modelHeight*scale*0.52
  local angleX,angleY,angleZ=
    ((bodyRotation.x or 0)+(poseRotation.x or 0))*math.pi/180,
    ((bodyRotation.y or 0)+(poseRotation.y or 0))*math.pi/180,
    ((bodyRotation.z or 0)+(poseRotation.z or 0))*math.pi/180
  local cosX,sinX=math.cos(angleX),math.sin(angleX)
  local cosY,sinY=math.cos(angleY),math.sin(angleY)
  local cosZ,sinZ=math.cos(angleZ),math.sin(angleZ)
  local vertexCache={}

  local function transformArmVertex(vertex,matrices,offsetX,offsetY,offsetZ,baseY)
    local x,y,z=0,0,0
    local joints,weights=vertex[4],vertex[5]
    if joints and weights then
      for component=1,4 do
        local weight=weights[component]
        local matrix=matrices[joints[component]+1]
        if weight>0 and matrix then
          x=x+weight*(matrix[1]*vertex[1]+matrix[5]*vertex[2]+matrix[9]*vertex[3]+matrix[13])
          y=y+weight*(matrix[2]*vertex[1]+matrix[6]*vertex[2]+matrix[10]*vertex[3]+matrix[14])
          z=z+weight*(matrix[3]*vertex[1]+matrix[7]*vertex[2]+matrix[11]*vertex[3]+matrix[15])
        end
      end
    else
      x,y,z=vertex[1],vertex[2],vertex[3]
    end
    local localX=(x-centerX)*scale+offsetX
    local localY=(y-bounds.minY)*scale+baseY+offsetY
    local localZ=(z-centerZ)*scale+offsetZ
    local relativeY=localY-pivotY
    local rotatedY=relativeY*cosX-localZ*sinX
    local rotatedZ=relativeY*sinX+localZ*cosX
    local rotatedX2=localX*cosY+rotatedZ*sinY
    local rotatedZ2=-localX*sinY+rotatedZ*cosY
    local rotatedX=rotatedX2*cosZ-rotatedY*sinZ
    local rotatedY2=rotatedX2*sinZ+rotatedY*cosZ
    return {
      rotatedX+(bodyPosition.x or 0)+(posePosition.x or 0),
      rotatedY2+pivotY+(bodyPosition.y or 0)+(posePosition.y or 0),
      depth+rotatedZ2+(bodyPosition.z or 0)+(posePosition.z or 0),
    }
  end

  local function cameraVertex(vertex)
    local cached=vertexCache[vertex]
    if cached then return cached end
    cached=transformArmVertex(vertex,jointMatrices,swayX,swayY,swayZ,vertical)
    vertexCache[vertex]=cached
    return cached
  end

  -- Move the held weapon by exactly how far the right hand moved from its
  -- standing pose, so every weapon follows the hand while walking.
  weapon.walkSwayX,weapon.walkSwayY,weapon.walkSwayZ=0,0,0
  if restJointMatrices then
    local restVertical=viewConfig.vertical or -1.55
    local dx,dy,dz=0,0,0
    local anchors=rig.rightHandAnchors
    for _,vertex in ipairs(anchors) do
      local moving=cameraVertex(vertex)
      local resting=transformArmVertex(vertex,restJointMatrices,0,0,0,restVertical)
      dx=dx+moving[1]-resting[1]
      dy=dy+moving[2]-resting[2]
      dz=dz+moving[3]-resting[3]
    end
    local count=#anchors
    weapon.walkSwayX,weapon.walkSwayY,weapon.walkSwayZ=dx/count,dy/count,dz/count
  end

  return function(side)
    local visibleTriangles={}
    for _,triangle in ipairs(rig.firstPersonArmTriangles[side]) do
      local projected,averageDepth={},0
      local visible=true
      for vertexIndex=1,3 do
        local cameraPoint=cameraVertex(triangle[vertexIndex])
        if cameraPoint[3]<=nearClipDistance then
          visible=false
          break
        end
        local point=projectCameraPoint(cameraPoint)
        projected[vertexIndex]={point[1],point[2]}
        averageDepth=averageDepth+point[3]
      end
      if visible then
        visibleTriangles[#visibleTriangles+1]={
          points=projected,depth=averageDepth/3,source=triangle,
        }
      end
    end
    table.sort(visibleTriangles,function(a,b) return a.depth>b.depth end)
    for _,entry in ipairs(visibleTriangles) do
      drawModelTriangle(entry.points,entry.source,characterTextures,false,0.8)
    end
  end
end

local function drawPlayerCharacter()
  drawRiggedPlayerCharacter()
end

local crowbarSwingSounds = {
  assetPath("weapon(sound)/crowbar/crowbar-swing.wav"),
  assetPath("weapon(sound)/crowbar/crowbar-swing.mp3"),
}
local crowbarClangSounds = {
  assetPath("weapon(sound)/crowbar/crowbar-clang.wav"),
  assetPath("weapon(sound)/crowbar/crowbar-clang.mp3"),
}
local crowbarClangVariationSound = assetPath("weapon(sound)/crowbar/crowbarclang2.wav")
local pistolFireSound = assetPath("weapon(sound)/pistol reload,fire/pl_gun3.wav")
local pistolReloadStartSound = assetPath("weapon(sound)/pistol reload,fire/357_reload1.wav")
local pistolReloadFinishSound = assetPath("weapon(sound)/pistol reload,fire/reload1.wav")
math.randomseed(os.time()+tonumber(SDL.SDL_GetTicks()))
local soundChunks = {}
local debugGlyphs = {
  A={"010","101","111","101","101"},
  B={"110","101","110","101","110"},
  C={"111","100","100","100","111"},
  D={"110","101","101","101","110"},
  E={"111","100","110","100","111"},
  F={"111","100","110","100","100"},
  G={"111","100","101","101","111"},
  H={"101","101","111","101","101"},
  I={"111","010","010","010","111"},
  J={"001","001","001","101","111"},
  K={"101","101","110","101","101"},
  L={"100","100","100","100","111"},
  M={"101","111","111","101","101"},
  N={"101","111","111","111","101"},
  O={"111","101","101","101","111"},
  P={"110","101","110","100","100"},
  Q={"111","101","101","111","001"},
  R={"110","101","110","101","101"},
  S={"111","100","111","001","111"},
  T={"111","010","010","010","010"},
  U={"101","101","101","101","111"},
  V={"101","101","101","101","010"},
  W={"101","101","101","111","101"},
  X={"101","101","010","101","101"},
  Y={"101","101","010","010","010"},
  Z={"111","001","010","100","111"},
  ["0"]={"111","101","101","101","111"},
  ["1"]={"010","110","010","010","111"},
  ["2"]={"111","001","111","100","111"},
  ["3"]={"111","001","111","001","111"},
  ["4"]={"101","101","111","001","001"},
  ["5"]={"111","100","111","001","111"},
  ["6"]={"111","100","111","101","111"},
  ["7"]={"111","001","010","010","010"},
  ["8"]={"111","101","111","101","111"},
  ["9"]={"111","101","111","001","111"},
  ["/"]={"001","001","010","100","100"},
  [">"]={"100","010","001","010","100"},
  ["-"]={"000","000","111","000","000"},
  ["_"]={"000","000","000","000","111"},
  ["."]={"000","000","000","000","010"},
}
local reloadPressed = false

local function loadGameSound(path,label)
  local rw=SDL.SDL_RWFromFile(path,"rb")
  if rw==nil then
    io.stderr:write("Cannot open ",label," sound: ",path,"\n")
    return nil
  end
  local chunk=MIX.Mix_LoadWAV_RW(rw,1)
  if chunk==nil then
    io.stderr:write("Cannot decode ",label," sound: ",ffi.string(SDL.SDL_GetError()),"\n")
  end
  return chunk
end

local function loadGameSoundVariants(paths,label)
  for _,path in ipairs(paths) do
    local chunk=loadGameSound(path,label)
    if chunk~=nil then return chunk end
  end
  return nil
end

if audioReady then
  soundChunks.swing=loadGameSoundVariants(crowbarSwingSounds,"crowbar swing")
  soundChunks.clang=loadGameSoundVariants(crowbarClangSounds,"crowbar clang")
  soundChunks.clang2=loadGameSound(crowbarClangVariationSound,"crowbar clang variation")
  soundChunks.pistol=loadGameSound(pistolFireSound,"pistol fire")
  soundChunks.enemyPistol=loadGameSound(pistolFireSound,"enemy pistol fire")
  soundChunks.reloadStart=loadGameSound(pistolReloadStartSound,"pistol reload start")
  soundChunks.reloadFinish=loadGameSound(pistolReloadFinishSound,"pistol reload finish")
  soundChunks.footstep1=loadGameSound(assetPath("footstep/pl_step1.wav"),"footstep 1")
  soundChunks.footstep2=loadGameSound(assetPath("footstep/pl_step2.wav"),"footstep 2")
  soundChunks.crossbowFire=loadGameSound(
    assetPath("weapon(sound)/crossbow/xbow_fire1.wav"),"crossbow fire")
  soundChunks.crossbowReload=loadGameSound(
    assetPath("weapon(sound)/crossbow/xbow_reload1.wav"),"crossbow reload")
  soundChunks.deathBeep=loadGameSound(assetPath("monitorbeep2.wav"),"death beep")
end

local function playGameSound(kind)
  local chunk=soundChunks[kind]
  if not audioReady or chunk==nil then
    io.stderr:write("Sound unavailable: ",kind," audio could not be played\n")
    return
  end
  local channel=MIX.Mix_PlayChannelTimed(-1,chunk,0,-1)
  local success=channel>=0
  if not success then
    io.stderr:write("Could not start ",kind," sound: ",ffi.string(SDL.SDL_GetError()),"\n")
  end
  return success
end

-- Crush button: press E near it to drop a heavy cube on the marked spot.
-- Anyone under the falling cube is crushed into a boneless ragdoll.
player.crushButton={x=2.5,z=-5.5,pressedTime=0,cooldown=0,useHeld=false}
player.dropZone={x=-2.5,z=-2.0,size=2.4}
player.props={}

function player.nearCrushButton()
  local dx,dz=player.x-player.crushButton.x,player.z-player.crushButton.z
  return dx*dx+dz*dz<=2.2*2.2
end

function player.pressCrushButton()
  local button=player.crushButton
  if button.cooldown>0 then return end
  button.cooldown=1.0
  button.pressedTime=0.25
  playGameSound("reloadFinish")
  -- Only one crush cube at a time: the old one disappears, a new one drops.
  for _,old in ipairs(player.props) do
    for index=#cubes,1,-1 do
      if cubes[index]==old then table.remove(cubes,index) break end
    end
  end
  local zone=player.dropZone
  local prop={zone.x,14,zone.z,zone.size,prop=true,falling=true,velocityY=0}
  cubes[#cubes+1]=prop
  player.props={prop}
end

function player.updateProps(dt)
  if player.refreshPortalState then player.refreshPortalState() end
  local button=player.crushButton
  button.cooldown=math.max(0,button.cooldown-dt)
  button.pressedTime=math.max(0,button.pressedTime-dt)
  for _,prop in ipairs(player.props) do
    if prop.falling then
      local half=prop[4]*0.5
      prop.velocityY=prop.velocityY-25*dt
      local oldBottom=prop[2]-half
      local newY=prop[2]+prop.velocityY*dt
      local newBottom=newY-half
      -- lands on the ground or on top of another cube
      local floorY=half
      for _,cube in ipairs(cubes) do
        if cube~=prop then
          local h=cube[4]*0.5
          if math.abs(cube[1]-prop[1])<h+half and math.abs(cube[3]-prop[3])<h+half then
            floorY=math.max(floorY,cube[2]+h+half)
          end
        end
      end
      -- crush the player
      if not player.dead and
        math.abs(player.x-prop[1])<half+player.radius and
        math.abs(player.z-prop[3])<half+player.radius and
        newBottom<player.y+player.height and oldBottom>player.y then
        player.damage(1000)
        if player.ragdoll then ragdollPhysics.crush(player.ragdoll,prop) end
        prop.crushedSomeone=true
        player.addBloodPool(prop[1],0,prop[3],half+0.9,4)
      end
      -- crush the enemy
      local enemyRadius=enemy.size*0.34
      if enemy.active and
        math.abs(enemy.x-prop[1])<half+enemyRadius and
        math.abs(enemy.z-prop[3])<half+enemyRadius and
        newBottom<enemy.y+enemy.size*0.5 and oldBottom>enemy.y-enemy.size*0.5 then
        player.killEnemy()
        if enemy.ragdoll then ragdollPhysics.crush(enemy.ragdoll,prop) end
        prop.crushedSomeone=true
        player.addBloodPool(prop[1],0,prop[3],half+0.9,4)
      end
      if newY<=floorY then
        newY=floorY
        prop.falling=false
        if prop.velocityY<-3 then playGameSound("clang") end
        if prop.crushedSomeone then
          -- blood squirts out from under all four edges as it slams down
          prop.crushedSomeone=false
          for _=1,220 do
            local angle=math.random()*math.pi*2
            local dirX,dirZ=math.cos(angle),math.sin(angle)
            local edge=half/math.max(math.abs(dirX),math.abs(dirZ))+0.05
            player.spawnBlood(prop[1]+dirX*edge,0.12,prop[3]+dirZ*edge,1,
              4+math.random()*5,dirX,dirZ,0.8)
          end
        end
        prop.velocityY=0
      end
      prop[2]=newY
    end
  end
end

local function startPistolReload()
  if weapon.mode~="pistol" or weapon.reloadStage>0 or weapon.ammo>=weapon.magazineSize or weapon.reserveAmmo<=0 then return end
  local reloadAnimation=weaponAnimation.pistol.reloadAnimation
  weapon.reload1Duration=reloadAnimation.stage1.duration+reloadAnimation.wait.duration
  weapon.reload2Duration=reloadAnimation.stage2.duration
  weapon.reloadStage=1
  weapon.reloadTime=0
  weapon.attackPressed=false
  weapon.attackHeld=false
  playGameSound("reloadStart")
end

local function drawDebugText(text,x,y,red,green,blue)
  color(red,green,blue)
  for characterIndex=1,#text do
    local glyph=debugGlyphs[text:sub(characterIndex,characterIndex):upper()]
    if glyph then
      for row=1,#glyph do
        for column=1,#glyph[row] do
          if glyph[row]:sub(column,column)=="1" then
            rect(x+(characterIndex-1)*8+(column-1)*2,y+(row-1)*2,2,2)
          end
        end
      end
    end
  end
end

local function drawAmmoHud()
  color(17,25,30)
  rect(width-112,height-62,100,50)
  drawDebugText(tostring(weapon.ammo).."/"..tostring(weapon.magazineSize),
    width-104,height-55,235,238,240)
  drawDebugText(tostring(weapon.reserveAmmo),width-48,height-33,210,190,95)
end

local function drawCrosshair()
  local centerX,centerY=math.floor(width*0.5),math.floor(height*0.5)
  color(12,18,20)
  rect(centerX-10,centerY-2,7,5)
  rect(centerX+3,centerY-2,7,5)
  rect(centerX-2,centerY-10,5,7)
  rect(centerX-2,centerY+3,5,7)
  color(255,255,255)
  rect(centerX-9,centerY-1,6,3)
  rect(centerX+3,centerY-1,6,3)
  rect(centerX-1,centerY-9,3,6)
  rect(centerX-1,centerY+3,3,6)
  rect(centerX-1,centerY-1,3,3)
end

local pauseMenu = {
  open=false,escapeHeld=false,suppressAttack=false,mouseX=0,mouseY=0,
  consoleOpen=false,consoleInput="",consoleLines={},
}

local function pauseMenuButtons()
  local buttonWidth=math.min(280,width-48)
  local buttonHeight=56
  local x=(width-buttonWidth)*0.5
  local firstY=height*0.54
  return {
    resume={x=x,y=firstY,w=buttonWidth,h=buttonHeight},
    quit={x=x,y=firstY+72,w=buttonWidth,h=buttonHeight},
  }
end

local function pointInRect(x,y,rectangle)
  return x>=rectangle.x and x<=rectangle.x+rectangle.w and
    y>=rectangle.y and y<=rectangle.y+rectangle.h
end

local function drawMenuText(text,x,y,scale,red,green,blue)
  color(red,green,blue)
  for characterIndex=1,#text do
    local glyph=debugGlyphs[text:sub(characterIndex,characterIndex):upper()]
    if glyph then
      for row=1,#glyph do
        for column=1,#glyph[row] do
          if glyph[row]:sub(column,column)=="1" then
            rect(x+(characterIndex-1)*4*scale+(column-1)*scale,
              y+(row-1)*scale,scale,scale)
          end
        end
      end
    end
  end
end

function player.startMenuGame()
  local menu=player.menu
  if menu.page=="lobby" and player.network.role=="client" and
    not player.network.connected then
    menu.networkMessage="WAITING FOR HOST CONNECTION"
    return
  end
  menu.open=false
  menu.networkMessage=""
  SDL.SDL_StopTextInput()
  SDL.SDL_SetRelativeMouseMode(1)
  SDL.SDL_ShowCursor(0)
  last=SDL.SDL_GetTicks()
end

-- While hosting, keep our server on the public list (refresh every 20 s);
-- take it off as soon as we stop hosting.
function player.updatePublicServer()
  local list=player.serverList
  if not list.enabled then return end
  local hosting=player.network.role=="host"
  local now=SDL.SDL_GetTicks()/1000
  if hosting then
    if not player.publicAnnounced or now>=(player.nextPublicAnnounce or 0) then
      local name=list.settings.name:gsub("_"," ")
      list.announce({
        name=name.." SERVER",
        port=tonumber(player.network.port) or 27015,
        players=math.max(1,#player.network.players),
        maxPlayers=12,
        portals=player.portalsEnabled,
      })
      player.publicAnnounced=true
      player.nextPublicAnnounce=now+20
    end
  elseif player.publicAnnounced then
    list.remove(false)
    player.publicAnnounced=false
  end
end

function player.startMenuNetwork(role,port)
  local menu=player.menu
  local ok,network=pcall(player.networkFactory,role,
    role=="client" and menu.joinAddress or nil,
    tostring(port or os.getenv("LUA_GAME_PORT") or "27015"))
  if not ok then
    menu.networkMessage=tostring(network)
    return
  end
  player.network:close()
  player.network=network
  if role=="client" then
    local angle=((tonumber(network.localId,16) or 1)%6283)/1000
    player.x,player.z=math.cos(angle)*2.5,-8+math.sin(angle)*2.5
    player.spawnX,player.spawnZ=player.x,player.z
  end
  menu.networkMessage=role=="host" and
    ("LOBBY HOSTING ON UDP PORT "..tostring(player.network.port or 27015)) or
    "CONNECTING TO HOST"
  menu.page="lobby"
end

function player.startMenuSingleplayer()
  player.network:close()
  player.network=player.networkFactory("off")
  player.menu.page="main"
  player.startMenuGame()
end

function player.finishNameEdit()
  local menu=player.menu
  menu.editField=nil
  SDL.SDL_StopTextInput()
  local settings=player.serverList.settings
  settings.name=settings.name:gsub("^%s+",""):gsub("%s+$","")
  if settings.name=="" then settings.name="Player" end
  player.serverList.saveSettings()
end

function player.handleMenuClick(x,y)
  local menu=player.menu
  local buttons=menu.buttons or {}
  -- clicking anywhere finishes typing your name
  if menu.editField=="name" and not (buttons.name and pointInRect(x,y,buttons.name)) then
    player.finishNameEdit()
  end
  if buttons.portals and pointInRect(x,y,buttons.portals) and
    (menu.page=="main" or (menu.page=="lobby" and player.network.role~="client")) then
    player.setPortalsEnabled(not player.portalsEnabled)
    return
  end
  if menu.page=="main" then
    if buttons.single and pointInRect(x,y,buttons.single) then
      player.startMenuSingleplayer()
    elseif buttons.multiplayer and pointInRect(x,y,buttons.multiplayer) and
      menu.multiplayerAvailable then
      menu.page="multiplayer"
      menu.networkMessage=""
      -- ask macOS for incoming-connection permission now (once per launch;
      -- macOS remembers the answer for the app)
      if not menu.networkPermissionAsked and player.network.probeIncoming then
        menu.networkPermissionAsked=true
        player.network.probeIncoming(27015)
      end
    end
  elseif menu.page=="multiplayer" then
    if buttons.name and pointInRect(x,y,buttons.name) then
      menu.editField="name"
      SDL.SDL_StartTextInput()
    elseif buttons.browse and pointInRect(x,y,buttons.browse) and menu.multiplayerAvailable then
      menu.page="browse"
      menu.networkMessage=""
      player.serverList.refresh()
      menu.nextListRefresh=SDL.SDL_GetTicks()/1000+8
    elseif buttons.host and pointInRect(x,y,buttons.host) and menu.multiplayerAvailable then
      player.startMenuNetwork("host")
    elseif buttons.join and pointInRect(x,y,buttons.join) and menu.multiplayerAvailable then
      menu.page="join"
      menu.joinAddress=""
      menu.networkMessage="TYPE HOST PUBLIC IPV4 ADDRESS"
      SDL.SDL_StartTextInput()
    elseif buttons.back and pointInRect(x,y,buttons.back) then
      menu.page="main"
      menu.networkMessage=""
    end
  elseif menu.page=="browse" then
    for index,server in ipairs(player.serverList.servers) do
      local bounds=buttons["server"..index]
      if bounds and pointInRect(x,y,bounds) then
        local address=tostring(server.address or "")
        if address:match("^%d+%.%d+%.%d+%.%d+$") then
          menu.joinAddress=address
          player.startMenuNetwork("client",tonumber(server.port) or 27015)
        else
          player.serverList.status="THAT SERVER HAS NO IPV4 ADDRESS"
        end
        return
      end
    end
    if buttons.refresh and pointInRect(x,y,buttons.refresh) then
      player.serverList.refresh()
      menu.nextListRefresh=SDL.SDL_GetTicks()/1000+8
    elseif buttons.back and pointInRect(x,y,buttons.back) then
      menu.page="multiplayer"
    end
  elseif menu.page=="join" then
    if buttons.address and pointInRect(x,y,buttons.address) then
      SDL.SDL_StartTextInput()
    elseif buttons.connect and pointInRect(x,y,buttons.connect) and
      menu.multiplayerAvailable then
      if menu.joinAddress:match("^%d+%.%d+%.%d+%.%d+$") then
        player.startMenuNetwork("client")
      else
        menu.networkMessage="ENTER A VALID IPV4 ADDRESS"
      end
    elseif buttons.back and pointInRect(x,y,buttons.back) then
      SDL.SDL_StopTextInput()
      menu.page="multiplayer"
      menu.networkMessage=""
    end
  elseif menu.page=="lobby" then
    if buttons.play and pointInRect(x,y,buttons.play) then
      player.startMenuGame()
    elseif buttons.back and pointInRect(x,y,buttons.back) then
      player.network:close()
      player.network=player.networkFactory("off")
      menu.page="multiplayer"
      menu.networkMessage=""
    end
  end
end

-- Network status shown in the Multiplayer menu: is there a network, and does
-- the macOS firewall let other players connect to this game when hosting?
-- (Read with macOS's own firewall tool; no password needed.)
player.networkStatus={network=false,firewall="CHECKING",firewallColor={220,190,120}}
function player.refreshNetworkStatus()
  local status=player.networkStatus
  status.network=player.network.hasNetwork()
  if package.config:sub(1,1)=="\\" then
    status.firewall,status.firewallColor="WINDOWS: ALLOW IT IF ASKED",{220,190,120}
    return
  end
  local tool="/usr/libexec/ApplicationFirewall/socketfilterfw"
  local function run(arguments)
    local pipe=io.popen(tool.." "..arguments.." 2>/dev/null")
    if not pipe then return "" end
    local text=pipe:read("*a") or ""
    pipe:close()
    return text
  end
  local state=run("--getglobalstate")
  if state=="" then
    status.firewall,status.firewallColor="UNKNOWN",{220,190,120}
    return
  end
  if not state:find("enabled") then
    status.firewall,status.firewallColor="FIREWALL OFF - FRIENDS CAN JOIN",{120,220,150}
    return
  end
  if run("--getblockall"):find("enabled") then
    status.firewall,status.firewallColor="BLOCKED - FIREWALL BLOCKS ALL",{235,110,100}
    return
  end
  -- which program is this game running as: the app, or luajit from Terminal?
  local init=os.getenv("LUA_INIT") or ""
  local asApp=init:find("main%.lua")~=nil
  local appPath=scriptDirectory.."Lua3D Engine.app"
  local list=run("--listapps")
  local verdict
  local lines={}
  for line in list:gmatch("[^\n]+") do lines[#lines+1]=line end
  for index,line in ipairs(lines) do
    local path=line:match("^%s*%d+%s*:%s*(.-)%s*$")
    if path then
      local mine
      if asApp then mine=(path==appPath) else mine=path:find("luajit")~=nil end
      if mine then
        local nextLine=lines[index+1] or ""
        if nextLine:find("Allow") then verdict="allow" elseif nextLine:find("Block") then verdict="block" end
      end
    end
  end
  if verdict=="allow" then
    status.firewall,status.firewallColor="ALLOWED - FRIENDS CAN JOIN",{120,220,150}
  elseif verdict=="block" then
    status.firewall,status.firewallColor="BLOCKED - CHANGE TO ALLOW",{235,110,100}
  else
    status.firewall,status.firewallColor=asApp and "NOT ADDED YET - ADD THE APP" or
      "NOT ADDED - OPEN LUA3D ENGINE APP",{235,200,90}
  end
end

-- Hold Tab in game: the server name and everyone's names.
function player.drawScoreboard()
  local keyState=SDL.SDL_GetKeyboardState(nil)
  if keyState[43]==0 then return end
  local network=player.network
  local myName=player.serverList.settings.name
  local function display(name) return tostring(name or "PLAYER"):gsub("_"," "):upper() end
  local rows,title={},"SINGLEPLAYER"
  if network.role~="off" then
    for _,entry in ipairs(network.players or {}) do
      rows[#rows+1]={name=display(entry.name),you=entry.id==network.localId}
      if entry.id=="HOST" then title=display(entry.name).." SERVER" end
    end
    if network.role=="host" then title=display(myName).." SERVER" end
  end
  if #rows==0 then rows={{name=display(myName),you=true}} end
  local panelWidth=math.min(560,width-40)
  local panelHeight=96+#rows*30
  local px,py=(width-panelWidth)*0.5,math.max(20,height*0.18)
  player.flushModelBatch()
  color(13,20,25,215)
  rect(px,py,panelWidth,panelHeight)
  color(25,49,54,235)
  rect(px,py,panelWidth,44)
  drawMenuText(title,px+16,py+14,2,235,240,230)
  drawMenuText(string.format("%d/12",#rows),px+panelWidth-70,py+14,2,200,225,215)
  drawMenuText("PLAYER",px+16,py+58,2,170,213,201)
  for index,row in ipairs(rows) do
    local rowY=py+84+(index-1)*30
    drawMenuText(row.name..(row.you and "  (YOU)" or ""),px+16,rowY,2,
      row.you and 120 or 235,row.you and 220 or 240,row.you and 150 or 230)
  end
end

function player.drawStartMenu()
  local menu=player.menu
  local buttonWidth=math.min(320,width*0.42)
  local buttonHeight=58
  local x=math.max(28,width*0.055)
  local firstY=height*0.43
  local function button(label,key,y,disabled)
    local bounds={x=x,y=y,w=buttonWidth,h=buttonHeight}
    menu.buttons[key]=bounds
    local hovered=pointInRect(menu.mouseX,menu.mouseY,bounds)
    color(disabled and 34 or hovered and 66 or 30,
      disabled and 39 or hovered and 133 or 45,
      disabled and 43 or hovered and 117 or 49)
    rect(bounds.x,bounds.y,bounds.w,bounds.h)
    local textWidth=#label*4*3-3
    drawMenuText(label,(bounds.x+bounds.w-textWidth)*0.5,
      bounds.y+19,3,disabled and 115 or 245,disabled and 120 or 245,
      disabled and 123 or 238)
    return bounds
  end

  -- checkbox: square + label; key is used for clicks
  local function checkbox(label,key,bx,by,checked,disabled)
    local bounds={x=bx,y=by,w=34+#label*4*2+12,h=34}
    menu.buttons[key]=bounds
    local hovered=not disabled and pointInRect(menu.mouseX,menu.mouseY,bounds)
    color(hovered and 66 or 30,hovered and 133 or 45,hovered and 117 or 49)
    rect(bx,by,34,34)
    color(13,20,25)
    rect(bx+4,by+4,26,26)
    if checked then
      color(disabled and 120 or 90,disabled and 140 or 210,disabled and 130 or 140)
      rect(bx+9,by+9,16,16)
    end
    drawMenuText(label,bx+46,by+10,2,disabled and 140 or 235,disabled and 145 or 240,disabled and 145 or 230)
  end

  menu.buttons={}
  player.flushModelBatch()
  color(13,20,25)
  SDL.SDL_RenderClear(renderer)
  color(25,49,54)
  rect(0,0,width,math.floor(height*0.16))
  drawMenuText("LUA 3D ENGINE",x,38,5,235,240,230)

  if menu.page=="main" then
    drawMenuText("SELECT MODE",x,firstY-52,3,170,213,201)
    button("SINGLEPLAYER","single",firstY,false)
    button("MULTIPLAYER","multiplayer",firstY+74,not menu.multiplayerAvailable)
    drawMenuText("SINGLEPLAYER WORKS OFFLINE",width*0.56,firstY+7,2,215,220,220)
    drawMenuText("MULTIPLAYER NEEDS INTERNET",width*0.56,firstY+80,2,
      menu.multiplayerAvailable and 215 or 120,menu.multiplayerAvailable and 220 or 125,
      menu.multiplayerAvailable and 220 or 130)
    checkbox(player.portalsEnabled and "PORTALS ON" or "PORTALS OFF","portals",x,firstY+156,
      player.portalsEnabled,false)
    drawMenuText("PORTAL GUN AND PORTALS (KEY 4)",width*0.56,firstY+166,2,215,220,220)
  elseif menu.page=="multiplayer" then
    drawMenuText("MULTIPLAYER LOBBY",x,firstY-52,3,170,213,201)
    button("HOST GAME","host",firstY,not menu.multiplayerAvailable)
    button("JOIN BY IP","join",firstY+74,not menu.multiplayerAvailable)
    button("SERVER LIST","browse",firstY+148,not menu.multiplayerAvailable)
    button("BACK","back",firstY+222,false)
    -- your name (click to type, Enter to finish)
    local nameX,nameY=width*0.56,firstY+182
    drawMenuText("YOUR NAME",nameX,nameY+12,2,170,213,201)
    local nameBox={x=nameX+130,y=nameY,w=math.min(300,width*0.3),h=36}
    menu.buttons.name=nameBox
    local editing=menu.editField=="name"
    color(editing and 66 or 30,editing and 133 or 45,editing and 117 or 49)
    rect(nameBox.x,nameBox.y,nameBox.w,nameBox.h)
    drawMenuText(string.upper(player.serverList.settings.name)..(editing and "_" or ""),
      nameBox.x+10,nameBox.y+12,2,245,245,238)
    drawMenuText("UP TO 12 PLAYERS",width*0.56,firstY+10,2,215,220,220)
    drawMenuText("HOST MUST FORWARD UDP 27015",width*0.56,firstY+42,2,215,220,220)
    drawMenuText("SHARE YOUR PUBLIC IP WITH FRIENDS",width*0.56,firstY+74,2,215,220,220)
  elseif menu.page=="browse" then
    drawMenuText("PUBLIC SERVERS",x,firstY-52,3,170,213,201)
    local list=player.serverList
    local rowWidth=math.min(width*0.62,760)
    for index,server in ipairs(list.servers) do
      if index>4 then break end
      local rowY=firstY+(index-1)*44
      local bounds={x=x,y=rowY,w=rowWidth,h=38}
      menu.buttons["server"..index]=bounds
      local hovered=pointInRect(menu.mouseX,menu.mouseY,bounds)
      color(hovered and 66 or 30,hovered and 133 or 45,hovered and 117 or 49)
      rect(bounds.x,bounds.y,bounds.w,bounds.h)
      local name=tostring(server.name or "SERVER"):upper():gsub("[^%w ]","")
      drawMenuText(name,bounds.x+12,rowY+12,2,245,245,238)
      drawMenuText(string.format("%d/%d",tonumber(server.players) or 0,tonumber(server.max_players) or 12),
        bounds.x+bounds.w-90,rowY+12,2,200,225,215)
    end
    if list.status~="" then
      drawMenuText(list.status,x,firstY+(math.min(#list.servers,4))*44+6,2,220,190,120)
    end
    button("REFRESH","refresh",firstY+184,not list.enabled)
    button("BACK","back",firstY+254,false)
  elseif menu.page=="join" then
    drawMenuText("JOIN SERVER",x,firstY-52,3,170,213,201)
    local address={x=x,y=firstY,w=buttonWidth,h=buttonHeight}
    menu.buttons.address=address
    color(30,45,49)
    rect(address.x,address.y,address.w,address.h)
    drawMenuText(menu.joinAddress=="" and "HOST IPV4 ADDRESS" or menu.joinAddress,
      address.x+14,address.y+23,2,245,245,238)
    button("CONNECT","connect",firstY+74,not menu.multiplayerAvailable)
    button("BACK","back",firstY+148,false)
    drawMenuText("HOST REQUIRES PUBLIC IP AND PORT FORWARD",width*0.56,
      firstY+12,2,215,220,220)
  elseif menu.page=="lobby" then
    drawMenuText("SERVER LOBBY",x,firstY-52,3,170,213,201)
    drawMenuText("PLAYERS "..string.format("%02d",#player.network.players).."/12",
      x,firstY,3,230,238,230)
    drawMenuText(player.network.role=="host" and
      ("HOST RUNNING ON UDP PORT "..tostring(player.network.port or 27015)) or
      "CONNECTED TO HOST",
      x,firstY+48,2,215,220,220)
    drawMenuText("SHARE YOUR PUBLIC IPV4 ADDRESS",x,firstY+82,2,215,220,220)
    button(player.network.role=="host" and "START GAME" or "JOIN GAME",
      "play",firstY+124,player.network.role=="client" and not player.network.connected)
    button("BACK","back",firstY+198,false)
    local isClient=player.network.role=="client"
    checkbox(player.portalsEnabled and "PORTALS ON" or "PORTALS OFF","portals",width*0.56,firstY+124,
      player.portalsEnabled,isClient)
    drawMenuText(isClient and "SET BY HOST" or "APPLIES TO ALL PLAYERS",width*0.56,firstY+166,2,
      215,220,220)
    if player.network.error then
      menu.networkMessage=player.network.error
    elseif player.network.role=="client" and not player.network.connected then
      menu.networkMessage="WAITING FOR HOST"
    elseif player.network.role=="host" then
      menu.networkMessage="HOST IS READY FOR PLAYERS"
    else
      menu.networkMessage="LOBBY CONNECTED"
    end
  end
  if menu.page=="multiplayer" or menu.page=="lobby" or menu.page=="join" then
    local status=player.networkStatus
    local sx,sy=width*0.56,firstY+(menu.page=="lobby" and 200 or 118)
    drawMenuText("NETWORK",sx,sy,2,170,213,201)
    drawMenuText(status.network and "CONNECTED" or "NO NETWORK",sx+130,sy,2,
      status.network and 120 or 235,status.network and 220 or 110,status.network and 150 or 100)
    drawMenuText("INCOMING",sx,sy+28,2,170,213,201)
    local c=status.firewallColor
    drawMenuText(status.firewall,sx+130,sy+28,2,c[1],c[2],c[3])
  end
  if menu.networkMessage~="" and menu.page~="browse" then
    drawMenuText(menu.networkMessage,x,firstY+292,2,220,190,120)
  end
  player.flushModelBatch()
  SDL.SDL_RenderPresent(renderer)
end

local function drawPauseMenu()
  local buttons=pauseMenuButtons()
  player.flushModelBatch()
  color(13,20,25)
  SDL.SDL_RenderClear(renderer)
  color(25,49,54)
  rect(0,0,width,math.floor(height*0.16))

  local title="LUA 3D ENGINE"
  local titleScale=5
  local titleWidth=#title*4*titleScale-titleScale
  drawMenuText(title,(width-titleWidth)*0.5,height*0.28,titleScale,235,240,230)



  color(30,45,49)
  rect(buttons.resume.x,buttons.resume.y,buttons.resume.w,buttons.resume.h)
  rect(buttons.quit.x,buttons.quit.y,buttons.quit.w,buttons.quit.h)
  if pointInRect(pauseMenu.mouseX,pauseMenu.mouseY,buttons.resume) then
    color(66,133,117)
    rect(buttons.resume.x,buttons.resume.y,buttons.resume.w,buttons.resume.h)
  end
  if pointInRect(pauseMenu.mouseX,pauseMenu.mouseY,buttons.quit) then
    color(155,76,61)
    rect(buttons.quit.x,buttons.quit.y,buttons.quit.w,buttons.quit.h)
  end

  local resumeWidth=6*4*4-4
  local quitWidth=4*4*4-4
  drawMenuText("RESUME",(width-resumeWidth)*0.5,buttons.resume.y+18,4,245,245,238)
  drawMenuText("QUIT",(width-quitWidth)*0.5,buttons.quit.y+18,4,245,245,238)
  player.flushModelBatch()
  SDL.SDL_RenderPresent(renderer)
end

function pauseMenu.addConsoleLine(text)
  pauseMenu.consoleLines[#pauseMenu.consoleLines+1]=string.upper(text)
  while #pauseMenu.consoleLines>9 do
    table.remove(pauseMenu.consoleLines,1)
  end
end

function pauseMenu.executeConsoleCommand()
  local command,argument,value=pauseMenu.consoleInput:lower():match(
    "^%s*(%S+)%s*(%S*)%s*(%S*)"
  )
  pauseMenu.consoleInput=""
  if not command then return end

  if command=="help" or command=="options" then
    pauseMenu.addConsoleLine("HELP - LIST COMMANDS")
    pauseMenu.addConsoleLine("SPAWN ENEMY - ADD ENEMY")
    pauseMenu.addConsoleLine("SPAWN HEALTH STATION - ADD HEALING")
    pauseMenu.addConsoleLine("KILL ENEMY - REMOVE ENEMY")
    pauseMenu.addConsoleLine("KILL ME - START RAGDOLL")
    pauseMenu.addConsoleLine("HEAL ME - RESTORE HEALTH")
    pauseMenu.addConsoleLine("WEAPON DAMAGE 100 - SET DAMAGE")
    pauseMenu.addConsoleLine("ENEMY RESET - RESET ENEMY")
    pauseMenu.addConsoleLine("CLEAR - CLEAR OUTPUT")
  elseif command=="spawn" and argument=="enemy" then
    enemy.active=true
    enemy.health=100
    enemy.brain.reset(enemy)
    enemy.ragdoll=nil
    enemy.x,enemy.y,enemy.z=player.x+3.2,0.9,player.z+9
    enemy.yaw=0
    enemy.walkCycle=0
    pauseMenu.addConsoleLine("ENEMY SPAWNED")
  elseif command=="spawn" and argument=="health" and value=="station" then
    player.healthStationSpawn()
    pauseMenu.addConsoleLine("HEALTH STATION SPAWNED")
  elseif command=="kill" and argument=="enemy" then
    if enemy.active then
      player.killEnemy()
      pauseMenu.addConsoleLine("ENEMY KILLED")
    else
      pauseMenu.addConsoleLine("NO ACTIVE ENEMY")
    end
  elseif command=="kill" and argument=="me" then
    if player.dead then
      pauseMenu.addConsoleLine("PLAYER ALREADY DEAD")
    else
      player.damage(100)
      pauseMenu.addConsoleLine("PLAYER KILLED")
    end
  elseif command=="heal" and argument=="me" then
    if player.dead then
      pauseMenu.addConsoleLine("WAIT FOR RESPAWN")
    else
      playerHealth=100
      pauseMenu.addConsoleLine("PLAYER HEALED")
    end
  elseif command=="weapon" and argument=="damage" then
    local damage=tonumber(value)
    if not damage or damage~=damage or damage==math.huge or damage==-math.huge or
      damage<1 or damage>100 then
      pauseMenu.addConsoleLine("DAMAGE MUST BE 1-100")
    else
      damage=math.floor(damage)
      weapon.damageByMode[weapon.mode]=damage
      pauseMenu.addConsoleLine(string.upper(weapon.mode).." DAMAGE "..damage)
    end
  elseif command=="enemy" and argument=="reset" then
    enemy.active=true
    enemy.health=100
    enemy.brain.reset(enemy)
    enemy.ragdoll=nil
    enemy.x,enemy.y,enemy.z=player.x+3.2,0.9,player.z+9
    enemy.attackCooldown=0
    enemy.yaw=0
    enemy.walkCycle=0
    pauseMenu.addConsoleLine("ENEMY RESET")
  elseif command=="clear" and argument=="" then
    pauseMenu.consoleLines={}
  else
    pauseMenu.addConsoleLine("UNKNOWN COMMAND")
    pauseMenu.addConsoleLine("TYPE HELP FOR COMMANDS")
  end
end

function pauseMenu.openDeveloperConsole()
  pauseMenu.consoleOpen=true
  pauseMenu.consoleInput=""
  pauseMenu.addConsoleLine("TYPE HELP FOR COMMANDS")
  SDL.SDL_SetRelativeMouseMode(0)
  SDL.SDL_ShowCursor(1)
  SDL.SDL_StartTextInput()
  last=SDL.SDL_GetTicks()
end

function pauseMenu.closeDeveloperConsole()
  pauseMenu.consoleOpen=false
  SDL.SDL_StopTextInput()
  SDL.SDL_SetRelativeMouseMode(pauseMenu.open and 0 or 1)
  SDL.SDL_ShowCursor(pauseMenu.open and 1 or 0)
  pauseMenu.suppressAttack=true
  last=SDL.SDL_GetTicks()
end

function pauseMenu.drawConsole()
  player.flushModelBatch()
  color(8,12,16)
  SDL.SDL_RenderClear(renderer)
  color(24,38,43)
  rect(0,0,width,52)
  drawDebugText("DEV CONSOLE",16,18,120,225,190)
  color(18,27,32)
  rect(12,66,width-24,height-126)
  for index,lineText in ipairs(pauseMenu.consoleLines) do
    drawDebugText(lineText,28,84+(index-1)*24,210,220,220)
  end
  color(33,50,54)
  rect(12,height-48,width-24,36)
  drawDebugText(">"..pauseMenu.consoleInput.."_",24,height-38,255,225,150)
  drawDebugText("ENTER RUN  ESC OR TILDE CLOSE",
    16,height-90,155,175,180)
  player.flushModelBatch()
  SDL.SDL_RenderPresent(renderer)
end

local function crowbarAttackVolume()
  local box={
    originX=camera.x,
    originY=camera.y,
    originZ=camera.z,
    yaw=camera.yaw,
    pitch=camera.pitch,
    near=0.25,
    far=3.0,
    halfWidth=0.65,
    halfHeight=0.55,
    remaining=0.24,
    hit=false,
  }
  local cosYaw,sinYaw=math.cos(box.yaw),math.sin(box.yaw)
  local cosPitch,sinPitch=math.cos(box.pitch),math.sin(box.pitch)
  local yawRadius=math.abs(cosYaw)+math.abs(sinYaw)

  for _,cube in ipairs(cubes) do
    local dx,dy,dz=cube[1]-box.originX,cube[2]-box.originY,cube[3]-box.originZ
    local localX=cosYaw*dx-sinYaw*dz
    local yawDepth=sinYaw*dx+cosYaw*dz
    local localY=cosPitch*dy-sinPitch*yawDepth
    local localDepth=sinPitch*dy+cosPitch*yawDepth
    local halfSize=cube[4]*0.5
    local radiusX=halfSize*yawRadius
    local radiusY=halfSize*(math.abs(cosPitch)+math.abs(sinPitch)*yawRadius)
    local radiusDepth=halfSize*(math.abs(sinPitch)+math.abs(cosPitch)*yawRadius)

    if localDepth+radiusDepth>=box.near and localDepth-radiusDepth<=box.far and
      math.abs(localX)<=box.halfWidth+radiusX and math.abs(localY)<=box.halfHeight+radiusY then
      box.hit=true
      break
    end
  end

  local halfDepth=(box.far-box.near)*0.5
  local centerDepth=(box.far+box.near)*0.5
  local centerY=box.originY+sinPitch*centerDepth
  local verticalExtent=box.halfHeight*math.abs(cosPitch)+halfDepth*math.abs(sinPitch)
  local centerX=box.originX+sinYaw*cosPitch*centerDepth
  local centerZ=box.originZ+cosYaw*cosPitch*centerDepth
  local extentX=box.halfWidth*math.abs(cosYaw)+halfDepth*math.abs(sinYaw*cosPitch)
  local extentZ=box.halfWidth*math.abs(sinYaw)+halfDepth*math.abs(cosYaw*cosPitch)
  if centerY-verticalExtent<=0 and centerY+verticalExtent>=0 and
    centerX+extentX>=-40 and centerX-extentX<=40 and
    centerZ+extentZ>=-40 and centerZ-extentZ<=40 then
    box.hit=true
  end

  return box.hit,box
end

local function crowbarBoxHitsEnemy(box)
  if not enemy.active then return false end
  local dx,dy,dz=enemy.x-box.originX,enemy.y-box.originY,enemy.z-box.originZ
  local cosYaw,sinYaw=math.cos(box.yaw),math.sin(box.yaw)
  local cosPitch,sinPitch=math.cos(box.pitch),math.sin(box.pitch)
  local localX=cosYaw*dx-sinYaw*dz
  local yawDepth=sinYaw*dx+cosYaw*dz
  local localY=cosPitch*dy-sinPitch*yawDepth
  local localDepth=sinPitch*dy+cosPitch*yawDepth
  local half=enemy.size*0.5
  local yawRadius=math.abs(cosYaw)+math.abs(sinYaw)
  local radiusX=half*yawRadius
  local radiusY=half*(math.abs(cosPitch)+math.abs(sinPitch)*yawRadius)
  local radiusDepth=half*(math.abs(sinPitch)+math.abs(cosPitch)*yawRadius)
  return localDepth+radiusDepth>=box.near and localDepth-radiusDepth<=box.far and
    math.abs(localX)<=box.halfWidth+radiusX and math.abs(localY)<=box.halfHeight+radiusY
end

local function rayBoxDistance(origin,direction,minBounds,maxBounds,limit)
  local nearDistance,farDistance=0,limit
  for axis=1,3 do
    local o,d=origin[axis],direction[axis]
    if math.abs(d)<0.000001 then
      if o<minBounds[axis] or o>maxBounds[axis] then return nil end
    else
      local first=(minBounds[axis]-o)/d
      local second=(maxBounds[axis]-o)/d
      if first>second then first,second=second,first end
      nearDistance=math.max(nearDistance,first)
      farDistance=math.min(farDistance,second)
      if nearDistance>farDistance then return nil end
    end
  end
  if farDistance<0 then return nil end
  return nearDistance
end

local function shootCrossbow()
  if crossbowRope.tension<0.98 or crossbowRope.action~=nil then return false end
  if crossbowBow.state~="attached" then return false end

  local direction={
    math.sin(camera.yaw)*math.cos(camera.pitch),
    math.sin(camera.pitch),
    math.cos(camera.yaw)*math.cos(camera.pitch),
  }
  local origin={camera.x,camera.y,camera.z}
  local maxDistance=60
  local travelDistance=maxDistance
  local hitEnemy=false
  local half=enemy.size*0.5
  local enemyDistance
  if enemy.active then
    enemyDistance=rayBoxDistance(origin,direction,
      {enemy.x-half,enemy.y-half,enemy.z-half},
      {enemy.x+half,enemy.y+half,enemy.z+half},maxDistance)
    if enemyDistance then
      travelDistance=enemyDistance
      hitEnemy=true
    end
  end

  for _,cube in ipairs(cubes) do
    local cubeHalf=cube[4]*0.5
    local distance=rayBoxDistance(origin,direction,
      {cube[1]-cubeHalf,cube[2]-cubeHalf,cube[3]-cubeHalf},
      {cube[1]+cubeHalf,cube[2]+cubeHalf,cube[3]+cubeHalf},travelDistance)
    if distance and distance<travelDistance then
      travelDistance=distance
      hitEnemy=false
    end
  end

  local config=weaponAnimation.crossbow
  local modelSize=math.max(
    crossbowBounds.maxX-crossbowBounds.minX,
    crossbowBounds.maxY-crossbowBounds.minY,
    crossbowBounds.maxZ-crossbowBounds.minZ
  )
  local focal=height*0.5/math.tan(fov*0.5)
  local viewDepth=math.max(0.2,1.8+config.position.z)
  local screenOffsetX=(config.anchor.x-0.5)*width+config.position.x
  local screenOffsetY=(0.5-config.anchor.y)*height-config.position.y
  -- Launch the bolt from where the (walk-swayed) crossbow actually is.
  local localCenterX=screenOffsetX*viewDepth/focal+weapon.walkSwayX
  local localCenterY=screenOffsetY*viewDepth/focal+weapon.walkSwayY
  viewDepth=viewDepth+weapon.walkSwayZ
  local modelScale=config.scale*height*viewDepth/(focal*modelSize)
  local radians=math.pi/180
  local angleX,angleY,angleZ=
    config.rotation.x*radians,config.rotation.y*radians,config.rotation.z*radians
  local cosX,sinX=math.cos(angleX),math.sin(angleX)
  local cosY,sinY=math.cos(angleY),math.sin(angleY)
  local cosZ,sinZ=math.cos(angleZ),math.sin(angleZ)
  local bowPosition=config.bow.position
  local bx,by,bz=bowPosition.x,bowPosition.y,bowPosition.z
  local rotatedY=by*cosX-bz*sinX
  local rotatedZ=by*sinX+bz*cosX
  local rotatedX2=bx*cosY+rotatedZ*sinY
  local rotatedZ2=-bx*sinY+rotatedZ*cosY
  local rotatedX=rotatedX2*cosZ-rotatedY*sinZ
  local rotatedY2=rotatedX2*sinZ+rotatedY*cosZ
  local rightX,rightZ=math.cos(camera.yaw),-math.sin(camera.yaw)
  local upX=-math.sin(camera.yaw)*math.sin(camera.pitch)
  local upY=math.cos(camera.pitch)
  local upZ=-math.cos(camera.yaw)*math.sin(camera.pitch)
  local forwardX=math.sin(camera.yaw)*math.cos(camera.pitch)
  local forwardY=math.sin(camera.pitch)
  local forwardZ=math.cos(camera.yaw)*math.cos(camera.pitch)
  local bowOrigin={
    camera.x+rightX*(localCenterX+rotatedX*modelScale)+
      upX*(localCenterY+rotatedY2*modelScale)+forwardX*(viewDepth+rotatedZ2*modelScale),
    camera.y+upY*(localCenterY+rotatedY2*modelScale)+forwardY*(viewDepth+rotatedZ2*modelScale),
    camera.z+rightZ*(localCenterX+rotatedX*modelScale)+
      upZ*(localCenterY+rotatedY2*modelScale)+forwardZ*(viewDepth+rotatedZ2*modelScale),
  }
  local bowConfig=config.bow
  crossbowBow.projectile={
    origin=origin,
    position=bowOrigin,
    direction=direction,
    distance=travelDistance,
    traveled=0,
    hitEnemy=hitEnemy,
    damage=weapon.damageByMode.crossbow,
    scale=modelScale,
    bowScale=bowConfig.scale or 1,
    rotation={
      x=bowConfig.rotation.x+(bowConfig.launchRotation and bowConfig.launchRotation.x or 0),
      y=bowConfig.rotation.y+(bowConfig.launchRotation and bowConfig.launchRotation.y or 0),
      z=bowConfig.rotation.z+(bowConfig.launchRotation and bowConfig.launchRotation.z or 0),
    },
    parentRotation={
      x=config.rotation.x,
      y=config.rotation.y,
      z=config.rotation.z,
    },
    yaw=camera.yaw,
    pitch=camera.pitch,
  }
  crossbowBow.state="projectile"
  crossbowRope.action="release"
  crossbowRope.actionTime=0
  crossbowRope.actionStart=crossbowRope.tension
  weapon.attackCooldown=0.55
  weapon.swinging=true
  weapon.swingTime=0
  return true
end

local function updateCrossbowProjectiles(dt)
  local projectile=crossbowBow.projectile
  if projectile then
    local speed=weaponAnimation.crossbow.bow.launchSpeed or 30
    local step=math.min(projectile.distance-projectile.traveled,speed*dt)
    projectile.traveled=projectile.traveled+step
    for axis=1,3 do
      projectile.position[axis]=projectile.position[axis]+
        projectile.direction[axis]*step
    end
    if projectile.traveled>=projectile.distance then
      if projectile.hitEnemy and enemy.active then
        enemy.health=math.max(0,enemy.health-projectile.damage)
        enemy.flashTime=0.16
        player.spawnBlood(enemy.x,enemy.y+0.35,enemy.z,24,3,
          projectile.direction[1],projectile.direction[3])
        if enemy.health<=0 then player.killEnemy() end
      end
      crossbowBow.projectile=nil
      crossbowBow.state="empty"
    end
  end
end

local function drawCrossbowProjectiles()
  local projectile=crossbowBow.projectile
  if not projectile or not bowMesh or not bowBounds then return end
  local config=weaponAnimation.crossbow
  local bowConfig=config.bow
  local centerX=(bowBounds.minX+bowBounds.maxX)*0.5
  local centerY=(bowBounds.minY+bowBounds.maxY)*0.5
  local centerZ=(bowBounds.minZ+bowBounds.maxZ)*0.5
  local radians=math.pi/180
  local angles={
    x=projectile.rotation.x*radians,
    y=projectile.rotation.y*radians,
    z=projectile.rotation.z*radians,
  }
  local cosX,sinX=math.cos(angles.x),math.sin(angles.x)
  local cosY,sinY=math.cos(angles.y),math.sin(angles.y)
  local cosZ,sinZ=math.cos(angles.z),math.sin(angles.z)
  local parentX,parentY,parentZ=
    projectile.parentRotation.x*radians,
    projectile.parentRotation.y*radians,
    projectile.parentRotation.z*radians
  local parentCosX,parentSinX=math.cos(parentX),math.sin(parentX)
  local parentCosY,parentSinY=math.cos(parentY),math.sin(parentY)
  local parentCosZ,parentSinZ=math.cos(parentZ),math.sin(parentZ)
  local rightX,rightZ=math.cos(projectile.yaw),-math.sin(projectile.yaw)
  local upX=-math.sin(projectile.yaw)*math.sin(projectile.pitch)
  local upY=math.cos(projectile.pitch)
  local upZ=-math.cos(projectile.yaw)*math.sin(projectile.pitch)
  local forwardX=math.sin(projectile.yaw)*math.cos(projectile.pitch)
  local forwardY=math.sin(projectile.pitch)
  local forwardZ=math.cos(projectile.yaw)*math.cos(projectile.pitch)
  local triangles={}

  for _,triangle in ipairs(bowMesh) do
    local points,depth={},0
    local visible=true
    for vertexIndex=1,3 do
      local vertex=triangle[vertexIndex]
      local x=(vertex[1]-centerX)*projectile.bowScale
      local y=(vertex[2]-centerY)*projectile.bowScale
      local z=(vertex[3]-centerZ)*projectile.bowScale
      local localY=y*cosX-z*sinX
      local localZ=y*sinX+z*cosX
      local localX2=x*cosY+localZ*sinY
      local localZ2=-x*sinY+localZ*cosY
      local localX=localX2*cosZ-localY*sinZ
      local localY2=localX2*sinZ+localY*cosZ
      local pY=localY2*parentCosX-localZ2*parentSinX
      local pZ=localY2*parentSinX+localZ2*parentCosX
      local pX2=localX*parentCosY+pZ*parentSinY
      local pZ2=-localX*parentSinY+pZ*parentCosY
      local pX=pX2*parentCosZ-pY*parentSinZ
      local pY2=pX2*parentSinZ+pY*parentCosZ
      local wx=projectile.position[1]+(rightX*pX+upX*pY2+forwardX*pZ2)*projectile.scale
      local wy=projectile.position[2]+(upY*pY2+forwardY*pZ2)*projectile.scale
      local wz=projectile.position[3]+(rightZ*pX+upZ*pY2+forwardZ*pZ2)*projectile.scale
      local sx,sy,sz=project(wx,wy,wz)
      if not sx then
        visible=false
        break
      end
      points[vertexIndex]={sx,sy}
      depth=depth+sz
    end
    if visible then
      triangles[#triangles+1]={points=points,depth=depth/3,source=triangle}
    end
  end
  table.sort(triangles,function(a,b) return a.depth>b.depth end)
  for _,triangle in ipairs(triangles) do
    drawModelTriangle(triangle.points,triangle.source,bowTextures,false,
      bowConfig.materialGamma or config.materialGamma)
  end
end

local function shootPistol()
  if weapon.reloadStage>0 or weapon.ammo<=0 then return false end
  weapon.muzzleFlash=0.07
  weapon.attackCooldown=0.24
  weapon.ammo=math.max(0,weapon.ammo-1)
    weapon.flashSize=0.8+math.random()*0.5
  weapon.swinging=true
  weapon.swingTime=0
  weapon.swingAnimation=weaponAnimation.pistol.recoil
  playGameSound("pistol")
  local direction={
    math.sin(camera.yaw)*math.cos(camera.pitch),
    math.sin(camera.pitch),
    math.cos(camera.yaw)*math.cos(camera.pitch),
  }
  local origin={camera.x,camera.y,camera.z}
  local nearestDistance=45
  local enemyDistance=nil

  if enemy.active then
    local half=enemy.size*0.5
    enemyDistance=rayBoxDistance(origin,direction,
      {enemy.x-half,enemy.y-half,enemy.z-half},
      {enemy.x+half,enemy.y+half,enemy.z+half},nearestDistance)
    if enemyDistance then nearestDistance=enemyDistance end
  end

  local blockedByWorld=false
  for _,cube in ipairs(cubes) do
    local half=cube[4]*0.5
    local distance=rayBoxDistance(origin,direction,
      {cube[1]-half,cube[2]-half,cube[3]-half},
      {cube[1]+half,cube[2]+half,cube[3]+half},nearestDistance)
    if distance and distance<nearestDistance then
      nearestDistance=distance
      blockedByWorld=true
    end
  end

  if enemyDistance and not blockedByWorld and enemyDistance<=nearestDistance then
    enemy.health=math.max(0,enemy.health-weapon.damageByMode.pistol)
    enemy.flashTime=0.12
    player.spawnBlood(enemy.x,enemy.y+0.35,enemy.z,16,2.5,math.sin(camera.yaw),math.cos(camera.yaw))
    if enemy.health<=0 then player.killEnemy() end
  end
  return true
end

-- ===================== Portals =====================
-- Left click: blue portal, right click: orange portal. Walk into one and come
-- out of the other, keeping your speed.
-- Back-face skipping: +1 / -1 = which screen winding is the front for each
-- model (the freecam body is mirrored, so it differs); nil = draw both sides.
player.playerCullSign=1
player.enemyCullSign=-1
-- Portals on/off (menu checkbox). In multiplayer the host's choice applies to all.
player.portalsEnabled=true
player.portals={}
player.portalColors={blue={45,125,255},orange={255,135,25}}
player.portalBeams={}
player.portalMomentumX,player.portalMomentumZ=0,0
player.portalCooldown=0

function player.portalSurfaceHit(origin,direction)
  local best,bestT=nil,80
  if direction[2]<-1e-4 then
    local t=-origin[2]/direction[2]
    local x,z=origin[1]+direction[1]*t,origin[3]+direction[3]*t
    if t>0 and t<bestT and math.abs(x)<39.5 and math.abs(z)<39.5 then
      bestT=t
      best={point={x,0,z},normal={0,1,0}}
    end
  end
  for _,cube in ipairs(cubes) do
    local h=cube[4]*0.5
    local t=rayBoxDistance(origin,direction,{cube[1]-h,cube[2]-h,cube[3]-h},
      {cube[1]+h,cube[2]+h,cube[3]+h},bestT)
    if t and t<bestT then
      local p={origin[1]+direction[1]*t,origin[2]+direction[2]*t,origin[3]+direction[3]*t}
      local dx,dy,dz=(p[1]-cube[1])/h,(p[2]-cube[2])/h,(p[3]-cube[3])/h
      local ax,ay,az=math.abs(dx),math.abs(dy),math.abs(dz)
      local normal
      if ax>=ay and ax>=az then normal={dx>0 and 1 or -1,0,0}
      elseif ay>=az then normal={0,dy>0 and 1 or -1,0}
      else normal={0,0,dz>0 and 1 or -1} end
      bestT=t
      best={point=p,normal=normal,cube=cube}
    end
  end
  return best,bestT
end

-- Returns the block (if any) that a portal oval would be inside of: points
-- around its edge and centre, just in front of the surface, are tested
-- against every block except the one the portal is on.
function player.portalBlockedAt(center,normal,side,up,w,h,ownCube)
  for index=0,8 do
    local along,upward=0,0
    if index>0 then
      local angle=index/8*math.pi*2
      along,upward=math.cos(angle)*w*0.5,math.sin(angle)*h*0.5
    end
    local x=center[1]+side[1]*along+up[1]*upward+normal[1]*0.06
    local y=center[2]+side[2]*along+up[2]*upward+normal[2]*0.06
    local z=center[3]+side[3]*along+up[3]*upward+normal[3]*0.06
    for _,cube in ipairs(cubes) do
      if cube~=ownCube then
        local half=cube[4]*0.5
        if math.abs(x-cube[1])<half and math.abs(y-cube[2])<half and math.abs(z-cube[3])<half then
          return cube
        end
      end
    end
  end
  return nil
end

function player.firePortal(colorName)
  local forward={math.sin(camera.yaw)*math.cos(camera.pitch),math.sin(camera.pitch),
    math.cos(camera.yaw)*math.cos(camera.pitch)}
  local origin={camera.x,camera.y,camera.z}
  local hit,distance=player.portalSurfaceHit(origin,forward)
  local color=player.portalColors[colorName]
  local glow=player.portalGun.glow
  glow[1],glow[2],glow[3]=color[1]/255,color[2]/255,color[3]/255
  weapon.swinging=true
  weapon.swingTime=0
  weapon.swingAnimation=weaponAnimation.portalgun.fire
  playGameSound("swing")
  local rightX,rightZ=math.cos(camera.yaw),-math.sin(camera.yaw)
  local beamStart={camera.x+rightX*0.25+forward[1]*0.5,camera.y-0.25+forward[2]*0.5,
    camera.z+rightZ*0.25+forward[3]*0.5}
  local beamEnd={origin[1]+forward[1]*distance,origin[2]+forward[2]*distance,origin[3]+forward[3]*distance}
  player.portalBeams[#player.portalBeams+1]={from=beamStart,to=beamEnd,color=color,time=0.12}
  -- nothing hit, a ceiling, or the crush cube (it disappears): the shot fizzles
  if not hit or hit.normal[2]<-0.5 or (hit.cube and hit.cube.prop) then return end

  local normal=hit.normal
  local up
  if math.abs(normal[2])>0.5 then
    up={math.sin(camera.yaw),0,math.cos(camera.yaw)} -- floor portal points the way you look
  else
    up={0,1,0}
  end
  local side={up[2]*normal[3]-up[3]*normal[2],up[3]*normal[1]-up[1]*normal[3],up[1]*normal[2]-up[2]*normal[1]}
  local w,h=1.0,1.7
  local center={hit.point[1],hit.point[2],hit.point[3]}
  local function fit()
    if hit.cube then
      local half=hit.cube[4]*0.5
      for axis=1,3 do
        if normal[axis]==0 then
          local extent=math.abs(side[axis])*w*0.5+math.abs(up[axis])*h*0.5
          local low,high=hit.cube[axis]-half+extent,hit.cube[axis]+half-extent
          if low>high then center[axis]=hit.cube[axis] else center[axis]=clamp(center[axis],low,high) end
        end
      end
    else
      center[1],center[3]=clamp(center[1],-39,39),clamp(center[3],-39,39)
    end
  end
  if hit.cube then
    w=math.min(w,hit.cube[4]-0.1)
    h=math.min(h,hit.cube[4]-0.1)
  end
  fit()
  -- a wall portal near the floor slides down to sit on it, so you can walk in
  if hit.cube and math.abs(normal[2])<0.5 then
    local blockBottom=hit.cube[2]-hit.cube[4]*0.5
    if center[2]-h*0.5-blockBottom<0.9 then center[2]=blockBottom+h*0.5+0.01 end
  end
  -- a block in the way (like the crush cube): slide the portal clear of it,
  -- or fizzle if there's no room
  for _=1,12 do
    local blocker=player.portalBlockedAt(center,normal,side,up,w,h,hit.cube)
    if not blocker then break end
    local dx,dy,dz=center[1]-blocker[1],center[2]-blocker[2],center[3]-blocker[3]
    local a=dx*side[1]+dy*side[2]+dz*side[3]
    local b=dx*up[1]+dy*up[2]+dz*up[3]
    local length=math.sqrt(a*a+b*b)
    if length<1e-4 then a,b,length=1,0,1 end
    for axis=1,3 do center[axis]=center[axis]+(side[axis]*a+up[axis]*b)/length*0.1 end
    fit()
  end
  if player.portalBlockedAt(center,normal,side,up,w,h,hit.cube) then return end
  -- don't overlap the other portal on the same surface: slide beside it
  local other=player.portals[colorName=="blue" and "orange" or "blue"]
  if other and other.normal[1]==normal[1] and other.normal[2]==normal[2] and other.normal[3]==normal[3] then
    local ox,oy,oz=center[1]-other.center[1],center[2]-other.center[2],center[3]-other.center[3]
    if math.abs(ox*normal[1]+oy*normal[2]+oz*normal[3])<0.1 then
      local a=ox*side[1]+oy*side[2]+oz*side[3]
      local b=ox*up[1]+oy*up[2]+oz*up[3]
      local needA=(w+other.w)*0.5+0.02
      if math.abs(b)<(h+other.h)*0.5 and math.abs(a)<needA then
        local push=(a>=0 and 1 or -1)*(needA-math.abs(a))
        for axis=1,3 do center[axis]=center[axis]+side[axis]*push end
        fit()
        ox,oy,oz=center[1]-other.center[1],center[2]-other.center[2],center[3]-other.center[3]
        if math.abs(ox*side[1]+oy*side[2]+oz*side[3])<needA-0.03 and
          math.abs(ox*up[1]+oy*up[2]+oz*up[3])<(h+other.h)*0.5 then
          return -- no room for it here
        end
      end
    end
  end
  player.portals[colorName]={center=center,normal=normal,u=side,v=up,w=w,h=h,cube=hit.cube,age=0}
  player.refreshPortalState()
end

function player.setPortalsEnabled(enabled)
  player.portalsEnabled=enabled and true or false
  if not player.portalsEnabled then
    player.portals={}
    player.portalBeams={}
    if player.refreshPortalState then player.refreshPortalState() end
    if weapon.mode=="portalgun" then
      inventory.selected=1
      weapon.mode="crowbar"
      weapon.name="Crowbar"
      weapon.swinging=false
    end
  end
end

-- Multiplayer: the host sends its setting, joined players follow it.
function player.syncPortalSetting()
  local network=player.network
  if not network then return end
  network.portalsEnabled=player.portalsEnabled
  if network.role=="client" and network.hostPortalsEnabled~=nil and
    network.hostPortalsEnabled~=player.portalsEnabled then
    player.setPortalsEnabled(network.hostPortalsEnabled)
  end
end

function player.updatePortalGun(leftPressed)
  local buttons=tonumber(SDL.SDL_GetMouseState(nil,nil)) or 0
  local rightDown=math.floor(buttons/4)%2==1
  if player.portalsEnabled and weapon.mode=="portalgun" and weapon.equipped and
    not player.dead and not freeCamera.active then
    if leftPressed then player.firePortal("blue") end
    if rightDown and not player.rightMouseHeld then player.firePortal("orange") end
  end
  player.rightMouseHeld=rightDown
end

-- Portal openings: with BOTH portals placed, the surface inside each oval is
-- open, so you can walk (or fall) into it, stop halfway, or back out.
-- A portal touched by the heavy crush cube is blocked: solid, nobody can go
-- through (no glitching into the cube), but it stays. If either end is
-- blocked, the pair is closed. Refreshed every frame and when portals change.
function player.portalCoveredByProp(portal)
  local blocker=player.portalBlockedAt(portal.center,portal.normal,portal.u,portal.v,
    portal.w,portal.h,portal.cube)
  if blocker and blocker.prop then return true end
  -- a portal on the crush cube's own surface can't exist, but check touching too:
  -- the cube resting right over a floor portal
  for _,cube in ipairs(cubes) do
    if cube.prop then
      local half=cube[4]*0.5+0.05
      local c=portal.center
      if math.abs(c[1]-cube[1])<half+portal.h*0.5 and math.abs(c[3]-cube[3])<half+portal.h*0.5 and
        c[2]>=cube[2]-half-0.1 and c[2]<=cube[2]+half+0.1 then
        -- close enough to touch: test the rim with a little margin
        if player.portalBlockedAt(portal.center,portal.normal,portal.u,portal.v,
          portal.w+0.1,portal.h+0.1,portal.cube)==cube then return true end
      end
    end
  end
  return false
end

function player.refreshPortalState()
  local blue,orange=player.portals.blue,player.portals.orange
  player.portalBlocked={}
  if blue and player.portalCoveredByProp(blue) then player.portalBlocked.blue=true end
  if orange and player.portalCoveredByProp(orange) then player.portalBlocked.orange=true end
  player.portalsAreOpen=blue~=nil and orange~=nil and
    not player.portalBlocked.blue and not player.portalBlocked.orange
end

function player.portalsOpen()
  return player.portalsAreOpen==true
end

-- Is the player at (x, feetY, z) inside an opening in this block?
function player.inPortalHole(cube,x,feetY,z)
  if not player.portalsOpen() then return false end
  for _,portal in pairs(player.portals) do
    if portal.cube==cube then
      local n=portal.normal
      local ox,oz=x-portal.center[1],z-portal.center[3]
      if math.abs(n[2])<0.5 then
        -- wall portal: inside the opening sideways, standing at its bottom or higher
        local depth=ox*n[1]+oz*n[3]
        local side=ox*portal.u[1]+oz*portal.u[3]
        if depth>-1.5 and depth<player.radius+0.3 and
          math.abs(side)<=portal.w*0.5+0.05 and
          feetY>=portal.center[2]-portal.h*0.5-0.45 then
          return true
        end
      elseif n[2]>0.5 then
        -- portal on top of the block: you can drop into it
        local a=ox*portal.u[1]+oz*portal.u[3]
        local b=ox*portal.v[1]+oz*portal.v[3]
        local rw,rh=portal.w*0.5-player.radius*0.4,portal.h*0.5-player.radius*0.4
        if rw>0 and rh>0 and (a/rw)^2+(b/rh)^2<=1 and feetY<=portal.center[2]+0.05 then
          return true
        end
      end
    end
  end
  return false
end

-- Is (x, z) over an open portal on the ground?
function player.overGroundPortal(x,z)
  if not player.portalsOpen() then return false end
  for _,portal in pairs(player.portals) do
    if not portal.cube then
      local ox,oz=x-portal.center[1],z-portal.center[3]
      local a=ox*portal.u[1]+oz*portal.u[3]
      local b=ox*portal.v[1]+oz*portal.v[3]
      local rw,rh=portal.w*0.5-player.radius*0.4,portal.h*0.5-player.radius*0.4
      if rw>0 and rh>0 and (a/rw)^2+(b/rh)^2<=1 then return true end
    end
  end
  return false
end

-- Move the player through: same offset, direction and speed at the other portal.
function player.crossPortal(entry,exit,velocityX,velocityZ)
  local eye=player.eyeHeight or 1.7
  local cx,cy,cz=player.portalMapPoint(entry,exit,player.x,player.y+eye,player.z)
  local vx,vy,vz=player.portalMapPoint(entry,exit,velocityX,player.velocityY,velocityZ,true)
  local fx,fy,fz=player.portalMapPoint(entry,exit,
    math.sin(camera.yaw)*math.cos(camera.pitch),math.sin(camera.pitch),
    math.cos(camera.yaw)*math.cos(camera.pitch),true)
  local oldYaw=camera.yaw
  if fx*fx+fz*fz>0.01 then camera.yaw=math.atan2(fx,fz) end
  camera.pitch=clamp(math.asin(clamp(fy,-1,1)),-1.45,1.45)
  freeCamera.playerYaw=freeCamera.playerYaw+(camera.yaw-oldYaw)
  player.x,player.y,player.z=cx,cy-eye,cz
  if math.abs(exit.normal[2])<0.5 then
    -- out of a wall portal: never with your feet below its bottom edge
    player.y=math.max(player.y,exit.center[2]-exit.h*0.5)
  end
  player.velocityY=vy
  local bothWalls=math.abs(entry.normal[2])<0.5 and math.abs(exit.normal[2])<0.5
  if bothWalls then
    -- walking keeps going on its own (you now face the new way); carry any extra fling
    local mx,_,mz=player.portalMapPoint(entry,exit,player.portalMomentumX,0,player.portalMomentumZ,true)
    player.portalMomentumX,player.portalMomentumZ=mx,mz
  else
    player.portalMomentumX,player.portalMomentumZ=vx,vz
  end
  if exit.normal[2]>0.5 then
    -- out of a floor portal: your eyes come out first, so pop up fast enough
    -- for the whole body to clear the floor
    player.velocityY=math.max(player.velocityY,8.5)
  end
  player.grounded=false
  player.portalCooldown=0.05
  player.portalPrevSide={}
  if not freeCamera.active then camera.x,camera.y,camera.z=player.x,player.y+player.eyeHeight,player.z end
  playGameSound("swing")
end

function player.updatePortalTravel(dt)
  for _,portal in pairs(player.portals) do portal.age=portal.age+dt end
  for index=#player.portalBeams,1,-1 do
    local beam=player.portalBeams[index]
    beam.time=beam.time-dt
    if beam.time<=0 then table.remove(player.portalBeams,index) end
  end
  player.portalCooldown=math.max(0,player.portalCooldown-dt)
  -- speed carried out of a portal, with collisions
  local mx,mz=player.portalMomentumX,player.portalMomentumZ
  if math.abs(mx)+math.abs(mz)>0.05 and not player.dead then
    local steps=math.max(1,math.ceil(math.max(math.abs(mx),math.abs(mz))*dt/0.1))
    for _=1,steps do
      local nextX=player.x+mx*dt/steps
      if not playerTouchesCube(nextX,player.y,player.z) then player.x=nextX else mx=0 end
      local nextZ=player.z+mz*dt/steps
      if not playerTouchesCube(player.x,player.y,nextZ) then player.z=nextZ else mz=0 end
    end
    local keep=player.grounded and math.max(0,1-6*dt) or math.max(0,1-0.2*dt)
    player.portalMomentumX,player.portalMomentumZ=mx*keep,mz*keep
    if not freeCamera.active then camera.x,camera.z=player.x,player.z end
  else
    player.portalMomentumX,player.portalMomentumZ=0,0
  end
  local previous=player.portalPrev or {player.x,player.y,player.z}
  local velocityX,velocityZ=0,0
  if dt>0 then velocityX,velocityZ=(player.x-previous[1])/dt,(player.z-previous[3])/dt end
  player.portalPrev={player.x,player.y,player.z}
  player.portalPrevSide=player.portalPrevSide or {}
  if player.dead or not player.portalsOpen() then
    player.portalPrevSide={}
    return
  end
  -- cross when your middle passes through the portal surface inside the oval
  for _,pair in ipairs({{player.portals.blue,player.portals.orange},{player.portals.orange,player.portals.blue}}) do
    local entry,exit=pair[1],pair[2]
    local n=entry.normal
    local eye=player.eyeHeight or 1.7
    local ox,oy,oz=player.x-entry.center[1],player.y+eye-entry.center[2],player.z-entry.center[3]
    local side=ox*n[1]+oy*n[2]+oz*n[3]
    local a=ox*entry.u[1]+oy*entry.u[2]+oz*entry.u[3]
    local b=ox*entry.v[1]+oy*entry.v[2]+oz*entry.v[3]
    local inside=(a/(entry.w*0.5+0.1))^2+(b/(entry.h*0.5+0.5))^2<=1
    local before=player.portalPrevSide[entry]
    player.portalPrevSide[entry]=side
    if before and before>=0 and side<0 and inside and player.portalCooldown<=0 then
      player.crossPortal(entry,exit,velocityX,velocityZ)
      return
    end
  end
end

function player.drawPortal(colorName,portal)
  local n=portal.normal
  local cx,cy,cz=portal.center[1]+n[1]*0.02,portal.center[2]+n[2]*0.022,portal.center[3]+n[3]*0.02
  if (camera.x-cx)*n[1]+(camera.y-cy)*n[2]+(camera.z-cz)*n[3]<=0 then return end -- back side
  local color=player.portalColors[colorName]
  local open=player.portalsOpen()
  local grow=math.min(1,portal.age/0.15)
  local time=SDL.SDL_GetTicks()/1000
  local function oval(scale,r,g,b,a,wobble)
    local points={}
    for index=0,23 do
      local angle=index/24*math.pi*2
      local wave=1+(wobble or 0)*math.sin(angle*3+time*6)
      local along=math.cos(angle)*portal.w*0.5*scale*grow*wave
      local upward=math.sin(angle)*portal.h*0.5*scale*grow*wave
      points[#points+1]={cx+portal.u[1]*along+portal.v[1]*upward,
        cy+portal.u[2]*along+portal.v[2]*upward,cz+portal.u[3]*along+portal.v[3]*upward}
    end
    fillPolygon(points,r,g,b,a)
  end
  oval(1.06,color[1],color[2],color[3],110,0.03)
  oval(1.0,color[1],color[2],color[3],255)
  local viewTexture=not player.drawingPortalView and player.portalViewReady[colorName]
  if open and viewTexture and grow>=1 then
    -- the view through to the other portal; the oval is clipped at the
    -- camera, so it keeps showing the other side right up to walking through
    local oval3d={}
    for index=0,31 do
      local angle=index/32*math.pi*2
      local along=math.cos(angle)*portal.w*0.5*0.88
      local upward=math.sin(angle)*portal.h*0.5*0.88
      oval3d[#oval3d+1]={cx+portal.u[1]*along+portal.v[1]*upward,
        cy+portal.u[2]*along+portal.v[2]*upward,cz+portal.u[3]*along+portal.v[3]*upward}
    end
    local points=clipWorldPolygon(oval3d)
    if #points>=3 then
      local first=points[1]
      local firstUV={first[1]/width,first[2]/height}
      for index=2,#points-1 do
        local a,b=points[index],points[index+1]
        player.queueModelTriangle({first,a,b},
          {nil,nil,nil,nil,firstUV,{a[1]/width,a[2]/height},{b[1]/width,b[2]/height}},
          viewTexture,255,255,255,255)
      end
      player.flushModelBatch()
      return
    end
  end
  if open then
    local pulse=0.5+0.5*math.sin(time*4)
    oval(0.86,math.floor(color[1]*0.35),math.floor(color[2]*0.35),math.floor(color[3]*0.35),255)
    oval(0.62,math.floor(color[1]*(0.5+0.3*pulse)),math.floor(color[2]*(0.5+0.3*pulse)),
      math.floor(color[3]*(0.5+0.3*pulse)),200,0.08)
    oval(0.3,255,255,255,90,0.15)
  else
    oval(0.86,25,28,34,255)
  end
end

function player.drawGroundPortals()
  for colorName,portal in pairs(player.portals) do
    if not portal.cube then player.drawPortal(colorName,portal) end
  end
end

function player.drawPortalBeams()
  for _,beam in ipairs(player.portalBeams) do
    local c=beam.color
    line3D(beam.from,beam.to,c[1],c[2],c[3])
    local sx,sy=project(beam.to[1],beam.to[2],beam.to[3])
    if sx then
      color(c[1],c[2],c[3])
      rect(sx-4,sy-4,8,8)
    end
  end
end

function player.drawPortalHud()
  if weapon.mode~="portalgun" or not weapon.equipped or player.dead then return end
  for index,colorName in ipairs({"blue","orange"}) do
    local c=player.portalColors[colorName]
    local x=width*0.5+(index==1 and -26 or 18)
    color(c[1],c[2],c[3])
    if player.portals[colorName] then
      rect(x,height*0.5-4,8,8)
    else
      rect(x,height*0.5-4,8,2)
      rect(x,height*0.5+2,8,2)
    end
  end
end

local function updateEnemy(dt)
  if enemy.ragdoll then
    local playerBody
    if not player.dead then
      playerBody = {
        x = player.x,
        y = player.y,
        z = player.z,
        radius = player.radius,
        height = player.height,
      }
    end
    ragdollPhysics.update(enemy.ragdoll,dt,cubes,playerBody)
  end
  if not enemy.active then return end
  enemy.animationTime=enemy.animationTime+dt
  enemy.attackCooldown=math.max(0,enemy.attackCooldown-dt)
  enemy.contactCooldown=math.max(0,enemy.contactCooldown-dt)
  enemy.shotFlash=math.max(0,enemy.shotFlash-dt)
  enemy.flashTime=math.max(0,enemy.flashTime-dt)
  local toX,toZ=player.x-enemy.x,player.z-enemy.z
  local distance=math.sqrt(toX*toX+toZ*toZ)
  enemy.pathTimer=math.max(0,enemy.pathTimer-dt)

  local function enemyCanSeePlayer()
    local origin={enemy.x,enemy.y+0.6,enemy.z}
    local target={player.x,player.y+1.0,player.z}
    local deltaX,deltaY,deltaZ=target[1]-origin[1],target[2]-origin[2],target[3]-origin[3]
    local targetDistance=math.sqrt(deltaX*deltaX+deltaY*deltaY+deltaZ*deltaZ)
    if targetDistance<=0.001 then return true end
    local direction={deltaX/targetDistance,deltaY/targetDistance,deltaZ/targetDistance}
    for _,cube in ipairs(cubes) do
      local half=cube[4]*0.5
      local obstruction=rayBoxDistance(origin,direction,
        {cube[1]-half,cube[2]-half,cube[3]-half},
        {cube[1]+half,cube[2]+half,cube[3]+half},targetDistance)
      if obstruction and obstruction<targetDistance-0.2 then return false end
    end
    return true
  end

  local wantsToShoot=enemy.brain.update(enemy,dt,{
    player=player,
    cubes=cubes,
    radius=enemy.size*0.34,
    canSeePlayer=enemyCanSeePlayer,
    playerDead=player.dead,
  })

  if wantsToShoot and enemy.attackCooldown<=0 then
    enemy.attackCooldown=1.15
    enemy.shotFlash=0.10
    playGameSound("enemyPistol")
    local origin={enemy.x+math.sin(enemy.yaw)*enemy.size*0.4,enemy.y+0.23,
      enemy.z+math.cos(enemy.yaw)*enemy.size*0.4}
    local target={player.x,player.y+1.0,player.z}
    local deltaX,deltaY,deltaZ=target[1]-origin[1],target[2]-origin[2],target[3]-origin[3]
    local targetDistance=math.sqrt(deltaX*deltaX+deltaY*deltaY+deltaZ*deltaZ)
    if targetDistance>0 then
      local direction={deltaX/targetDistance,deltaY/targetDistance,deltaZ/targetDistance}
      local blocked=false
      for _,cube in ipairs(cubes) do
        local half=cube[4]*0.5
        local obstruction=rayBoxDistance(origin,direction,
          {cube[1]-half,cube[2]-half,cube[3]-half},
          {cube[1]+half,cube[2]+half,cube[3]+half},targetDistance)
        if obstruction and obstruction<targetDistance-0.2 then
          blocked=true
          break
        end
      end
      if not blocked then player.damage(8) end
    end
  end

  if distance<=enemy.size*0.5+player.radius and enemy.contactCooldown<=0 then
    player.damage(12)
    enemy.contactCooldown=0.8
  end
end

local function attackBoxCorner(box,side,vertical,depth)
  local cosYaw,sinYaw=math.cos(box.yaw),math.sin(box.yaw)
  local cosPitch,sinPitch=math.cos(box.pitch),math.sin(box.pitch)
  local yawDepth=-sinPitch*vertical+cosPitch*depth
  return {
    box.originX+cosYaw*side+sinYaw*yawDepth,
    box.originY+cosPitch*vertical+sinPitch*depth,
    box.originZ-sinYaw*side+cosYaw*yawDepth,
  }
end

local function drawAttackBox(box)
  local corners={}
  for _,depth in ipairs({box.near,box.far}) do
    for _,vertical in ipairs({-box.halfHeight,box.halfHeight}) do
      for _,side in ipairs({-box.halfWidth,box.halfWidth}) do
        corners[#corners+1]=attackBoxCorner(box,side,vertical,depth)
      end
    end
  end

  local red,green,blue=box.hit and 55 or 235,box.hit and 235 or 55,box.hit and 100 or 55
  local edges={{1,2},{3,4},{1,3},{2,4},{5,6},{7,8},{5,7},{6,8},
    {1,5},{2,6},{3,7},{4,8}}
  for _,edge in ipairs(edges) do
    line3D(corners[edge[1]],corners[edge[2]],red,green,blue)
  end
end

-- Can anything inside this sphere be seen? Off-screen models are skipped
-- before any of their triangles are processed. In a portal view only the
-- portal's area on screen counts (player.viewRect).
function player.sphereVisible(x,y,z,radius)
  local cx,cy,cz=rotatePoint(x,y,z)
  if cz+radius<nearClipDistance then return false end
  if cz<=radius then return true end
  local focal=height*0.5/math.tan(fov*0.5)
  local sx=width*0.5+cx/cz*focal
  local sy=height*0.5-cy/cz*focal
  local sr=radius/cz*focal*1.25
  local rect=player.viewRect
  local x0,y0,x1,y1=0,0,width,height
  if rect then x0,y0,x1,y1=rect[1],rect[2],rect[3],rect[4] end
  return sx+sr>=x0 and sx-sr<=x1 and sy+sr>=y0 and sy-sr<=y1
end

-- Draws the whole 3D world from the current camera. view (optional):
-- skipCube = a block not to draw, skipGround = don't draw the ground layer.
-- Used for the normal view and for the view seen through a portal.
function player.drawWorldScene(view)
  view=view or {}
  drawBackground()
  if not view.skipGround then
    drawGround()
    for _, cube in ipairs(cubes) do
      if cube~=view.skipCube then
        player.lighting.drawCubeShadow(cube[1], cube[2], cube[3], cube[4])
      end
    end
    player.drawDropZone()
    player.drawBloodPools()
    player.drawGroundPortals()
    player.lighting.drawCubeShadow(player.crushButton.x,0.45,player.crushButton.z,0.5,80)
    if player.healthStation.active then
      player.lighting.drawCubeShadow(player.healthStation.x, 0.7, player.healthStation.z, 1.1, 90)
    end
  end

  local worldObjects = {}
  for _, cube in ipairs(cubes) do
    if cube~=view.skipCube and player.sphereVisible(cube[1],cube[2],cube[3],cube[4]*0.87) then
      local _, _, depth = rotatePoint(cube[1], cube[2], cube[3])
      worldObjects[#worldObjects+1] = { kind="cube", object=cube, depth=depth }
    end
  end
  for _, magazine in ipairs(ammoBlock.dropped) do
    local _, _, depth = rotatePoint(magazine.x, magazine.y, magazine.z)
    worldObjects[#worldObjects+1] = { kind="magazine", object=magazine, depth=depth }
  end
  if enemy.active and player.sphereVisible(enemy.x,enemy.y,enemy.z,1.4) then
    local _, _, depth = rotatePoint(enemy.x, enemy.y, enemy.z)
    worldObjects[#worldObjects+1]={
      kind="shadow",object={x=enemy.x,z=enemy.z,size=enemy.size},depth=depth+0.001,
    }
    worldObjects[#worldObjects+1] = { kind="enemy", depth=depth }
  elseif enemy.ragdoll and player.sphereVisible(
    enemy.ragdoll.nodes[enemy.ragdoll.indices.pelvis].x,
    enemy.ragdoll.nodes[enemy.ragdoll.indices.pelvis].y,
    enemy.ragdoll.nodes[enemy.ragdoll.indices.pelvis].z,1.8) then
    local pelvis=enemy.ragdoll.nodes[enemy.ragdoll.indices.pelvis]
    local _,_,depth=rotatePoint(pelvis.x,pelvis.y,pelvis.z)
    if not enemy.ragdoll.crushed then -- a flattened body needs no blob shadow
      worldObjects[#worldObjects+1]={
        kind="shadow",object={x=pelvis.x,z=pelvis.z,size=enemy.size},depth=depth+0.001,
      }
    end
    worldObjects[#worldObjects+1]={
      kind="enemyRagdoll",object=enemy.ragdoll,
      depth=depth+(enemy.ragdoll.crushed and 4 or 0),
    }
  end
  if player.healthStation.active then
    local _,_,depth=rotatePoint(
      player.healthStation.x,player.healthStation.y,player.healthStation.z
    )
    worldObjects[#worldObjects+1]={kind="healthStation",depth=depth}
  end
  for colorName,portal in pairs(player.portals) do
    if portal.cube then
      local _,_,depth=rotatePoint(portal.center[1],portal.center[2],portal.center[3])
      worldObjects[#worldObjects+1]={kind="portal",object=portal,colorName=colorName,depth=depth-0.3}
    end
  end
  do
    local button=player.crushButton
    local _,_,depth=rotatePoint(button.x,0.6,button.z)
    worldObjects[#worldObjects+1]={kind="crushButton",depth=depth}
  end
  if player.dead and player.ragdoll and player.sphereVisible(
    player.ragdoll.nodes[player.ragdoll.indices.pelvis].x,
    player.ragdoll.nodes[player.ragdoll.indices.pelvis].y,
    player.ragdoll.nodes[player.ragdoll.indices.pelvis].z,1.8) then
    local pelvis=player.ragdoll.nodes[player.ragdoll.indices.pelvis]
    local _,_,depth=rotatePoint(pelvis.x,pelvis.y,pelvis.z)
    worldObjects[#worldObjects+1]={
      kind="ragdoll",object=player.ragdoll,
      depth=depth+(player.ragdoll.crushed and 4 or 0),
    }
  end
  for _,remotePlayer in ipairs(player.network.players) do
    if remotePlayer.id~=player.network.localId and
      player.sphereVisible(remotePlayer.x,remotePlayer.y+0.9,remotePlayer.z,1.4) then
      worldObjects[#worldObjects+1] = {
        kind="remote",
        object=remotePlayer,
        depth=select(3,rotatePoint(
          remotePlayer.x,remotePlayer.y+0.9,remotePlayer.z
        )),
      }
    end
  end
  if view.showSelf and not player.dead and
    player.sphereVisible(player.x,player.y+0.9,player.z,1.4) then
    local _,_,depth=rotatePoint(player.x,player.y+0.9,player.z)
    worldObjects[#worldObjects+1]={kind="self",depth=depth}
  end
  table.sort(worldObjects, function(a, b) return a.depth > b.depth end)

  for _, item in ipairs(worldObjects) do
    if item.kind == "cube" then
      local cube = item.object
      drawCube(cube[1], cube[2], cube[3], cube[4], cube.prop and {138,144,150} or nil)
    elseif item.kind == "shadow" then
      local shadow=item.object
      player.drawGroundShadow(shadow.x,shadow.z,shadow.size)
    elseif item.kind == "magazine" then
      ammoBlock:drawDropped(item.object)
    elseif item.kind == "remote" then
      drawRiggedPlayerCharacter(item.object)
    elseif item.kind == "ragdoll" then
      player.drawRagdoll(item.object)
    elseif item.kind == "enemyRagdoll" then
      player.drawCombineEnemy(item.object)
    elseif item.kind == "healthStation" then
      player.drawHealthStation()
    elseif item.kind == "crushButton" then
      player.drawCrushButton()
    elseif item.kind == "portal" then
      player.drawPortal(item.colorName,item.object)
    elseif item.kind == "enemy" then
      drawEnemy()
    elseif item.kind == "self" then
      drawRiggedPlayerCharacter()
    end
  end
  drawCrossbowProjectiles()
  player.drawBloodParticles()
  player.drawPortalBeams()
end


-- Seeing through portals: each frame the world is drawn from a camera placed
-- behind the OTHER portal into an off-screen picture, which is then shown
-- inside this portal's oval. The surface the exit portal sits on is left out
-- so it doesn't block the view.
player.portalViewTextures={}
player.portalViewReady={}

-- Where a point/direction in front of `entry` comes out of `exit`.
function player.portalMapPoint(entry,exit,x,y,z,isDirection)
  local rx,ry,rz=x,y,z
  if not isDirection then rx,ry,rz=x-entry.center[1],y-entry.center[2],z-entry.center[3] end
  local a=rx*entry.u[1]+ry*entry.u[2]+rz*entry.u[3]
  local b=rx*entry.v[1]+ry*entry.v[2]+rz*entry.v[3]
  local d=rx*entry.normal[1]+ry*entry.normal[2]+rz*entry.normal[3]
  -- turned around (180 degrees about the portal's up axis)
  local ox=-a*exit.u[1]+b*exit.v[1]-d*exit.normal[1]
  local oy=-a*exit.u[2]+b*exit.v[2]-d*exit.normal[2]
  local oz=-a*exit.u[3]+b*exit.v[3]-d*exit.normal[3]
  if isDirection then return ox,oy,oz end
  return exit.center[1]+ox,exit.center[2]+oy,exit.center[3]+oz
end

function player.renderPortalViews()
  player.portalViewReady={}
  local blue,orange=player.portals.blue,player.portals.orange
  if not blue or not orange or not player.portalsOpen() then return end
  local saved={camera.x,camera.y,camera.z,camera.yaw,camera.pitch}
  for _,pair in ipairs({{"blue",blue,orange},{"orange",orange,blue}}) do
    local name,entry,exit=pair[1],pair[2],pair[3]
    local n=entry.normal
    local facing=(saved[1]-entry.center[1])*n[1]+(saved[2]-entry.center[2])*n[2]+
      (saved[3]-entry.center[3])*n[3]>0
    -- the portal's area on screen (seen from the real camera)
    local rect
    if facing then
      local oval3d={}
      for index=0,15 do
        local angle=index/16*math.pi*2
        local along,upward=math.cos(angle)*entry.w*0.5,math.sin(angle)*entry.h*0.5
        oval3d[#oval3d+1]={entry.center[1]+entry.u[1]*along+entry.v[1]*upward,
          entry.center[2]+entry.u[2]*along+entry.v[2]*upward,
          entry.center[3]+entry.u[3]*along+entry.v[3]*upward}
      end
      local projected=clipWorldPolygon(oval3d)
      if #projected>=3 then
        rect={math.huge,math.huge,-math.huge,-math.huge}
        for _,point in ipairs(projected) do
          rect[1],rect[2]=math.min(rect[1],point[1]),math.min(rect[2],point[2])
          rect[3],rect[4]=math.max(rect[3],point[1]),math.max(rect[4],point[2])
        end
        rect[1],rect[2]=math.max(0,rect[1]),math.max(0,rect[2])
        rect[3],rect[4]=math.min(width,rect[3]),math.min(height,rect[4])
        local distance=math.sqrt((saved[1]-entry.center[1])^2+(saved[2]-entry.center[2])^2+
          (saved[3]-entry.center[3])^2)
        -- off screen, too small, or far away: just show the swirl
        if rect[3]-rect[1]<36 or rect[4]-rect[2]<36 or distance>30 then rect=nil end
      end
    end
    if rect then
      -- half resolution: the portal view is softer but costs much less to fill
      local view=player.portalViewTextures[name]
      local viewW,viewH=math.max(1,math.floor(width/2)),math.max(1,math.floor(height/2))
      if not view or view.w~=viewW or view.h~=viewH then
        view={w=viewW,h=viewH,texture=SDL.SDL_CreateTexture(renderer,372645892,2,viewW,viewH)}
        player.portalViewTextures[name]=view
      end
      if view.texture~=nil then
        local forwardX=math.sin(saved[4])*math.cos(saved[5])
        local forwardY=math.sin(saved[5])
        local forwardZ=math.cos(saved[4])*math.cos(saved[5])
        camera.x,camera.y,camera.z=player.portalMapPoint(entry,exit,saved[1],saved[2],saved[3])
        local fx,fy,fz=player.portalMapPoint(entry,exit,forwardX,forwardY,forwardZ,true)
        camera.yaw=math.atan2(fx,fz)
        camera.pitch=math.asin(clamp(fy,-1,1))
        player.flushModelBatch()
        SDL.SDL_SetRenderTarget(renderer,view.texture)
        -- draw at half size: all drawing uses width/height, so shrink them for now
        local fullWidth,fullHeight=width,height
        local shrinkX,shrinkY=view.w/fullWidth,view.h/fullHeight
        width,height=view.w,view.h
        color(120,170,210)
        SDL.SDL_RenderClear(renderer)
        player.viewRect={rect[1]*shrinkX,rect[2]*shrinkY,rect[3]*shrinkX,rect[4]*shrinkY}
        player.drawingPortalView=true
        -- your own body shows up through portals too (facing your real view)
        local savedBodyYaw=freeCamera.playerYaw
        if not freeCamera.active then freeCamera.playerYaw=saved[4] end
        player.drawWorldScene({
          skipCube=exit.cube,
          skipGround=(not exit.cube and exit.normal[2]>0.5) or camera.y<0.02,
          showSelf=true,
        })
        freeCamera.playerYaw=savedBodyYaw
        player.drawingPortalView=false
        player.viewRect=nil
        player.flushModelBatch()
        width,height=fullWidth,fullHeight
        SDL.SDL_SetRenderTarget(renderer,nil)
        camera.x,camera.y,camera.z,camera.yaw,camera.pitch=saved[1],saved[2],saved[3],saved[4],saved[5]
        player.portalViewReady[name]=view.texture
      end
    end
  end
end

while running do
  
  while SDL.SDL_PollEvent(event) ~= 0 do
    if tonumber(event.type) == SDL_QUIT then
      running = false
    elseif tonumber(event.type) == SDL_WINDOWEVENT then
      local we = ffi.cast("SDL_WindowEvent *", event)
      if we.event == SDL_WINDOWEVENT_RESIZED or we.event == SDL_WINDOWEVENT_SIZE_CHANGED then
        width, height = we.data1, we.data2
      end
    elseif tonumber(event.type) == 0x303 and
      (pauseMenu.consoleOpen or player.menu.open and
        (player.menu.page=="join" or player.menu.editField=="name")) then
      local textEvent=ffi.cast("SDL_TextInputEvent *",event)
      local typed=ffi.string(textEvent.text):gsub("[^ -~]","")
      if pauseMenu.consoleOpen then
        pauseMenu.consoleInput=(pauseMenu.consoleInput..typed):sub(1,80)
      elseif player.menu.editField=="name" then
        local settings=player.serverList.settings
        settings.name=(settings.name..typed:gsub("[^%w ]","")):sub(1,16)
      else
        typed=typed:gsub("[^%d%.]","")
        player.menu.joinAddress=(player.menu.joinAddress..typed):sub(1,15)
      end
    elseif tonumber(event.type) == 0x300 then
      local keyEvent=ffi.cast("SDL_KeyboardEvent *",event)
      if keyEvent["repeat"]==0 then
        if player.menu.open then
          if player.menu.editField=="name" and keyEvent.sym==8 then
            local settings=player.serverList.settings
            settings.name=settings.name:sub(1,-2)
          elseif player.menu.editField=="name" and (keyEvent.sym==13 or keyEvent.sym==27) then
            player.finishNameEdit()
          elseif player.menu.page=="join" and keyEvent.sym==8 then
            player.menu.joinAddress=player.menu.joinAddress:sub(1,-2)
          elseif player.menu.page=="join" and keyEvent.sym==13 then
            if player.menu.joinAddress:match("^%d+%.%d+%.%d+%.%d+$") then
              player.startMenuNetwork("client")
            else
              player.menu.networkMessage="ENTER A VALID IPV4 ADDRESS"
            end
          elseif keyEvent.sym==27 then
            if player.menu.page=="main" then
              running=false
            elseif player.menu.page=="lobby" then
              player.network:close()
              player.network=player.networkFactory("off")
              player.menu.page="multiplayer"
            else
              SDL.SDL_StopTextInput()
              local page=player.menu.page
              player.menu.page=(page=="join" or page=="browse") and "multiplayer" or "main"
              player.menu.networkMessage=""
            end
          end
        elseif pauseMenu.consoleOpen then
          if keyEvent.sym==13 then
            pauseMenu.addConsoleLine(">"..pauseMenu.consoleInput)
            pauseMenu.executeConsoleCommand()
            if player.dead then pauseMenu.closeDeveloperConsole() end
          elseif keyEvent.sym==8 then
            pauseMenu.consoleInput=pauseMenu.consoleInput:sub(1,-2)
          elseif keyEvent.sym==27 then
            pauseMenu.closeDeveloperConsole()
            pauseMenu.escapeHeld=true
          elseif keyEvent.scancode==53 then
            pauseMenu.closeDeveloperConsole()
          end
        elseif keyEvent.scancode==53 and not pauseMenu.open and not player.dead and
          not player.menu.open then
          pauseMenu.openDeveloperConsole()
        end
      end
    elseif tonumber(event.type) == SDL_MOUSEMOTION then
      local me = ffi.cast("SDL_MouseMotionEvent *", event)
      if player.menu.open then
        player.menu.mouseX,player.menu.mouseY=me.x,me.y
      elseif pauseMenu.open or pauseMenu.consoleOpen then
        pauseMenu.mouseX,pauseMenu.mouseY=me.x,me.y
      elseif not pauseMenu.consoleOpen then
        camera.yaw = camera.yaw + me.xrel * 0.0022
        camera.pitch = clamp(camera.pitch - me.yrel * 0.0022, -1.45, 1.45)
      end
    elseif tonumber(event.type) == SDL_MOUSEBUTTONDOWN or tonumber(event.type) == SDL_MOUSEBUTTONUP then
      local be = ffi.cast("SDL_MouseButtonEvent *", event)
      if be.button == SDL_LEFT_MOUSE_BUTTON then
        if be.state == 1 then
          if player.menu.open then
            player.menu.mouseX,player.menu.mouseY=be.x,be.y
            player.handleMenuClick(be.x,be.y)
          elseif pauseMenu.open then
            pauseMenu.mouseX,pauseMenu.mouseY=be.x,be.y
            local buttons=pauseMenuButtons()
            if pointInRect(be.x,be.y,buttons.resume) then
              pauseMenu.open=false
              pauseMenu.suppressAttack=true
              SDL.SDL_SetRelativeMouseMode(1)
              SDL.SDL_ShowCursor(0)
              last=SDL.SDL_GetTicks()
            elseif pointInRect(be.x,be.y,buttons.quit) then
              running=false
            end
          elseif not player.dead and not pauseMenu.consoleOpen then
            -- Clicking only attacks; it no longer pulls out the crowbar on its own.
            weapon.attackPressed = true
            weapon.attackHeld = true
          end
        elseif be.state == 0 then
          weapon.attackHeld = false
          weapon.swinging = false
        end
      end
    end
  end

  local keys = SDL.SDL_GetKeyboardState(keyCount)
  local escapeDown=keys[41]~=0
  if not player.dead and not player.menu.open and not pauseMenu.consoleOpen and
    escapeDown and not pauseMenu.escapeHeld then
    pauseMenu.open=not pauseMenu.open
    weapon.attackHeld=false
    weapon.swinging=false
    weapon.attackBox=nil
    SDL.SDL_SetRelativeMouseMode(pauseMenu.open and 0 or 1)
    SDL.SDL_ShowCursor(pauseMenu.open and 1 or 0)
    if not pauseMenu.open then pauseMenu.suppressAttack=true end
    last=SDL.SDL_GetTicks()
  end
  pauseMenu.escapeHeld=escapeDown

  if pauseMenu.open and not player.dead and not player.menu.open then
    SDL.SDL_GetMouseState(menuMouseX,menuMouseY)
    pauseMenu.mouseX=menuMouseX[0]
    pauseMenu.mouseY=menuMouseY[0]
    if keys[40]~=0 then
      pauseMenu.open=false
      pauseMenu.suppressAttack=true
      SDL.SDL_SetRelativeMouseMode(1)
      SDL.SDL_ShowCursor(0)
      last=SDL.SDL_GetTicks()
    elseif keys[20]~=0 then
      running=false
    end
  end

  if player.menu.open then
    SDL.SDL_SetRelativeMouseMode(0)
    SDL.SDL_ShowCursor(1)
    SDL.SDL_GetMouseState(menuMouseX,menuMouseY)
    player.menu.mouseX,player.menu.mouseY=menuMouseX[0],menuMouseY[0]
    local now=os.clock()
    if now>=player.menu.nextNetworkCheck then
      player.menu.multiplayerAvailable=player.network.hasNetwork()
      player.menu.nextNetworkCheck=now+1
    end
    local page=player.menu.page
    if page=="browse" then
      player.serverList.poll()
      local seconds=SDL.SDL_GetTicks()/1000
      if seconds>=(player.menu.nextListRefresh or 0) then
        player.serverList.refresh()
        player.menu.nextListRefresh=seconds+8
      end
    end
    if (page=="multiplayer" or page=="lobby" or page=="join") and
      now>=(player.menu.nextStatusCheck or 0) then
      player.refreshNetworkStatus()
      player.menu.nextStatusCheck=now+3
    end
    if player.menu.page=="lobby" then
      player.network:update(player.x,player.y,player.z,camera.yaw,"none",
        player.serverList.settings.name)
      player.syncPortalSetting()
      player.updatePublicServer()
    end
    player.drawStartMenu()
  elseif pauseMenu.consoleOpen then
    pauseMenu.drawConsole()
  elseif pauseMenu.open and not player.dead then
    drawPauseMenu()
  else
  local modeBeforeInput=weapon.mode
  local equippedBeforeInput=weapon.equipped
  local mouseButtons=tonumber(SDL.SDL_GetMouseState(nil,nil)) or 0
  local leftMouseDown=mouseButtons%2==1
  if player.dead then
    weapon.attackHeld=false
    weapon.attackPressed=false
  elseif pauseMenu.suppressAttack then
    weapon.attackHeld=false
    weapon.attackPressed=false
    if not leftMouseDown then pauseMenu.suppressAttack=false end
  else
    if leftMouseDown and not weapon.attackHeld then weapon.attackPressed=true end
    weapon.attackHeld=leftMouseDown
  end

  local oneDown = keys[30] ~= 0
  if not player.dead and oneDown and not onePressed then
    inventory.selected = 1
    weapon.mode = "crowbar"
    weapon.name = "Crowbar"
    weapon.equipped = true
    weapon.swinging = false
    weapon.swingAnimation = nil
    weapon.swingTime = 0
    weapon.attackBox = nil
  end
  onePressed = oneDown

  local twoDown=keys[31]~=0
  if not player.dead and twoDown and not twoPressed then
    inventory.selected=2
    weapon.mode="pistol"
    weapon.name="Pistol"
    weapon.equipped=true
    weapon.swinging=false
    weapon.swingAnimation=nil
    weapon.swingTime=0
    weapon.attackBox=nil
  end
  twoPressed=twoDown

  local threeDown=keys[32]~=0
  if not player.dead and threeDown and not threePressed then
    inventory.selected=3
    weapon.mode="crossbow"
    weapon.name="Crossbow"
    weapon.equipped=true
    weapon.swinging=false
    weapon.swingAnimation=nil
    weapon.swingTime=0
    weapon.attackBox=nil
  end
  threePressed=threeDown

  if not player.dead and keys[33]~=0 and not player.fourPressed and player.portalGun.mesh and
    player.portalsEnabled then
    inventory.selected=4
    weapon.mode="portalgun"
    weapon.name="Portal Gun"
    weapon.equipped=true
    weapon.swinging=false
    weapon.swingAnimation=nil
    weapon.swingTime=0
    weapon.attackBox=nil
  end
  player.fourPressed=keys[33]~=0

  if not player.dead and weapon.equipped and
    (not equippedBeforeInput or modeBeforeInput~=weapon.mode) then
    weapon.equipAnimationTime=0
  end

  local useDown=keys[8]~=0
  if not player.dead and useDown and not player.crushButton.useHeld and
    player.nearCrushButton() then
    player.pressCrushButton()
  end
  player.crushButton.useHeld=useDown

  local reloadDown=keys[21]~=0
  if not player.dead and weapon.equipped and reloadDown and not reloadPressed then
    if weapon.mode=="crossbow" then
      if crossbowBow.state=="empty" then
        startCrossbowReload()
        if crossbowBow.state=="reloading" then playGameSound("crossbowReload") end
      else
        startCrossbowReload()
      end
    else
      startPistolReload()
    end
  end
  reloadPressed=reloadDown

  local f1Down = keys[58] ~= 0
  if not player.dead and f1Down and not freeCamera.f1Pressed then
    freeCamera.active = not freeCamera.active
    if freeCamera.active then
      freeCamera.playerYaw = camera.yaw
      local forwardX,forwardZ=math.sin(freeCamera.playerYaw),math.cos(freeCamera.playerYaw)
      camera.x=player.x+forwardX*4
      camera.y=player.y+1.4
      camera.z=player.z+forwardZ*4
      camera.yaw=freeCamera.playerYaw+math.pi
    else
      camera.yaw=freeCamera.playerYaw
    end
  end
  freeCamera.f1Pressed = f1Down

  local now = SDL.SDL_GetTicks()
  local dt = math.min((now - last) / 1000, 0.05)
  last = now
  player.updateProps(dt)
  player.updateBlood(dt)
  if player.dead then
    player.updateRagdoll(dt)
    player.updateDeathCamera(dt,keys)
  end
  if weapon.equipped then
    weapon.equipAnimationTime=math.min(
      weapon.equipAnimationTime+dt,
      characterAnimation.equip.duration
    )
  end
  weapon.ammo=normalizeAmmoCount(weapon.ammo,weapon.magazineSize,"magazine")
  weapon.reserveAmmo=normalizeAmmoCount(weapon.reserveAmmo,weapon.reserveCapacity,"reserve")
  weapon.attackCooldown = math.max(0,weapon.attackCooldown-dt)
  weapon.muzzleFlash=math.max(0,weapon.muzzleFlash-dt)
  if weapon.reloadStage>0 then
    weapon.reloadTime=weapon.reloadTime+dt
    if weapon.reloadStage==1 and weapon.reloadTime>=weapon.reload1Duration*0.58 and not weapon.emptyMagazineDropped then
      weapon.emptyMagazineDropped=true
      ammoBlock:spawn(false)
    end
    if weapon.reloadStage==1 and weapon.reloadTime>=weapon.reload1Duration then
      weapon.reloadStage=2
      weapon.reloadTime=0
      weapon.emptyMagazineDropped=false
      playGameSound("reloadFinish")
    elseif weapon.reloadStage==2 and weapon.reloadTime>=weapon.reload2Duration then
      weapon.reloadStage=0
      weapon.reloadTime=0
      weapon.ammo=clamp(weapon.ammo,0,weapon.magazineSize)
      weapon.reserveAmmo=clamp(weapon.reserveAmmo,0,weapon.reserveCapacity)
      local loaded=math.min(weapon.magazineSize-weapon.ammo,weapon.reserveAmmo)
      weapon.ammo=weapon.ammo+loaded
      weapon.reserveAmmo=weapon.reserveAmmo-loaded
    end
  end
  ammoBlock:update(dt)
  local collected=not player.dead and ammoBlock:updatePickup(player,weapon,1.05) or 0
  if collected>0 then playGameSound("reloadFinish") end

  if weapon.attackBox then
    weapon.attackBox.remaining=weapon.attackBox.remaining-dt
    if weapon.attackBox.remaining<=0 then weapon.attackBox=nil end
  end

  local dx, dz = 0, 0
  local fx, fz = math.sin(camera.yaw), math.cos(camera.yaw)
  local rx, rz = math.cos(camera.yaw), -math.sin(camera.yaw)
  if keys[26] ~= 0 then dx, dz = dx + fx, dz + fz end
  if keys[22] ~= 0 then dx, dz = dx - fx, dz - fz end
  if keys[7] ~= 0 then dx, dz = dx + rx, dz + rz end
  if keys[4] ~= 0 then dx, dz = dx - rx, dz - rz end

  local length = player.dead and 0 or math.sqrt(dx * dx + dz * dz)
  -- Crouching only slows you on the ground: in the air (bonus jump) you keep
  -- sprinting; land while still crouched and the sprint switches off.
  local speed = (player.crouching and player.grounded) and player.crouchSpeed or
    ((keys[225] ~= 0) and 8 or 4)
  characterAnimationClock=characterAnimationClock+dt
  characterMovement=length>0 and (speed/8) or 0
  -- Fallback weapon walk sway when no rigged arms are loaded (otherwise the
  -- weapon follows the right hand, see prepareFirstPersonMale07Arms).
  if not (characterRig and characterRig.rightHandAnchors and #characterRig.rightHandAnchors>0) then
    local moving=characterMovement
    weapon.walkSwayPhase=weapon.walkSwayPhase+dt*(6+6*moving)*(moving>0 and 1 or 0)
    local phase=weapon.walkSwayPhase
    local targetX=math.sin(phase)*0.008*moving
    local targetY=-math.abs(math.cos(phase))*0.006*moving
    local targetZ=math.sin(phase*2)*0.003*moving
    local ease=math.min(1,dt*12)
    weapon.walkSwayX=weapon.walkSwayX+(targetX-weapon.walkSwayX)*ease
    weapon.walkSwayY=weapon.walkSwayY+(targetY-weapon.walkSwayY)*ease
    weapon.walkSwayZ=weapon.walkSwayZ+(targetZ-weapon.walkSwayZ)*ease
  end
  if player.dead then
    -- Keep normal player facing fixed while the spectator camera is active.
  elseif freeCamera.active and length>0 then
    local targetYaw=math.atan2(dx,dz)
    local yawDelta=math.atan2(
      math.sin(targetYaw-freeCamera.playerYaw),
      math.cos(targetYaw-freeCamera.playerYaw)
    )
    freeCamera.playerYaw=freeCamera.playerYaw+yawDelta*math.min(1,dt*8)
  end

  updateEnemy(dt)
  updateCrossbowProjectiles(dt)
  updateCrossbowBow(dt)

  -- Flat-line monitor beep when the player or the enemy dies.
  if player.deathSoundPending then
    player.deathSoundPending=false
    playGameSound("deathBeep")
  end
  if enemy.deathSoundPending then
    enemy.deathSoundPending=false
    playGameSound("deathBeep")
  end

  if player.dead then
    -- Death-camera movement runs separately; keep the player and camera detached.
  else
    camera.x = player.x
    camera.z = player.z

    if length > 0 then
    local moveX = dx / length * speed * dt
    local moveZ = dz / length * speed * dt

    local substeps = math.max(1, math.ceil(math.max(math.abs(moveX), math.abs(moveZ)) / 0.12))
    local stepX = moveX / substeps
    local stepZ = moveZ / substeps
    local wallContactThisFrame=false
    local wallNudged=false

    for _ = 1, substeps do
      local nextX = player.x + stepX
      local nextZ = player.z + stepZ

      local function blocked(x, z)
        local playerHeight = player.crouching and player.crouchingHeight or player.standingHeight
        for _, cube in ipairs(cubes) do
          local cx, cy, cz, size = cube[1], cube[2], cube[3], cube[4]
          local h = size * 0.5

          local insideX = x + player.radius > cx-h and x - player.radius < cx+h
          local insideZ = z + player.radius > cz-h and z - player.radius < cz+h
          local playerBottom = player.y
          local playerTop = player.y + playerHeight

          if insideX and insideZ and playerTop > cy-h and playerBottom < cy+h and
            not player.inPortalHole(cube,x,player.y,z) then
            return true
          end
        end
        return false
      end

      if not blocked(nextX, player.z) then
        player.x = nextX
      else
        wallContactThisFrame=true
        if not player.wallContact and not wallNudged and stepX~=0 then
          local nudgeX=player.x-(stepX>0 and 0.025 or -0.025)
          if not blocked(nudgeX,player.z) then player.x=nudgeX end
          wallNudged=true
        end
      end
      if not blocked(player.x, nextZ) then
        player.z = nextZ
      else
        wallContactThisFrame=true
        if not player.wallContact and not wallNudged and stepZ~=0 then
          local nudgeZ=player.z-(stepZ>0 and 0.025 or -0.025)
          if not blocked(player.x,nudgeZ) then player.z=nudgeZ end
          wallNudged=true
        end
      end
    end
    player.wallContact=wallContactThisFrame

    camera.x = player.x
    camera.z = player.z
    else
      player.wallContact=false
    end

    local targetEye = player.crouching and 1.05 or 1.7
    player.eyeHeight = player.eyeHeight + (targetEye - player.eyeHeight) * math.min(1, dt * 12)
    local eyeHeight = player.eyeHeight
    camera.x = player.x
    camera.y = player.y + eyeHeight
    camera.z = player.z

    local floorHeight = supportHeight(player.x, player.z)
    player.grounded = math.abs(player.y - floorHeight) < 0.02

    local wantsCrouch = keys[224] ~= 0
    if player.grounded then player.bonusJumpUsed = false end
    if wantsCrouch then
      -- Bonus jump: holding crouch while still rising after a jump boosts it
      -- so the whole jump reaches bonusJumpMultiplier times the normal height.
      if not player.grounded and not player.bonusJumpUsed and player.velocityY > 0 then
        player.bonusJumpUsed = true
        local normalHeight = player.jumpVelocity^2 / (2 * 18)
        local targetY = player.jumpStartY + normalHeight * player.bonusJumpMultiplier
        if targetY > player.y then
          player.velocityY = math.max(player.velocityY, math.sqrt(2 * 18 * (targetY - player.y)))
        end
      end
      player.crouching = true
      player.height = player.crouchingHeight
    elseif player.crouching and headRoomFits(player.y) then
      player.crouching = false
      player.height = player.standingHeight
    end

    if not player.dead and keys[44] ~= 0 and not jumpPressed then
      if player.grounded then
        player.velocityY = player.jumpVelocity
        player.grounded = false
        player.jumpStartY = player.y
        -- crouching already when jumping: the bonus comes from holding crouch
        -- after takeoff, so allow it (it triggers on the next frame)
        player.bonusJumpUsed = false
        jumpPressed = true
      end
    end

    if keys[44] == 0 then
      jumpPressed = false
    end

    updatePlayerVertical(dt)

    if freeCamera.active then
      -- Third-person camera: orbits the player, the mouse turns it.
      local distance=3.6
      local forwardX=math.sin(camera.yaw)*math.cos(camera.pitch)
      local forwardY=math.sin(camera.pitch)
      local forwardZ=math.cos(camera.yaw)*math.cos(camera.pitch)
      camera.x=player.x-forwardX*distance
      camera.y=math.max(0.3,player.y+1.5-forwardY*distance)
      camera.z=player.z-forwardZ*distance
    end
  end

  player.updatePortalTravel(dt)

  if not player.dead and length>0 and player.grounded then
    player.footstepTimer=player.footstepTimer-dt
    if player.footstepTimer<=0 then
      playGameSound(player.nextFootstep)
      player.nextFootstep=player.nextFootstep=="footstep1" and "footstep2" or "footstep1"
      player.footstepTimer=(keys[225]~=0 and not player.crouching) and 0.34 or 0.48
      player.footstepCount=(player.footstepCount or 0)+1
      player.footstepInterval=player.footstepTimer
    end
  else
    player.footstepTimer=0
  end

  player.network:update(player.x,player.y,player.z,
    freeCamera.active and freeCamera.playerYaw or camera.yaw,
    (weapon.equipped and not player.dead) and weapon.mode or "none",
    player.serverList.settings.name)
  player.syncPortalSetting()
  player.updatePublicServer()
  player.updateHealthStation(dt)

  local crossbowFired=false
  if not player.dead and not freeCamera.active and weapon.equipped and weapon.mode=="crossbow" and
    weapon.attackPressed and weapon.attackCooldown<=0 then
    crossbowFired=shootCrossbow()
    if crossbowFired then playGameSound("crossbowFire") end
  end
  -- Empty hands: no swing, no shot.
  if not player.dead and not freeCamera.active and weapon.equipped and weapon.attackCooldown<=0 then
    if weapon.mode=="pistol" and weapon.attackHeld and weapon.ammo>0 then
      shootPistol()
    elseif weapon.mode=="crowbar" and weapon.attackHeld then
      weapon.swinging=true
      weapon.swingTime=0
      local randomValue=math.random()
      weapon.swingAnimation=randomValue<weaponAnimation.swing1Chance and
        weaponAnimation.swing1 or weaponAnimation.swing2
      local hit,attackBox=crowbarAttackVolume()
      if crowbarBoxHitsEnemy(attackBox) then
        enemy.health=math.max(0,enemy.health-weapon.damageByMode.crowbar)
        enemy.flashTime=0.12
        player.spawnBlood(enemy.x,enemy.y+0.35,enemy.z,20,2.2,math.sin(camera.yaw),math.cos(camera.yaw))
        if enemy.health<=0 then player.killEnemy() end
        attackBox.hit=true
        hit=true
      end
      weapon.attackBox=attackBox
      if hit then
        weapon.attackCooldown=0.3
        local clangSound=math.random(1,5)==1 and "clang2" or "clang"
        playGameSound(clangSound)
      else
        weapon.attackCooldown=0.5
        playGameSound("swing")
      end
    end
  end
  if weapon.equipped and weapon.mode=="crossbow" then
    updateCrossbowRope(dt,crossbowFired)
  end
  player.updatePortalGun(weapon.attackPressed)
  weapon.attackPressed=false

  player.flushModelBatch()
  color(0, 0, 0)
  SDL.SDL_RenderClear(renderer)
  player.renderPortalViews()
  player.flushModelBatch()
  color(0, 0, 0)
  SDL.SDL_RenderClear(renderer)
  player.drawWorldScene()

  if weapon.attackBox and not freeCamera.active then
    drawAttackBox(weapon.attackBox)
  end

  if not player.dead and freeCamera.active then
    drawPlayerCharacter()
  elseif not player.dead and weapon.equipped then
    if weapon.swinging then
      weapon.swingTime = weapon.swingTime + dt
      local animation=weapon.swingAnimation or weaponAnimation.swing1
      if weapon.swingTime > animation.duration then weapon.swinging = false end
    end

    local animation=weapon.swingAnimation or weaponAnimation.swing1
    local swingPhase=weapon.swinging and
      clamp(weapon.swingTime/math.max(animation.duration,0.001),0,1) or nil
    local swing= swingPhase and math.sin(swingPhase*math.pi) or 0
    local riggedArms=prepareFirstPersonMale07Arms(swingPhase,animation)
    if riggedArms then
      riggedArms("right")
    else
      drawRightArm(swing,animation)
    end
    if weapon.mode=="pistol" then
      drawPistol(swing)
      if not riggedArms then drawLeftReloadArm() end
    elseif weapon.mode=="crossbow" then
      drawCrossbowModel()
      drawCrossbowRope()
      if not riggedArms then drawLeftCrossbowArm() end
    elseif weapon.mode=="portalgun" then
      if player.portalGun.mesh then
        drawWeaponModel(player.portalGun.mesh,player.portalGun.bounds,player.portalGun.textures,
          weaponAnimation.portalgun,swing,animation,false)
      end
    elseif crowbarMesh and crowbarBounds then
      drawCrowbarModel(swing,animation)
    else
      local handX = width * 0.70 + swing * 100
      local handY = height * 0.78 - swing * 55
      color(178,132,92)
      rect(handX-42,handY-15,95,42)
      color(72,76,82)
      line(handX,handY,handX+20,handY+155)
      line(handX+20,handY+155,handX-35,handY+155)
    end
    if riggedArms then riggedArms("left") end
  end

  if not player.dead and not freeCamera.active then drawCrosshair() end
  if not freeCamera.active then player.drawPortalHud() end
  player.drawScoreboard()
  if not player.dead and player.nearCrushButton() then
    drawDebugText("PRESS E",width*0.5-24,height*0.5+28,255,225,120)
  end
  drawPlayerHealth()
  if player.dead then
    local countdown=tostring(math.max(1,math.ceil(player.respawnTimer)))
    color(20,25,30)
    rect(width*0.5-18,height-74,36,48)
    drawDebugText(countdown,width*0.5-4,height-66,245,225,170)
  end
  if weapon.equipped and weapon.mode=="pistol" then drawAmmoHud() end
  player.flushModelBatch()
  SDL.SDL_RenderPresent(renderer)
  end
end

SDL.SDL_SetRelativeMouseMode(0)
for _,chunk in pairs(soundChunks) do
  MIX.Mix_FreeChunk(chunk)
end
if audioReady then MIX.Mix_CloseAudio() end
MIX.Mix_Quit()
player.network:close()
for _,texture in pairs(crowbarTextures or {}) do
  SDL.SDL_DestroyTexture(texture)
end
for _,texture in pairs(pistolTextures or {}) do
  SDL.SDL_DestroyTexture(texture)
end
for _,texture in pairs(crossbowTextures or {}) do
  SDL.SDL_DestroyTexture(texture)
end
for _,texture in pairs(bowTextures or {}) do
  SDL.SDL_DestroyTexture(texture)
end
for _,texture in pairs(characterTextures or {}) do
  SDL.SDL_DestroyTexture(texture)
end
if player.publicAnnounced then player.serverList.remove(true) end
IMG.IMG_Quit()
SDL.SDL_DestroyRenderer(renderer)
SDL.SDL_DestroyWindow(window)
SDL.SDL_Quit()
          if weapon.mode=="crowbar" then weapon.swinging = false end