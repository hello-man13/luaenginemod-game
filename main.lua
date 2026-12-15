-- LuaJIT + SDL2 software 3D demo (no Love2D and no LuaSDL2 binding)
-- Run with: luajit main.lua

-- This game is big: give LuaJIT's compiler more room, or it gives up on
-- much of the code and runs it slowly (about 5x slower physics).
if jit and jit.opt then
  jit.opt.start("maxtrace=10000", "maxmcode=16384", "maxrecord=10000", "maxirconst=2000",
    "maxside=200", "maxsnap=1000", "hotloop=56")
end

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
char *SDL_GetClipboardText(void);
void SDL_free(void *mem);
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
uint64_t SDL_GetPerformanceCounter(void);
uint64_t SDL_GetPerformanceFrequency(void);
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
int Mix_GroupChannels(int from, int to, int tag);
int Mix_GroupAvailable(int tag);
int Mix_GroupOldest(int tag);
int Mix_PlayChannelTimed(int channel, Mix_Chunk *chunk, int loops, int ticks);
int Mix_HaltChannel(int channel);
int Mix_Playing(int channel);
int Mix_SetPanning(int channel, Uint8 left, Uint8 right);
Mix_Chunk *Mix_QuickLoad_RAW(Uint8 *mem, Uint32 len);
int Mix_FadeOutChannel(int which, int ms);
int Mix_FadeInChannelTimed(int channel, Mix_Chunk *chunk, int loops, int ms, int ticks);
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
  home .. "/.homebrew/lib/libSDL2.dylib",
  "/opt/homebrew/lib/libSDL2.dylib", "/usr/local/lib/libSDL2.dylib", "SDL2",
})
local IMG = loadNativeLibrary("SDL2_image", "LUA_SDL2_IMAGE_LIBRARY", isWindows and {
  "SDL2_image.dll", "SDL2_image",
} or {
  home .. "/.homebrew/lib/libSDL2_image.dylib",
  "/opt/homebrew/lib/libSDL2_image.dylib", "/usr/local/lib/libSDL2_image.dylib", "SDL2_image",
})
local MIX = loadNativeLibrary("SDL2_mixer", "LUA_SDL2_MIXER_LIBRARY", isWindows and {
  "SDL2_mixer.dll", "SDL2_mixer",
} or {
  home .. "/.homebrew/lib/libSDL2_mixer.dylib",
  "/opt/homebrew/lib/libSDL2_mixer.dylib", "/usr/local/lib/libSDL2_mixer.dylib", "SDL2_mixer",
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
-- TWO PLAYERS: player 2's window is put where player 1's window says
do
  local wx,wy,ww,wh=(os.getenv("LUA_WINDOW") or ""):match("^(%-?%d+),(%-?%d+),(%d+),(%d+)$")
  if wx then
    pcall(ffi.cdef,"void SDL_SetWindowPosition(SDL_Window *window, int x, int y);")
    SDL.SDL_SetWindowSize(window,tonumber(ww),tonumber(wh))
    SDL.SDL_SetWindowPosition(window,tonumber(wx),tonumber(wy))
  end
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
  MIX.Mix_AllocateChannels(58) -- 32: car starting, 33-36: car running, 37: car in the air,
  -- 49-50: mod plane propeller (idle, flying), 51: flamethrower (start), 52: jet thruster,
  -- 53: flamethrower (loop), 54-57: rockets in flight,
  -- 38: plane starting, 39-41: plane running (slow to fast),
  -- 44: mod engine starting, 45-48: mod engine running
  MIX.Mix_GroupChannels(0,31,1) -- ordinary sounds stay on 0-31, never on the engine channels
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
-- game controllers (weapon/controller.lua): from here on SDL's keyboard and
-- mouse state also hold what a controller presses (early: the gadgets and the
-- sandbox keep their own copy of SDL and must get this one)
player.controller=dofile(scriptDirectory.."weapon/controller.lua")
-- Desk VR: two Joy-Cons count as ONE controller (left stick walks, right stick looks)
SDL.SDL_SetHint("SDL_JOYSTICK_HIDAPI_COMBINE_JOY_CONS","1")
-- TWO PLAYERS: player 2's window is never the one in front, yet the
-- controller is theirs
if os.getenv("LUA_TWO_PLAYER")=="2" then SDL.SDL_SetHint("SDL_JOYSTICK_ALLOW_BACKGROUND_EVENTS","1") end
player.realSDL=SDL -- (the SDL2 library itself, under the controller's)
SDL=player.controller.init(SDL,{say=function(text) player.sandbox.netSay(text) end})
player.network=player.networkFactory(
  os.getenv("LUA_GAME_ROLE"),os.getenv("LUA_GAME_HOST"),os.getenv("LUA_GAME_PORT")
)
-- Public server list (Supabase) + your name / server id (player_settings.txt)
player.serverList=dofile(scriptDirectory.."weapon/server_list.lua")
player.serverList.load(scriptDirectory)
if os.getenv("LUA_TWO_PLAYER")=="2" then
  -- player 2's window: not signed in, named PLAYER 2, never writes the settings
  player.serverList.enabled=false
  player.serverList.settings.name="Player 2"
  player.serverList.saveSettings=function() end
end

local jumpPressed = false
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
function player.killEnemy(byCommand)
  if not enemy.active then return end
  enemy.active=false
  if not byCommand and not player.netWorld.mirrored() then player.stats.kill() end
  enemy.health=0
  enemy.deathSoundPending=true
  enemy.pathWaypointX=nil
  enemy.pathWaypointZ=nil
  enemy.ragdoll=ragdollPhysics.create(
    enemy.x,enemy.y-enemy.size*0.5,enemy.z,enemy.yaw,player.combineRagdollLayout()
  )
  -- Bites the fork and knife can cut from this body.
  -- Pieces the fork and knife can cut off this body, one by one.
  enemy.ragdoll.eatenParts={}
  enemy.ragdoll.meatLeft=#((weaponAnimation.forkknife and weaponAnimation.forkknife.eatOrder) or {})
end

local playerHealth = 100
player.healthStation = { active=false,x=0,y=0,z=0,yaw=0,charge=100 }

local inventory = {
  slots = { "Crowbar", "Pistol", "Crossbow", "Portal Gun", "Fork & Knife" },
  selected = 1,
}

local weapon = {
  name = "Crowbar",
  mode = "crowbar",
  damageByMode = { crowbar=2,pistol=2,crossbow=34,forkknife=3 },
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

-- Low graphics: no shadows, simpler lighting and models, half-size C# picture.
function player.setLowGraphics(on)
  player.lowGraphics=on
  player.csharpRaster.setScale(on and 0.5 or 1)
end

-- Once per frame: watches the frame rate (see weapon/fps_meter.lua).
-- Returns true when the game should be left.
function player.fpsGuard(ticks,paused)
  local action=player.fpsMeter.update(ticks,not paused)
  if action=="lower" then
    player.setLowGraphics(true)
    if player.playGameSound then player.playGameSound("samFpsSystem") end
  elseif action=="raise" then
    player.setLowGraphics(false)
  elseif action=="leave" then
    io.stderr:write("Left the game: still 0-1 fps with shadows and graphics off\n")
    return true
  end
  return false
end

-- painting order: farthest first (a fast sort, see weapon/depth_sort.lua)
player.sortFar=dofile(scriptDirectory.."weapon/depth_sort.lua")

-- C# auto layering (depth buffer); only on when started by the C# host
player.csharpRaster=dofile(scriptDirectory.."weapon/csharp_raster.lua")
player.csharpRaster.init(SDL,renderer)
-- frames-per-second meter (Ctrl+F2) and the low-fps guard
player.fpsMeter=dofile(scriptDirectory.."weapon/fps_meter.lua")
-- pause menu with the frozen game picture, and its SETTINGS page
player.pauseUI=dofile(scriptDirectory.."weapon/pause_ui.lua")
-- falling snow, and tracks pressed into the snowy ground
player.snow=dofile(scriptDirectory.."weapon/snow.lua")
player.maps=dofile(scriptDirectory.."weapon/maps.lua") -- MAPS (pause menu): snow field, night city, volcano island
player.training=dofile(scriptDirectory.."weapon/training.lua") -- the GUN TRAINING map's targets
-- Lua 3D Engine Mod: Q spawn menu, physgun / weld / wire / remove tools
player.sandbox=dofile(scriptDirectory.."weapon/sandbox.lua")
player.gadgets=dofile(scriptDirectory.."weapon/gadgets.lua") -- flamethrower, rockets, paint, spike shield (the weapon picker, 1-7)
player.netWorld=dofile(scriptDirectory.."weapon/net_world.lua") -- multiplayer: everyone in the host's world
player.deathmatch=dofile(scriptDirectory.."weapon/deathmatch.lua") -- multiplayer: everyone against everyone (host's lobby)
-- DESK VR: two mice are your two hands (weapon/vr_desk.lua; set up after shootPistol)
player.vr=dofile(scriptDirectory.."weapon/vr_desk.lua")
-- while Desk VR is playing, the real mice are the hands: their clicks and the
-- pointer don't also fire / look (the controller still looks, see SDL_MOUSEMOTION)
if type(SDL)=="table" then -- (the controller's SDL: a table we may add to)
  local mouseState=SDL.SDL_GetMouseState
  SDL.SDL_GetMouseState=function(x,y)
    local buttons=mouseState(x,y)
    if player.vr.on and SDL.SDL_GetRelativeMouseMode()~=0 then return 0 end
    return buttons
  end
end
-- TWO PLAYERS (weapon/two_players.lua): each window listens only to its own
-- player's mouse; each player has a paper cursor (set up after the menus)
player.twoPlayers=dofile(scriptDirectory.."weapon/two_players.lua")
if type(SDL)=="table" then player.twoPlayers.install(SDL,player.realSDL,window) end
player.controller.playingNow=function() return SDL.SDL_GetRelativeMouseMode()~=0 end
player.netVehicles=dofile(scriptDirectory.."weapon/net_vehicles.lua") -- multiplayer: one car, one plane
player.netVehicles.init(player)
player.netHandover=dofile(scriptDirectory.."weapon/net_handover.lua") -- multiplayer: the host left, someone takes over

local function color(r, g, b, a)
  SDL.SDL_SetRenderDrawColor(renderer, r, g, b, a or 255)
end

do
  local maxBatchVertices = 6144
  local vertices = ffi.new("SDL_Vertex[?]", maxBatchVertices)
  local depths = ffi.new("float[?]", maxBatchVertices) -- for the C# depth buffer
  local batchHasDepth = true
  local vertexCount = 0
  local batchTexture

  player.flushModelBatch = function()
    if vertexCount == 0 then return end
    if player.csharpRaster.active and
      player.csharpRaster.geometry(batchTexture, vertices, batchHasDepth and depths or nil, vertexCount, nil, 0) then
      vertexCount = 0
      batchTexture = nil
      batchHasDepth = true
      return
    end
    batchHasDepth = true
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
    local viewRect = player.viewRect
    if viewRect then -- drawing a portal view: only the portal's area is ever shown
      local a, b, c = points[1], points[2], points[3]
      local ax, bx, cx, ay, by, cy = a[1], b[1], c[1], a[2], b[2], c[2]
      if (ax < viewRect[1] and bx < viewRect[1] and cx < viewRect[1]) or
        (ax > viewRect[3] and bx > viewRect[3] and cx > viewRect[3]) or
        (ay < viewRect[2] and by < viewRect[2] and cy < viewRect[2]) or
        (ay > viewRect[4] and by > viewRect[4] and cy > viewRect[4]) then return end
    end
    -- (every vertex carries its own colour: only a new texture needs a new
    -- batch, so thousands of differently lit triangles go out in one draw)
    if vertexCount + 3 > maxBatchVertices or (vertexCount > 0 and texture ~= batchTexture) then
      player.flushModelBatch()
    end
    if vertexCount == 0 then batchTexture = texture end
    local roll = player.screenRoll -- (gun mode: your gun copies the controller's twist)
    for vertexIndex = 1, 3 do
      local vertex = vertices[vertexCount]
      local uv = triangle[vertexIndex + 4]
      local px, py = points[vertexIndex][1], points[vertexIndex][2]
      if roll then
        local dx, dy = px - roll[3], py - roll[4]
        px, py = roll[3] + dx * roll[1] - dy * roll[2], roll[4] + dx * roll[2] + dy * roll[1]
      end
      vertex.position.x = px
      vertex.position.y = py
      vertex.color.r, vertex.color.g = red, green
      vertex.color.b, vertex.color.a = blue, alpha
      vertex.tex_coord.x = uv and uv[1] or 0
      vertex.tex_coord.y = uv and uv[2] or 0
      local z = points[vertexIndex][3]
      if z then depths[vertexCount] = z else batchHasDepth = false end
      vertexCount = vertexCount + 1
    end
  end

  -- a flat-coloured polygon (screen points {x, y, depth}) as a fan of
  -- triangles in the same batch (no draw call of its own)
  player.queuePolygon = function(projected, red, green, blue, alpha)
    local count = #projected
    local needed = (count - 2) * 3
    if needed > maxBatchVertices then return false end
    if vertexCount + needed > maxBatchVertices or (vertexCount > 0 and batchTexture ~= nil) then
      player.flushModelBatch()
    end
    batchTexture = nil
    local first = projected[1]
    local roll = player.screenRoll
    for t = 2, count - 1 do
      local p, q = projected[t], projected[t + 1]
      for k = 1, 3 do
        local point = k == 1 and first or (k == 2 and p or q)
        local vertex = vertices[vertexCount]
        local px, py = point[1], point[2]
        if roll then
          local dx, dy = px - roll[3], py - roll[4]
          px, py = roll[3] + dx * roll[1] - dy * roll[2], roll[4] + dx * roll[2] + dy * roll[1]
        end
        vertex.position.x, vertex.position.y = px, py
        vertex.color.r, vertex.color.g, vertex.color.b, vertex.color.a = red, green, blue, alpha
        vertex.tex_coord.x, vertex.tex_coord.y = 0, 0
        local z = point[3]
        if z then depths[vertexCount] = z else batchHasDepth = false end
        vertexCount = vertexCount + 1
      end
    end
    return true
  end
end

local function rect(x, y, w, h)
  player.flushModelBatch()
  local r = ffi.new("SDL_Rect", math.floor(x), math.floor(y), math.max(1, math.ceil(w)), math.max(1, math.ceil(h)))
  if player.csharpRaster.deferRect(r) then return end
  SDL.SDL_RenderFillRect(renderer, r)
end

local function line(x1, y1, x2, y2)
  player.flushModelBatch()
  if player.csharpRaster.deferLine(math.floor(x1), math.floor(y1), math.floor(x2), math.floor(y2)) then return end
  SDL.SDL_RenderDrawLine(renderer, math.floor(x1), math.floor(y1), math.floor(x2), math.floor(y2))
end

local rotatePoint
do -- sin/cos of the camera angles only change when the camera turns
  local lastYaw, lastPitch, lastRoll, cy, sy, cp, sp, cr, sr
  rotatePoint = function(x, y, z)
    local yaw, pitch, roll = camera.yaw, camera.pitch, camera.roll or 0
    if yaw ~= lastYaw or pitch ~= lastPitch or roll ~= lastRoll then
      lastYaw, lastPitch, lastRoll = yaw, pitch, roll
      cy, sy = math.cos(yaw), math.sin(yaw)
      cp, sp = math.cos(pitch), math.sin(pitch)
      cr, sr = math.cos(roll), math.sin(roll)
    end
    local rx, ry, rz = x - camera.x, y - camera.y, z - camera.z
    local xYaw = cy * rx - sy * rz
    local zYaw = sy * rx + cy * rz
    local yPitch = cp * ry - sp * zYaw
    local zPitch = sp * ry + cp * zYaw
    if roll ~= 0 then -- banking in the plane: the view tilts
      return xYaw * cr + yPitch * sr, -xYaw * sr + yPitch * cr, zPitch
    end
    return xYaw, yPitch, zPitch
  end
end

local project
do
  local lastHeight, lastFov, focal
  project = function(x, y, z)
  x, y, z = rotatePoint(x, y, z)
  if z <= 0.05 then return nil end
  if height ~= lastHeight or fov ~= lastFov then
    lastHeight, lastFov, focal = height, fov, height * 0.5 / math.tan(fov * 0.5)
  end
  return width * 0.5 + x / z * focal,
         height * 0.5 - y / z * focal,
         z
  end
end

local nearClipDistance = 0.05

local projectFocal
do
  local lastHeight, lastFov, focal
  projectFocal = function()
    if height ~= lastHeight or fov ~= lastFov then
      lastHeight, lastFov, focal = height, fov, height * 0.5 / math.tan(fov * 0.5)
    end
    return focal
  end
end

local function projectCameraPoint(point)
  local focal = projectFocal()
  return {
    width * 0.5 + point[1] / point[3] * focal,
    height * 0.5 - point[2] / point[3] * focal,
    point[3],
  }
end

local noPoints = {}
local function clipWorldPolygon(points)
  local count = #points
  if count < 2 then return {} end
  -- the usual case: every corner in front of the camera. Put them on screen
  -- straight away (one small table per corner), and skip the polygon when
  -- all of it lies off one side of the screen.
  local focal = projectFocal()
  local halfW, halfH = width * 0.5, height * 0.5
  local projected = {}
  local allFront = true
  local left, right, above, below = true, true, true, true
  for i = 1, count do
    local point = points[i]
    local x, y, z = rotatePoint(point[1], point[2], point[3])
    if z < nearClipDistance then allFront = false break end
    local sx, sy = halfW + x / z * focal, halfH - y / z * focal
    projected[i] = { sx, sy, z }
    if sx >= 0 then left = false end
    if sx <= width then right = false end
    if sy >= 0 then above = false end
    if sy <= height then below = false end
  end
  if allFront then
    if left or right or above or below then return noPoints end
    return projected
  end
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

  projected={}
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
  if player.csharpRaster.active then
    player.csharpRaster.line(projectedA,projectedB,r,g,b2)
    return
  end
  color(r, g, b2)
  line(projectedA[1],projectedA[2],projectedB[1],projectedB[2])
end

local function fillProjectedPolygon(projected, r, g, b, a)
  if #projected < 3 then return end
  local viewRect = player.viewRect
  if viewRect then -- drawing a portal view: only the portal's area is ever shown
    local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
    for index = 1, #projected do
      local point = projected[index]
      local px, py = point[1], point[2]
      if px < minX then minX = px end
      if px > maxX then maxX = px end
      if py < minY then minY = py end
      if py > maxY then maxY = py end
    end
    if maxX < viewRect[1] or minX > viewRect[3] or maxY < viewRect[2] or minY > viewRect[4] then return end
  end
  a = a or 255
  if player.preparedLights and #player.preparedLights>0 and projected[1][3] then
    player.flushModelBatch()
    local done,nr,ng,nb,na=player.drawFlashlit(projected, r, g, b, a)
    if done then return end
    if nr then r,g,b,a=nr,ng,nb,na end -- small polygon: one light value
  end
  if player.csharpRaster.active and projected[1][3] then
    player.flushModelBatch()
    player.csharpRaster.polygon(projected, r, g, b, a)
    return
  end
  -- into the shared batch (one draw call for many polygons)
  if not player.csharpRaster.active and player.queuePolygon(projected, r, g, b, a) then return end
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
  if player.csharpRaster.defer(nil, vertices, vertexCount, indices, indexCount) then return end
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
-- gun mode: a polygon drawn while your gun copies the controller's twist
-- (player.screenRoll) is turned here once; the batch below must not turn it again
do
  local drawPolygon=fillProjectedPolygon
  fillProjectedPolygon=function(projected,r,g,b,a)
    local roll=player.screenRoll
    if not roll then return drawPolygon(projected,r,g,b,a) end
    local turned={}
    for i,point in ipairs(projected) do
      local dx,dy=point[1]-roll[3],point[2]-roll[4]
      turned[i]={roll[3]+dx*roll[1]-dy*roll[2],roll[4]+dx*roll[2]+dy*roll[1],point[3]}
    end
    player.screenRoll=nil
    drawPolygon(turned,r,g,b,a)
    player.screenRoll=roll
  end
end

-- Lights (no models, just light): your flashlight (F on foot) and the car's
-- two headlights (F while driving: they point where the car points, not
-- where you look). Each light is a cone from a point. Polygons the light
-- reaches are cut into small pieces and every corner is lit by how close it
-- is to the middle of the beam and how far it is from the lamp, so the
-- light falls off smoothly. Shadows (see-through dark polygons) fade in it.
player.flashlightOn=false

function player.lightList()
  local list={}
  local car=player.buggy
  if car.lightsOn and not car.exploded then
    local right,up,forward=player.buggyLib.axes(car)
    local dir={forward[1]-up[1]*0.12,forward[2]-up[2]*0.12,forward[3]-up[3]*0.12}
    for _,side in ipairs({-0.62,0.62}) do
      local l={side,0.55,1.95} -- front of the car, lamp height
      list[#list+1]={pos={car.x+right[1]*l[1]+up[1]*l[2]+forward[1]*l[3],
        car.y+right[2]*l[1]+up[2]*l[2]+forward[2]*l[3],
        car.z+right[3]*l[1]+up[3]*l[2]+forward[3]*l[3]},
        dir=dir,inner=0.22,outer=0.5,range=16,power=0.85}
    end
  end
  if player.flashlightOn and not player.dead and not player.inVehicle() then
    local pos,dir
    if freeCamera.active then
      -- seen from outside: the light comes from your head, where you face
      local yaw,pitch=freeCamera.playerYaw or 0,-0.12
      pos={player.x,player.y+1.55,player.z}
      dir={math.sin(yaw)*math.cos(pitch),math.sin(pitch),math.cos(yaw)*math.cos(pitch)}
    else
      -- held a little right of and below your eyes, pointing where you look
      local yaw,pitch=camera.yaw,camera.pitch
      dir={math.sin(yaw)*math.cos(pitch),math.sin(pitch),math.cos(yaw)*math.cos(pitch)}
      pos={camera.x+math.cos(yaw)*0.18,camera.y-0.15,camera.z-math.sin(yaw)*0.18}
    end
    list[#list+1]={pos=pos,dir=dir,inner=0.1,outer=0.3,range=11,power=1}
  end
  -- LIGHT props that are on (the nearest 4)
  for _,l in ipairs(player.sandbox.lightSources(camera.x,camera.z,4)) do
    list[#list+1]={pos=l.pos,dir=l.dir,inner=0.2,outer=0.45,range=14,power=0.85}
  end
  return list
end

-- Once per drawn view: lights in camera space, and the part of the screen
-- each one can reach (polygons elsewhere are drawn as usual).
function player.prepareLights()
  local prepared={}
  local focal=height*0.5/math.tan(fov*0.5)
  for _,l in ipairs(player.lightList()) do
    local px,py,pz=rotatePoint(l.pos[1],l.pos[2],l.pos[3])
    local dx,dy,dz=rotatePoint(camera.x+l.dir[1],camera.y+l.dir[2],camera.z+l.dir[3])
    local dl=math.sqrt(dx*dx+dy*dy+dz*dz)
    dx,dy,dz=dx/dl,dy/dl,dz/dl
    -- two directions across the beam
    local ax,ay,az=0,1,0
    if math.abs(dy)>0.9 then ax,ay,az=1,0,0 end
    local ux,uy,uz=dy*az-dz*ay,dz*ax-dx*az,dx*ay-dy*ax
    local ul=math.sqrt(ux*ux+uy*uy+uz*uz)
    ux,uy,uz=ux/ul,uy/ul,uz/ul
    local vx,vy,vz=dy*uz-dz*uy,dz*ux-dx*uz,dx*uy-dy*ux
    local minX,minY,maxX,maxY=math.huge,math.huge,-math.huge,-math.huge
    local full=false
    for _,dist in ipairs({0,0.6,2,5,10,18,30}) do
      local r=dist*l.outer*2.2+0.3
      for k=0,7 do
        local c,sn=math.cos(k*math.pi/4)*r,math.sin(k*math.pi/4)*r
        local qx=px+dx*dist+ux*c+vx*sn
        local qy=py+dy*dist+uy*c+vy*sn
        local qz=pz+dz*dist+uz*c+vz*sn
        if qz<0.1 then full=true break end
        local sx,sy=width*0.5+qx/qz*focal,height*0.5-qy/qz*focal
        minX,minY,maxX,maxY=math.min(minX,sx),math.min(minY,sy),math.max(maxX,sx),math.max(maxY,sy)
      end
      if full then break end
    end
    if full then minX,minY,maxX,maxY=-1e9,-1e9,1e9,1e9 end
    prepared[#prepared+1]={x=px,y=py,z=pz,dx=dx,dy=dy,dz=dz,inner=l.inner,outer=l.outer,
      range=l.range,power=l.power,minX=minX,minY=minY,maxX=maxX,maxY=maxY}
  end
  player.preparedLights=prepared
  player.lightFocal=focal
end

-- how much light reaches a screen point at depth z (0 = none)
function player.lightAt(sx,sy,z)
  local f=player.lightFocal
  local X,Y=(sx-width*0.5)*z/f,(height*0.5-sy)*z/f
  local total=0
  for _,L in ipairs(player.preparedLights) do
    local vx,vy,vz=X-L.x,Y-L.y,z-L.z
    local d=math.sqrt(vx*vx+vy*vy+vz*vz)
    if d>0.01 then
      local c=(vx*L.dx+vy*L.dy+vz*L.dz)/d
      if c>0.05 then
        local t=math.sqrt(math.max(0,1-c*c))/c -- tan of the angle from the beam's middle
        local a=(t-L.inner)/(L.outer-L.inner) a=a<0 and 0 or (a>1 and 1 or a)
        local b=(t-L.outer*0.8)/(L.outer*1.2) b=b<0 and 0 or (b>1 and 1 or b)
        local beam=(1-a*a*(3-2*a))+0.3*(1-b*b*(3-2*b)) -- bright middle + soft edge
        if d<0.3 then d=0.3 end
        total=total+L.power*beam/(1+(d/L.range)^2)
      end
    end
  end
  return total
end

-- one lit colour
function player.flashlitColor(light,r,g,b,a)
  if a<255 then return r,g,b,math.floor(a*(1-0.85*math.min(1,light))) end
  return math.min(255,math.floor(r+(r*0.8+40)*light)),math.min(255,math.floor(g+(g*0.7+36)*light)),
    math.min(255,math.floor(b+(b*0.8+30)*light)),a
end

function player.drawFlashlit(projected,r,g,b,a)
  local minX,minY,maxX,maxY=math.huge,math.huge,-math.huge,-math.huge
  local nearest=math.huge
  for _,p in ipairs(projected) do
    minX,minY=math.min(minX,p[1]),math.min(minY,p[2])
    maxX,maxY=math.max(maxX,p[1]),math.max(maxY,p[2])
    nearest=math.min(nearest,p[3])
  end
  if nearest>60 then return false end -- too far for any lamp
  local reached=false
  for _,L in ipairs(player.preparedLights) do
    if maxX>=L.minX and minX<=L.maxX and maxY>=L.minY and minY<=L.maxY then reached=true break end
  end
  if not reached then return false end
  local lightAt,litColor=player.lightAt,player.flashlitColor
  local size=math.max(maxX-minX,maxY-minY)
  if size<50 or player.lowGraphics then -- small (or low graphics): light it once at its middle
    local sx,sy,sz=0,0,0
    for _,p in ipairs(projected) do sx,sy,sz=sx+p[1],sy+p[2],sz+p[3] end
    local count=#projected
    return false,litColor(lightAt(sx/count,sy/count,sz/count),r,g,b,a)
  end
  -- big: more pieces (smooth light, not too slow)
  local steps=math.max(1,math.min(8,math.ceil(size/90)))
  local count=#projected
  local triangles=count-2
  local perTriangle=(steps+1)*(steps+2)/2
  -- reuse one buffer (making new ones for every polygon is slow)
  local needV,needI=triangles*perTriangle,triangles*steps*steps*3
  local buf=player.flashBuffer
  if not buf or buf.v<needV or buf.i<needI then
    buf={v=math.max(needV,4096),i=math.max(needI,16384)}
    buf.vertices=ffi.new("SDL_Vertex[?]",buf.v)
    buf.indices=ffi.new("int[?]",buf.i)
    buf.depths=ffi.new("float[?]",buf.v)
    player.flashBuffer=buf
  end
  local vertices,indices,depths=buf.vertices,buf.indices,buf.depths
  local v,k=0,0
  local A=projected[1]
  for t=1,triangles do
    local B,C=projected[t+1],projected[t+2]
    -- 1/z goes straight across the screen (perspective-correct depth)
    local ia,ib,ic=1/A[3],1/B[3],1/C[3]
    local row={}
    for i=0,steps do
      row[i]=v
      for j=0,steps-i do
        local u,w=i/steps,j/steps
        local sx=A[1]+(B[1]-A[1])*u+(C[1]-A[1])*w
        local sy=A[2]+(B[2]-A[2])*u+(C[2]-A[2])*w
        local z=1/(ia+(ib-ia)*u+(ic-ia)*w)
        local vertex=vertices[v]
        vertex.position.x,vertex.position.y=sx,sy
        vertex.tex_coord.x,vertex.tex_coord.y=0,0
        vertex.color.r,vertex.color.g,vertex.color.b,vertex.color.a=litColor(lightAt(sx,sy,z),r,g,b,a)
        depths[v]=z
        v=v+1
      end
    end
    for i=0,steps-1 do
      for j=0,steps-1-i do
        local p0=row[i]+j
        local p1=row[i+1]+j
        indices[k],indices[k+1],indices[k+2]=p0,p1,p0+1
        k=k+3
        if j<steps-1-i then
          indices[k],indices[k+1],indices[k+2]=p0+1,p1,p1+1
          k=k+3
        end
      end
    end
  end
  if player.csharpRaster.active then
    return player.csharpRaster.geometry(nil,vertices,depths,v,indices,k)
  end
  return SDL.SDL_RenderGeometry(renderer,nil,vertices,v,indices,k)==0
end

local function fillPolygon(points, r, g, b, a)
  local projected=clipWorldPolygon(points)
  fillProjectedPolygon(projected, r, g, b, a)
end

-- Direction toward the sun (normalized). Used for cube lighting and shadows.
-- (stored on player: main.lua is at the 200 top-level local limit)
player.lighting = { sun = { 0.36, 0.72, 0.6 } }
player.worldHalf = 500 -- the world is 1 km across (500 m each way from the middle)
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
  if player.lowGraphics then return end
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
    -- the map's sky (snow field: pale winter sky, it is snowing)
    local theme = player.maps.current
    local red = math.floor(theme.skyBottom[1] + (theme.skyTop[1] - theme.skyBottom[1]) * blend)
    local green = math.floor(theme.skyBottom[2] + (theme.skyTop[2] - theme.skyBottom[2]) * blend)
    local blue = math.floor(theme.skyBottom[3] + (theme.skyTop[3] - theme.skyBottom[3]) * blend)
    for segment = 0, segments - 1 do
      local firstAngle = segment * math.pi * 2 / segments
      local secondAngle = (segment + 1) * math.pi * 2 / segments
      local function skyPoint(angle, elevation)
        local horizontal = math.cos(elevation) * radius
        return {
          camera.x + math.cos(angle) * horizontal,
          camera.y + math.sin(elevation) * radius, -- follows the camera up (flying high)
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

  -- far ground below the horizon: past the edge of the play area you see
  -- grass running out to the horizon instead of an empty black void
  for ring = 0, 2 do
    local upper = -ring / 3 * math.pi * 0.5
    local lower = -(ring + 1) / 3 * math.pi * 0.5
    local shade = ring * 6
    for segment = 0, segments - 1 do
      local firstAngle = segment * math.pi * 2 / segments
      local secondAngle = (segment + 1) * math.pi * 2 / segments
      local function groundPoint(angle, elevation)
        local horizontal = math.cos(elevation) * radius
        return { camera.x + math.cos(angle) * horizontal, camera.y + math.sin(elevation) * radius,
          camera.z + math.sin(angle) * horizontal }
      end
      fillPolygon({
        groundPoint(firstAngle, upper), groundPoint(secondAngle, upper),
        groundPoint(secondAngle, lower), groundPoint(firstAngle, lower),
      }, player.maps.current.horizon[1] - shade, player.maps.current.horizon[2] - shade,
        player.maps.current.horizon[3] - shade) -- (snow) out to the horizon
    end
  end

  local sunX = camera.x + player.lighting.sun[1] * 96
  local sunY = camera.y + player.lighting.sun[2] * 96
  local sunZ = camera.z + player.lighting.sun[3] * 96
  local sunRadius = player.maps.current.sunSize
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
  local sc = player.maps.current.sun
  fillPolygon(sun, sc[1], sc[2], sc[3])
  player.maps.drawSky() -- stars, the far skyline...
end

-- The world is about 1 km across (player.worldHalf each way from the middle).
-- The old 80 x 80 m play area keeps its 10 m checker squares; outside it the
-- grass is 20 m squares, drawn only near you and in front of the camera.
local function drawGround()
  -- snow-covered ground (soft white and blue-white squares)
  local theme = player.maps.current
  fillPolygon({{-40, 0, -40}, {40, 0, -40}, {40, 0, 40}, {-40, 0, 40}}, theme.base[1], theme.base[2], theme.base[3])

  local tileSize = 10
  local tileIndexX = 0
  for x = -40, 40 - tileSize, tileSize do
    local tileIndexZ = 0
    for z = -40, 40 - tileSize, tileSize do
      local alternate = (tileIndexX + tileIndexZ) % 2 == 0
      local tile = theme.near[alternate and 1 or 2]
      local red, green, blue = tile[1], tile[2], tile[3]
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

  -- outside the old area: big squares out to the edge of the world
  local half, big = player.worldHalf, 20
  local reach = 260 + math.max(0, camera.y) * 1.5 -- see further when flying high
  local fx, fz = math.sin(camera.yaw), math.cos(camera.yaw)
  local cells = math.floor(half / big)
  local cx0 = math.max(-cells, math.floor((camera.x - reach) / big))
  local cx1 = math.min(cells - 1, math.floor((camera.x + reach) / big))
  local cz0 = math.max(-cells, math.floor((camera.z - reach) / big))
  local cz1 = math.min(cells - 1, math.floor((camera.z + reach) / big))
  for i = cx0, cx1 do
    local x = i * big
    for j = cz0, cz1 do
      local z = j * big
      if not (x >= -40 and x < 40 and z >= -40 and z < 40) then
        local dx, dz = x + big * 0.5 - camera.x, z + big * 0.5 - camera.z
        if dx * dx + dz * dz < reach * reach and dx * fx + dz * fz > -big * 1.5 then
          local tile = theme.far[(i + j) % 2 == 0 and 1 or 2]
          fillPolygon({ {x, 0, z}, {x + big, 0, z}, {x + big, 0, z + big}, {x, 0, z + big} },
            tile[1], tile[2], tile[3])
        end
      end
    end
  end
end

player.drawGroundShadow = function(x, z, size)
  if player.lowGraphics then return end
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

local function drawCube(cx, cy, cz, size, palette, cube)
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
  local hall=cube and cube.building and player.hall
  for index,corners in ipairs(faceCorners) do
    local shade=shades[index]
    if hall then
      -- inside the hall (under the roof): no sun, dim
      local n=normals[index]
      local fx,fy,fz=cx+n[1]*h,cy+n[2]*h,cz+n[3]*h
      if fx>hall.minX+0.01 and fx<hall.maxX-0.01 and fz>hall.minZ+0.01 and fz<hall.maxZ-0.01 and
        fy<hall.top-size+0.01 then
        shade=0.42
      end
    end
    faces[index]={corners,{
      math.min(255,math.floor(base[1]*shade)),
      math.min(255,math.floor(base[2]*shade)),
      math.min(255,math.floor(base[3]*shade)),
    }}
  end

  local visibleFaces = {}
  local hidden = cube and cube.hidden
  for faceIndex, face in ipairs(faces) do
    local i1, i2, i3 = face[1][1], face[1][2], face[1][3]
    if not (hidden and hidden[faceIndex]) and faceVisible(p[i1], p[i2], p[i3], {cx, cy, cz}) then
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
-- old blood cleans itself up (keeps the fps up): small splats last 20 s, the
-- pools under bodies 60 s, each fading out over its last 5 s
player.blood.splatLife,player.blood.poolLife,player.blood.fadeTime=20,60,5
function player.bloodPoolLife(pool)
  return (pool.keep or pool.radius>=0.3) and player.blood.poolLife or player.blood.splatLife
end

-- count droplets from (x,y,z); speed in m/s; dirX/dirZ (optional) bias the spray.
function player.spawnBlood(x,y,z,count,speed,dirX,dirZ,upward)
  local particles=player.blood.particles
  for _=1,count do
    if #particles>=300 then table.remove(particles,1) end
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
  if radius<0.3 then -- a drop landing on a splat already there makes no new one
    for _,pool in ipairs(pools) do
      local dx,dz=pool.x-x,pool.z-z
      if pool.y==y and dx*dx+dz*dz<(pool.radius*0.8)^2 then
        pool.age=math.min(pool.age,1) -- (fresh again)
        return pool
      end
    end
  end
  if #pools>=120 then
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
  local pools=player.blood.pools
  for index=#pools,1,-1 do
    local pool=pools[index]
    pool.age=pool.age+dt
    if pool.age>player.bloodPoolLife(pool) then
      table.remove(pools,index)
    end
  end
  local debris=player.debris or {}
  for index=#debris,1,-1 do
    local d=debris[index]
    d.life=d.life-dt
    d.vy=d.vy-(d.float and -1.5 or 18)*dt
    d.x,d.y,d.z=d.x+d.vx*dt,d.y+d.vy*dt,d.z+d.vz*dt
    if d.y<d.size*0.5 then
      d.y=d.size*0.5
      d.vy=-d.vy*0.25
      d.vx,d.vz=d.vx*0.6,d.vz*0.6
    end
    if d.life<=0 then table.remove(debris,index) end
  end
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
      local life=player.bloodPoolLife(pool)
      local fade=clamp((life-pool.age)/player.blood.fadeTime,0,1)
      fillPolygon(points,95,6,8,math.floor(225*fade))
    end
  end
end

function player.drawBloodParticles()
  local focal=height*0.5/math.tan(fov*0.5)
  for _,d in ipairs(player.debris or {}) do
    local sx,sy,depth=project(d.x,d.y,d.z)
    if sx then
      local size=clamp(d.size*focal/depth,2,40)
      color(d.shade,d.shade,d.shade+6)
      rect(sx-size*0.5,sy-size*0.5,size,size)
    end
  end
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
      spawn = function(self, full) end,
      spawnAt = function(self, full, x, y, z) end,
      setScale = function(self, scale) end,
      update = function(self, dt) end,
      updatePickup = function(self, who, weapon, distance) return 0 end,
      drawDropped = function(self, onlyMagazine) end,
      drawOnGun = function(self, ctx) end,
      setModel = function(self, mesh, bounds, textures, drawTriangle) return false end,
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
    local reloadElapsed = weapon.reloadTime
    if weapon.reloadStage == 2 then
      -- Stage 2: the pistol holds still until the left hand has pushed the
      -- magazine in (returnAfter = fraction of stage 2), then turns back.
      local stage2 = cfg.reloadAnimation.stage2
      local hold = clamp(stage2.returnAfter or 0, 0, 0.95)
      local progress = clamp(weapon.reloadTime / math.max(weapon.reload2Duration, 0.001), 0, 1)
      local returning = math.max(0, (progress - hold) / (1 - hold))
      reloadElapsed = weapon.reload1Duration + returning * (stage2.duration or 0)
    end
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
          points[i]={sx,sy,d}
          depth=depth+d
        end
        local area=(points[2][1]-points[1][1])*(points[3][2]-points[1][2])-
          (points[2][2]-points[1][2])*(points[3][1]-points[1][1])
        if math.abs(area)>0.15 then
          magTriangles[#magTriangles+1]={points=points,depth=depth/3,source=triangle}
        end
      end
      player.sortFar(magTriangles)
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
  if player.shield then
    color(80,170,255)
    rect(9,height-33,170,24)
  end
  color(18,25,29)
  rect(12,height-30,164,18)
  if player.infiniteHealth then color(235,195,60) else color(57,184,105) end
  rect(16,height-26,math.max(0,156*playerHealth/100),10)
end

local event = ffi.new("SDL_Event")
local keyCount = ffi.new("int[1]")
local menuMouseX = ffi.new("int[1]")
local menuMouseY = ffi.new("int[1]")
SDL.SDL_SetRelativeMouseMode(player.menu.open and 0 or 1)
SDL.SDL_ShowCursor(player.menu.open and 1 or 0)
if player.menu.open then SDL.SDL_GetMouseState(menuMouseX,menuMouseY) end

-- Frame clock in milliseconds with fractions: SDL_GetTicks counts whole
-- milliseconds, so over 1000 fps a frame would last "0 ms" and nothing would
-- move. This one keeps counting, so the frame rate has no cap (2000+ fps).
do
  local frequency=tonumber(SDL.SDL_GetPerformanceFrequency())
  local start=SDL.SDL_GetPerformanceCounter()
  player.frameTicks=function()
    return tonumber(SDL.SDL_GetPerformanceCounter()-start)*1000/frequency
  end
end
local last = player.frameTicks()
local running = true

-- Physics cubes in the way of the body? (You push them instead: see
-- player.updatePhysCubes.) Low ones you can step over are not in the way.
function player.physBlocked(x,feetY,z,bodyHeight)
  local P=player.cubePhys
  if not P or P.count==0 then return false end
  local r=player.radius*0.85
  local top=feetY+(bodyHeight or 1.8)
  for y=feetY+0.3+r,top-r+0.01,0.45 do
    if P.sphereBlocked(x,y,z,r) then return true end
  end
  return false
end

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
  return player.physBlocked(x,feetY,z,player.height)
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
  if player.hillHeight and highest>=0 then highest=math.max(highest,player.hillHeight(x,z)) end
  if player.cubePhys and player.cubePhys.count>0 then
    local top=player.cubePhys.floorAt(x,z,player.radius*0.7,player.y+0.32)
    if top and top>highest then highest=top end
  end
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
    if player.parachute then player.velocityY = math.max(player.velocityY, -4.5) end -- floating down
  end
  local fallSpeed = -player.velocityY

  local previousFeet = player.y
  local playerHeight = player.crouching and player.crouchingHeight or player.standingHeight
  local previousHead = previousFeet + playerHeight

  player.y = player.y + player.velocityY * dt
  local nextHead = player.y + playerHeight

  local floor = supportHeight(player.x, player.z)
  -- walking on the hill: step up the slope, and stick to it going down
  local hill=player.hillHeight and player.hillHeight(player.x,player.z) or 0
  if hill>0 and player.velocityY<=0 and math.abs(previousFeet-hill)<0.45 and floor<=hill+0.001 then
    previousFeet=math.max(previousFeet,hill)
    if player.grounded then player.y=math.min(player.y,hill) end
  end
  if player.velocityY <= 0 and floor>previousFeet and floor-previousFeet<=0.32 then
    previousFeet=floor -- step up (onto a low cube)
  end
  if player.velocityY <= 0 and previousFeet >= floor and player.y <= floor then
    player.y = floor
    player.velocityY = 0
    if not player.grounded then player.landedHard(fallSpeed) end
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
    if not player.grounded then player.landedHard(fallSpeed) end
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
        if player.csharpRaster.enabled then player.csharpRaster.registerSurface(texture,surface) end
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
            transformedTriangle[8]=triangle[8] -- (which glTF mesh: the revolver's cylinder and hammer move apart)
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
-- The pump under the crossbow (your pump.glb): pull it back and the string
-- is dragged back and held; push it forward and a bolt comes up from the
-- clip inside the crossbow.
player.pumpMesh,player.pumpBounds,player.pumpTextures=
  loadGLBModel(assetPath("model/orginal/pump.glb"),"pump",true)
if not player.pumpMesh or #player.pumpMesh==0 then
  player.pumpMesh,player.pumpBounds,player.pumpTextures=nil,nil,nil
  io.stderr:write("Crossbow pump model could not be loaded from ",assetPath("model/orginal/pump.glb"),"\n")
end
-- Portal gun. Its handles are painted in the model: blue (Cube.004, material 8)
-- and orange (Cube.005, material 9). The white glowing parts (claws and barrel
-- ring) share one colour that turns blue/orange with the last shot.
-- Fork and knife (slot 5).
player.forkKnife={}
player.forkKnife.mesh,player.forkKnife.bounds,player.forkKnife.textures=
  loadGLBModel(assetPath("model/food/fork_and_knife.glb"),"fork and knife",true)
-- The model is one mesh with the two pieces side by side (a gap in x between
-- them): split it so the knife goes in the right hand and the fork in the left.
if player.forkKnife.mesh and #player.forkKnife.mesh>0 then
  local b=player.forkKnife.bounds
  local splitX=b.minX+(b.maxX-b.minX)*0.4
  local groups={{},{}}
  for _,triangle in ipairs(player.forkKnife.mesh) do
    local cx=(triangle[1][1]+triangle[2][1]+triangle[3][1])/3
    local group=cx<splitX and groups[1] or groups[2]
    group[#group+1]=triangle
  end
  local function boundsOf(list)
    local out={minX=math.huge,minY=math.huge,minZ=math.huge,maxX=-math.huge,maxY=-math.huge,maxZ=-math.huge}
    for _,triangle in ipairs(list) do
      for i=1,3 do
        local v=triangle[i]
        out.minX,out.maxX=math.min(out.minX,v[1]),math.max(out.maxX,v[1])
        out.minY,out.maxY=math.min(out.minY,v[2]),math.max(out.maxY,v[2])
        out.minZ,out.maxZ=math.min(out.minZ,v[3]),math.max(out.maxZ,v[3])
      end
    end
    return out
  end
  -- the fork (tines) has more triangles than the knife
  local forkList,knifeList=groups[2],groups[1]
  if #groups[1]>#groups[2] then forkList,knifeList=groups[1],groups[2] end
  if #forkList>0 and #knifeList>0 then
    player.forkKnife.forkMesh,player.forkKnife.forkBounds=forkList,boundsOf(forkList)
    player.forkKnife.knifeMesh,player.forkKnife.knifeBounds=knifeList,boundsOf(knifeList)
  end
end
-- Table with a steak on a plate: eat it with the fork and knife.
player.steak={}
player.steak.mesh,player.steak.bounds,player.steak.textures=
  loadGLBModel(assetPath("model/food/steak.glb"),"steak",true)
player.foodTable={x=4.2,z=1.2,yaw=0.3,height=0.75,width=1.2,depth=0.8,
  bites=5,maxBites=5,respawnTime=nil}
player.plate={}
player.plate.mesh,player.plate.bounds,player.plate.textures=
  loadGLBModel(assetPath("model/food/dinner_plate.glb"),"dinner plate",true)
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
  -- Elbows (skin bound to both the upper arm and the forearm) and shoulders:
  -- the gadget arms check with these that an elbow bends the human way.
  characterRig.elbowAnchors={left={},right={}}
  characterRig.shoulderAnchors={left={},right={}}
  for paletteIndex,nodeIndex in ipairs(characterRig.joints) do
    local name=characterRig.nodes[nodeIndex+1].name or ""
    local side=armJointSide[paletteIndex]
    if side then
      characterRig.armPart=characterRig.armPart or {}
      characterRig.armPart[paletteIndex]=(name:match("^shoulder") and "shoulder") or
        (name:match("^arm_") and "upper") or (name:match("^forearm_") and "forearm") or nil
    end
  end
  for _,side in ipairs({"left","right"}) do
    for _,triangle in ipairs(characterRig.firstPersonArmTriangles[side]) do
      for vertexIndex=1,3 do
        local vertex=triangle[vertexIndex]
        local part={shoulder=0,upper=0,forearm=0}
        for component=1,4 do
          local jointIndex=(vertex[4] and vertex[4][component] or -1)+1
          local which=characterRig.armPart and characterRig.armPart[jointIndex]
          if which and armJointSide[jointIndex]==side then
            part[which]=part[which]+(vertex[5] and vertex[5][component] or 0)
          end
        end
        if part.upper>0.3 and part.forearm>0.3 and #characterRig.elbowAnchors[side]<16 then
          characterRig.elbowAnchors[side][#characterRig.elbowAnchors[side]+1]=vertex
        elseif part.shoulder>0.5 and #characterRig.shoulderAnchors[side]<16 then
          characterRig.shoulderAnchors[side][#characterRig.shoulderAnchors[side]+1]=vertex
        end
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
    #characterRig.elbowAnchors.left.."/"..#characterRig.elbowAnchors.right.." elbow and "..
    #characterRig.shoulderAnchors.left.."/"..#characterRig.shoulderAnchors.right.." shoulder points, "..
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
  -- the colour and light of a triangle never change: work them out once
  local shadeKey=preserveTextureBrightness and -1 or (materialGamma or 0)
  if triangle.shadeKey==shadeKey then
    player.queueModelTriangle(points,triangle,texture,triangle.shadeR,triangle.shadeG,triangle.shadeB,triangle.shadeA)
    return
  end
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
  triangle.shadeKey,triangle.shadeR,triangle.shadeG,triangle.shadeB,triangle.shadeA=shadeKey,red,green,blue,alpha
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
        points[vertexIndex]={screenX,screenY,screenDepth}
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
  if player.pumpMesh and config.pump then
    local pump=config.pump
    local slide=-player.crossbowPumpSlide()*(pump.pullBack or 1.6) -- back = -x
    appendModel(player.pumpMesh,player.pumpBounds,player.pumpTextures,{scale=pump.scale,
      materialGamma=pump.materialGamma,rotation=pump.rotation,
      position={x=pump.position.x+slide,y=pump.position.y,z=pump.position.z}})
  end
  if bowMesh and bowBounds and crossbowBow.state~="projectile" and
    crossbowBow.state~="empty" then
    local bowPose={
      scale=config.bow.scale,
      materialGamma=config.bow.materialGamma,
      position={x=config.bow.position.x,y=config.bow.position.y,z=config.bow.position.z},
      rotation={x=config.bow.rotation.x,y=config.bow.rotation.y,z=config.bow.rotation.z},
    }
    local stage,phase=player.crossbowReloadPhase()
    local show=not stage or crossbowBow.hadBolt or stage=="load"
    if stage=="load" and not crossbowBow.hadBolt then
      -- stage 2: the bolt comes from the pocket up onto the crossbow
      local eased=phase*phase*(3-2*phase)
      local pocketPosition=config.bow.pocketPosition or {x=2,y=-5,z=0}
      local pocketRotation=config.bow.pocketRotation or {x=-35,y=0,z=65}
      for _,axis in ipairs({"x","y","z"}) do
        bowPose.position[axis]=pocketPosition[axis]+
          (config.bow.position[axis]-pocketPosition[axis])*eased
        bowPose.rotation[axis]=pocketRotation[axis]+
          (config.bow.rotation[axis]-pocketRotation[axis])*eased
      end
    end
    if show then appendModel(bowMesh,bowBounds,bowTextures,bowPose) end
  end
  player.sortFar(visibleTriangles)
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

-- Crossbow reload, in two stages (R):
--   stage 1 "pump": the left hand goes onto the pump, pulls it back (the
--   string is dragged back and caught) and pushes it forward again;
--   stage 2 "load": the hand takes a bolt and puts it on the crossbow
--   (skipped when a bolt is already on).
-- Returns the stage and how far into it (0..1).
function player.crossbowReloadPhase()
  if crossbowBow.state~="reloading" then return nil end
  local pump=weaponAnimation.crossbow.pump or {}
  local reach,pull,push=pump.reachDuration or 0.15,pump.pullDuration or 0.32,pump.pushDuration or 0.28
  local t=crossbowBow.reloadTime
  if t<reach then return "reach",t/reach end
  t=t-reach
  if t<pull then return "pull",t/pull end
  t=t-pull
  if t<push then return "push",t/push end
  t=t-push
  return "load",clamp(t/math.max(weaponAnimation.crossbow.bow.reloadDuration or 0.8,0.001),0,1)
end

-- How far back the pump is right now: 0 = forward, 1 = pulled all the way.
function player.crossbowPumpSlide()
  local stage,a=player.crossbowReloadPhase()
  local function ease(v) v=clamp(v,0,1) return v*v*(3-2*v) end
  if stage=="pull" then return ease(a) end
  if stage=="push" then return 1-ease(a) end
  return 0
end

function player.crossbowReloadDuration()
  local pump=weaponAnimation.crossbow.pump or {}
  local total=(pump.reachDuration or 0.15)+(pump.pullDuration or 0.32)+(pump.pushDuration or 0.28)
  if not crossbowBow.hadBolt then total=total+(weaponAnimation.crossbow.bow.reloadDuration or 0.8) end
  return total
end

-- A point on the crossbow (model units from its centre, like bow / pump
-- positions) in first-person camera space (x right, y up, z forward), the
-- same space the first-person arms are drawn in. No walk sway.
function player.crossbowCameraPoint(mx,my,mz)
  local config=weaponAnimation.crossbow
  local b=crossbowBounds
  local modelSize=math.max(b.maxX-b.minX,b.maxY-b.minY,b.maxZ-b.minZ)
  local viewDepth=math.max(0.2,1.8+config.position.z)
  local focal=height*0.5/math.tan(fov*0.5)
  local cx=((config.anchor.x-0.5)*width+config.position.x)*viewDepth/focal
  local cy=((0.5-config.anchor.y)*height-config.position.y)*viewDepth/focal
  local modelScale=config.scale*height*viewDepth/(focal*modelSize)
  local r=math.pi/180
  local ax,ay,az=config.rotation.x*r,config.rotation.y*r,config.rotation.z*r
  local y1=my*math.cos(ax)-mz*math.sin(ax)
  local z1=my*math.sin(ax)+mz*math.cos(ax)
  local x2=mx*math.cos(ay)+z1*math.sin(ay)
  local z2=-mx*math.sin(ay)+z1*math.cos(ay)
  local x3=x2*math.cos(az)-y1*math.sin(az)
  local y3=x2*math.sin(az)+y1*math.cos(az)
  return {cx+x3*modelScale,cy+y3*modelScale,viewDepth+z2*modelScale}
end

-- R: pump (string back and caught), then load a bolt if there isn't one.
local function startCrossbowReload()
  local loaded=crossbowBow.state=="attached" or crossbowBow.state=="settling"
  if crossbowBow.state=="empty" or (loaded and crossbowRope.tension<0.98 and crossbowRope.action~="draw") then
    crossbowBow.hadBolt=loaded
    crossbowBow.soundStage=nil
    crossbowBow.state="reloading"
    crossbowBow.reloadTime=0
    crossbowRope.action=nil
    return
  end
end

local function updateCrossbowBow(dt)
  if crossbowBow.state=="reloading" then
    crossbowBow.reloadTime=crossbowBow.reloadTime+math.min(dt,0.05)
    -- the string goes back with the pump and stays caught
    crossbowRope.action=nil
    local stage=player.crossbowReloadPhase()
    if stage~=crossbowBow.soundStage then
      crossbowBow.soundStage=stage
      local play=player.playGameSound
      if play and stage=="pull" then play("crossbowPump")        -- scock1: the pump
      elseif play and stage=="load" then play("crossbowReload") end -- the bolt goes on
    end
    if stage=="pull" then
      crossbowRope.tension=math.max(crossbowRope.tension,player.crossbowPumpSlide())
    elseif stage~="reach" then
      crossbowRope.tension=1
    end
    if crossbowBow.reloadTime>=player.crossbowReloadDuration() then
      crossbowBow.state="attached"
      crossbowBow.reloadTime=0
      crossbowRope.tension=1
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
  player.stats.death()
  player.deathmatch.died() -- (deathmatch: whoever shot you last gets the kill)
  player.deathSoundPending=true
  player.respawnTimer=5
  player.ragdoll=ragdollPhysics.create(player.x,player.y,player.z,camera.yaw,
    player.male07RagdollLayout())
  if player.aliveRagdoll then
    -- already boneless: the dead body stays that way
    player.ragdoll=player.aliveRagdoll
    player.ragdoll.inflate=nil
    player.aliveRagdoll=nil
    player.bonesCrushed=false
  end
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
    camera.x,camera.y,camera.z=player.cameraSafe(pelvis.x,pelvis.y+0.6,pelvis.z,
      pelvis.x-forwardX*3.2,pelvis.y+2.2,pelvis.z-forwardZ*3.2)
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
  if player.shield then return end -- SHIELD ME: nothing can touch you
  if amount<1000 then player.spawnBlood(player.x,player.y+1.2,player.z,10,2) end
  if player.infiniteHealth then return end -- INF HEALTH: you bleed, never lose health
  if amount<1000 and player.gadgets then amount=math.floor(amount*player.gadgets.damageScale()+0.5) end -- (spike shield up)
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
  player.restoreBones()
  player.x,player.y,player.z=player.spawnX,player.spawnY,player.spawnZ
  if player.deathmatch.active() then
    -- deathmatch: come back somewhere free, far from the others
    local spot=player.deathmatch.spawnSpot(player.spawnX,player.spawnZ,function(x,z)
      for _,cube in ipairs(cubes) do
        local half=cube[4]*0.5+0.6
        if math.abs(x-cube[1])<half and math.abs(z-cube[3])<half and cube[2]+half>player.spawnY then return false end
      end
      return true
    end)
    if spot then player.x,player.z=spot[1],spot[2] player.y=math.max(player.spawnY,supportHeight(spot[1],spot[2])) end
  end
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

  player.sortFar(visibleParts)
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
  if state=="reloading" and player.pumpMesh and crossbowMesh then
    -- the hand goes onto the pump, rides it back and forward, then returns
    local pump=weaponAnimation.crossbow.pump
    local size=math.max(crossbowBounds.maxX-crossbowBounds.minX,
      crossbowBounds.maxY-crossbowBounds.minY,crossbowBounds.maxZ-crossbowBounds.minZ)
    local slide=-player.crossbowPumpSlide()*(pump.pullBack or 1.6)
    local world=crossbowPointToWorld({x=(pump.position.x+slide)/size,
      y=(pump.position.y-0.2)/size,z=pump.position.z/size})
    local px,py=project(world.x,world.y,world.z)
    if px then
      local t,total=crossbowBow.reloadTime,player.crossbowReloadDuration()
      local on=clamp(math.min(t,total-t)/0.08,0,1) -- reach over / let go
      local dx,dy=(px-wristX)*on,(py-wristY)*on
      wristX,wristY=wristX+dx,wristY+dy
      elbowTargetX,elbowTargetY=elbowTargetX+dx*0.7,elbowTargetY+dy*0.7
    end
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
      projected[vertexIndex]={screenX,screenY,screenZ}
      minX,minY=math.min(minX,screenX),math.min(minY,screenY)
      maxX,maxY=math.max(maxX,screenX),math.max(maxY,screenY)
      depth=depth+screenZ
    end
    if visible and maxX>=0 and minX<width and maxY>=0 and minY<height and
      maxX-minX>=0.5 and maxY-minY>=0.5 then
      visibleTriangles[#visibleTriangles+1]={points=projected,depth=depth/3,source=triangle}
    end
  end

  player.sortFar(visibleTriangles)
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

-- Which ragdoll body part a Combine joint belongs to.
function player.combinePartForJoint(name)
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

-- Body part of one Combine triangle (the joint with the most weight), cached.
function player.combineTrianglePart(triangle)
  local model=player.enemyModel
  local rig=model.rig
  model.trianglePart=model.trianglePart or setmetatable({},{__mode="k"})
  local cached=model.trianglePart[triangle]
  if cached then return cached end
  local totals={}
  for vertexIndex=1,3 do
    local vertex=triangle[vertexIndex]
    local joints,weights=vertex[4],vertex[5]
    if joints and weights then
      for component=1,4 do
        local weight=weights[component] or 0
        if weight>0 then
          local node=rig.nodes[rig.joints[joints[component]+1]+1]
          local part=player.combinePartForJoint(node and node.name or "")
          totals[part]=(totals[part] or 0)+weight
        end
      end
    end
  end
  local best,bestWeight="pelvis",-1
  for part,weight in pairs(totals) do
    if weight>bestWeight then best,bestWeight=part,weight end
  end
  model.trianglePart[triangle]=best
  return best
end

-- The triangles of one body part as a loose piece of meat (bloody tint),
-- with its own bounds. Cached per part.
function player.combinePartMesh(partName)
  local model=player.enemyModel
  if not model.mesh then return nil end
  model.partMeshes=model.partMeshes or {}
  local cached=model.partMeshes[partName]
  if cached then return cached.mesh,cached.bounds end
  local list={}
  local b={minX=math.huge,minY=math.huge,minZ=math.huge,maxX=-math.huge,maxY=-math.huge,maxZ=-math.huge}
  local tint={1,0.5,0.45,1}
  for _,triangle in ipairs(model.mesh) do
    if player.combineTrianglePart(triangle)==partName then
      local copy={}
      for key,value in pairs(triangle) do copy[key]=value end
      copy[9]=tint
      copy.shadeKey=nil -- (its colour is worked out again with the tint)
      list[#list+1]=copy
      for i=1,3 do
        local v=triangle[i]
        b.minX,b.maxX=math.min(b.minX,v[1]),math.max(b.maxX,v[1])
        b.minY,b.maxY=math.min(b.minY,v[2]),math.max(b.maxY,v[2])
        b.minZ,b.maxZ=math.min(b.minZ,v[3]),math.max(b.maxZ,v[3])
      end
    end
  end
  if #list==0 then return nil end
  model.partMeshes[partName]={mesh=list,bounds=b}
  return list,b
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
  -- drawn again in the same frame (seen through a portal and in the normal
  -- view): reuse the pose and skinned body, and step its walk/aim only once
  local skin=not ragdollBody and player.enemySkin
  if skin and (skin.frame~=player.frameId or skin.mesh~=mesh) then skin=nil end
  if skin then
    gait=skin.gait
  elseif not ragdollBody then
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
  if not ragdollBody and not skin then
    local recoil=enemy.shotFlash>0 and
      math.sin(math.min(1,enemy.shotFlash/0.1)*math.pi) or 0
    -- Walk/run cycle. Combine axes: thigh -z = forward, calf +z bends the knee.
    setPose("ValveBiped.Bip01_L_Thigh_02",{x=0,y=0,z=-gait.leftThigh})
    setPose("ValveBiped.Bip01_R_Thigh_06",{x=0,y=0,z=-gait.rightThigh})
    setPose("ValveBiped.Bip01_L_Calf_03",{x=0,y=0,z=gait.leftKnee})
    setPose("ValveBiped.Bip01_R_Calf_07",{x=0,y=0,z=gait.rightKnee})
    -- Both hands on the pistol: aimed at you while chasing/attacking, held
    -- low in front otherwise (blended so it raises/lowers smoothly).
    local poseSet=characterAnimation.enemyPistol
    local alert=enemy.aiState=="attack" or enemy.aiState=="chase"
    local blendDt=enemy.gaitTracker.lastDt or 0
    enemy.aimBlend=(enemy.aimBlend or 0)+((alert and 1 or 0)-(enemy.aimBlend or 0))*math.min(1,blendDt*6)
    local aimAmount=enemy.aimBlend
    local function mix(a,b)
      return {x=a.x+(b.x-a.x)*aimAmount,y=a.y+(b.y-a.y)*aimAmount,z=a.z+(b.z-a.z)*aimAmount}
    end
    local ready,aim=poseSet.ready,poseSet.aim
    local rightUpper=mix(ready.right.upper,aim.right.upper)
    local leftUpper=mix(ready.left.upper,aim.left.upper)
    setPose("ValveBiped.Bip01_R_UpperArm_030",rightUpper)
    setPose("ValveBiped.Bip01_R_Forearm_031",mix(ready.right.forearm,aim.right.forearm))
    setPose("ValveBiped.Bip01_L_UpperArm_016",leftUpper)
    setPose("ValveBiped.Bip01_L_Forearm_017",mix(ready.left.forearm,aim.left.forearm))
    -- Point the gun up/down at you: the chest bends (arms follow), recoil kicks it up.
    local toX,toZ=player.x-enemy.x,player.z-enemy.z
    local flat=math.max(0.3,math.sqrt(toX*toX+toZ*toZ))
    local chestY=enemy.y-enemy.size*0.5+enemy.size*0.75
    local aimPitch=math.atan2((player.y+1.0)-chestY,flat)
    aimPitch=clamp(aimPitch,-0.7,0.7)*aimAmount*(poseSet.aimTilt or 1)
    enemy.aimPitch=aimPitch+recoil*0.12
    setPose("ValveBiped.Bip01_Spine1_011",{
      x=enemy.moving and -3 or 0,y=math.sin(enemy.animationTime*0.8)*1.5,z=0,
    })
    setPose("ValveBiped.Bip01_Spine2_012",{x=0,y=0,z=(poseSet.spineSign or 1)*math.deg(enemy.aimPitch)})
  end
  local jointMatrices,globalMatrices,vertexCache
  if skin then
    jointMatrices,globalMatrices,vertexCache=skin.jointMatrices,skin.globalMatrices,skin.vertexCache
  else
    jointMatrices,globalMatrices=calculateCharacterJointMatrices(rig,poses,nil)
    vertexCache={}
    if not ragdollBody then
      player.enemySkinId=(player.enemySkinId or 0)+1
      player.enemySkin={id=player.enemySkinId,frame=player.frameId,mesh=mesh,gait=gait,jointMatrices=jointMatrices,
        globalMatrices=globalMatrices,vertexCache=vertexCache}
    end
  end
  local visibleTriangles={}

  -- Ragdoll: every bone's vertices turn with their body part.
  local transforms=ragdollBody and player.ragdollTransforms(ragdollBody)
  local partForJoint=player.combinePartForJoint
  local eatenParts=ragdollBody and ragdollBody.eatenParts
  local partByJoint={}
  local function transformForJoint(index)
    local cached=partByJoint[index]
    if cached then return cached end
    local node=rig.nodes[rig.joints[index]+1]
    cached=transforms[partForJoint(node.name or "")] or transforms.pelvis
    partByJoint[index]=cached
    return cached
  end

  local function place(x,y,z)
    local localX=(x-centerX)*scale
    local localY=(y-bindBounds.minY)*scale
    local localZ=(z-centerZ)*scale
    return originX+localX*cosine+localZ*sine,originY+localY,originZ-localX*sine+localZ*cosine
  end
  local function worldVertex(vertex)
    local cached=vertexCache[vertex]
    if cached then return cached end
    local outX,outY,outZ=0,0,0
    local joints,weights=vertex[4],vertex[5]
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
  local fastPath=not ragdollBody and player.enemySkin and player.enemySkin.vertexCache==vertexCache
  local skinXYZ
  if not transforms and not (ragdollBody and ragdollBody.crushed) then
    -- the fast way (the same result): the placing in the world (size, turn,
    -- position) is folded into each joint's matrix once, so each corner is
    -- just its joints' matrices mixed by weight
    local A,B=scale*cosine,scale*sine
    local Kx=originX-A*centerX-B*centerZ
    local Ky=originY-scale*bindBounds.minY
    local Kz=originZ+B*centerX-A*centerZ
    local folded={}
    for index,m in pairs(jointMatrices) do
      folded[index]={
        A*m[1]+B*m[3],A*m[5]+B*m[7],A*m[9]+B*m[11],A*m[13]+B*m[15]+Kx,
        scale*m[2],scale*m[6],scale*m[10],scale*m[14]+Ky,
        -B*m[1]+A*m[3],-B*m[5]+A*m[7],-B*m[9]+A*m[11],-B*m[13]+A*m[15]+Kz,
      }
    end
    skinXYZ=function(vertex)
      local vx,vy,vz=vertex[1],vertex[2],vertex[3]
      local outX,outY,outZ=0,0,0
      local joints,weights=vertex[4],vertex[5]
      if joints and weights then
        for component=1,4 do
          local weight=weights[component]
          local f=folded[joints[component]+1]
          if weight>0 and f then
            outX=outX+weight*(f[1]*vx+f[2]*vy+f[3]*vz+f[4])
            outY=outY+weight*(f[5]*vx+f[6]*vy+f[7]*vz+f[8])
            outZ=outZ+weight*(f[9]*vx+f[10]*vy+f[11]*vz+f[12])
          end
        end
      else
        outX,outY,outZ=place(vx,vy,vz)
      end
      return outX,outY,outZ
    end
    worldVertex=function(vertex)
      local cached=vertexCache[vertex]
      if cached then return cached end
      cached={skinXYZ(vertex)}
      vertexCache[vertex]=cached
      return cached
    end
  end

  if fastPath then
    -- (the living soldier, drawn every frame: each corner and triangle keeps
    -- its own small tables from frame to frame instead of making new ones)
    player.enemyDrawId=(player.enemyDrawId or 0)+1
    local drawId,skinId=player.enemyDrawId,player.enemySkin.id
    visibleTriangles=player.enemyVisibleList or {}
    player.enemyVisibleList=visibleTriangles
    local count=0
    for _,triangle in ipairs(mesh) do
      local visible=true
      local depth=0
      local minX,minY,maxX,maxY=math.huge,math.huge,-math.huge,-math.huge
      for vertexIndex=1,3 do
        local vertex=triangle[vertexIndex]
        if vertex.drawId~=drawId then
          vertex.drawId=drawId
          if vertex.skinId~=skinId then
            vertex.skinId=skinId
            vertex.wx,vertex.wy,vertex.wz=skinXYZ(vertex)
          end
          local px,py,pz=project(vertex.wx,vertex.wy,vertex.wz)
          if px then
            local point=vertex.screen
            if not point then point={} vertex.screen=point end
            point[1],point[2],point[3]=px,py,pz
            vertex.onScreen=true
          else
            vertex.onScreen=false
          end
        end
        if not vertex.onScreen then visible=false break end
        local point=vertex.screen
        local x,y=point[1],point[2]
        if x<minX then minX=x end
        if x>maxX then maxX=x end
        if y<minY then minY=y end
        if y>maxY then maxY=y end
        depth=depth+point[3]
      end
      if visible and maxX>=0 and minX<width and maxY>=0 and minY<height then
        local entry=triangle.drawEntry
        if not entry then
          entry={points={triangle[1].screen,triangle[2].screen,triangle[3].screen},source=triangle}
          triangle.drawEntry=entry
        end
        local p1,p2,p3=entry.points[1],entry.points[2],entry.points[3]
        entry.area=cullSign and (p2[1]-p1[1])*(p3[2]-p1[2])-(p2[2]-p1[2])*(p3[1]-p1[1]) or 0
        entry.depth=depth/3
        entry.minX,entry.minY,entry.maxX,entry.maxY=minX,minY,maxX,maxY
        count=count+1
        visibleTriangles[count]=entry
      end
    end
    for index=#visibleTriangles,count+1,-1 do visibleTriangles[index]=nil end
  else
    local onScreen={} -- each corner is placed on screen once (shared by its triangles)
    for _,triangle in ipairs(mesh) do
      local projected,depth={},0
      -- parts already cut off and eaten are gone from the body
      local visible=not (eatenParts and eatenParts[player.combineTrianglePart(triangle)])
      local minX,minY,maxX,maxY=math.huge,math.huge,-math.huge,-math.huge
      for vertexIndex=1,visible and 3 or 0 do
        local vertex=triangle[vertexIndex]
        local point=onScreen[vertex]
        if point==nil then
          local world=worldVertex(vertex)
          local px,py,pz=project(world[1],world[2],world[3])
          point=px and {px,py,pz} or false
          onScreen[vertex]=point
        end
        if not point then
          visible=false
          break
        end
        local x,y,z=point[1],point[2],point[3]
        projected[vertexIndex]=point
        minX,minY=math.min(minX,x),math.min(minY,y)
        maxX,maxY=math.max(maxX,x),math.max(maxY,y)
        depth=depth+z
      end
      local area=0
      if visible and cullSign then
        -- which way the triangle winds on screen (front or back, decided below)
        local p1,p2,p3=projected[1],projected[2],projected[3]
        area=(p2[1]-p1[1])*(p3[2]-p1[2])-(p2[2]-p1[2])*(p3[1]-p1[1])
      end
      -- Keep tiny triangles: skipping ones under half a pixel left see-through
      -- holes far away once the back side was hidden.
      if visible and maxX>=0 and minX<width and maxY>=0 and minY<height then
        visibleTriangles[#visibleTriangles+1]={
          points=projected,depth=depth/3,source=triangle,area=area,
          minX=minX,minY=minY,maxX=maxX,maxY=maxY,
        }
      end
    end
  end
  if cullSign then player.cullBackFaces(visibleTriangles) end
  local viewRect=player.viewRect
  if viewRect then -- in a portal view only the portal's area on screen is shown
    local kept=0
    for index=1,#visibleTriangles do
      local entry=visibleTriangles[index]
      if entry.maxX>=viewRect[1] and entry.minX<=viewRect[3] and
        entry.maxY>=viewRect[2] and entry.minY<=viewRect[4] then
        kept=kept+1
        visibleTriangles[kept]=entry
      end
    end
    for index=#visibleTriangles,kept+1,-1 do visibleTriangles[index]=nil end
  end

  player.sortFar(visibleTriangles)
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
    local gunOffsetZ=enemy.size*(config.enemyGripForward or 0.085)
    local gunOffsetY=enemy.size*(config.enemyGripUp or 0.0)
    -- tilt the gun up/down at the player (same pitch the chest uses)
    local pitch=enemy.aimPitch or 0
    local cosP,sinP=math.cos(pitch),math.sin(pitch)
    local function transformGunVertex(vertex)
      local vx,vy,vz=(vertex[1]-centerGunX)*gunScale,
        (vertex[2]-centerGunY)*gunScale,(vertex[3]-centerGunZ)*gunScale
      local ry=vy*cosX-vz*sinX
      local rz=vy*sinX+vz*cosX
      local rx2=vx*cosY+rz*sinY
      local rz2=-vx*sinY+rz*cosY
      local rx=rx2*cosZ-ry*sinZ
      local finalY=rx2*sinZ+ry*cosZ
      -- the pistol model faces backwards for this rig: turn it around so the
      -- barrel points at the player, not back at the enemy's own head
      rx,rz2=-rx,-rz2
      local forward=rz2+gunOffsetZ
      local up=finalY+gunOffsetY
      forward,up=forward*cosP-up*sinP,forward*sinP+up*cosP
      local finalX=originX+handX+cosine*rx+sine*forward
      local finalZ=originZ+handZ-sine*rx+cosine*forward
      return {finalX,originY+handY+up,finalZ}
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
        points[vertexIndex]={screenX,screenY,screenDepth}
        depth=depth+screenDepth
      end
      if visible then
        gunTriangles[#gunTriangles+1]={
          points=points,depth=depth/3,source=triangle,
        }
      end
    end
    player.sortFar(gunTriangles)
    for _,entry in ipairs(gunTriangles) do
      drawModelTriangle(entry.points,entry.source,pistolTextures)
    end

    if enemy.shotFlash>0 then
      local muzzleDistance=enemy.size*0.16
      local flatReach=math.cos(pitch)*muzzleDistance
      local muzzleX=originX+handX+math.sin(yaw)*flatReach
      local muzzleY=originY+handY+gunOffsetY+math.sin(pitch)*muzzleDistance
      local muzzleZ=originZ+handZ+math.cos(yaw)*flatReach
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

  local partNameByPalette={}
  local function partNameForPalette(paletteIndex)
    local name=partNameByPalette[paletteIndex]
    if not name then
      name=partForJoint(rig.nodes[rig.joints[paletteIndex]+1].name or "")
      partNameByPalette[paletteIndex]=name
    end
    return name
  end
  local partInflate,partBulge=body.partInflate,body.partBulge
  local pelvisNode=body.nodes[body.indices.pelvis]

  local vertexCache={}
  local function worldVertex(vertex)
    local cached=vertexCache[vertex]
    if cached then return cached end
    local outX,outY,outZ=0,0,0
    local inflate,bulge=0,0
    local joints,weights=vertex[4],vertex[5]
    if joints and weights then
      for component=1,4 do
        local weight=weights[component]
        local paletteIndex=joints[component]+1
        local matrix=jointMatrices[paletteIndex]
        if partInflate and weight>0 then
          local part=partNameForPalette(paletteIndex)
          inflate=inflate+weight*(partInflate[part] or 0)
          bulge=bulge+weight*(partBulge[part] or 0)
        end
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
      -- crushed: squash the body flat against the ground (the air pump
      -- blows it back up: inflate goes 0 -> 1)
      local filled=partInflate and inflate or (body.inflate or 0)
      local amount=math.min(1,(body.crushTime or 0)/0.1)*(1-filled)
      outY=0.02+(outY-0.02)*(1-0.92*amount)
    end
    if bulge>0 then
      -- balloon swell as a part pops full
      outX=outX+(outX-pelvisNode.x)*bulge*0.35
      outY=outY+math.max(0,outY-0.02)*bulge*0.5
      outZ=outZ+(outZ-pelvisNode.z)*bulge*0.35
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
      projected[vertexIndex]={screenX,screenY,screenDepth}
      depth=depth+screenDepth
    end
    if visible then
      visibleTriangles[#visibleTriangles+1]={
        points=projected,depth=depth/3,source=triangle,
      }
    end
  end

  player.sortFar(visibleTriangles)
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
    -- left hand swaps the magazine while reloading
    if w.reloadStage>0 then
      reloading=true
      local stage=w.reloadStage==1 and "stage1" or "stage2"
      local duration=w.reloadStage==1 and w.reload1Duration or w.reload2Duration
      left=characterArmAnimation.sampleArmPose(config.pistolReload[stage],
        clamp(w.reloadTime/math.max(duration,0.001),0,1))
    end
  elseif w.mode=="forkknife" then
    local hold=config.weaponHold.forkknife or config.weaponHold.crowbar
    right=hold.right
    if hold.left then left=hold.left end
    local eat=w==weapon and player.forkKnife.eatTime
    if eat and config.forkKnifeEat then
      local phase=clamp(eat/math.max(weaponAnimation.forkknife.eatDuration,0.001),0,1)
      right=characterArmAnimation.sampleArmPose(config.forkKnifeEat,phase)
      if config.forkKnifeEatLeft then
        left=characterArmAnimation.sampleArmPose(config.forkKnifeEatLeft,phase)
      end
    elseif w.swinging and swingPhase then
      right=characterArmAnimation.sampleArmPose(config.crowbarSwing,swingPhase)
    end
  elseif w.mode=="portalgun" then
    -- two hands: left on the blue handle, right on the orange handle
    local hold=config.weaponHold.portalgun or config.weaponHold.pistol
    right=hold.right
    if hold.left then left=hold.left end
  elseif w.mode=="crossbow" then
    right=config.weaponHold.crossbow.right
    left=config.weaponHold.crossbow.left
    if bow.state=="reloading" then
      reloading=true
      local stage,phase
      if bow==crossbowBow then stage,phase=player.crossbowReloadPhase() end
      if stage and stage~="load" and config.crossbowPump then
        -- stage 1: working the pump (keyframes over reach + pull + push)
        local pump=weaponAnimation.crossbow.pump or {}
        local reach,pull,push=pump.reachDuration or 0.15,pump.pullDuration or 0.32,pump.pushDuration or 0.28
        left=characterArmAnimation.sampleArmPose(config.crossbowPump,
          clamp(bow.reloadTime/(reach+pull+push),0,1))
      else
        -- stage 2: your bolt reload keyframes (pocket -> up -> rail)
        left=characterArmAnimation.sampleArmPose(config.crossbowReload,stage=="load" and phase or
          clamp(bow.reloadTime/math.max(weaponAnimation.crossbow.bow.reloadDuration,0.001),0,1))
      end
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
  -- Running: arms swing wide (one forward, one back) so from the side they
  -- make an upside-down V like the legs. Walking is unchanged.
  local armSwing=(16+40*run)*amount
  local function leg(p)
    -- the knee bends while that leg swings forward
    return thighSwing*math.sin(p),kneeSwing*math.max(0,math.cos(p))+kneeBase
  end
  local leftThigh,leftKnee=leg(phase)
  local rightThigh,rightKnee=leg(phase+math.pi)
  return {
    leftThigh=leftThigh,leftKnee=leftKnee,rightThigh=rightThigh,rightKnee=rightKnee,
    leftArm=-armSwing*math.sin(phase),rightArm=armSwing*math.sin(phase),
    elbow=(10+45*run)*amount, -- running: bent elbows (not flat) on top of the wide upside-down V swing
    bob=0, -- no up-and-down bounce while walking/running
    amountRun=run*amount,
  }
end

-- Hands on the car's steering wheel: arm angles that put each palm on the
-- rim (10 and 2 o'clock) for every wheel turn. Worked out once (small search
-- per sample), then looked up and blended while driving.
-- basePoses: the sitting legs/spine; toBody(x,y,z): model point -> body
-- space relative to the hips (metres, car axes).
function player.solveWheelGrips(rig,basePoses,toBody,config)
  local c={-0.38,0.76,0.42}   -- wheel centre (car space), as drawn in buggy_model.lua
  local hip={-0.38,0.36,-0.26} -- where the hips sit (player.sitInfo)
  local n={0,0.45,-1}
  local nl=math.sqrt(n[1]^2+n[2]^2+n[3]^2) n={n[1]/nl,n[2]/nl,n[3]/nl}
  local u={n[2]*1-n[3]*0, n[3]*0-n[1]*1, n[1]*0-n[2]*0} -- n x up
  local ul=math.sqrt(u[1]^2+u[2]^2+u[3]^2) u={u[1]/ul,u[2]/ul,u[3]/ul}
  local v={n[2]*u[3]-n[3]*u[2], n[3]*u[1]-n[1]*u[3], n[1]*u[2]-n[2]*u[1]}
  local radius=0.17
  local function rim(angle)
    local ca,sa=math.cos(angle)*radius,math.sin(angle)*radius
    return {c[1]+u[1]*ca+v[1]*sa-hip[1],c[2]+u[2]*ca+v[2]*sa-hip[2],c[3]+u[3]*ca+v[3]*sa-hip[3]}
  end
  local sides={
    right={upper="arm_stretch.r_08",forearm="forearm_stretch.r_010",anchors=rig.rightHandAnchors,
      grip=-math.pi/3,start=config.right},           -- 2 o'clock
    left={upper="arm_stretch.l_033",forearm="forearm_stretch.l_035",anchors=rig.leftHandAnchors,
      grip=math.pi+math.pi/3,start=config.left},      -- 10 o'clock
  }
  local function handAt(side,q)
    local poses={}
    for k,v2 in pairs(basePoses) do poses[k]=v2 end
    poses[rig.nodeByName[side.upper]+1]=eulerQuaternion({x=q[1],y=q[2],z=q[3]})
    poses[rig.nodeByName[side.forearm]+1]=eulerQuaternion({x=0,y=0,z=q[4]})
    local M=calculateCharacterJointMatrices(rig,poses,nil)
    local sx,sy,sz,count=0,0,0,0
    for _,vertex in ipairs(side.anchors) do
      local x,y,z=0,0,0
      for k=1,4 do
        local w=vertex[5][k]
        local m=M[vertex[4][k]+1]
        if w>0 and m then
          x=x+w*(m[1]*vertex[1]+m[5]*vertex[2]+m[9]*vertex[3]+m[13])
          y=y+w*(m[2]*vertex[1]+m[6]*vertex[2]+m[10]*vertex[3]+m[14])
          z=z+w*(m[3]*vertex[1]+m[7]*vertex[2]+m[11]*vertex[3]+m[15])
        end
      end
      sx,sy,sz,count=sx+x,sy+y,sz+z,count+1
    end
    return toBody(sx/count,sy/count,sz/count)
  end
  local result={}
  for name,side in pairs(sides) do
    local q={side.start.upper.x,side.start.upper.y,side.start.upper.z,side.start.forearm.z}
    local table_={}
    for i=-8,8 do
      local turn=i*0.25
      local target=rim(side.grip+turn)
      local function cost(qq)
        local h=handAt(side,qq)
        local d=(h[1]-target[1])^2+(h[2]-target[2])^2+(h[3]-target[3])^2
        local r=0
        for k=1,4 do r=r+(qq[k]-q[k])^2 end -- small: stay close to the last pose
        return d+r*1e-7
      end
      local best=cost(q)
      for _,step in ipairs({12,6,3,1.5}) do
        local improved=true
        local rounds=0
        while improved and rounds<12 do
          improved=false rounds=rounds+1
          for k=1,4 do
            for _,dir in ipairs({1,-1}) do
              local t={q[1],q[2],q[3],q[4]}
              t[k]=t[k]+dir*step
              local value=cost(t)
              if value<best then best,q,improved=value,t,true end
            end
          end
        end
      end
      table_[i]={q[1],q[2],q[3],q[4],miss=math.sqrt(best)}
    end
    -- solve back from the middle so both turning ways start from the rest grip
    result[name]=table_
  end
  return result
end

-- Arm angles for this wheel turn (blended between the solved samples).
function player.wheelGrip(grips,name,turn)
  local t=grips[name]
  local f=math.max(-8,math.min(8,turn/0.25))
  local i=math.min(7,math.floor(f))
  local a,b=t[i],t[i+1]
  local k=f-i
  local function mix(j) return a[j]+(b[j]-a[j])*k end
  return {upper={x=mix(1),y=mix(2),z=mix(3)},forearm={x=0,y=0,z=mix(4)}}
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
  -- Sitting in the car / plane: thighs forward, knees bent, no walking.
  local sit=(state and state.sit) or (not state and player.inVehicle() and player.sitInfo())
  local sitConfig=sit and config.sit
  if sit then
    crouch,air=0,0
    pose("thigh_stretch.l_056",{x=0,y=0,z=-sitConfig.thigh})
    pose("thigh_stretch.r_062",{x=0,y=0,z=sitConfig.thigh})
    pose("leg_stretch.l_058",{x=0,y=0,z=sitConfig.knee})
    pose("leg_stretch.r_064",{x=0,y=0,z=-sitConfig.knee})
    pose("spine_01.x_02",{x=sitConfig.lean,y=0,z=0})
  end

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
  -- Running only: arms lift out to the sides (wide, like skipping) and turn
  -- so the bent forearms point outward instead of crossing the chest.
  local runArms=gait.amountRun*walk
  local runSpread=(config.runArmSpread or 0)*runArms
  local runTwist=(config.runArmTwist or 0)*runArms
  if isFree(rightPose) then
    rightPose={upper={x=idleArmX+runSpread,y=runTwist,z=gait.rightArm*walk+armForward},
      forearm={x=0,y=0,z=elbowBend}}
  end
  if isFree(leftPose) then
    leftPose={upper={x=idleArmX+runSpread,y=-runTwist,z=-(gait.leftArm*walk+armForward)},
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
  if sit then
    -- arms stay still; in the car the hands stay on the wheel rim and go
    -- round with it when you steer
    local hold=sitConfig[sit.kind]
    local r,l=hold.right,hold.left
    if sit.kind=="car" and rig.rightHandAnchors and #rig.rightHandAnchors>0 and
      rig.leftHandAnchors and #rig.leftHandAnchors>0 then
      if not rig.wheelGrips then
        local base={}
        for k,v in pairs(poses) do base[k]=v end
        local bb=rig.bindBounds or characterBounds
        local sc=(player.standingHeight or 1.8)/math.max(0.001,bb.maxY-bb.minY)
        local cx,cz=(bb.minX+bb.maxX)*0.5,(bb.minZ+bb.maxZ)*0.5
        local _,g=calculateCharacterJointMatrices(rig,base,nil)
        local ta=g[rig.nodeByName["thigh_stretch.l_056"]+1]
        local tb=g[rig.nodeByName["thigh_stretch.r_062"]+1]
        local hx,hy,hz=(ta[13]+tb[13])*0.5,(ta[14]+tb[14])*0.5,(ta[15]+tb[15])*0.5
        rig.wheelGrips=player.solveWheelGrips(rig,base,function(x,y,z)
          return {-(x-cx)*sc+(hx-cx)*sc,(y-hy)*sc,(z-cz)*sc-(hz-cz)*sc}
        end,hold)
      end
      r=player.wheelGrip(rig.wheelGrips,"right",sit.wheelTurn)
      l=player.wheelGrip(rig.wheelGrips,"left",sit.wheelTurn)
    end
    pose("arm_stretch.r_08",r.upper)
    pose("forearm_stretch.r_010",r.forearm)
    pose("arm_stretch.l_033",l.upper)
    pose("forearm_stretch.l_035",l.forearm)
  end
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
  local yaw=(state and state.yaw) or (sit and sit.yaw) or freeCamera.playerYaw
  local cosYaw,sinYaw=math.cos(yaw),math.sin(yaw)
  local vertexCache={}
  -- sitting: move the whole body so the hips land on the seat
  -- sitting: the body is fixed in the seat - hips on the cushion, and it
  -- turns and tilts with the car / plane (vehicle axes)
  local hipLX,hipLY,hipLZ
  if sit then
    local a=globalMatrices[rig.nodeByName["thigh_stretch.l_056"]+1]
    local b=globalMatrices[rig.nodeByName["thigh_stretch.r_062"]+1]
    local hx,hy,hz=(a[13]+b[13])*0.5,(a[14]+b[14])*0.5,(a[15]+b[15])*0.5
    hipLX,hipLY,hipLZ=-(hx-centerX)*scale,(hy-minY)*scale,(hz-centerZ)*scale
  end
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
    if sit then
      local dx,dy,dz=localX-hipLX,localY-hipLY,localZ-hipLZ
      local R,U,F,h=sit.R,sit.U,sit.F,sit.hip
      cached={h[1]+R[1]*dx+U[1]*dy+F[1]*dz,h[2]+R[2]*dx+U[2]*dy+F[2]*dz,h[3]+R[3]*dx+U[3]*dy+F[3]*dz}
      vertexCache[vertex]=cached
      return cached
    end
    local worldY=(state and state.y or player.y)+localY+bodyOffsetY
    cached={
      (state and state.x or player.x)+localX*cosYaw+localZ*sinYaw,
      worldY,
      (state and state.z or player.z)-localX*sinYaw+localZ*cosYaw,
    }
    vertexCache[vertex]=cached
    return cached
  end

  local hideNearEye=sit and not state and not freeCamera.active -- first person: no head / neck in your eyes
  local onScreen={} -- each corner is placed on screen once (shared by its triangles)
  for _,triangle in ipairs(characterMesh) do
    local projected,depth={},0
    local minX,minY,maxX,maxY=math.huge,math.huge,-math.huge,-math.huge
    local visible=true
    for vertexIndex=1,3 do
      local vertex=triangle[vertexIndex]
      local point=onScreen[vertex]
      if point==nil then
        local world=skinnedWorldVertex(vertex)
        point=false
        local near=false
        if hideNearEye then
          local ex,ey,ez=world[1]-camera.x,world[2]-camera.y,world[3]-camera.z
          near=ex*ex+ey*ey+ez*ez<0.45*0.45
        end
        if not near then
          local px,py,pz=project(world[1],world[2],world[3])
          if px then point={px,py,pz} end
        end
        onScreen[vertex]=point
      end
      if not point then
        visible=false
        break
      end
      local x,y,z=point[1],point[2],point[3]
      projected[vertexIndex]=point
      minX,minY=math.min(minX,x),math.min(minY,y)
      maxX,maxY=math.max(maxX,x),math.max(maxY,y)
      depth=depth+z
    end
    local area=0
    if visible and cullSign then
      -- which way the triangle winds on screen (front or back, decided below)
      local p1,p2,p3=projected[1],projected[2],projected[3]
      area=(p2[1]-p1[1])*(p3[2]-p1[2])-(p2[2]-p1[2])*(p3[1]-p1[1])
    end
    -- Keep tiny triangles too: the face is made of many small pieces. Skipping
    -- ones under half a pixel used to leave holes once the back side was hidden.
    if visible and maxX>=0 and minX<width and maxY>=0 and minY<height then
      visibleTriangles[#visibleTriangles+1]={
        points=projected,
        depth=depth/3,
        source=triangle,
        area=area,
      }
    end
  end
  if cullSign then player.cullBackFaces(visibleTriangles) end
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
    elseif heldWeapon.mode=="forkknife" then
      local fk=player.forkKnife
      parts[1]={mesh=fk.knifeMesh or fk.mesh,bounds=fk.knifeBounds or fk.bounds,
        textures=fk.textures,preserve=true}
      if fk.forkMesh then
        parts[2]={mesh=fk.forkMesh,bounds=fk.forkBounds,textures=fk.textures,preserve=true,
          leftHand=true}
      end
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
      if player.pumpMesh and crossbowConfig.pump then
        parts[#parts+1]={mesh=player.pumpMesh,bounds=player.pumpBounds,textures=player.pumpTextures,
          part=crossbowConfig.pump,gamma=crossbowConfig.pump.materialGamma or crossbowConfig.materialGamma}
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
      -- Left palm (fork of the fork and knife).
      local leftPalmX,leftPalmY,leftPalmZ
      if rig.leftHandAnchors and #rig.leftHandAnchors>0 then
        leftPalmX,leftPalmY,leftPalmZ=0,0,0
        for _,vertex in ipairs(rig.leftHandAnchors) do
          local p=skinnedWorldVertex(vertex)
          leftPalmX,leftPalmY,leftPalmZ=leftPalmX+p[1],leftPalmY+p[2],leftPalmZ+p[3]
        end
        local n=#rig.leftHandAnchors
        leftPalmX,leftPalmY,leftPalmZ=leftPalmX/n,leftPalmY/n,leftPalmZ/n
      end
      for _,part in ipairs(parts) do
        if part.mesh and part.bounds and (not part.leftHand or leftPalmX) then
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
              elseif part.leftHand then
                -- mirror image of the right-hand grip, placed in the left palm
                x,y,z=-(vertex[1]-partCX),vertex[2]-partCY,vertex[3]-partCZ
              else
                x,y,z=vertex[1]-centerWX,vertex[2]-centerWY,vertex[3]-centerWZ
              end
              local wx,wy,wz=weaponPointToWorld(x,y,z)
              if part.leftHand then
                wx,wy,wz=wx-handX+leftPalmX,wy-handY+leftPalmY,wz-handZ+leftPalmZ
              end
              local sx,sy,sz=project(wx,wy,wz)
              if not sx then
                visible=false
                break
              end
              projected[vertexIndex]={sx,sy,sz}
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

  player.sortFar(visibleTriangles)
  for _,entry in ipairs(visibleTriangles) do
    if entry.weapon then
      drawModelTriangle(entry.points,entry.source,entry.textures,entry.preserve or false,entry.gamma)
    else
      drawModelTriangle(entry.points,entry.source,characterTextures,false,0.8)
    end
  end
end

-- reach (gadgets: flamethrower, rocket launcher, ...): { right = {x,y,z},
-- left = {x,y,z} } in camera space: the hands go there.
local function prepareFirstPersonMale07Arms(swingPhase,animation,reach)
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
  -- Eating with the fork: the weapon follows the hand from its hold pose.
  if weapon.mode=="forkknife" and player.forkKnife.eatTime and
    rig.rightHandAnchors and #rig.rightHandAnchors>0 then
    local eatingPose=rightPose
    rightPose=(config.weaponHold.forkknife or config.weaponHold.crowbar).right
    restJointMatrices=buildArmPoses(0,0)
    rightPose=eatingPose
  end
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
  elseif weapon.mode=="forkknife" then
    weaponPose=weaponPoses.forkknife or weaponPoses.crowbar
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
  if reach then weaponPose=nil end -- (a gadget: no weapon pose)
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

  -- Crossbow stage 1 (pump): the left hand really grips the pump and rides
  -- it back and forward. Arm angles that put the hand on the pump are worked
  -- out once (small search, like the car's steering wheel) for the pump
  -- forward / halfway / back, then blended.
  local pumpStage,pumpPhase
  if weapon.mode=="crossbow" then pumpStage,pumpPhase=player.crossbowReloadPhase() end
  -- (not reloading: the left hand rests on the pump too)
  if weapon.mode=="crossbow" and player.pumpMesh and crossbowBounds and
    rig.leftHandAnchors and #rig.leftHandAnchors>0 then
    local pumpConfig=weaponAnimation.crossbow.pump
    local cb=weaponAnimation.crossbow
    local key=string.format("%.3f|%.3f|%.3f|%.3f|%.3f|%.3f|%.3f|%.3f|%.3f|%.3f|%.3f|%d|%d|%.3f|%.3f",
      pumpConfig.handBelow or 1.4,pumpConfig.position.x,pumpConfig.position.y,pumpConfig.position.z,pumpConfig.pullBack or 1.6,
      cb.position.x,cb.position.y,cb.position.z,cb.anchor.x,cb.anchor.y,cb.scale,cb.rotation.y,
      width,height,player.baseFov or fov)
    if not rig.pumpGrips or rig.pumpGrips.key~=key then
      local restVertical=viewConfig.vertical or -1.55
      local savedLeft=leftPose
      local function handAt(candidate)
        leftPose=candidate
        local m=buildArmPoses(0,0)
        local x,y,z=0,0,0
        for _,vertex in ipairs(rig.leftHandAnchors) do
          local p=transformArmVertex(vertex,m,0,0,0,restVertical)
          x,y,z=x+p[1],y+p[2],z+p[3]
        end
        local n=#rig.leftHandAnchors
        return x/n,y/n,z/n
      end
      local function copy(p)
        return {upper={x=p.upper.x,y=p.upper.y,z=p.upper.z},forearm={x=p.forearm.x,y=p.forearm.y,z=p.forearm.z}}
      end
      local hold=(config.weaponHold.crossbow and config.weaponHold.crossbow.left) or savedLeft
      local grips={key=key}
      local start=copy(hold)
      for index,amount in ipairs({0,0.5,1}) do
        local target=player.crossbowCameraPoint(
          pumpConfig.position.x-amount*(pumpConfig.pullBack or 1.6),
          pumpConfig.position.y-(pumpConfig.handBelow or 1.4),pumpConfig.position.z)
        local best=copy(start)
        local function cost(p)
          local x,y,z=handAt(p)
          return (x-target[1])^2+(y-target[2])^2+(z-target[3])^2
        end
        local bestCost=cost(best)
        local slots={{"upper","x"},{"upper","y"},{"upper","z"},{"forearm","x"},{"forearm","y"}}
        for _,step in ipairs({16,8,4,2,1}) do
          local improved=true
          local rounds=0
          while improved and rounds<12 do
            improved=false
            rounds=rounds+1
            for _,slot in ipairs(slots) do
              for _,dir in ipairs({step,-step}) do
                local trial=copy(best)
                trial[slot[1]][slot[2]]=trial[slot[1]][slot[2]]+dir
                local c=cost(trial)
                if c<bestCost then best,bestCost,improved=trial,c,true end
              end
            end
          end
        end
        grips[index]=best
        start=best
      end
      leftPose=savedLeft
      rig.pumpGrips=grips
    end
    local grips=rig.pumpGrips
    local blend=characterArmAnimation.blendArmPose
    local function ease(v) v=clamp(v,0,1) return v*v*(3-2*v) end
    local slide=player.crossbowPumpSlide()
    local grip=slide<0.5 and blend(grips[1],grips[2],slide*2) or blend(grips[2],grips[3],(slide-0.5)*2)
    if not pumpStage then
      -- resting: hand on the pump (blended in while the crossbow comes out)
      local equip=config.equip
      local progress=equip and clamp(weapon.equipAnimationTime/math.max(equip.duration,0.001),0,1) or 1
      leftPose=blend(leftPose,grips[1],ease(progress))
    elseif pumpStage=="reach" then
      leftPose=grips[1]
    elseif pumpStage=="load" then
      -- stage 2: from the pump into your bolt reload keyframes, and when the
      -- bolt is on, back to the same place on the pump
      if pumpPhase<0.2 then
        leftPose=blend(grips[1],leftPose,ease(pumpPhase/0.2))
      elseif pumpPhase>0.8 then
        leftPose=blend(leftPose,grips[1],ease((pumpPhase-0.8)/0.2))
      end
    else
      leftPose=grip
    end
    jointMatrices=buildArmPoses(gait,forearmGait)
  end

  -- A gadget: each arm is turned so its hand lands where the gadget's grip
  -- is (a small search, like the crossbow pump; it starts from last frame's
  -- answer, so it only has to follow the gadget's movement).
  if reach then
    swayX,swayY,swayZ=0,0,0
    vertical=viewConfig.vertical or -1.55
    restJointMatrices=nil
    rig.reachPoses=rig.reachPoses or {}
    local function copy(p)
      return {upper={x=p.upper.x,y=p.upper.y,z=p.upper.z},forearm={x=p.forearm.x,y=p.forearm.y,z=p.forearm.z}}
    end
    -- Human limits: the bones never roll round their own length (y: kept
    -- as in your crossbow pose), the shoulder swings (x, z) and the elbow
    -- bends (forearm x) within reach of that pose, never sideways (z).
    local slots={{"upper","x"},{"upper","z"},{"forearm","x"}}
    local LIMIT={upper={x=75,y=0,z=75},forearm={x=80,y=0,z=0}}
    for _,side in ipairs({"right","left"}) do
      local target=reach[side]
      local anchors=side=="right" and rig.rightHandAnchors or rig.leftHandAnchors
      if target and anchors and #anchors>0 then
        local base=(config.weaponHold.crossbow and config.weaponHold.crossbow[side]) or
          (side=="right" and rightPose or leftPose)
        local function inside(p)
          for _,part in ipairs({"upper","forearm"}) do
            for _,axis in ipairs({"x","y","z"}) do
              if math.abs(p[part][axis]-base[part][axis])>LIMIT[part][axis]+0.001 then return false end
            end
          end
          return true
        end
        local function clampPose(p)
          for _,part in ipairs({"upper","forearm"}) do
            for _,axis in ipairs({"x","y","z"}) do
              local b,l=base[part][axis],LIMIT[part][axis]
              p[part][axis]=math.max(b-l,math.min(b+l,p[part][axis]))
            end
          end
          return p
        end
        local function average(list,m)
          local x,y,z=0,0,0
          for _,vertex in ipairs(list) do
            local q=transformArmVertex(vertex,m,0,0,0,vertical)
            x,y,z=x+q[1],y+q[2],z+q[3]
          end
          local n=#list
          return x/n,y/n,z/n
        end
        local elbows=rig.elbowAnchors and rig.elbowAnchors[side] or {}
        local shoulders=rig.shoulderAnchors and rig.shoulderAnchors[side] or {}
        local outward=side=="right" and 1 or -1
        local function cost(p)
          if side=="right" then rightPose=p else leftPose=p end
          local m=buildArmPoses(0,0)
          local hx,hy,hz=average(anchors,m)
          local c=(hx-target[1])^2+(hy-target[2])^2+(hz-target[3])^2
          if #elbows>0 and #shoulders>0 then
            -- the elbow must point down and/or outward from the shoulder-hand
            -- line (pointing up or in: a broken arm), and not fold flat
            local sx,sy,sz=average(shoulders,m)
            local ex,ey,ez=average(elbows,m)
            local lx,ly,lz=hx-sx,hy-sy,hz-sz
            local ll=math.max(1e-6,lx*lx+ly*ly+lz*lz)
            local t=((ex-sx)*lx+(ey-sy)*ly+(ez-sz)*lz)/ll
            local dx,dy=ex-(sx+lx*t),ey-(sy+ly*t)
            local up=math.max(0,dy-0.02)
            local inward=math.max(0,-dx*outward-0.04)
            local ux,uy,uz=sx-ex,sy-ey,sz-ez
            local fx,fy,fz=hx-ex,hy-ey,hz-ez
            local cosine=(ux*fx+uy*fy+uz*fz)/math.max(1e-6,math.sqrt((ux*ux+uy*uy+uz*uz)*(fx*fx+fy*fy+fz*fz)))
            local folded=math.max(0,cosine-0.5) -- (tighter than 60 degrees)
            c=c+4*(up*up+inward*inward)+0.2*folded*folded
          end
          return c
        end
        local previous=rig.reachPoses[side]
        local best=clampPose(copy(previous or base))
        local bestCost=cost(best)
        for _,step in ipairs(previous and {4,2,1,0.5} or {32,16,8,4,2,1,0.5}) do
          local improved,rounds=true,0
          while improved and rounds<(previous and 4 or 12) and bestCost>0.00002 do
            improved,rounds=false,rounds+1
            for _,slot in ipairs(slots) do
              for _,dir in ipairs({step,-step}) do
                local trial=copy(best)
                trial[slot[1]][slot[2]]=trial[slot[1]][slot[2]]+dir
                if inside(trial) then
                  local c=cost(trial)
                  if c<bestCost then best,bestCost,improved=trial,c,true end
                end
              end
            end
          end
        end
        rig.reachPoses[side]=best
        if side=="right" then rightPose=best else leftPose=best end
      end
    end
    jointMatrices=buildArmPoses(0,0)
    -- where each hand really ended up (an arm can't always reach the spot):
    -- reach[side].actual = {x,y,z} in camera space (Desk VR puts the gun there)
    for _,side in ipairs({"right","left"}) do
      local target=reach[side]
      local anchors=side=="right" and rig.rightHandAnchors or rig.leftHandAnchors
      if target and anchors and #anchors>0 then
        local x,y,z=0,0,0
        for _,vertex in ipairs(anchors) do
          local q=transformArmVertex(vertex,jointMatrices,0,0,0,vertical)
          x,y,z=x+q[1],y+q[2],z+q[3]
        end
        target.actual={x/#anchors,y/#anchors,z/#anchors}
      end
    end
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
  -- Fork in the left hand: same idea, measured from the left hand's hold pose.
  weapon.leftSwayX,weapon.leftSwayY,weapon.leftSwayZ=0,0,0
  if weapon.mode=="forkknife" and rig.leftHandAnchors and #rig.leftHandAnchors>0 then
    local hold=config.weaponHold.forkknife or config.weaponHold.crowbar
    local savedRight,savedLeft=rightPose,leftPose
    rightPose,leftPose=hold.right,hold.left or leftPose
    local holdMatrices=buildArmPoses(0,0)
    rightPose,leftPose=savedRight,savedLeft
    local restVertical=viewConfig.vertical or -1.55
    local dx,dy,dz=0,0,0
    for _,vertex in ipairs(rig.leftHandAnchors) do
      local moving=cameraVertex(vertex)
      local resting=transformArmVertex(vertex,holdMatrices,0,0,0,restVertical)
      dx,dy,dz=dx+moving[1]-resting[1],dy+moving[2]-resting[2],dz+moving[3]-resting[3]
    end
    local count=#rig.leftHandAnchors
    weapon.leftSwayX,weapon.leftSwayY,weapon.leftSwayZ=dx/count,dy/count,dz/count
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
        -- (holding a gadget: a depth squeezed in front of the world, so the
        -- hands and the gadget layer with each other - weapon/gadgets.lua)
        projected[vertexIndex]={point[1],point[2],player.viewDepth and point[3]*player.viewDepth or nil}
        averageDepth=averageDepth+point[3]
      end
      if visible then
        visibleTriangles[#visibleTriangles+1]={
          points=projected,depth=averageDepth/3,source=triangle,
        }
      end
    end
    player.sortFar(visibleTriangles)
    for _,entry in ipairs(visibleTriangles) do
      drawModelTriangle(entry.points,entry.source,characterTextures,false,0.8)
    end
  end
end

local function drawPlayerCharacter()
  -- crushed bones (INF HEALTH): your body is the floppy ragdoll, not the rig
  if player.aliveRagdoll then
    player.drawRagdoll(player.aliveRagdoll)
  else
    drawRiggedPlayerCharacter()
  end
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
  soundChunks.crossbowPump=loadGameSound(
    assetPath("weapon(sound)/crossbow/scock1.wav"),"crossbow pump")
  soundChunks.deathBeep=loadGameSound(assetPath("monitorbeep2.wav"),"death beep")
  soundChunks.knifeDraw=loadGameSound(assetPath("sound/food/knife-draw.mp3"),"knife draw")
  soundChunks.knifeCut=loadGameSound(assetPath("sound/food/knife-cut.mp3"),"knife cut")
  soundChunks.knifeSlice=loadGameSound(assetPath("sound/food/slice-sfx.mp3"),"knife slice")
  soundChunks.omNom=loadGameSound(assetPath("sound/food/tf2-heavy-om-nom-nom-sound-effect.mp3"),"om nom nom")
  -- Sam voice: "automatic fps system, activated" when low fps turns graphics off
  soundChunks.samFpsSystem=loadGameSound(assetPath("sound/sam voice system/sam fps syste.wav"),"sam fps system")
  soundChunks.explosion=loadGameSound(assetPath("sound/explosion3.mp3"),"explosion")
  soundChunks.carStart=loadGameSound(assetPath("sound/engine/car-engine-startin.mp3"),"car starting")
  soundChunks.carRunning=loadGameSound(assetPath("sound/engine/car-engine-running.mp3"),"car running")
  soundChunks.planeStart=loadGameSound(
    assetPath("sound/engine/freesound_community-airplane-start-propeller-94940.mp3"),"plane starting")
  soundChunks.planeRunning=loadGameSound(
    assetPath("sound/engine/freesound_community-prop-plane-14513.mp3"),"plane running")
end

-- Your running recording, first half only (0-14 s: the steady running; the
-- second half revs loud and drives away, so it is cut). The end is blended
-- into the start so the loop has no click. Then 4 speeds: as it is, and
-- copies played faster (higher). While driving they fade into each other.
-- your starting sound is quiet too: 4x louder, softly limited
if audioReady and soundChunks.carStart~=nil then
  local raw=ffi.cast("struct {int allocated; uint8_t *abuf; uint32_t alen; uint8_t volume;}*",
    soundChunks.carStart)
  local samples=ffi.cast("int16_t*",raw.abuf)
  for index=0,math.floor(raw.alen/2)-1 do
    samples[index]=32000*math.tanh(samples[index]*4/32000)
  end
end

-- Builds looping engine sounds from a recording: takes `seconds` from
-- `from`, blends the end into the start (no click), multiplies the level by
-- `gain`, then makes copies at other speeds: copies = {{speed, louder}, ...}.
function player.makeEngineLoops(chunk,from,seconds,gain,copies)
  local loops={}
  if not audioReady or chunk==nil then return loops end
  local raw=ffi.cast("struct {int allocated; uint8_t *abuf; uint32_t alen; uint8_t volume;}*",chunk)
  local src=ffi.cast("int16_t*",raw.abuf) -- 16-bit stereo, as the mixer was opened
  local total=math.floor(raw.alen/4)
  local first=math.min(total-1,math.floor(from*44100))
  local frames=math.min(total-first,math.floor(seconds*44100))
  local blend=math.floor(0.3*44100)
  local length=frames-blend
  local base=ffi.new("int16_t[?]",length*2)
  for frame=0,length-1 do
    for side=0,1 do
      local value=src[(first+frame)*2+side]
      if frame<blend then -- fade the tail in under the start
        local t=frame/blend
        value=value*t+src[(first+length+frame)*2+side]*(1-t)
      end
      base[frame*2+side]=math.max(-32767,math.min(32767,value*gain))
    end
  end
  for _,copy in ipairs(copies) do
    local rate,louder=copy[1],copy[2]
    local buffer=base
    local outFrames=length
    if rate~=1 or louder~=1 then
      outFrames=math.floor(length/rate)
      buffer=ffi.new("int16_t[?]",outFrames*2)
      local position=0
      for frame=0,outFrames-1 do
        local index=math.floor(position)
        local t=position-index
        local a=(index%length)*2
        local b=((index+1)%length)*2
        for side=0,1 do
          local value=(base[a+side]+(base[b+side]-base[a+side])*t)*louder
          if louder>1 then value=32000*math.tanh(value/32000) end -- soft limit, no crackle
          buffer[frame*2+side]=value
        end
        position=position+rate
      end
    end
    local made=MIX.Mix_QuickLoad_RAW(ffi.cast("uint8_t*",buffer),outFrames*4)
    if made~=nil then loops[#loops+1]={chunk=made,buffer=buffer,louder=louder} end
  end
  return loops
end

-- Car: first 14 s only (the rest revs loud and drives away), 4x louder (the
-- recording is very quiet), 4 speeds for driving + 2x speed loud for the air.
player.carRunLoops={}
do
  local loops=player.makeEngineLoops(soundChunks.carRunning,0,14,4,
    {{1,1},{1.22,1},{1.5,1},{1.85,1},{2,1.9}})
  for _,loop in ipairs(loops) do
    if loop.louder>1 then player.carAirLoop=loop
    else player.carRunLoops[#player.carRunLoops+1]=loop end
  end
end
-- Plane: your propeller recording (already loud), 3 speeds for the throttle.
player.planeRunLoops=player.makeEngineLoops(soundChunks.planeRunning,2,20,1,{{1,1},{1.25,1},{1.55,1}})

-- Sounds in the world (explosions, tank shots, ...): loud near you, quieter
-- the farther away, and from the side they are on. No position: full volume.
function player.placeSound(channel,x,y,z)
  if channel<0 then return end
  if not x then
    MIX.Mix_Volume(channel,128)
    MIX.Mix_SetPanning(channel,255,255)
    return
  end
  local dx,dy,dz=x-camera.x,y-camera.y,z-camera.z
  local distance=math.sqrt(dx*dx+dy*dy+dz*dz)
  -- full within 3 m; half at 18 m, a fifth at 33 m, faint past 60 m
  local far=math.max(0,distance-3)/15
  local volume=1/(1+far*far)
  MIX.Mix_Volume(channel,math.max(4,math.floor(128*volume)))
  -- left / right: the side away from the sound gets quieter
  local side=(dx*math.cos(camera.yaw)-dz*math.sin(camera.yaw))/math.max(distance,0.001)
  local fade=math.min(1,distance/3)*0.6
  MIX.Mix_SetPanning(channel,math.floor(255*(1-math.max(0,side)*fade)),math.floor(255*(1-math.max(0,-side)*fade)))
end

local function playGameSound(kind)
  local chunk=soundChunks[kind]
  if not audioReady or chunk==nil then
    io.stderr:write("Sound unavailable: ",kind," audio could not be played\n")
    return
  end
  local free=MIX.Mix_GroupAvailable(1)
  if free<0 then free=MIX.Mix_GroupOldest(1) end
  player.placeSound(free)
  local channel=MIX.Mix_PlayChannelTimed(free,chunk,0,-1)
  local success=channel>=0
  if not success then
    io.stderr:write("Could not start ",kind," sound: ",ffi.string(SDL.SDL_GetError()),"\n")
  end
  return success
end
player.playGameSound=playGameSound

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
    if not prop.falling and not prop.shattered then
      prop.age=(prop.age or 0)+dt
      if prop.age>10 then player.vanishProp(prop) end
    end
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
      -- crush the player (SHIELD ME: the cube shatters on you instead;
      -- INF HEALTH: your bones break but you live, flat, and keep playing)
      if not player.dead and
        math.abs(player.x-prop[1])<half+player.radius and
        math.abs(player.z-prop[3])<half+player.radius and
        newBottom<player.y+player.height and oldBottom>player.y then
        if player.shield then
          player.shatterProp(prop)
          goto nextProp
        elseif player.infiniteHealth then
          if not player.bonesCrushed then player.crushBonesAlive(prop) end
        else
          player.damage(1000)
          if player.ragdoll then ragdollPhysics.crush(player.ragdoll,prop) end
        end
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
      -- crush the car: the engine explodes (INF ARMOR: squashed flat only)
      local car=player.buggy
      if not car.exploded and not car.flat and player.buggyUnder(prop,half) and
        newBottom<car.y+1.45 and oldBottom>=car.y+1.45-0.001 then
        player.crushBuggy(prop)
      end
      if car.pinnedBy==prop then
        floorY=math.max(floorY,(car.flatGround or 0)+0.3+half) -- rests on the flat car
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
    ::nextProp::
  end
  for index=#player.props,1,-1 do
    if player.props[index].shattered then table.remove(player.props,index) end
  end
end

-- The crusher block is gone 10 s after it lands (so you can get out / drive
-- away): it vanishes in a puff of dust.
function player.vanishProp(prop)
  for index=#cubes,1,-1 do
    if cubes[index]==prop then table.remove(cubes,index) end
  end
  prop.shattered=true
  local half=prop[4]*0.5
  for _=1,60 do
    local a=math.random()*math.pi*2
    player.airPuff(prop[1]+math.cos(a)*half*math.random(),prop[2]-half+math.random()*prop[4],
      prop[3]+math.sin(a)*half*math.random(),math.cos(a)*1.5,0.5+math.random(),math.sin(a)*1.5,
      0.08+math.random()*0.1,0.5+math.random()*0.4)
  end
end

-- INF HEALTH + crusher: bones break but you stay alive. You get squeezed out
-- from under the cube, flat and boneless; you can still move and use weapons
-- (no standing up or jumping) until BRING BACK BONE.
function player.crushBonesAlive(prop)
  player.bonesCrushed=true
  player.buggy.driving=false
  local half=prop[4]*0.5+player.radius+0.05
  local dx,dz=player.x-prop[1],player.z-prop[3]
  if half-math.abs(dx)<half-math.abs(dz) then
    player.x=prop[1]+(dx>=0 and half or -half)
  else
    player.z=prop[3]+(dz>=0 and half or -half)
  end
  player.crouching=true
  player.height=player.crouchingHeight
  player.velocityY=0
  -- your body becomes a floppy crushed ragdoll that follows you as you move
  local body=ragdollPhysics.create(player.x,player.y,player.z,camera.yaw,
    player.male07RagdollLayout())
  ragdollPhysics.crush(body,prop)
  body.crushedBy=nil -- not pinned under the cube: you were squeezed out
  player.aliveRagdoll=body
end

-- Every frame while your bones are crushed: the ragdoll's hips are pulled
-- to where you are, the rest flops along behind.
function player.updateAliveRagdoll(dt)
  local body=player.aliveRagdoll
  if not body then return end
  if not player.bonesCrushed or player.dead then player.aliveRagdoll=nil return end
  local nodes,indices=body.nodes,body.indices
  local pelvis=nodes[indices.pelvis]
  local dx,dz=player.x-pelvis.x,player.z-pelvis.z
  pelvis.x,pelvis.z=pelvis.x+dx,pelvis.z+dz
  pelvis.px,pelvis.pz=pelvis.px+dx,pelvis.pz+dz

  -- Crawl with both arms: head first in the direction you move, hands take
  -- turns reaching forward and pulling the flat body along.
  local moved=math.sqrt(dx*dx+dz*dz)
  if not body.crawlDirX then
    body.crawlDirX,body.crawlDirZ=math.sin(camera.yaw),math.cos(camera.yaw)
    body.crawlPhase=0
  end
  if moved>0.0005 and moved<1 then
    local ease=math.min(1,dt*8)
    local cx=body.crawlDirX+(dx/moved-body.crawlDirX)*ease
    local cz=body.crawlDirZ+(dz/moved-body.crawlDirZ)*ease
    local length=math.sqrt(cx*cx+cz*cz)
    if length>0.001 then body.crawlDirX,body.crawlDirZ=cx/length,cz/length end
    body.crawlPhase=body.crawlPhase+moved/0.55*math.pi
  end
  local fx,fz=body.crawlDirX,body.crawlDirZ
  local sideX,sideZ=fz,-fx
  local function pull(node,tx,ty,tz,strength)
    local mx,my,mz=(tx-node.x)*strength,(ty-node.y)*strength,(tz-node.z)*strength
    node.x,node.y,node.z=node.x+mx,node.y+my,node.z+mz
    node.px,node.py,node.pz=node.px+mx,node.py+my,node.pz+mz
  end
  local chestX,chestZ=pelvis.x+fx*0.42,pelvis.z+fz*0.42
  local crawling=moved>0.0005 and moved<1
  if not player.airPump.inflateTime then -- the pump is standing you up: no crawling
    pull(nodes[indices.chest],chestX,0.06,chestZ,0.35)
    pull(nodes[indices.head],pelvis.x+fx*0.85,0.08,pelvis.z+fz*0.85,0.25)
    for _,arm in ipairs({{name="leftHand",side=-1,offset=0},{name="rightHand",side=1,offset=math.pi}}) do
      local hand=nodes[indices[arm.name]]
      if hand then
        local phase=body.crawlPhase+arm.offset
        local reach=crawling and (math.sin(phase)+1)*0.5 or 0.55
        local lift=crawling and math.max(0,math.cos(phase))*0.10 or 0
        local tx=chestX+fx*(0.05+0.55*reach)+sideX*arm.side*0.32
        local tz=chestZ+fz*(0.05+0.55*reach)+sideZ*arm.side*0.32
        pull(hand,tx,0.04+lift,tz,crawling and 0.45 or 0.1)
      end
    end
  end
  ragdollPhysics.update(body,dt,cubes)
  player.updateBleeding(body,dt)
  player.updateAirPump(dt)
end

function player.restoreBones()
  local pump=player.airPump
  player.bonesCrushed=false
  player.aliveRagdoll=nil
  pump.inflateTime=nil
  pump.standRef=nil
  if pump.cinematic then
    -- back to the view you had before the pump show
    if not pump.cinematic.wasFreecam and not player.dead then
      freeCamera.active=false
      camera.yaw=pump.standYaw or camera.yaw
      camera.pitch=0
    end
    pump.cinematic=nil
  end
end

-- Air pump behind the crusher: crawl onto its pad with crushed bones and it
-- blows air into you until your bones pop back.
player.airPump={x=-2.5,z=1.8,padSize=1.4,tankX=-2.5,tankZ=3.0,inflateDuration=1.6}
function player.onAirPumpPad()
  local pump=player.airPump
  local half=pump.padSize*0.5
  return math.abs(player.x-pump.x)<half and math.abs(player.z-pump.z)<half
end
-- The pump show (2.6 s): a hose shoots out and plugs into your chest, air
-- pulses run down it, each limb pops up like a balloon one after another
-- (wobbling past full), you spring up with a little hop, and a shockwave of
-- air bursts out when your bones are back.
player.airPump.inflateDuration=2.6
player.airPump.pops={ -- part, when it pops (fraction of the show), node for the puff
  {parts={"leftThigh","leftShin"},at=0.16,node="leftKnee"},
  {parts={"rightThigh","rightShin"},at=0.24,node="rightKnee"},
  {parts={"leftUpperArm","leftForearm"},at=0.33,node="leftElbow"},
  {parts={"rightUpperArm","rightForearm"},at=0.41,node="rightElbow"},
  {parts={"pelvis"},at=0.48,node="pelvis"},
  {parts={"chest"},at=0.53,node="chest"},
  {parts={"head"},at=0.60,node="head"},
}
function player.airPuff(x,y,z,vx,vy,vz,size,life)
  player.debris[#player.debris+1]={x=x,y=y,z=z,vx=vx,vy=vy,vz=vz,
    size=size,life=life,shade=230,float=true}
end
function player.airHosePoints(segments)
  -- curve from the tank nozzle to your chest (sags in the middle)
  local pump=player.airPump
  local body=player.aliveRagdoll
  if not body or not pump.inflateTime then return nil end
  local amount=pump.inflateTime/pump.inflateDuration
  local chest=body.nodes[body.indices.chest]
  local sx,sy,sz=pump.tankX,0.75,pump.tankZ-0.5
  local reach=math.min(1,amount/0.1) -- the hose shoots out first
  reach=1-(1-reach)^3
  local ex,ey,ez=sx+(chest.x-sx)*reach,sy+(chest.y+0.05-sy)*reach,sz+(chest.z-sz)*reach
  local points={}
  for index=0,segments do
    local t=index/segments
    local sag=math.sin(t*math.pi)*0.35*reach
    points[#points+1]={sx+(ex-sx)*t,sy+(ey-sy)*t-sag,sz+(ez-sz)*t,t}
  end
  return points
end
function player.updateAirPump(dt)
  local pump=player.airPump
  local body=player.aliveRagdoll
  if not body then return end
  if not pump.inflateTime then
    if player.onAirPumpPad() then
      if player.buggy.driving then player.buggy.driving=false end
      pump.inflateTime=0
      pump.popped={}
      body.partInflate,body.partBulge={},{}
      playGameSound("crossbowReload") -- hose clacks on
      -- cinematic: jump to a freecam that circles your body while you wait
      -- (you can't move or look around until the show is over)
      pump.cinematic={wasFreecam=freeCamera.active,
        yaw=math.atan2(body.crawlDirX or 0,body.crawlDirZ or 1)+math.pi*0.6}
      freeCamera.active=true
    end
    return
  end
  pump.inflateTime=pump.inflateTime+dt
  if pump.cinematic then
    pump.cinematic.yaw=pump.cinematic.yaw+dt*0.5 -- slow orbit around you
    camera.yaw=pump.cinematic.yaw
    camera.pitch=-0.32
  end
  local duration=pump.inflateDuration
  local amount=math.min(1,pump.inflateTime/duration)

  -- balloon pops, one body part after another
  for index,pop in ipairs(pump.pops) do
    local since=(amount-pop.at)*duration
    local value,bulge=0,0
    if since>0 then
      value=1-math.exp(-since*14)*math.cos(since*22) -- overshoots, wobbles, settles
      bulge=0.45*math.exp(-since*7)
      if not pump.popped[index] then
        pump.popped[index]=true
        playGameSound(index%2==0 and "reloadStart" or "reloadFinish")
        local node=body.nodes[body.indices[pop.node]]
        if node then
          node.py=node.y-0.07 -- the part jumps a little as it fills
          for _=1,14 do
            local a=math.random()*math.pi*2
            player.airPuff(node.x,node.y+0.05,node.z,math.cos(a)*2,0.8+math.random()*1.5,math.sin(a)*2,
              0.04+math.random()*0.05,0.35+math.random()*0.25)
          end
        end
      end
    end
    for _,part in ipairs(pop.parts) do
      body.partInflate[part]=value
      body.partBulge[part]=bulge
    end
  end
  body.inflate=math.min(1,amount/0.6)

  -- air pulses down the hose
  local hose=player.airHosePoints(10)
  if hose and amount>0.1 and amount<0.95 and math.random()<0.6 then
    local tip=hose[#hose]
    player.airPuff(tip[1],tip[2],tip[3],(math.random()-0.5)*1.2,0.6+math.random(),(math.random()-0.5)*1.2,
      0.04+math.random()*0.04,0.3+math.random()*0.2)
  end

  -- stand up (springy) with a hop at the end
  if not pump.standRef then
    pump.standYaw=math.atan2(body.crawlDirX or 0,body.crawlDirZ or 1)
    pump.standRef=ragdollPhysics.create(player.x,player.y,player.z,pump.standYaw,
      player.male07RagdollLayout())
  end
  local rise=math.max(0,math.min(1,(amount-0.6)/0.3))
  rise=rise*rise*(3-2*rise)
  local hop=0
  if amount>0.8 and amount<0.97 then hop=0.32*math.sin(math.pi*(amount-0.8)/0.17) end
  if amount>=0.97 and not pump.landed then
    pump.landed=true
    playGameSound("footstep1")
  end
  body.standRise=rise
  if rise>0 then
    for index,node in ipairs(body.nodes) do
      local ref=pump.standRef.nodes[index]
      if ref then
        local tx,ty,tz=ref.x,0.05+(ref.y-0.05)*rise+hop,ref.z
        local strength=0.2+0.6*rise
        node.x=node.x+(tx-node.x)*strength
        node.y=node.y+(ty-node.y)*strength
        node.z=node.z+(tz-node.z)*strength
        node.px,node.py,node.pz=node.x,node.y,node.z
      end
    end
  end

  if amount>=1 then
    -- shockwave of air around your feet
    for index=1,70 do
      local a=index/70*math.pi*2
      player.airPuff(player.x+math.cos(a)*0.3,0.08,player.z+math.sin(a)*0.3,
        math.cos(a)*(5+math.random()*2),0.2+math.random()*0.4,math.sin(a)*(5+math.random()*2),
        0.06+math.random()*0.06,0.5+math.random()*0.3)
    end
    playGameSound("clang2")
    player.pumpBannerTime=1.6
    pump.landed=nil
    freeCamera.playerYaw=pump.standYaw or freeCamera.playerYaw
    player.restoreBones()
    if headRoomFits(player.y) then
      player.crouching=false
      player.height=player.standingHeight
      if player.gaitTracker then player.gaitTracker.crouch=0 end
    end
  end
end

function player.drawAirPump()
  local pump=player.airPump
  local half=pump.padSize*0.5
  local y=0.017
  fillPolygon({{pump.x-half,y,pump.z-half},{pump.x+half,y,pump.z-half},
    {pump.x+half,y,pump.z+half},{pump.x-half,y,pump.z+half}},70,150,200)
  local inner=half*0.6
  fillPolygon({{pump.x-inner,y+0.001,pump.z-inner},{pump.x+inner,y+0.001,pump.z-inner},
    {pump.x+inner,y+0.001,pump.z+inner},{pump.x-inner,y+0.001,pump.z+inner}},210,235,250)
end
function player.drawAirPumpTank()
  local pump=player.airPump
  local hose=player.airHosePoints(18)
  if hose then
    local time=pump.inflateTime or 0
    for index=#hose,1,-1 do
      local point=hose[index]
      local pulse=math.max(0,math.sin(point[4]*14-time*28))
      local size=0.07+pulse^6*0.07
      local light=math.floor(pulse^6*90)
      drawCube(point[1],point[2],point[3],size,{40+light,45+light,55+light})
    end
  end
  drawCube(pump.tankX,0.45,pump.tankZ,0.9,{70,120,175})
  drawCube(pump.tankX,1.0,pump.tankZ,0.25,{200,60,55}) -- valve
  drawCube(pump.tankX,0.75,pump.tankZ-0.5,0.16,{170,175,185}) -- nozzle
  local n=pump.carNozzle
  drawCube(n[1]-0.03,n[2],n[3],0.16,{170,175,185}) -- side nozzle (for the car)
  local carHose=player.carPumpHose(18)
  if carHose then
    local time=player.buggy.inflateTime or 0
    for index=#carHose,1,-1 do
      local point=carHose[index]
      local pulse=math.max(0,math.sin(point[4]*14-time*28))
      local light=math.floor(pulse^6*90)
      drawCube(point[1],point[2],point[3],0.08+pulse^6*0.08,{40+light,45+light,55+light})
    end
  end
end

-- SHIELD ME + crusher: the cube cracks apart on you and falls as debris.
player.debris={}
function player.shatterProp(prop)
  for index=#cubes,1,-1 do
    if cubes[index]==prop then table.remove(cubes,index) end
  end
  prop.shattered=true
  prop.falling=false
  playGameSound("clang")
  local half=prop[4]*0.5
  for _=1,180 do
    local x=prop[1]+(math.random()*2-1)*half
    local y=prop[2]+(math.random()*2-1)*half
    local z=prop[3]+(math.random()*2-1)*half
    local dx,dz=x-prop[1],z-prop[3]
    local length=math.sqrt(dx*dx+dz*dz)+0.001
    local speed=2+math.random()*4
    player.debris[#player.debris+1]={x=x,y=y,z=z,
      vx=dx/length*speed,vy=1+math.random()*3,vz=dz/length*speed,
      size=0.06+math.random()*0.12,life=2.5+math.random()*1.5,
      shade=90+math.floor(math.random()*60)}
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
  -- light text gets a dark shadow so it stays readable on the white snow
  if red+green+blue>450 and not player.textShadow then
    player.textShadow=true
    drawDebugText(text,x+1,y+1,25,30,38)
    player.textShadow=false
  end
  if player.pauseUI.smooth then return player.pauseUI.text(text,x,y,2,red,green,blue) end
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

local function pointInRect(x,y,rectangle)
  return x>=rectangle.x and x<=rectangle.x+rectangle.w and
    y>=rectangle.y and y<=rectangle.y+rectangle.h
end

local function drawMenuText(text,x,y,scale,red,green,blue)
  if player.pauseUI.smooth then return player.pauseUI.text(text,x,y,scale,red,green,blue) end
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

-- ===== Chat: press / to type, Enter to send, Esc to cancel =====
-- Extra letters for chat (the menu font only had A-Z, 0-9 and / > - _ .)
debugGlyphs["!"]={"010","010","010","000","010"}
debugGlyphs["?"]={"111","001","010","000","010"}
debugGlyphs[","]={"000","000","000","010","100"}
debugGlyphs["'"]={"010","010","000","000","000"}
debugGlyphs[":"]={"000","010","000","010","000"}
debugGlyphs["#"]={"101","111","101","111","101"}
debugGlyphs["+"]={"000","010","111","010","000"}
debugGlyphs["="]={"000","111","000","111","000"}
debugGlyphs["("]={"001","010","010","010","001"}
debugGlyphs[")"]={"100","010","010","010","100"}

player.chat={
  open=false,input="",messages={},maxMessages=10,lastSent=-10,
  noKeys=ffi.new("uint8_t[512]"), -- game controls see "no keys" while typing
}
-- Rude words become ### (any word that starts with one of these).
player.chatBlockedWords={"fuck","shit","bitch","bastard","dick","cunt","pussy",
  "asshole","nigg","fag","retard","whore","slut","porn","sex"}

function player.chatFilter(text)
  return (text:gsub("%a+",function(word)
    local lower=word:lower()
    for _,bad in ipairs(player.chatBlockedWords) do
      if lower:find(bad,1,true) then return string.rep("#",#word) end
    end
    return word
  end))
end

function player.addChatMessage(name,text,mine)
  local chat=player.chat
  chat.messages[#chat.messages+1]={
    name=((name and name~="") and tostring(name) or "PLAYER"):gsub("_"," "):upper(),
    text=player.chatFilter(text),mine=mine,time=SDL.SDL_GetTicks()/1000,
  }
  -- only the newest 10 are kept (no scrolling)
  while #chat.messages>chat.maxMessages do table.remove(chat.messages,1) end
end

function player.openChat()
  local chat=player.chat
  chat.open=true
  chat.input=""
  chat.skipSlash=true -- the "/" that opened the chat isn't typed into it
  weapon.attackHeld=false
  weapon.swinging=false
  SDL.SDL_StartTextInput()
end

function player.closeChat()
  player.chat.open=false
  player.chat.input=""
  pauseMenu.escapeHeld=true -- Esc closes the chat, not opens the pause menu
  pauseMenu.suppressAttack=true
  SDL.SDL_StopTextInput()
end

function player.sendChat()
  local chat=player.chat
  local text=chat.input:gsub("^%s+",""):gsub("%s+$","")
  local now=SDL.SDL_GetTicks()/1000
  if text~="" and now-chat.lastSent>=1 then -- at most one message a second
    chat.lastSent=now
    local name=player.serverList.settings.name
    player.addChatMessage(name,text,true)
    player.network:sendChat(name,player.chatFilter(text))
  end
  player.closeChat()
end

function player.updateChat()
  local inbox=player.network.chatInbox
  if inbox and #inbox>0 then
    for _,message in ipairs(inbox) do player.addChatMessage(message.name,message.text,false) end
    for index=#inbox,1,-1 do inbox[index]=nil end
  end
end

function player.drawChat()
  local chat=player.chat
  local now=SDL.SDL_GetTicks()/1000
  local lineHeight=20
  local bottom=height-64
  -- messages, newest at the bottom; they fade 15 s after arriving
  -- (while the chat is open every one of the 10 shows)
  local count=#chat.messages
  for index=count,1,-1 do
    local message=chat.messages[index]
    local age=now-message.time
    if chat.open or age<15 then
      local y=bottom-(count-index+1)*lineHeight
      local label=message.name..": "
      local textWidth=(#label+#message.text)*8+12
      color(10,14,18)
      rect(12,y-4,textWidth,18)
      if message.mine then
        drawMenuText(label,18,y,2,120,220,255)
      else
        drawMenuText(label,18,y,2,255,205,110)
      end
      drawMenuText(message.text,18+#label*8,y,2,240,240,235)
    end
  end
  if chat.open then
    local boxWidth=math.min(width-24,560)
    color(25,40,44)
    rect(12,bottom,boxWidth,24)
    color(70,140,125)
    rect(12,bottom,boxWidth,2)
    local blink=math.floor(now*2)%2==0 and "_" or ""
    drawMenuText("SAY: "..chat.input..blink,18,bottom+6,2,245,245,238)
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
  last=player.frameTicks()
end

-- While hosting, keep our server on the public list (refresh every 20 s);
-- take it off as soon as we stop hosting.
function player.updatePublicServer()
  local list=player.serverList
  if not list.enabled then return end
  list.update()
  player.profilePics.update()
  player.stats.update()
  local hosting=player.network.role=="host" and not player.network.private -- (TWO PLAYERS: this computer only)
  local now=SDL.SDL_GetTicks()/1000
  if list.retryAnnounce then list.retryAnnounce=false player.nextPublicAnnounce=0 end
  if hosting and list.signedIn() then
    if not player.publicAnnounced or now>=(player.nextPublicAnnounce or 0) then
      local name=list.settings.name:gsub("_"," ")
      list.announce({
        name=name.." SERVER",
        port=tonumber(player.network.port) or 27015,
        players=math.max(1,#player.network.players),
        maxPlayers=12,
        portals=player.portalsEnabled,
        localAddress=player.network.homeAddress and player.network.homeAddress() or nil,
        gameId=player.network.gameId,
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

-- LEAVE GAME (pause menu): out of the match and back to the start menu,
-- without quitting. A host's server leaves the public list; the world starts fresh.
function player.leaveGame()
  if player.twoPlayers.running then player.twoPlayers.stop() player.applyTwoPlayers(player.twoPlayers.mode) end
  local wasOnline=player.network.role~="off"
  if player.publicAnnounced then player.serverList.remove(false); player.publicAnnounced=false end
  player.network:goodbye() -- (host: the next host takes over at once)
  player.network:close()
  player.network=player.networkFactory("off")
  player.netWorld.update(0) -- (a player drops the host's props)
  player.sandbox.netLeave()
  player.loadMap(player.maps.current.id)
  player.closeChat()
  pauseMenu.open=false
  player.pauseUI.page="main"
  local menu=player.menu
  menu.open=true
  menu.page=wasOnline and "multiplayer" or "main"
  menu.networkMessage=wasOnline and "YOU LEFT THE GAME" or ""
  SDL.SDL_SetRelativeMouseMode(0)
  SDL.SDL_ShowCursor(1)
end

function player.startMenuSingleplayer()
  player.network:close()
  player.network=player.networkFactory("off")
  player.menu.page="main"
  player.startMenuGame()
end

-- Add typed or pasted text to the active menu box (each box keeps its rules).
function player.menuInsertText(typed)
  local menu=player.menu
  typed=typed:gsub("[^ -~]","")
  if menu.editField=="name" then
    local settings=player.serverList.settings
    settings.name=(settings.name..typed:gsub("[^%w ]","")):sub(1,16)
  elseif menu.editField=="accountUser" then
    menu.accountUser=((menu.accountUser or "")..typed:gsub("[^%w_]","")):sub(1,16)
  elseif menu.editField=="accountPassword" then
    menu.accountPassword=((menu.accountPassword or "")..typed):sub(1,64)
  elseif menu.page=="join" then
    menu.joinAddress=(menu.joinAddress..typed:gsub("[^%d%.]","")):sub(1,15)
  end
end

-- Cmd+V / Ctrl+V: paste from the clipboard into the active box.
function player.menuPaste()
  local text=SDL.SDL_GetClipboardText()
  if text==nil then return end
  local pasted=ffi.string(text)
  SDL.SDL_free(text)
  player.menuInsertText((pasted:gsub("[\r\n\t]","")))
end

-- Create account / sign in from the Account page.
function player.submitAccount(kind)
  local menu=player.menu
  local username=(menu.accountUser or ""):gsub("%s","")
  local password=menu.accountPassword or ""
  local function finished(success)
    menu.accountPassword="" -- never kept
    if success then
      menu.editField=nil
      SDL.SDL_StopTextInput()
      menu.page="multiplayer"
    end
  end
  if kind=="signup" then
    player.serverList.signUp(username,password,finished)
  else
    player.serverList.signIn(username,password,finished)
  end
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
  if (menu.editField=="accountUser" or menu.editField=="accountPassword") and
    not (buttons.accountUser and pointInRect(x,y,buttons.accountUser)) and
    not (buttons.accountPassword and pointInRect(x,y,buttons.accountPassword)) then
    menu.editField=nil
    SDL.SDL_StopTextInput()
  end
  if buttons.portals and pointInRect(x,y,buttons.portals) and
    (menu.page=="main" or (menu.page=="lobby" and player.network.role~="client")) then
    player.setPortalsEnabled(not player.portalsEnabled)
    return
  end
  if menu.page=="main" and buttons.credits and pointInRect(x,y,buttons.credits) then
    menu.page="credits"
    menu.creditsPage=1
    return
  end
  if menu.page=="main" and buttons.twoPlayers and pointInRect(x,y,buttons.twoPlayers) then
    menu.page="two"
    menu.networkMessage=""
    player.vr.rescan()
    return
  end
  if menu.page=="two" then -- TWO PLAYERS page
    local action=player.twoPlayers.click(x,y)
    if action=="back" then menu.page="main" menu.networkMessage=""
    elseif action=="start" then player.startTwoPlayers() end
    return
  end
  if menu.page=="main" and buttons.deskvr and pointInRect(x,y,buttons.deskvr) then
    menu.page="vr"
    player.vr.rescan()
    return
  end
  if menu.page=="vr" then -- DESK VR page
    local vr=player.vr
    if vr.panelClick(x,y) then return end -- (the two mouse icons, SWAP)
    if buttons.vrOn and pointInRect(x,y,buttons.vrOn) then
      vr.setOn(not vr.on)
      if not vr.on then vr.reset() end
    elseif buttons.vrGrab and pointInRect(x,y,buttons.vrGrab) then
      vr.setGrabHold(not vr.grabHold)
    elseif buttons.vrRescan and pointInRect(x,y,buttons.vrRescan) then
      vr.rescan()
    elseif buttons.back and pointInRect(x,y,buttons.back) then
      menu.page="main"
    else
      for index,mouse in ipairs(vr.mice.mice) do
        for _,side in ipairs({"left","right"}) do
          local box=buttons["vr"..side..index]
          if box and pointInRect(x,y,box) then vr.assign(side,mouse.key) return end
        end
      end
    end
    return
  end
  if menu.page=="credits" then
    if buttons.nextPage and pointInRect(x,y,buttons.nextPage) then
      menu.creditsPage=(menu.creditsPage or 1)+1 -- (goes back to page 1 after the last)
    elseif buttons.back and pointInRect(x,y,buttons.back) then
      menu.page="main"
    end
    return
  end
  if menu.page=="main" then
    for index,option in ipairs(player.options) do
      local box=buttons["option"..index]
      if box and pointInRect(x,y,box) then
        player.setOption(option.key,not player[option.flag])
        return
      end
    end
    if buttons.single and pointInRect(x,y,buttons.single) then
      player.startMenuSingleplayer()
    elseif buttons.multiplayer and pointInRect(x,y,buttons.multiplayer) and
      menu.multiplayerAvailable then
      menu.page="multiplayer"
      menu.networkMessage=""
      if player.serverList.enabled and not player.serverList.signedIn() then
        menu.page="account"
        menu.accountUser=menu.accountUser or (player.serverList.settings.account or "")
        menu.accountPassword=""
      end
      -- ask macOS for incoming-connection permission now (once per launch;
      -- macOS remembers the answer for the app)
      if not menu.networkPermissionAsked and player.network.probeIncoming then
        menu.networkPermissionAsked=true
        player.network.probeIncoming(27015)
      end
    end
  elseif menu.page=="account" then
    if buttons.accountUser and pointInRect(x,y,buttons.accountUser) then
      menu.editField="accountUser"
      SDL.SDL_StartTextInput()
    elseif buttons.accountPassword and pointInRect(x,y,buttons.accountPassword) then
      menu.editField="accountPassword"
      SDL.SDL_StartTextInput()
    elseif buttons.signup and pointInRect(x,y,buttons.signup) then
      player.submitAccount("signup")
    elseif buttons.signin and pointInRect(x,y,buttons.signin) then
      player.submitAccount("signin")
    elseif buttons.back and pointInRect(x,y,buttons.back) then
      menu.editField=nil
      SDL.SDL_StopTextInput()
      menu.accountPassword=""
      menu.page="main"
    end
  elseif menu.page=="multiplayer" then
    if buttons.signout and pointInRect(x,y,buttons.signout) then
      if player.publicAnnounced then player.serverList.remove(false); player.publicAnnounced=false end
      player.serverList.signOut()
      menu.page="account"
      menu.accountPassword=""
    elseif buttons.name and pointInRect(x,y,buttons.name) then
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
        -- same home network as the host: the list also gives its home address
        -- (never shown), so the join doesn't go out through the router and back
        local address=tostring(server.address or "")
        local home=type(server.local_address)=="string" and server.local_address or ""
        if home:match("^%d+%.%d+%.%d+%.%d+$") then address=home end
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
    if player.network.role~="client" and buttons.deathmatch and pointInRect(x,y,buttons.deathmatch) then
      player.deathmatch.setOn(not player.deathmatch.on)
    elseif player.network.role~="client" and player.deathmatch.on and buttons.dmGoal and pointInRect(x,y,buttons.dmGoal) then
      player.deathmatch.nextGoal()
    elseif buttons.play and pointInRect(x,y,buttons.play) then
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
      rows[#rows+1]={name=display(entry.name),raw=entry.name,you=entry.id==network.localId}
      if entry.id=="HOST" then title=display(entry.name).." SERVER" end
    end
    if network.role=="host" then title=display(myName).." SERVER" end
  end
  if #rows==0 then rows={{name=display(myName),raw=myName,you=true}} end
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
    player.drawProfilePicture(row.raw,px+28,rowY+6,11)
    drawMenuText(row.name..(row.you and "  (YOU)" or ""),px+60,rowY,2,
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
    -- CREDITS button at the right of the top bar
    local bw=#"CREDITS"*8-2+40
    local bounds={x=width-x-bw,y=30,w=bw,h=44}
    menu.buttons.credits=bounds
    local hovered=pointInRect(menu.mouseX,menu.mouseY,bounds)
    color(hovered and 66 or 13,hovered and 133 or 20,hovered and 117 or 25) -- (dark box on the top bar)
    rect(bounds.x,bounds.y,bounds.w,bounds.h)
    drawMenuText("CREDITS",bounds.x+20,bounds.y+15,2,245,245,238)
    -- DESK VR button, left of CREDITS
    local vw=#"DESK VR"*8-2+40
    local vrBounds={x=bounds.x-vw-14,y=30,w=vw,h=44}
    menu.buttons.deskvr=vrBounds
    local vrHovered=pointInRect(menu.mouseX,menu.mouseY,vrBounds)
    color(vrHovered and 66 or 13,vrHovered and 133 or 20,vrHovered and 117 or 25)
    rect(vrBounds.x,vrBounds.y,vrBounds.w,vrBounds.h)
    drawMenuText("DESK VR",vrBounds.x+20,vrBounds.y+15,2,
      player.vr.on and 120 or 245,player.vr.on and 230 or 245,player.vr.on and 150 or 238)
    -- TWO PLAYERS button, left of DESK VR
    local tw=#"TWO PLAYERS"*8-2+40
    local tpBounds={x=vrBounds.x-tw-14,y=30,w=tw,h=44}
    menu.buttons.twoPlayers=tpBounds
    local tpHovered=pointInRect(menu.mouseX,menu.mouseY,tpBounds)
    local tpOn=player.twoPlayers.mode~="off"
    color(tpHovered and 66 or 13,tpHovered and 133 or 20,tpHovered and 117 or 25)
    rect(tpBounds.x,tpBounds.y,tpBounds.w,tpBounds.h)
    drawMenuText("TWO PLAYERS",tpBounds.x+20,tpBounds.y+15,2,tpOn and 120 or 245,tpOn and 230 or 245,tpOn and 150 or 238)
  end
  if menu.page=="two" then
    -- TWO PLAYERS (weapon/two_players.lua)
    local top=math.floor(height*0.16)+24
    player.twoPlayers.drawPage(x,top,math.min(width-2*x,900),menu.mouseX,menu.mouseY,SDL.SDL_GetTicks()/1000)
  end

  if menu.page=="vr" then
    -- DESK VR: two mice are your hands (weapon/vr_desk.lua)
    local vr=player.vr
    local now=SDL.SDL_GetTicks()/1000
    vr.menuOpen=true
    vr.update(0,false,now) -- (read the mice so their lights show)
    local top=math.floor(height*0.16)+24
    drawMenuText("DESK VR - TWO MICE ARE YOUR HANDS",x,top,3,170,213,201)
    checkbox(vr.on and "DESK VR ON" or "DESK VR OFF","vrOn",x,top+40,vr.on,false)
    checkbox(vr.grabHold and "GRAB: HOLD BUTTON" or "GRAB: CLICK TO TOGGLE","vrGrab",
      x+math.max(300,buttonWidth),top+40,vr.grabHold,false)
    drawMenuText("MICE FOUND - MOVE ONE AND ITS LIGHT TURNS GREEN",x,top+96,2,215,220,220)
    -- the two mouse icons (click one, then move the mouse you want for that hand)
    local panelW=math.min(380,math.floor(width*0.3))
    vr.drawMicePanel(width-x-panelW,top+96,panelW,menu.mouseX,menu.mouseY,now)
    local rowY=top+124
    for index,mouse in ipairs(vr.mice.mice) do
      if index>6 then break end
      local lit=mouse.moved and now-mouse.moved<0.25
      color(lit and 90 or 40,lit and 220 or 50,lit and 120 or 55)
      rect(x,rowY+6,18,18)
      drawMenuText(vr.shortName(mouse.name),x+30,rowY+10,2,
        mouse.working and 235 or 140,mouse.working and 240 or 145,mouse.working and 230 or 145)
      for side,label in pairs({left="LEFT HAND",right="RIGHT HAND"}) do
        local bx=x+math.max(330,width*0.36)+(side=="right" and 150 or 0)
        local box={x=bx,y=rowY,w=140,h=30}
        menu.buttons["vr"..side..index]=box
        local chosen=vr.keyFor(side)==mouse.key
        local hovered=pointInRect(menu.mouseX,menu.mouseY,box)
        if chosen then color(side=="left" and 60 or 170,side=="left" and 100 or 100,side=="left" and 190 or 50)
        else color(hovered and 66 or 30,hovered and 133 or 45,hovered and 117 or 49) end
        rect(box.x,box.y,box.w,box.h)
        drawMenuText(label,box.x+(box.w-(#label*8-2))*0.5,box.y+10,2,245,245,238)
      end
      rowY=rowY+38
    end
    if #vr.mice.mice==0 then
      drawMenuText("NO MICE FOUND YET",x+30,rowY+10,2,255,200,110)
      rowY=rowY+38
    end
    local problem=vr.mice.problem
    if not problem and vr.mice.access()=="denied" then problem="ALLOW INPUT MONITORING" end
    if problem then
      drawMenuText(problem,x,rowY+8,2,255,200,110)
      if problem=="ALLOW INPUT MONITORING" then
        drawMenuText("SYSTEM SETTINGS > PRIVACY > INPUT MONITORING > TURN ON THE GAME",x,rowY+28,2,255,200,110)
      end
      rowY=rowY+52
    end
    local padName=player.controller.connected
    drawMenuText("WALK AND LOOK: "..(padName and vr.shortName(padName) or "NO CONTROLLER - CONNECT TWO JOY-CONS"),
      x,rowY+8,2,padName and 170 or 255,padName and 213 or 200,padName and 201 or 110)
    drawMenuText("LEFT HAND: LEFT CLICK GRAB  RIGHT CLICK FIRE",x,rowY+34,2,140,180,255)
    drawMenuText("RIGHT HAND: RIGHT CLICK GRAB  LEFT CLICK FIRE",x,rowY+54,2,255,190,130)
    drawMenuText("MOVE: HAND AROUND   SCROLL: FORWARD / BACK   MIDDLE CLICK: GUNS BACK",x,rowY+74,2,215,220,220)
    button("RESCAN","vrRescan",height-88,false)
    local backBounds={x=x+buttonWidth+20,y=height-88,w=buttonWidth,h=buttonHeight}
    menu.buttons.back=backBounds
    local backHovered=pointInRect(menu.mouseX,menu.mouseY,backBounds)
    color(backHovered and 66 or 30,backHovered and 133 or 45,backHovered and 117 or 49)
    rect(backBounds.x,backBounds.y,backBounds.w,backBounds.h)
    drawMenuText("BACK",backBounds.x+(backBounds.w-(#"BACK"*12-3))*0.5,backBounds.y+19,3,245,245,238)
  else
    player.vr.menuOpen=false
  end

  if menu.page=="credits" then
    -- who made what (weapon/credits.lua), a page at a time
    local top=math.floor(height*0.16)+28
    local perPage=math.max(4,math.floor((height-150-top)/24))
    local pages=player.credits.pages(perPage)
    menu.creditsPage=((math.max(1,menu.creditsPage or 1))-1)%#pages+1
    -- left-aligned text (the text size setting grows text from its middle)
    local function leftText(text,lx,ly,scale,red,green,blue)
      local ui=player.pauseUI
      if ui.smooth and ui.fontSize and ui.fontSize~=100 then
        local newScale=scale*ui.fontSize/100
        lx=lx-((#text*4*scale-scale)-(#text*4*newScale-newScale))*0.5
      end
      drawMenuText(text,lx,ly,scale,red,green,blue)
    end
    local lineY=top
    for _,line in ipairs(pages[menu.creditsPage]) do
      local text,kind=line[1],line[2]
      if kind=="title" then
        leftText(text,x,lineY,3,240,150,70)
      elseif kind=="note" then
        leftText(text,x,lineY+4,2,170,213,201)
      elseif kind=="item" then
        leftText(text,x+24,lineY+4,2,235,240,230)
      end
      lineY=lineY+24
    end
    leftText("PAGE "..menu.creditsPage.." OF "..#pages,x,height-120,2,170,213,201)
    button("BACK","back",height-88,false)
    if #pages>1 then
      -- NEXT PAGE, right of BACK (label centred in its own box)
      local bounds={x=x+buttonWidth+20,y=height-88,w=buttonWidth,h=buttonHeight}
      menu.buttons.nextPage=bounds
      local hovered=pointInRect(menu.mouseX,menu.mouseY,bounds)
      color(hovered and 66 or 30,hovered and 133 or 45,hovered and 117 or 49)
      rect(bounds.x,bounds.y,bounds.w,bounds.h)
      drawMenuText("NEXT PAGE",bounds.x+(bounds.w-(#"NEXT PAGE"*12-3))*0.5,bounds.y+19,3,245,245,238)
    end
  elseif menu.page=="main" then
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
    -- game options (saved in player_settings.txt): two columns
    for index,option in ipairs(player.options) do
      local column=(index-1)%2
      local row=math.floor((index-1)/2)
      checkbox(option.label,"option"..index,x+column*math.max(260,buttonWidth*0.85),
        firstY+206+row*42,player[option.flag],false)
    end
  elseif menu.page=="multiplayer" then
    drawMenuText("MULTIPLAYER LOBBY",x,firstY-52,3,170,213,201)
    button("HOST GAME","host",firstY,not menu.multiplayerAvailable)
    button("JOIN BY IP","join",firstY+74,not menu.multiplayerAvailable)
    button("SERVER LIST","browse",firstY+148,not menu.multiplayerAvailable)
    button("BACK","back",firstY+222,false)
    -- your name: from your account when signed in, otherwise the name box
    local nameX,nameY=width*0.56,firstY+182
    if player.serverList.enabled and player.serverList.signedIn() then
      drawMenuText("SIGNED IN AS",nameX,nameY+12,2,170,213,201)
      local accountName=player.serverList.account.username or ""
      drawMenuText(accountName,nameX+190,nameY+12,2,120,220,150)
      player.drawProfilePicture(accountName,nameX+190+#accountName*8+44,nameY+18,16)
      local signout={x=nameX,y=nameY+40,w=150,h=34}
      menu.buttons.signout=signout
      local hovered=pointInRect(menu.mouseX,menu.mouseY,signout)
      color(hovered and 155 or 60,hovered and 76 or 45,hovered and 61 or 49)
      rect(signout.x,signout.y,signout.w,signout.h)
      drawMenuText("SIGN OUT",signout.x+22,signout.y+11,2,245,245,238)
    else
    drawMenuText("YOUR NAME",nameX,nameY+12,2,170,213,201)
    local nameBox={x=nameX+130,y=nameY,w=math.min(300,width*0.3),h=36}
    menu.buttons.name=nameBox
    local editing=menu.editField=="name"
    color(editing and 66 or 30,editing and 133 or 45,editing and 117 or 49)
    rect(nameBox.x,nameBox.y,nameBox.w,nameBox.h)
    drawMenuText(string.upper(player.serverList.settings.name)..(editing and "_" or ""),
      nameBox.x+10,nameBox.y+12,2,245,245,238)
    end
    drawMenuText("UP TO 12 PLAYERS",width*0.56,firstY+10,2,215,220,220)
    drawMenuText("HOST MUST FORWARD UDP 27015",width*0.56,firstY+42,2,215,220,220)
    drawMenuText("SHARE YOUR PUBLIC IP WITH FRIENDS",width*0.56,firstY+74,2,215,220,220)
  elseif menu.page=="account" then
    drawMenuText("YOUR ACCOUNT",x,firstY-52,3,170,213,201)
    local function field(label,key,y,text)
      drawMenuText(label,x,y+12,2,170,213,201)
      local box={x=x+150,y=y,w=math.min(320,width*0.36),h=38}
      menu.buttons[key]=box
      local editing=menu.editField==key
      color(editing and 66 or 30,editing and 133 or 45,editing and 117 or 49)
      rect(box.x,box.y,box.w,box.h)
      if key=="accountPassword" then
        -- hidden: one small square per character (the menu font has no "*")
        color(245,245,238)
        local count=math.min(#text,24)
        for index=1,count do rect(box.x+10+(index-1)*12,box.y+15,8,8) end
        if editing then drawMenuText("_",box.x+10+count*12,box.y+12,2,245,245,238) end
      else
        drawMenuText(text..(editing and "_" or ""),box.x+10,box.y+12,2,245,245,238)
      end
    end
    field("USERNAME","accountUser",firstY,string.upper(menu.accountUser or ""))
    field("PASSWORD","accountPassword",firstY+50,menu.accountPassword or "")
    button("CREATE ACCOUNT","signup",firstY+110,false)
    button("SIGN IN","signin",firstY+178,false)
    button("BACK","back",firstY+246,false)
    drawMenuText("FIRST TIME: CREATE ACCOUNT",width*0.56,firstY+12,2,215,220,220)
    drawMenuText("USERNAME: 3 TO 16 LETTERS OR NUMBERS",width*0.56,firstY+44,2,215,220,220)
    drawMenuText("PASSWORD: AT LEAST 6 CHARACTERS",width*0.56,firstY+76,2,215,220,220)
    drawMenuText("THE GAME REMEMBERS YOU NEXT TIME",width*0.56,firstY+108,2,215,220,220)
    if player.serverList.removedReason then
      drawMenuText("YOUR ACCOUNT WAS REMOVED",width*0.56,firstY+150,3,235,70,60)
      drawMenuText("REASON - "..player.serverList.removedReason,width*0.56,firstY+190,2,235,150,140)
    elseif player.serverList.authStatus~="" then
      drawMenuText(player.serverList.authStatus,width*0.56,firstY+150,2,220,190,120)
    end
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
    if player.network.role=="host" then
      -- did the public server list take us? (filled in by serverList.announce)
      local list=player.serverList
      local state=not list.enabled and "OFF" or not list.signedIn() and "NOT SIGNED IN" or
        list.announceStatus or "SENDING..."
      local good=state=="ON THE PUBLIC LIST"
      drawMenuText("PUBLIC LIST: "..state,x,firstY+82,2,good and 120 or 240,good and 230 or 170,good and 140 or 90)
    else
      drawMenuText("SHARE YOUR PUBLIC IPV4 ADDRESS",x,firstY+82,2,215,220,220)
    end
    button(player.network.role=="host" and "START GAME" or "JOIN GAME",
      "play",firstY+124,player.network.role=="client" and not player.network.connected)
    button("BACK","back",firstY+198,false)
    local isClient=player.network.role=="client"
    -- DEATHMATCH (weapon/deathmatch.lua): the host turns it on for everyone
    do
      local dm=player.deathmatch
      local on=isClient and dm.active() or (not isClient and dm.on)
      checkbox(on and "DEATHMATCH ON" or "DEATHMATCH OFF","deathmatch",x,firstY+272,on,isClient)
      if on then
        local goalText="KILLS TO WIN: "..dm.goalShown()
        local bounds={x=x,y=firstY+316,w=#goalText*8+28,h=34}
        menu.buttons.dmGoal=not isClient and bounds or nil
        local hovered=not isClient and pointInRect(menu.mouseX,menu.mouseY,bounds)
        color(hovered and 66 or 30,hovered and 133 or 45,hovered and 117 or 49)
        rect(bounds.x,bounds.y,bounds.w,bounds.h)
        drawMenuText(goalText,bounds.x+14,bounds.y+10,2,245,245,238)
        drawMenuText(isClient and "SET BY HOST - NO CONSOLE OR CHEATS" or "CLICK TO CHANGE - NO CONSOLE OR CHEATS",
          x+bounds.w+14,firstY+326,2,215,220,220)
      else
        menu.buttons.dmGoal=nil
        drawMenuText(isClient and "SET BY HOST" or "EVERY PLAYER AGAINST EVERY PLAYER",x+300,firstY+282,2,215,220,220)
      end
    end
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
  player.flushModelBatch()
  player.pauseUI.draw(width,height,pauseMenu.mouseX,pauseMenu.mouseY)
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
    pauseMenu.addConsoleLine("INF HEALTH - NEVER DIE (TYPE AGAIN = OFF)")
    pauseMenu.addConsoleLine("BRING BACK BONE - FIX CRUSHED BONES")
    pauseMenu.addConsoleLine("SHIELD ME - NOTHING CAN TOUCH YOU")
    pauseMenu.addConsoleLine("INF ARMOR 1 / 0 - CRUSHER SQUASHES THE CAR, NO EXPLOSION")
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
      player.killEnemy(true)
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
  elseif command=="inf" and argument=="health" then
    if value=="on" then player.setOption("infHealth",true)
    elseif value=="off" then player.setOption("infHealth",false)
    else player.setOption("infHealth",not player.infiniteHealth) end
    pauseMenu.addConsoleLine(player.infiniteHealth and "INF HEALTH ON" or "INF HEALTH OFF")
  elseif command=="inf" and argument=="armor" then
    if value=="1" or value=="on" then player.setOption("carArmor",true)
    elseif value=="0" or value=="off" then player.setOption("carArmor",false)
    else player.setOption("carArmor",not player.carArmor) end
    pauseMenu.addConsoleLine(player.carArmor and "CAR INF ARMOR ON (NO DAMAGE, CRUSH = FLAT)" or
      "CAR INF ARMOR OFF")
  elseif command=="shield" and argument=="me" then
    if value=="on" then player.shield=true
    elseif value=="off" then player.shield=false
    else player.shield=not player.shield end
    pauseMenu.addConsoleLine(player.shield and "SHIELD ON" or "SHIELD OFF")
  elseif (command=="bring" and argument=="back" and value:match("^bones?$")) or
    (command=="fix" and argument:match("^bones?$")) then
    -- works while dead too (until you respawn)
    if player.dead and player.ragdoll and player.ragdoll.crushed then
      local body=player.ragdoll
      local pelvis=body.nodes[body.indices.pelvis]
      local x,z=pelvis.x,pelvis.z
      local cube=body.crushedBy
      if cube then -- stand the body up beside the cube, not inside it
        local half=cube[4]*0.5+0.45
        local dx,dz=x-cube[1],z-cube[3]
        if math.abs(dx)<half and math.abs(dz)<half then
          if half-math.abs(dx)<half-math.abs(dz) then x=cube[1]+(dx>=0 and half or -half)
          else z=cube[3]+(dz>=0 and half or -half) end
        end
      end
      player.ragdoll=ragdollPhysics.create(x,0,z,player.deathYaw or camera.yaw,
        player.male07RagdollLayout())
      pauseMenu.addConsoleLine("BONES BACK (STILL DEAD)")
    elseif not player.dead and player.bonesCrushed then
      player.restoreBones()
      pauseMenu.addConsoleLine("BONES BACK")
    else
      pauseMenu.addConsoleLine("NO BROKEN BONES")
    end
  elseif command=="clear" and argument=="" then
    pauseMenu.consoleLines={}
  else
    pauseMenu.addConsoleLine("UNKNOWN COMMAND")
    pauseMenu.addConsoleLine("TYPE HELP FOR COMMANDS")
  end
end

function pauseMenu.openDeveloperConsole()
  if player.deathmatch.active() then
    player.sandbox.netSay("NO CONSOLE IN DEATHMATCH")
    return
  end
  pauseMenu.consoleOpen=true
  pauseMenu.consoleInput=""
  pauseMenu.addConsoleLine("TYPE HELP FOR COMMANDS")
  SDL.SDL_SetRelativeMouseMode(0)
  SDL.SDL_ShowCursor(1)
  SDL.SDL_StartTextInput()
  last=player.frameTicks()
end

function pauseMenu.closeDeveloperConsole()
  pauseMenu.consoleOpen=false
  SDL.SDL_StopTextInput()
  SDL.SDL_SetRelativeMouseMode(pauseMenu.open and 0 or 1)
  SDL.SDL_ShowCursor(pauseMenu.open and 1 or 0)
  pauseMenu.suppressAttack=true
  last=player.frameTicks()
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
    centerX+extentX>=-player.worldHalf and centerX-extentX<=player.worldHalf and
    centerZ+extentZ>=-player.worldHalf and centerZ-extentZ<=player.worldHalf then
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

-- Buggy and a steep hill to drive it on -----------------------------------
-- Physics (springs, dampers, driving) live in weapon/buggy.lua.
player.buggyLib=dofile(scriptDirectory.."weapon/buggy.lua")
-- Hill: steep way up (about 34 degrees), flat top, a gentler way down.
player.hill={upStart=8,upEnd=11,downStart=14,downEnd=18,z0=-8,z1=0,height=2}

function player.hillHeight(x,z)
  local mapHeight=player.maps.height(x,z) -- (other maps: their own ground)
  if mapHeight then return mapHeight end
  local h=player.hill
  if z<h.z0 or z>h.z1 or x<=h.upStart or x>=h.downEnd then return 0 end
  if x<h.upEnd then return (x-h.upStart)/(h.upEnd-h.upStart)*h.height end
  if x<=h.downStart then return h.height end
  return (h.downEnd-x)/(h.downEnd-h.downStart)*h.height
end

-- Ground height for the buggy's wheels: the floor, the hill and cube tops.
function player.groundAt(x,z)
  local g=player.hillHeight(x,z)
  for _,cube in ipairs(cubes) do
    local half=cube[4]*0.5
    -- (the hall's roof is overhead, not ground)
    if not cube.falling and not cube.roof and math.abs(x-cube[1])<half and math.abs(z-cube[3])<half then
      g=math.max(g,cube[2]+half)
    end
  end
  return g
end

-- Walls for the buggy: a cube side taller than a small step stops it.
function player.buggyBlocked(car,x,z)
  local edge=player.worldHalf-1.5 -- edge of the (big) world
  if math.abs(x)>edge or math.abs(z)>edge then return true end
  local fx,fz=math.sin(car.yaw),math.cos(car.yaw)
  local here=player.groundAt(car.x,car.z)
  for _,offset in ipairs({{0,1.95},{1.15,1.6},{-1.15,1.6},{0,-1.8},{1.15,-1.5},{-1.15,-1.5}}) do
    local px=x+fx*offset[2]+fz*offset[1]
    local pz=z+fz*offset[2]-fx*offset[1]
    for _,cube in ipairs(cubes) do
      local half=cube[4]*0.5
      if math.abs(px-cube[1])<half and math.abs(pz-cube[3])<half and
        cube[2]+half>here+0.5 and cube[2]-half<car.y+1.2 then
        return true
      end
    end
  end
  return false
end

-- Is a point inside the parked/driven car's outer box? (grow = extra margin)
function player.insideBuggy(x,y,z,grow)
  local car=player.buggy
  if car.exploded then return false end
  local right,up,forward=player.buggyLib.axes(car)
  local dx,dy,dz=x-car.x,y-car.y,z-car.z
  local lx=dx*right[1]+dy*right[2]+dz*right[3]
  local ly=dx*up[1]+dy*up[2]+dz*up[3]
  local lz=dx*forward[1]+dy*forward[2]+dz*forward[3]
  return math.abs(lx)<1.1+grow and lz>-1.7-grow and lz<1.8+grow and
    ly>-0.85-grow and ly<1.5+grow
end

-- Third-person camera: slide out from the head (a) toward where the camera
-- wants to be (b) and stop just before it would go into a block, the car,
-- the hill or the ground, so you never see through them.
function player.cameraSafe(ax,ay,az,bx,by,bz)
  local dx,dy,dz=bx-ax,by-ay,bz-az
  local length=math.sqrt(dx*dx+dy*dy+dz*dz)
  if length<0.001 then return bx,by,bz end
  local steps=math.ceil(length/0.05)
  local margin=0.22
  local startedInCar=player.insideBuggy(ax,ay,az,margin)
  local sx,sy,sz=ax,ay,az
  for i=1,steps do
    local t=i/steps
    local x,y,z=ax+dx*t,ay+dy*t,az+dz*t
    local hit=y<player.groundAt(x,z)+margin
    if not hit then
      for _,cube in ipairs(cubes) do
        local half=cube[4]*0.5+margin
        if math.abs(x-cube[1])<half and math.abs(y-cube[2])<half and math.abs(z-cube[3])<half then
          hit=true break
        end
      end
    end
    if not hit then
      local inCar=player.insideBuggy(x,y,z,margin)
      if startedInCar then
        if not inCar then startedInCar=false end -- left the car (driving): now it is solid
      elseif inCar then hit=true end
    end
    if hit then return sx,sy,sz end
    sx,sy,sz=x,y,z
  end
  return bx,by,bz
end

player.buggy=player.buggyLib.new(5,-4,math.pi*0.5,player.groundAt)
player.buggy.useHeld=false
-- Look (tube frame, V8 with a blower, flames, smoke) and engine sound.
player.buggyModel=dofile(scriptDirectory.."weapon/buggy_model.lua")
player.buggyModel.use(player.buggyLib)
player.buggyModel.loadEngine(scriptDirectory) -- engine.obj (falls back to the built-in engine)
player.buggyModel.viewer=camera -- (smoke puffs face the camera)

-- The car's engine on its own somewhere else (the engine prop, the plane):
-- look = its state (revs, belt, smoke...), R/U/F = its axes, scale = how big
-- next to the car's, (ax,ay,az) = where the point "ref" of the car's engine
-- goes. Steps it once a frame (on, power 0-1) and gives its polygons.
function player.looseEngine(look,R,U,F,scale,ref,ax,ay,az,on,power,far)
  local bm=player.buggyModel
  look.axes,look.scale=look.axes or {},scale
  look.axes[1],look.axes[2],look.axes[3]=R,U,F
  local rx,ry,rz=ref[1]*scale,ref[2]*scale,ref[3]*scale
  look.x=ax-(R[1]*rx+U[1]*ry+F[1]*rz)
  look.y=ay-(R[2]*rx+U[2]*ry+F[2]*rz)
  look.z=az-(R[3]*rx+U[3]*ry+F[3]*rz)
  if look.frame~=player.frameId then -- (a portal view draws it again: step once)
    look.frame=player.frameId
    bm.runEngine(look,player.frameDt or 0,on,power)
  end
  return bm.shape(look,SDL.SDL_GetTicks()/1000,far,true)
end

-- Light, sort and fill polygons from the car's model (back faces skipped).
function player.fillModelPolys(polys)
  local visible={}
  for _,poly in ipairs(polys) do
    local p1,n=poly.points[1],poly.normal
    if poly.noCull or n[1]*(camera.x-p1[1])+n[2]*(camera.y-p1[2])+n[3]*(camera.z-p1[3])>0 then
      local depth=0
      for _,q in ipairs(poly.points) do depth=depth+select(3,rotatePoint(q[1],q[2],q[3])) end
      poly.depth=depth/#poly.points
      visible[#visible+1]=poly
    end
  end
  player.sortFar(visible)
  local light,sun=player.buggyModel.light,player.lighting.sun
  for _,poly in ipairs(visible) do
    light(poly,sun,camera.x,camera.y,camera.z)
    fillPolygon(poly.points,math.floor(poly.r),math.floor(poly.g),math.floor(poly.b),
      poly.smoke and math.floor(poly.smoke*170) or nil)
  end
end
player.buggyWreck=dofile(scriptDirectory.."weapon/buggy_wreck.lua") -- crushed car blows apart
-- Engine sound = only your recordings: the starting sound, then your
-- running sound looping (faster copies blended in as the car speeds up).
player.engineAudio={}

-- Engine loudness: on while someone drives, quieter far away, louder on the gas.
function player.updateEngineSound(dt)
  local audio=player.engineAudio
  if not audioReady then return end
  local car=player.buggy
  local running=car.driving and not car.exploded
  if running then
    car.startTime=(car.startTime or 0)+dt
    local dx,dz=camera.x-car.x,camera.z-car.z
    local distance=math.sqrt(dx*dx+dz*dz)
    -- your running recording loops after the starting sound
    local loops=player.carRunLoops
    if car.startTime>3.6 and not audio.runningOn and #loops>0 then
      for index,loop in ipairs(loops) do
        MIX.Mix_Volume(32+index,0)
        MIX.Mix_PlayChannelTimed(32+index,loop.chunk,-1,-1)
      end
      if player.carAirLoop then
        MIX.Mix_Volume(37,0)
        MIX.Mix_PlayChannelTimed(37,player.carAirLoop.chunk,-1,-1)
      end
      audio.runningOn=true
    end
    if audio.runningOn then
      -- faster car = the faster (higher) copy; pressing the gas pushes it up a bit
      local pace=math.min(1,math.abs(car.speed)/13+(car.throttle or 0)*0.12)*(#loops-1)
      -- in the air (wheels off the ground a moment): the engine screams,
      -- the 2x speed, twice as loud copy takes over
      car.airTime=(car.contacts or 4)==0 and (car.airTime or 0)+dt or 0
      local flying=car.airTime>0.12
      audio.pace=(audio.pace or pace)+(pace-(audio.pace or pace))*math.min(1,dt*4)
      audio.air=(audio.air or 0)+((flying and 1 or 0)-(audio.air or 0))*math.min(1,dt*(flying and 9 or 5))
      local loud=128*(0.85+0.15*(car.throttle or 0))/(1+distance*0.1)
      local ground=math.sqrt(1-audio.air)
      for index=1,#loops do
        local weight=math.max(0,1-math.abs(audio.pace-(index-1)))
        MIX.Mix_Volume(32+index,math.floor(loud*math.sqrt(weight)*ground))
      end
      if player.carAirLoop then
        MIX.Mix_Volume(37,math.floor(128*math.sqrt(audio.air)/(1+distance*0.1)))
      end
    end
  elseif audio.runningOn or audio.startOn then
    -- engine off: the sound dies away
    for channel=32,37 do
      -- a fade does nothing on a silent channel, so stop those outright
      if MIX.Mix_Volume(channel,-1)==0 then MIX.Mix_HaltChannel(channel)
      else MIX.Mix_FadeOutChannel(channel,channel==32 and 250 or 600) end
    end
    audio.pace,audio.air=nil,nil
    audio.runningOn,audio.startOn=false,false
  end
end

-- Engines in the mod (sandbox): the buggy's sound. Starting sound when one
-- starts, then the running loops (faster copy as the build speeds up),
-- quieter far away. All engines off: it dies away.
player.modEngineAudio={}
function player.updateModEngineSound(dt)
  local audio=player.modEngineAudio
  if not audioReady then return end
  local running,distance,speed,throttle,plane=player.sandbox.engineSound(camera.x,camera.y,camera.z)
  local loops=player.carRunLoops
  -- jet thrusters: their roar, louder the harder they burn
  local SB=player.sandbox
  local jetDistance,jetLevel=SB.loopSounds(camera.x,camera.y,camera.z)
  player.loopFileSound(52,SB.SOUND.thrusterLoop,jetDistance and 128*(0.35+0.65*jetLevel)/(1+jetDistance*0.08) or 0)
  -- an engine turning a propeller: the plane sound (idle fading into flying)
  local propeller=running and plane and player.fileChunk(SB.SOUND.propIdle)~=nil
  local fast=propeller and math.min(1,speed/18+throttle*0.4) or 0
  local loud=propeller and 128/(1+distance*0.08) or 0
  player.loopFileSound(49,SB.SOUND.propIdle,loud*math.sqrt(1-fast))
  player.loopFileSound(50,SB.SOUND.propFlying,loud*math.sqrt(fast))
  if propeller then running=false end
  if running then
    if not audio.on then
      audio.on,audio.time=true,0
      if soundChunks.carStart~=nil then
        MIX.Mix_Volume(44,math.floor(128/(1+distance*0.1)))
        MIX.Mix_PlayChannelTimed(44,soundChunks.carStart,0,-1)
      end
    end
    audio.time=audio.time+dt
    if audio.time>(soundChunks.carStart~=nil and 3.6 or 0) and not audio.runningOn and #loops>0 then
      for index=1,math.min(4,#loops) do
        MIX.Mix_Volume(44+index,0)
        MIX.Mix_PlayChannelTimed(44+index,loops[index].chunk,-1,-1)
      end
      audio.runningOn=true
    end
    local starting=math.floor(128/(1+distance*0.1))
    if audio.time<3.6 then MIX.Mix_Volume(44,starting) end
    if audio.runningOn then
      local count=math.min(4,#loops)
      local pace=math.min(1,speed/10+throttle*0.15)*(count-1)
      audio.pace=(audio.pace or pace)+(pace-(audio.pace or pace))*math.min(1,dt*4)
      local loud=128*(0.8+0.2*throttle)/(1+distance*0.1)
      for index=1,count do
        local weight=math.max(0,1-math.abs(audio.pace-(index-1)))
        MIX.Mix_Volume(44+index,math.floor(loud*math.sqrt(weight)))
      end
    end
  elseif audio.on then
    for channel=44,48 do
      if MIX.Mix_Volume(channel,-1)==0 then MIX.Mix_HaltChannel(channel)
      else MIX.Mix_FadeOutChannel(channel,channel==44 and 250 or 600) end
    end
    audio.on,audio.runningOn,audio.pace=false,false,nil
  end
end

-- Get in: the starter sound, then the engine runs.
function player.startBuggyEngine()
  local car=player.buggy
  car.startTime=0
  if audioReady and soundChunks.carStart~=nil then
    MIX.Mix_Volume(32,128)
    MIX.Mix_PlayChannelTimed(32,soundChunks.carStart,0,-1)
    player.engineAudio.startOn=true
  end
end

-- Is the car (any corner or its middle) under a crusher block's footprint?
function player.buggyUnder(prop,half)
  local car=player.buggy
  local right,_,forward=player.buggyLib.axes(car)
  for _,o in ipairs({{0,0},{0.9,1.5},{-0.9,1.5},{0.9,-1.5},{-0.9,-1.5},{0,1.7},{0,-1.7}}) do
    local x=car.x+right[1]*o[1]+forward[1]*o[2]
    local z=car.z+right[3]*o[1]+forward[3]*o[2]
    if math.abs(x-prop[1])<half and math.abs(z-prop[3])<half then return true end
  end
  return false
end

-- The crusher came down on the car. INF ARMOR: it only gets squashed flat.
-- Otherwise the engine blows up and the car flies apart.
function player.crushBuggy(prop)
  local car=player.buggy
  if player.carArmor or player.noEngineExplode then
    car.flat=true
    car.squash=0.2
    car.pinnedBy=prop
    car.flatGround=player.groundAt(car.x,car.z) -- the block is still falling: not ground yet
    car.speed=0
  else
    player.explodeBuggy()
  end
end

function player.explodeBuggy()
  local car=player.buggy
  if player.netWorld.mirrored() and not player.netVehicles.applying then player.netWorld.sendAction("w:wreck|1") end
  local polys=player.buggyModel.shape(car,SDL.SDL_GetTicks()/1000,false)
  local _,up,forward=player.buggyLib.axes(car)
  local blast={car.x+up[1]*0.4-forward[1]*1.05,car.y+up[2]*0.4-forward[2]*1.05,
    car.z+up[3]*0.4-forward[3]*1.05}
  player.carWreck=player.buggyWreck.explode(polys,blast)
  car.exploded=true
  car.driving=false
  car.respawnTimer=20
  playGameSound("explosion")
  -- the blast itself: anyone right next to the engine
  local function near(x,y,z) return (x-blast[1])^2+(y-blast[2])^2+(z-blast[3])^2<3*3 end
  if not player.dead and near(player.x,player.y+0.9,player.z) then player.damage(1000) end
  if enemy.active and near(enemy.x,enemy.y,enemy.z) then player.killEnemy() end
end

-- Flying / hot pieces, the car coming back, the squashed car popping back.
function player.updateWreck(dt)
  local car=player.buggy
  if player.planeWreck then
    local lib=player.buggyWreck
    lib.update(player.planeWreck,dt,player.groundAt)
    if not player.dead and lib.hits(player.planeWreck,player.x,player.y+0.9,player.z,0.45) then
      player.damage(1000)
    end
    if enemy.active and lib.hits(player.planeWreck,enemy.x,enemy.y,enemy.z,enemy.size*0.35) then
      player.killEnemy()
    end
  end
  local state=player.carWreck
  if state then
    player.buggyWreck.update(state,dt,player.groundAt)
    local lib=player.buggyWreck
    if not player.dead and lib.hits(state,player.x,player.y+0.9,player.z,0.45) then
      player.damage(1000)
    end
    if enemy.active and lib.hits(state,enemy.x,enemy.y,enemy.z,enemy.size*0.35) then
      player.killEnemy()
    end
  end
  if car.exploded then
    car.respawnTimer=car.respawnTimer-dt
    local dx,dz=player.x-5,player.z+4
    if car.respawnTimer<=0 and dx*dx+dz*dz>3.5*3.5 and not player.netWorld.mirrored() then
      player.buggy=player.buggyLib.new(5,-4,math.pi*0.5,player.groundAt)
      player.buggy.useHeld=true
      player.carWreck=nil
    end
  end
  if car.pinnedBy then
    local still=false
    for _,cube in ipairs(cubes) do if cube==car.pinnedBy then still=true break end end
    if not still then car.pinnedBy=nil end -- block gone: drive it (still flat) to the air pump
  end
  player.updateCarPump(dt)
end

-- Air pump for the flat car: park it on the pump pad and a second hose (from
-- the side nozzle) plugs into it and blows it back up, wobbling like a
-- balloon. If you are flat too, both hoses pump at the same time.
player.airPump.carNozzle={-2.5+0.5,0.6,3.0}
function player.carPumpHose(segments)
  local car=player.buggy
  if not car.inflateTime then return nil end
  local amount=car.inflateTime/player.airPump.inflateDuration
  local _,up=player.buggyLib.axes(car)
  local height=-0.82+1.82*(car.squash or 1)
  local tx,ty,tz=car.x+up[1]*height,car.y+up[2]*height+0.05,car.z+up[3]*height
  local n=player.airPump.carNozzle
  local reach=math.min(1,amount/0.1)
  reach=1-(1-reach)^3
  local ex,ey,ez=n[1]+(tx-n[1])*reach,n[2]+(ty-n[2])*reach,n[3]+(tz-n[3])*reach
  local points={}
  for index=0,segments do
    local t=index/segments
    local sag=math.sin(t*math.pi)*0.4*reach
    points[#points+1]={n[1]+(ex-n[1])*t,n[2]+(ey-n[2])*t-sag,n[3]+(ez-n[3])*t,t}
  end
  return points
end
function player.updateCarPump(dt)
  local car=player.buggy
  local pump=player.airPump
  if not car.flat or car.pinnedBy or car.exploded then return end
  if not car.inflateTime then
    local dx,dz=car.x-pump.x,car.z-pump.z
    if dx*dx+dz*dz<1.3*1.3 and math.abs(car.speed)<2 then
      car.inflateTime=0
      playGameSound("crossbowReload") -- hose clacks on
    end
    return
  end
  car.inflateTime=car.inflateTime+dt
  car.speed=car.speed*(1-math.min(1,dt*8)) -- held still while pumping
  local amount=math.min(1,car.inflateTime/pump.inflateDuration)
  -- slow fill, then it pops up past full and wobbles back
  local fill=math.max(0,(amount-0.15)/0.85)
  local since=fill*pump.inflateDuration
  local value=fill<=0 and 0 or 1-math.exp(-since*3.2)*math.cos(since*7)
  car.squash=0.2+0.8*math.min(1.15,value)
  local hose=player.carPumpHose(10)
  if hose and amount>0.1 and amount<0.95 and math.random()<0.6 then
    local tip=hose[#hose]
    player.airPuff(tip[1],tip[2],tip[3],(math.random()-0.5)*1.5,0.6+math.random(),(math.random()-0.5)*1.5,
      0.05+math.random()*0.05,0.3+math.random()*0.2)
  end
  if amount>=1 then
    for index=1,60 do
      local a=index/60*math.pi*2
      player.airPuff(car.x+math.cos(a)*1.2,0.1,car.z+math.sin(a)*1.6,
        math.cos(a)*(5+math.random()*2),0.2+math.random()*0.4,math.sin(a)*(5+math.random()*2),
        0.07+math.random()*0.06,0.5+math.random()*0.3)
    end
    playGameSound("clang2")
    car.flat,car.squash,car.inflateTime=false,nil,nil
    player.carBannerTime=1.6
  end
end

function player.nearBuggy()
  local car=player.buggy
  if car.exploded or car.netTaken then return false end
  local dx,dz=player.x-car.x,player.z-car.z
  return dx*dx+dz*dz<=2.6*2.6
end

-- E: get in / out. Driving: W/S gas and reverse, A/D steer, SPACE brake.
function player.updateBuggy(dt,keys)
  player.updateWreck(dt)
  local car=player.buggy
  if car.exploded then player.updateEngineSound(dt) return end
  local useDown=keys[8]~=0 and not player.eTaken
  local usePressed=useDown and not car.useHeld
  car.useHeld=useDown
  if player.dead and car.driving then car.driving=false end
  if usePressed and not player.chat.open and not pauseMenu.consoleOpen then
    if car.driving then
      -- step out on the left side
      car.driving=false
      local right=player.buggyLib.axes(car)
      local x,z=car.x-right[1]*1.6,car.z-right[3]*1.6
      player.x,player.z=x,z
      player.y=supportHeight(x,z)
      player.velocityY=0
    elseif not player.dead and player.nearBuggy() and not player.nearCrushButton() then
      car.driving=true
      car.lastYaw=car.yaw
      car.lastPitch=car.pitch
      player.startBuggyEngine()
    end
  end
  -- multiplayer: someone else drives it, or the host keeps it parked
  if not car.driving and (car.netTaken or car.netParked) then player.updateEngineSound(dt) return end
  local input={brake=true} -- parked: hand brake on
  if car.driving and not player.chat.open then
    input={
      throttle=(keys[26]~=0 and 1 or 0)-(keys[22]~=0 and 1 or 0),
      steer=(keys[7]~=0 and 1 or 0)-(keys[4]~=0 and 1 or 0),
      brake=keys[44]~=0,
    }
  end
  car.throttleIn=input.throttle or 0
  if (car.fuel or 100)<=0 and input.throttle then input.throttle=0 end -- out of fuel: it only rolls
  if car.pinnedBy then input={brake=true} car.speed=0
  else player.buggyLib.update(car,dt,input,player.groundAt,player.buggyBlocked) end
  player.buggyModel.updateEngine(car,dt,input)
  player.updateEngineSound(dt)
  if car.crashed then
    car.crashed=false
    if math.abs(car.speed)>1 then playGameSound("clang") end
    car.hitSpeed=math.abs(car.speed)/0.25 -- how fast it hit (it bounced back at 1/4)
  end
  if car.driving then
    -- sit in the seat; the view turns with the car
    local sx,sy,sz=player.buggyLib.seat(car)
    local squash=car.flat and (car.squash or 0.2) or 1
    if squash~=1 then
      local _,up=player.buggyLib.axes(car)
      local drop=1.82*(1-squash)
      sx,sy,sz=sx-up[1]*drop,sy-up[2]*drop,sz-up[3]*drop
    end
    player.x,player.z=sx,sz
    player.y=sy-1.0
    player.velocityY=0
    player.grounded=true
    if not freeCamera.active then
      camera.yaw=camera.yaw+(car.yaw-(car.lastYaw or car.yaw))
      -- nose up the hill: the view tips up with the car
      camera.pitch=clamp(camera.pitch+(car.pitch-(car.lastPitch or car.pitch)),-1.45,1.45)
      camera.x,camera.y,camera.z=sx,sy,sz
    end
    car.lastYaw=car.yaw
    car.lastPitch=car.pitch
  end
end

-- Plane ----------------------------------------------------------------------
-- E near it: get in (pilot seat). S nose up, W nose down, A/D roll left/right
-- (on the ground: steer), SHIFT more power, CTRL less power, SPACE brake.
player.objLib=dofile(scriptDirectory.."weapon/engine_obj.lua")
player.planeLib=dofile(scriptDirectory.."weapon/plane.lua")

-- Physics cubes: loose cubes that fall, tumble and rest (G drops more).
player.cubePhys=dofile(scriptDirectory.."weapon/cube_physics.lua")
player.cubeColors={{214,92,78},{232,170,70},{120,186,96},{86,150,214},{170,110,200},{226,226,220}}
function player.buildCubeWall()
  -- a wall of 1000 cubes (10 x 10 x 10), resting (asleep) until something hits it
  local P=player.cubePhys
  local size=0.5
  for layer=0,9 do
    local c=player.cubeColors[layer%#player.cubeColors+1]
    for row=0,9 do
      for col=0,9 do
        P.add(-16+col*size,size*0.5+layer*size,9+row*size,size,c[1],c[2],c[3],{asleep=true})
      end
    end
  end
end
player.buildCubeWall()

-- G: drop 100 cubes in front of you (a 5 x 4 x 5 pile, spinning as it falls)
function player.dropPhysCubes(count,atX,atY,atZ,atYaw)
  local P=player.cubePhys
  local yaw=atYaw or camera.yaw
  local fx,fz=math.sin(yaw),math.cos(yaw)
  local cx,cz=(atX or player.x)+fx*5,(atZ or player.z)+fz*5
  local baseY=math.max(atY or player.y,player.groundAt(cx,cz))+3
  local size=0.5
  count=count or 100
  for index=0,count-1 do
    local col,row,layer=index%5,math.floor(index/5)%5,math.floor(index/25)
    local c=player.cubeColors[math.random(#player.cubeColors)]
    P.add(cx+(col-2)*0.62+(math.random()-0.5)*0.1,baseY+layer*0.62,cz+(row-2)*0.62+(math.random()-0.5)*0.1,size,
      c[1],c[2],c[3],{ax=math.random()-0.5,ay=math.random()-0.5,az=math.random()-0.5,angle=math.random()*6.28,
      wx=(math.random()-0.5)*4,wy=(math.random()-0.5)*4,wz=(math.random()-0.5)*4})
  end
end

-- The world's still blocks in a grid of 2 m cells (for the physics cubes)
function player.cubeStaticGrid()
  local grid={}
  for _,cube in ipairs(cubes) do
    if not cube.moving then
      local h=cube[4]*0.5
      for gx=math.floor((cube[1]-h)/2),math.floor((cube[1]+h)/2) do
        for gz=math.floor((cube[3]-h)/2),math.floor((cube[3]+h)/2) do
          local key=gx*100000+gz
          local list=grid[key]
          if not list then list={} grid[key]=list end
          list[#list+1]=cube
        end
      end
    end
  end
  return function(x,y,z,r)
    return grid[math.floor(x/2)*100000+math.floor(z/2)]
  end
end

function player.updatePhysCubes(dt,keys)
  local P=player.cubePhys
  -- (G no longer drops 100 cubes: it is the toolgun's grid snap now)
  local mirrored=player.netWorld.mirrored()
  if mirrored then return end
  local env=player.cubeEnv or {pushers={}}
  player.cubeEnv=env
  env.groundAt=env.groundAt or function(x,z) return player.hillHeight(x,z) end
  env.edge=player.worldHalf-0.5
  if not env.staticGrid or #cubes~=env.staticCount then
    env.staticGrid,env.staticCount=player.cubeStaticGrid(),#cubes
  end
  -- what pushes cubes: your body, and the car
  local pushers=env.pushers
  for k=#pushers,1,-1 do pushers[k]=nil end
  local last=env.last or {}
  env.last=last
  local function moving(name,x,y,z)
    local old=last[name]
    local vx,vy,vz=0,0,0
    if old and dt>0 then vx,vy,vz=(x-old[1])/dt,(y-old[2])/dt,(z-old[3])/dt end
    last[name]={x,y,z}
    return vx,vy,vz
  end
  if not player.dead and not player.inVehicle() then
    local vx,vy,vz=moving("player",player.x,player.y,player.z)
    local r=player.radius*0.85+0.08
    pushers[#pushers+1]={x=player.x,y=player.y+0.3+r,z=player.z,r=r,vx=vx,vy=vy*0.2,vz=vz}
    pushers[#pushers+1]={x=player.x,y=player.y+1.3,z=player.z,r=r,vx=vx,vy=vy*0.2,vz=vz}
  end
  if player.network.role=="host" then
    for _,p in ipairs(player.network.players or {}) do
      if p.id~="HOST" then
        local vx,vy,vz=moving(p.id,p.x,p.y,p.z)
        local r=player.radius*0.85+0.08
        pushers[#pushers+1]={x=p.x,y=p.y+0.3+r,z=p.z,r=r,vx=vx,vy=vy*0.2,vz=vz}
        pushers[#pushers+1]={x=p.x,y=p.y+1.3,z=p.z,r=r,vx=vx,vy=vy*0.2,vz=vz}
      end
    end
  end
  local car=player.buggy
  if car and not car.exploded and car.x then
    local vx,vy,vz=moving("car",car.x,car.y,car.z)
    local fx,fz=math.sin(car.yaw),math.cos(car.yaw)
    for _,along in ipairs({-1.4,0,1.4}) do
      pushers[#pushers+1]={x=car.x+fx*along,y=car.y+0.1,z=car.z+fz*along,r=1.05,vx=vx,vy=vy,vz=vz}
    end
  end
  P.step(dt,env)
end

function player.drawPhysHint() end -- (G dropped cubes: not any more)
player.planeModel=player.planeLib.load(scriptDirectory.."assets/model/plane.obj",player.objLib)
player.planeSpawn={x=-25,z=-30,yaw=0}
function player.newPlane()
  if not player.planeModel then return {flying=false,gone=true} end
  local spawn=player.planeSpawn
  return player.planeLib.new(player.planeModel,spawn.x,spawn.z,spawn.yaw,player.groundAt)
end
player.plane=player.newPlane()
player.planeAudio={}

function player.inVehicle()
  return player.buggy.driving or player.plane.flying or player.sandbox.seat~=nil
end

-- Sitting in a vehicle: hips on the seat cushion, body facing forward,
-- and how far the wheel / stick is pushed left-right (for the arms).
function player.sitInfo()
  if player.buggy.driving then return player.sitFor("car",player.buggy) end
  if player.plane.flying then return player.sitFor("plane",player.plane) end
  if player.sandbox.seat then return player.sandbox.sitInfo() end -- mod seat
end

-- the same for any car / plane (also another player's, in multiplayer)
function player.sitFor(kind,v)
  local car,p=v,v
  if kind=="car" then
    local right,up,forward=player.buggyLib.axes(car)
    local l={-0.38,0.36,-0.26} -- driver seat cushion (left seat), hips just above it
    local squash=car.flat and (car.squash or 0.2) or 1
    if squash~=1 then l[2]=l[2]-1.82*(1-squash) end
    return {kind="car",yaw=car.yaw,wheelTurn=(car.steer or 0)*3,R=right,U=up,F=forward,
      hip={car.x+right[1]*l[1]+up[1]*l[2]+forward[1]*l[3],
        car.y+right[2]*l[1]+up[2]*l[2]+forward[2]*l[3],
        car.z+right[3]*l[1]+up[3]*l[2]+forward[3]*l[3]}}
  elseif kind=="plane" then
    local seat=p.model.seat
    local yaw=player.planeLib.angles(p)
    return {kind="plane",yaw=yaw,R=p.R,U=p.U,F=p.F,
      hip=player.planeLib.world(p,{seat[1],seat[2]-0.62,seat[3]-0.05})}
  end
end

function player.nearPlane()
  local p=player.plane
  if p.gone or p.crashed or p.netTaken then return false end
  local dx,dz=player.x-p.x,player.z-p.z
  return dx*dx+dz*dz<=4.2*4.2 and math.abs(player.y-p.y)<3
end

-- a cube at this point? (the plane flying into blocks)
function player.solidAt(x,y,z)
  for _,cube in ipairs(cubes) do
    local half=cube[4]*0.5
    if math.abs(x-cube[1])<half and math.abs(y-cube[2])<half and math.abs(z-cube[3])<half then
      return true
    end
  end
  return false
end

function player.updatePlaneSound(dt)
  if not audioReady then return end
  local p=player.plane
  local audio=player.planeAudio
  local loops=player.planeRunLoops
  if p.flying and not p.crashed and (p.fuel or 100)>0 then
    p.soundTime=(p.soundTime or 0)+dt
    local dx,dz=camera.x-p.x,camera.z-p.z
    local distance=math.sqrt(dx*dx+dz*dz)
    if p.soundTime>3.2 and not audio.runningOn and #loops>0 then
      for index,loop in ipairs(loops) do
        MIX.Mix_Volume(38+index,0)
        MIX.Mix_PlayChannelTimed(38+index,loop.chunk,-1,-1)
      end
      MIX.Mix_FadeOutChannel(38,900) -- starting sound gives way to the running loop
      audio.runningOn=true
      audio.fade=0
    end
    if audio.runningOn then
      audio.fade=math.min(1,(audio.fade or 0)+dt/0.9)
      -- more throttle = the faster (higher) copy
      local pace=math.min(1,p.throttle*0.85+p.speed/45)*(#loops-1)
      audio.pace=(audio.pace or pace)+(pace-(audio.pace or pace))*math.min(1,dt*3)
      local loud=128*(0.6+0.4*p.throttle)*audio.fade/(1+distance*0.06)
      for index=1,#loops do
        local weight=math.max(0,1-math.abs(audio.pace-(index-1)))
        MIX.Mix_Volume(38+index,math.floor(loud*math.sqrt(weight)))
      end
    end
  elseif audio.runningOn or audio.startOn then
    for channel=38,38+#loops do
      -- a fade does nothing on a silent channel, so stop those outright
      if MIX.Mix_Volume(channel,-1)==0 then MIX.Mix_HaltChannel(channel)
      else MIX.Mix_FadeOutChannel(channel,channel==38 and 400 or 900) end
    end
    audio.runningOn,audio.startOn,audio.pace=false,false,nil
  end
end

function player.crashPlane()
  local p=player.plane
  if player.netWorld.mirrored() and not player.netVehicles.applying then player.netWorld.sendAction("w:wreck|2") end
  local polys=player.planeLib.shape(p,false)
  for _,poly in ipairs(player.planeEnginePolys(p,false)) do polys[#polys+1]=poly end
  local blast=player.planeLib.world(p,{0,p.model.gearH+0.8,1.5})
  player.planeWreck=player.buggyWreck.explode(polys,blast)
  p.crashed=true
  p.respawnTimer=20
  playGameSound("explosion")
  if p.flying then
    p.flying=false
    player.camera0Roll()
    player.damage(1000) -- the pilot goes down with it
  end
  local function near(x,y,z) return (x-blast[1])^2+(y-blast[2])^2+(z-blast[3])^2<4*4 end
  if not player.dead and near(player.x,player.y+0.9,player.z) then player.damage(1000) end
  if enemy.active and near(enemy.x,enemy.y,enemy.z) then player.killEnemy() end
end

function player.camera0Roll() camera.roll=0 end

-- ===================== Vehicle health, smoke, plane gun, fuel =====================
-- Car and plane each have health (100). Bullets, crashing into blocks and
-- hard landings hurt them. Hurt engines smoke (grey < 60%, black < 30%, fire
-- < 15%); at 0 it blows up (the car never does with INF ARMOR).
player.damagePuffs={}
player.tracers={}
player.fuelPump={x=-14,z=-18,yaw=0.6}

-- A big hall: block walls with a wide doorway (big enough for the car) and
-- a big flat roof. Built from the same blocks as the rest of the map, so you,
-- the car, the plane, bullets and the enemy all bump into it.
player.hall={x=24,z=20,cells=8,cell=2,wallLayers=2,doorCells={3,4,5}}
do
  local hall=player.hall
  local n,c=hall.cells,hall.cell
  local x0=hall.x-(n-1)*c*0.5
  local z0=hall.z-(n-1)*c*0.5
  local wall,roof={176,170,158},{128,74,56}
  local door={}
  for _,i in ipairs(hall.doorCells) do door[i]=true end
  local function add(x,y,z,col,isRoof)
    cubes[#cubes+1]={x,y,z,c,building=true,color=col,roof=isRoof}
  end
  for layer=0,hall.wallLayers-1 do
    local y=c*0.5+layer*c
    for i=0,n-1 do
      for j=0,n-1 do
        local edge=i==0 or j==0 or i==n-1 or j==n-1
        local doorway=i==0 and door[j] -- west side (toward the start)
        if edge and not doorway then add(x0+i*c,y,z0+j*c,wall) end
      end
    end
  end
  local roofY=c*0.5+hall.wallLayers*c
  for i=0,n-1 do
    for j=0,n-1 do add(x0+i*c,roofY,z0+j*c,roof,true) end
  end
  -- faces pressed against another hall block can never be seen: skip them
  -- (in drawCube's face order: -z, +z, -y, +y, -x, +x)
  local taken={}
  local function key(x,y,z) return math.floor(x*2+0.5)..","..math.floor(y*2+0.5)..","..math.floor(z*2+0.5) end
  for _,cube in ipairs(cubes) do
    if cube.building then taken[key(cube[1],cube[2],cube[3])]=true end
  end
  local dirs={{0,0,-1},{0,0,1},{0,-1,0},{0,1,0},{-1,0,0},{1,0,0}}
  for _,cube in ipairs(cubes) do
    if cube.building then
      cube.hidden={}
      for index,d in ipairs(dirs) do
        if taken[key(cube[1]+d[1]*c,cube[2]+d[2]*c,cube[3]+d[3]*c)] then cube.hidden[index]=true end
      end
    end
  end
  local half=n*c*0.5
  hall.minX,hall.maxX,hall.minZ,hall.maxZ=hall.x-half,hall.x+half,hall.z-half,hall.z+half
  hall.top=roofY+c*0.5
  cubes.buildingBox={hall.minX,hall.maxX,hall.minZ,hall.maxZ}
end

-- Small boxes you can pick up: look at one and press E, it's carried in
-- front of you; press E again to put it down (it falls and settles). They
-- are normal blocks while on the ground (stand on them, the car bumps them).
player.boxSize=0.5
do
  local wood={168,118,68}
  for _,p in ipairs({{-4.5,0.25,-6},{-5.2,0.25,-6.3},{-4.5,0.75,-6},{-5.6,0.25,-5.4},
    {21,0.25,17},{22.5,0.25,23}}) do
    cubes[#cubes+1]={p[1],p[2],p[3],player.boxSize,grab=true,color=wood}
  end
end

-- what you're looking at, close enough to pick up
function player.grabTarget()
  local o,d=player.grabRay()
  local best,bestT=nil,2.6
  for _,cube in ipairs(cubes) do
    local h=cube[4]*0.5
    local t=player.rayBox(o,d,{cube[1]-h,cube[2]-h,cube[3]-h},{cube[1]+h,cube[2]+h,cube[3]+h},bestT)
    if t and t<bestT then
      bestT=t
      best=cube.grab and cube or false -- something else (a wall) in the way: nothing
    end
  end
  return best or nil
end

function player.grabRay()
  if freeCamera.active then
    local yaw=freeCamera.playerYaw or 0
    return {player.x,player.y+1.5,player.z},{math.sin(yaw)*0.97,-0.25,math.cos(yaw)*0.97}
  end
  return {camera.x,camera.y,camera.z},{math.sin(camera.yaw)*math.cos(camera.pitch),math.sin(camera.pitch),
    math.cos(camera.yaw)*math.cos(camera.pitch)}
end

-- a block (other than this one) overlapping a box at x,y,z?
function player.boxBlocked(box,x,y,z)
  local h=box[4]*0.5
  for _,cube in ipairs(cubes) do
    if cube~=box then
      local reach=cube[4]*0.5+h-0.01
      if math.abs(x-cube[1])<reach and math.abs(y-cube[2])<reach and math.abs(z-cube[3])<reach then
        return true
      end
    end
  end
  return false
end

function player.updateGrab(dt,keys)
  local down=keys[8]~=0
  local pressed=down and not player.grabKeyHeld and not (player.eTaken and not player.heldBox)
  player.grabKeyHeld=down
  if not down then player.eTaken=nil end
  local held=player.heldBox
  if held and (player.dead or player.inVehicle()) then pressed=true end -- let go
  if pressed and not player.chat.open and not pauseMenu.consoleOpen then
    if held then
      -- put it down: back into the world, falling, with a small push forward
      local _,d=player.grabRay()
      held.vx,held.vy,held.vz=d[1]*1.2,0.3,d[3]*1.2
      held.moving=true
      cubes[#cubes+1]=held
      player.heldBox=nil
      player.eTaken=true
    elseif not player.dead and not player.inVehicle() then
      local target=player.grabTarget()
      if target then
        for index,cube in ipairs(cubes) do
          if cube==target then table.remove(cubes,index) break end
        end
        player.heldBox=target
        player.eTaken=true
        -- anything resting on it starts falling
        for _,cube in ipairs(cubes) do if cube.grab then cube.moving=true cube.vx,cube.vy,cube.vz=cube.vx or 0,cube.vy or 0,cube.vz or 0 end end
      end
    end
  end
  held=player.heldBox
  if held then
    -- carried in front of you (pulled closer if a wall is in the way)
    local o,d=player.grabRay()
    local distance=1.25
    local x,y,z
    repeat
      x,y,z=o[1]+d[1]*distance,o[2]+d[2]*distance-0.2,o[3]+d[3]*distance
      distance=distance-0.1
    until distance<0.45 or not player.boxBlocked(held,x,y,z)
    y=math.max(y,player.hillHeight(x,z)+held[4]*0.5)
    held[1],held[2],held[3]=x,y,z
  end
  -- loose boxes fall and settle
  for _,box in ipairs(cubes) do
    if box.grab and box.moving then
      local h=box[4]*0.5
      box.vx,box.vy,box.vz=box.vx or 0,(box.vy or 0)-9.8*dt,box.vz or 0
      local nx,nz=box[1]+box.vx*dt,box[3]+box.vz*dt
      if player.boxBlocked(box,nx,box[2],nz) then
        box.vx,box.vz=-box.vx*0.3,-box.vz*0.3
      else
        box[1],box[3]=nx,nz
      end
      -- floor under it: the ground, the hill, or the top of a block below it
      local floor=player.hillHeight(box[1],box[3])
      for _,cube in ipairs(cubes) do
        if cube~=box then
          local reach=cube[4]*0.5+h-0.02
          local top=cube[2]+cube[4]*0.5
          if math.abs(box[1]-cube[1])<reach and math.abs(box[3]-cube[3])<reach and top<=box[2]-h+0.06 then
            floor=math.max(floor,top)
          end
        end
      end
      local ny=box[2]+box.vy*dt
      if ny-h<=floor then
        ny=floor+h
        if box.vy<-2.5 then
          box.vy=-box.vy*0.25 -- small bounce
        else
          box.vy=0
          local slow=1-math.min(1,dt*8)
          box.vx,box.vz=box.vx*slow,box.vz*slow
          if box.vx*box.vx+box.vz*box.vz<0.01 then box.moving=false box.vx,box.vz=0,0 end
        end
      end
      box[2]=ny
    end
  end
end

function player.drawGrabHint()
  if player.dead or player.inVehicle() or freeCamera.active then return end
  if player.heldBox then
    player.hintText("PRESS E TO DROP",width*0.5-56,height*0.5+44,255,225,120)
  elseif player.grabTarget() then
    player.hintText("PRESS E TO PICK UP",width*0.5-68,height*0.5+44,255,225,120)
  end
end

-- one shadow for the whole hall (the roof's), instead of one per block
function player.drawHallShadow()
  if player.lowGraphics then return end
  local hall=player.hall
  local corners={}
  for _,x in ipairs({hall.minX,hall.maxX}) do
    for _,z in ipairs({hall.minZ,hall.maxZ}) do
      for _,y in ipairs({0,hall.top}) do
        corners[#corners+1]=player.lighting.shadowPoint(x,y,z,0.02)
      end
    end
  end
  local hull=player.lighting.groundHull(corners)
  if #hull>=3 then fillPolygon(hull,0,10,0,120) end
end

function player.hurtVehicle(which,amount)
  local ride=which=="car" and player.buggy or player.plane
  if ride.netParked and player.netWorld.mirrored() then
    -- multiplayer: the host's car / plane is the real one
    player.netWorld.sendAction(string.format("w:vhurt|%d,%.1f",which=="car" and 1 or 2,amount))
    return
  end
  if ride.netTaken then return end
  if which=="car" then
    local car=player.buggy
    if car.exploded then return end
    if player.carArmor then return end -- INF ARMOR CAR: no damage at all
    car.health=math.max(0,(car.health or 100)-amount)
    if car.health<=0 then
      -- NO ENGINE EXPLODE: it smokes and burns but never blows up
      if player.noEngineExplode then car.health=1 else player.explodeBuggy() end
    end
  else
    local p=player.plane
    if p.crashed or p.gone then return end
    p.health=math.max(0,(p.health or 100)-amount)
    if p.health<=0 then
      if player.noEngineExplode then p.health=1 else player.crashPlane() end
    end
  end
end

-- where each engine is (smoke comes out there)
function player.vehicleEngine(which)
  if which=="car" then
    local car=player.buggy
    local _,up,forward=player.buggyLib.axes(car)
    return {car.x+up[1]*0.7-forward[1]*1.05,car.y+up[2]*0.7-forward[2]*1.05,car.z+up[3]*0.7-forward[3]*1.05}
  end
  local p=player.plane
  local e=p.model.centres.Engine1
  return player.planeLib.world(p,e and {e[1],e.max[2],e[3]} or {0,p.model.gearH+1.4,-2})
end

function player.addPuff(x,y,z,kind,size,life,vx,vy,vz)
  local list=player.damagePuffs
  if #list>260 then table.remove(list,1) end
  list[#list+1]={x=x,y=y,z=z,vx=vx or (math.random()-0.5)*0.6,vy=vy or 1.2+math.random()*0.8,
    vz=vz or (math.random()-0.5)*0.6,kind=kind,size=size,life=0,max=life}
end

function player.updateVehicleDamage(dt)
  -- smoke from hurt engines
  local car,p=player.buggy,player.plane
  for _,which in ipairs({"car","plane"}) do
    local hp,alive
    if which=="car" then hp,alive=car.health or 100,not car.exploded
    else hp,alive=p.health or 100,not p.crashed and not p.gone end
    if alive and hp<60 then
      local key=which.."SmokeTimer"
      player[key]=(player[key] or 0)-dt
      if player[key]<=0 then
        player[key]=hp<15 and 0.05 or (hp<30 and 0.08 or 0.14)
        local e=player.vehicleEngine(which)
        player.addPuff(e[1],e[2],e[3],hp<30 and "black" or "smoke",0.25+math.random()*0.15,1.6+math.random())
        if hp<15 then player.addPuff(e[1],e[2]+0.1,e[3],"fire",0.22,0.45) end
      end
    end
  end
  for i=#player.damagePuffs,1,-1 do
    local f=player.damagePuffs[i]
    f.life=f.life+dt
    if f.life>=f.max then table.remove(player.damagePuffs,i)
    else
      local drag=1-math.min(1,dt*1.5)
      f.vx,f.vz=f.vx*drag,f.vz*drag
      if f.kind=="spark" then f.vy=f.vy-9.8*dt end
      f.x,f.y,f.z=f.x+f.vx*dt,f.y+f.vy*dt,f.z+f.vz*dt
    end
  end
  for i=#player.tracers,1,-1 do
    local t=player.tracers[i]
    t.life=t.life-dt
    if t.life<=0 then table.remove(player.tracers,i) end
  end
  -- crashing the car into blocks hurts it (bounce speed was 1/4 of the hit)
  if car.hitSpeed then
    if car.hitSpeed>6 then player.hurtVehicle("car",(car.hitSpeed-6)*3) end
    car.hitSpeed=nil
  end
  if p.bump then
    player.hurtVehicle("plane",(p.bump-7)*6+8)
    p.bump=nil
  end
end

function player.damagePuffList()
  local out={}
  for _,f in ipairs(player.damagePuffs) do
    local t=f.life/f.max
    local size=f.size*(1+t*2.5)
    if f.kind=="smoke" then out[#out+1]={f.x,f.y,f.z,size,150,150,150,math.floor(150*(1-t))}
    elseif f.kind=="black" then out[#out+1]={f.x,f.y,f.z,size*1.2,35,33,32,math.floor(190*(1-t))}
    elseif f.kind=="fire" then out[#out+1]={f.x,f.y,f.z,size,255,math.floor(200-150*t),40,math.floor(230*(1-t))}
    else out[#out+1]={f.x,f.y,f.z,f.size,255,230,120,math.floor(255*(1-t))} end -- spark
  end
  return out
end

-- Shot along a line: does it hit the car or the plane first (before `limit`)?
-- Returns the distance and which one. skip = the vehicle you are in.
function player.rayVehicles(o,d,limit,skip)
  local best,which=limit,nil
  local function sphere(cx,cy,cz,r,name)
    local ox,oy,oz=o[1]-cx,o[2]-cy,o[3]-cz
    local b=ox*d[1]+oy*d[2]+oz*d[3]
    local c=ox*ox+oy*oy+oz*oz-r*r
    local disc=b*b-c
    if disc<0 then return end
    local t=-b-math.sqrt(disc)
    if t>0 and t<best then best,which=t,name end
  end
  local car=player.buggy
  if skip~="car" and not car.exploded then
    local _,up=player.buggyLib.axes(car)
    sphere(car.x+up[1]*0.5,car.y+up[2]*0.5,car.z+up[3]*0.5,1.3,"car")
  end
  local p=player.plane
  if skip~="plane" and not p.crashed and not p.gone then
    local m=p.model
    for _,l in ipairs({{0,m.gearH+0.6,m.nose-0.6},{0,m.gearH+0.6,0.8},{0,m.gearH+0.6,-1.6},
      {0,m.gearH+0.6,m.tail+0.8},{-2.4,m.gearH+1,0.9},{2.4,m.gearH+1,0.9}}) do
      local w=player.planeLib.world(p,l)
      sphere(w[1],w[2],w[3],l[1]~=0 and 1.1 or 0.85,"plane")
    end
  end
  if which then return best,which end
end

-- Twin guns on the plane: hold the left mouse button while flying.
function player.updatePlaneGun(dt)
  local p=player.plane
  p.gunCooldown=math.max(0,(p.gunCooldown or 0)-dt)
  local buttons=tonumber(SDL.SDL_GetMouseState(nil,nil)) or 0
  if buttons%2~=1 or player.chat.open or p.gunCooldown>0 then return end
  p.gunCooldown=0.09
  p.gunSide=-(p.gunSide or 1)
  local m=p.model
  local o=player.planeLib.world(p,{0.3*p.gunSide,m.gearH+1.25,m.nose-0.5})
  local spread=0.008
  local d={p.F[1]+(math.random()-0.5)*spread,p.F[2]+(math.random()-0.5)*spread,p.F[3]+(math.random()-0.5)*spread}
  local l=math.sqrt(d[1]^2+d[2]^2+d[3]^2) d={d[1]/l,d[2]/l,d[3]/l}
  local limit,hit=300,nil
  if enemy.active then
    local h=enemy.size*0.5
    local t=player.rayBox(o,d,{enemy.x-h,enemy.y-h,enemy.z-h},{enemy.x+h,enemy.y+h,enemy.z+h},limit)
    if t then limit,hit=t,"enemy" end
  end
  for _,cube in ipairs(cubes) do
    local h=cube[4]*0.5
    local t=player.rayBox(o,d,{cube[1]-h,cube[2]-h,cube[3]-h},{cube[1]+h,cube[2]+h,cube[3]+h},limit)
    if t and t<limit then limit,hit=t,"block" end
  end
  local vt,vehicle=player.rayVehicles(o,d,limit,"plane")
  if vt then limit,hit=vt,vehicle end
  local pt,prop=player.sandbox.rayProp(o,d,limit)
  if pt then limit,hit=pt,prop end
  if d[2]<0 then
    local t=-o[2]/d[2]
    if t<limit then limit,hit=t,"ground" end
  end
  local e={o[1]+d[1]*limit,o[2]+d[2]*limit,o[3]+d[3]*limit}
  player.tracers[#player.tracers+1]={a=o,b=e,life=0.07}
  playGameSound("pistol")
  if hit=="enemy" then
    enemy.health=math.max(0,enemy.health-15)
    enemy.flashTime=0.12
    player.spawnBlood(e[1],e[2],e[3],8,2.5,d[1],d[3])
    if enemy.health<=0 then player.killEnemy() end
  elseif hit=="car" then
    player.hurtVehicle("car",4)
  elseif type(hit)=="table" then
    player.sandbox.shoot(hit,o,d,limit,6) -- a mod prop
  end
  if hit and hit~="enemy" then
    for _=1,3 do
      player.addPuff(e[1],e[2]+0.05,e[3],"spark",0.06,0.3,(math.random()-0.5)*4,2+math.random()*3,(math.random()-0.5)*4)
    end
    if hit=="ground" then player.addPuff(e[1],e[2]+0.1,e[3],"smoke",0.18,0.6) end
  end
end

-- Fuel ------------------------------------------------------------------------
-- The car burns fuel while the engine runs (full throttle: about 4 minutes a
-- tank). Empty: the car can only roll. Park next to the fuel pump to fill up.
function player.updateFuel(dt)
  local car,p,pump=player.buggy,player.plane,player.fuelPump
  if player.fuelEnabled==false then -- FUEL unticked: tanks never run dry
    car.fuel,p.fuel,player.refueling=100,100,nil
    return
  end
  car.fuel=car.fuel or 100
  p.fuel=p.fuel or 100
  if car.driving and car.engineOn and car.fuel>0 then
    car.fuel=math.max(0,car.fuel-(0.1+0.35*math.abs(car.throttleIn or 0))*dt)
  end
  player.refueling=nil
  local function near(x,z,speed)
    local dx,dz=x-pump.x,z-pump.z
    return dx*dx+dz*dz<4.5*4.5 and math.abs(speed)<1
  end
  if not car.exploded and car.fuel<100 and near(car.x,car.z,car.speed) then
    car.fuel=math.min(100,car.fuel+25*dt) player.refueling="car"
  end
  if not p.crashed and not p.gone and p.onGround and p.fuel<100 and near(p.x,p.z,p.speed) then
    p.fuel=math.min(100,p.fuel+25*dt) player.refueling="plane"
  end
end

-- the fuel pump: a red box with a white top, a dial and a black hose
function player.drawFuelPump()
  local pump=player.fuelPump
  local c,s2=math.cos(pump.yaw),math.sin(pump.yaw)
  local sun=player.lighting.sun
  local faces={}
  local function box(cx,cy,cz,hx,hy,hz,col)
    local function w(x,y,z) return {pump.x+(cx+x)*c+(cz+z)*s2,cy+y,pump.z-(cx+x)*s2+(cz+z)*c} end
    local list={
      {{w(-hx,-hy,hz),w(hx,-hy,hz),w(hx,hy,hz),w(-hx,hy,hz)},{s2,0,c}},
      {{w(hx,-hy,-hz),w(-hx,-hy,-hz),w(-hx,hy,-hz),w(hx,hy,-hz)},{-s2,0,-c}},
      {{w(hx,-hy,hz),w(hx,-hy,-hz),w(hx,hy,-hz),w(hx,hy,hz)},{c,0,-s2}},
      {{w(-hx,-hy,-hz),w(-hx,-hy,hz),w(-hx,hy,hz),w(-hx,hy,-hz)},{-c,0,s2}},
      {{w(-hx,hy,hz),w(hx,hy,hz),w(hx,hy,-hz),w(-hx,hy,-hz)},{0,1,0}},
    }
    for _,f in ipairs(list) do
      local p1,n=f[1][1],f[2]
      if n[1]*(camera.x-p1[1])+n[2]*(camera.y-p1[2])+n[3]*(camera.z-p1[3])>0 then
        local depth=0
        for _,q in ipairs(f[1]) do depth=depth+select(3,rotatePoint(q[1],q[2],q[3])) end
        local light=0.6+0.4*math.max(0,n[1]*sun[1]+n[2]*sun[2]+n[3]*sun[3])
        faces[#faces+1]={pts=f[1],depth=depth/4,r=col[1]*light,g=col[2]*light,b=col[3]*light}
      end
    end
  end
  box(0,0.1,0,0.55,0.1,0.4,{90,90,95})        -- base
  box(0,0.95,0,0.42,0.75,0.3,{200,40,35})      -- body
  box(0,1.8,0,0.46,0.1,0.34,{235,235,230})     -- white top
  box(0,1.25,0.31,0.26,0.18,0.02,{235,235,230}) -- dial face
  box(0.48,1.0,0,0.06,0.25,0.08,{30,30,32})    -- nozzle holder
  player.sortFar(faces)
  for _,f in ipairs(faces) do fillPolygon(f.pts,math.floor(f.r),math.floor(f.g),math.floor(f.b)) end
  local function w(x,y,z) return {pump.x+x*c+z*s2,y,pump.z-x*s2+z*c} end
  line3D(w(0.5,1.2,0),w(0.7,0.4,0.2),25,25,25)
  line3D(w(0.7,0.4,0.2),w(0.55,0.75,0.05),25,25,25)
end

-- Parachute (pause menu checkbox turns it on/off). Falling: press E and it
-- opens; you float down slowly and can steer with WASD. Closes on landing.
player.parachuteEnabled=true

-- Pause menu checkboxes (single player and multiplayer). Each one is saved
-- in player_settings.txt so it stays the way you left it.
player.options={
  {key="parachute",label="PARACHUTE",flag="parachuteEnabled",default=true},
  {key="fuel",label="FUEL",flag="fuelEnabled",default=true},
  {key="noExplode",label="NO ENGINE EXPLODE",flag="noEngineExplode",default=false},
  {key="infHealth",label="INF HEALTH",flag="infiniteHealth",default=false},
  {key="carArmor",label="INF ARMOR CAR",flag="carArmor",default=false},
  -- (weapon/controller.lua: held like a pistol, point to aim, swing to fire)
  {key="padGun",label="CONTROLLER GUN MODE",flag="controllerGun",default=false},
}
function player.loadOptions()
  local saved=player.serverList.settings or {}
  for _,option in ipairs(player.options) do
    local value=saved[option.key]
    if value=="1" then player[option.flag]=true
    elseif value=="0" then player[option.flag]=false
    else player[option.flag]=option.default end
  end
end
function player.setOption(key,on)
  if player.deathmatch and player.deathmatch.active() and (key=="infHealth" or key=="carArmor") then
    player.sandbox.netSay("CHEATS ARE OFF IN DEATHMATCH")
    return
  end
  for _,option in ipairs(player.options) do
    if option.key==key then
      player[option.flag]=on and true or false
      local saved=player.serverList.settings
      if saved then
        saved[key]=on and "1" or "0"
        player.serverList.saveSettings()
      end
    end
  end
end
player.loadOptions()
function player.landedHard(speed)
  if player.parachute then player.parachute=nil return end -- soft landing
  -- big falls hurt: nothing under ~9 m, dead from ~25 m
  if speed>18 and not player.dead and not player.inVehicle() then
    player.damage(math.floor((speed-18)*9))
  end
end

-- Crossbow glass: hold right click to zoom in (only the crossbow has it).
-- Left click still shoots. The view narrows (fov) and the glass circle is
-- drawn instead of the crossbow and arms.
player.baseFov=fov
player.scopeAmount=0
function player.rightButtonDown()
  return math.floor((tonumber(SDL.SDL_GetMouseState(nil,nil)) or 0)/4)%2==1
end

function player.scopeWanted()
  if weapon.mode~="crossbow" or not weapon.equipped or player.dead or freeCamera.active or
    player.inVehicle() or pauseMenu.open or pauseMenu.consoleOpen or player.menu.open or
    crossbowBow.state=="reloading" then
    return false
  end
  local buttons=tonumber(SDL.SDL_GetMouseState(nil,nil)) or 0
  local rightDown=math.floor(buttons/4)%2==1
  return rightDown and not player.weaponMenu.busy(rightDown)
end

function player.updateScope(dt)
  local cfg=weaponAnimation.crossbow.scope or {}
  local target=player.scopeWanted() and 1 or 0
  local a=player.scopeAmount
  local step=dt*(cfg.speed or 7)
  a=a<target and math.min(target,a+step) or math.max(target,a-step)
  player.scopeAmount=a
  local zoom=1+((cfg.zoom or 4)-1)*a*a*(3-2*a)
  fov=2*math.atan(math.tan(player.baseFov*0.5)/zoom)
  player.scopeLook=1/zoom
end

-- looking through the glass (crossbow and arms hidden)
function player.scoped()
  return player.scopeAmount>0.6
end

function player.drawScope()
  local cfg=weaponAnimation.crossbow.scope or {}
  local cx,cy=width*0.5,height*0.5
  local r=height*(cfg.radius or 0.46)
  local far=width+height
  local segments=48
  for i=0,segments-1 do
    local a1,a2=2*math.pi*i/segments,2*math.pi*(i+1)/segments
    local c1,s1,c2,s2=math.cos(a1),math.sin(a1),math.cos(a2),math.sin(a2)
    fillProjectedPolygon({{cx+c1*r,cy+s1*r},{cx+c2*r,cy+s2*r},{cx+c2*far,cy+s2*far},{cx+c1*far,cy+s1*far}},0,0,0)
  end
  -- glass rim
  color(40,40,40)
  for i=0,segments-1 do
    local a1,a2=2*math.pi*i/segments,2*math.pi*(i+1)/segments
    for k=0,3 do
      local rr=r-k
      line(cx+math.cos(a1)*rr,cy+math.sin(a1)*rr,cx+math.cos(a2)*rr,cy+math.sin(a2)*rr)
    end
  end
  -- thin cross lines and a centre dot
  color(10,10,10)
  rect(math.floor(cx-r),math.floor(cy),math.floor(r*2),1)
  rect(math.floor(cx),math.floor(cy-r),1,math.floor(r*2))
  color(220,40,30)
  rect(math.floor(cx)-1,math.floor(cy)-1,3,3)
end

function player.updateParachute(dt,keys)
  local useDown=keys[8]~=0 and not player.eTaken
  local pressed=useDown and not player.parachuteUseHeld
  player.parachuteUseHeld=useDown
  if player.dead or player.inVehicle() or player.grounded then
    player.parachute=nil
    return
  end
  if pressed and player.parachuteEnabled and not player.parachute and player.velocityY<-2 and
    not player.chat.open and not pauseMenu.consoleOpen then
    player.parachute={open=0}
    playGameSound("crossbowReload") -- whoomp
  end
  if player.parachute then
    player.parachute.open=math.min(1,player.parachute.open+dt*2.5)
  end
end

function player.drawParachuteHint()
  if player.dead or player.inVehicle() or player.grounded or player.parachute or
    not player.parachuteEnabled or player.velocityY>-6 then return end
  drawDebugText("E  OPEN PARACHUTE",width*0.5-68,height*0.62,255,235,150)
end

-- the canopy: a dome of red and white panels with lines down to you
function player.drawParachute()
  local chute=player.parachute
  local open=chute.open
  local cx,cy,cz=player.x,player.y+1.8+2.4*open,player.z
  local radius=0.6+1.9*open
  local segments,rings=10,3
  local lighting=player.lighting
  local sun=lighting.sun
  local function point(a,ring)
    local e=ring/rings*math.pi*0.42 -- dome: 0 = top
    local h=math.sin(e)*radius
    return {cx+math.cos(a)*h,cy+math.cos(e)*radius*0.55-radius*0.2,cz+math.sin(a)*h}
  end
  local faces={}
  for i=0,segments-1 do
    local a0,a1=i/segments*math.pi*2,(i+1)/segments*math.pi*2
    for ring=0,rings-1 do
      local p1,p2,p3,p4=point(a0,ring),point(a1,ring),point(a1,ring+1),point(a0,ring+1)
      local mid={(p1[1]+p3[1])*0.5,(p1[2]+p3[2])*0.5,(p1[3]+p3[3])*0.5}
      local _,_,depth=rotatePoint(mid[1],mid[2],mid[3])
      local nx,ny,nz=mid[1]-cx,mid[2]-(cy-radius*0.6),mid[3]-cz
      local l=math.sqrt(nx*nx+ny*ny+nz*nz)+1e-6
      local shade=0.55+0.45*math.max(0,(nx*sun[1]+ny*sun[2]+nz*sun[3])/l)
      local red=i%2==0
      faces[#faces+1]={pts={p1,p2,p3,p4},depth=depth,
        r=math.floor((red and 210 or 235)*shade),g=math.floor((red and 50 or 235)*shade),
        b=math.floor((red and 45 or 230)*shade)}
    end
  end
  player.sortFar(faces)
  -- lines from the rim to your shoulders
  for i=0,segments-1,2 do
    local rim=point(i/segments*math.pi*2,rings)
    line3D(rim,{player.x,player.y+1.5,player.z},60,55,50)
  end
  for _,f in ipairs(faces) do fillPolygon(f.pts,f.r,f.g,f.b) end
end

-- A spinning propeller hurts whoever walks into it (player or enemy).
function player.propellerHits(dt)
  local p=player.plane
  local lib=player.planeLib
  p.hurtPlayer=math.max(0,(p.hurtPlayer or 0)-dt)
  p.hurtEnemy=math.max(0,(p.hurtEnemy or 0)-dt)
  if p.propSpeed<5 then return end -- stopped or barely turning: safe
  local m=p.model
  local c=lib.world(p,m.propCentre)
  local F=p.F
  local function inDisc(x,y,z,r)
    local dx,dy,dz=x-c[1],y-c[2],z-c[3]
    local along=dx*F[1]+dy*F[2]+dz*F[3]
    if math.abs(along)>0.35+r then return false end
    local rx,ry,rz=dx-along*F[1],dy-along*F[2],dz-along*F[3]
    return rx*rx+ry*ry+rz*rz<(m.propRadius+r)^2
  end
  local damage=math.floor(12+p.propSpeed*0.8) -- faster prop, bigger cut
  if not p.flying and not player.dead and p.hurtPlayer<=0 then
    for _,h in ipairs({0.4,0.9,1.5}) do
      if inDisc(player.x,player.y+h,player.z,0.35) then
        p.hurtPlayer=0.35
        player.damage(damage)
        playGameSound("knifeSlice")
        break
      end
    end
  end
  if enemy.active and p.hurtEnemy<=0 then
    for _,h in ipairs({-0.5,0,0.5}) do
      if inDisc(enemy.x,enemy.y+h,enemy.z,0.4) then
        p.hurtEnemy=0.35
        enemy.health=math.max(0,enemy.health-damage)
        enemy.flashTime=0.12
        playGameSound("knifeSlice")
        player.spawnBlood(enemy.x,enemy.y+h,enemy.z,14,2.5,F[1],F[3])
        if enemy.health<=0 then player.killEnemy() end
        break
      end
    end
  end
end

function player.updatePlane(dt,keys)
  local p=player.plane
  if p.gone then return end
  if p.crashed then
    p.respawnTimer=p.respawnTimer-dt
    local spawn=player.planeSpawn
    local dx,dz=player.x-spawn.x,player.z-spawn.z
    if p.respawnTimer<=0 and dx*dx+dz*dz>6*6 and not player.netWorld.mirrored() then
      player.plane=player.newPlane()
      player.plane.useHeld=true
      player.planeWreck=nil
    end
    player.updatePlaneSound(dt)
    return
  end
  local useDown=keys[8]~=0 and not player.eTaken
  local usePressed=useDown and not p.useHeld
  p.useHeld=useDown
  if player.dead and p.flying then p.flying=false player.camera0Roll() end
  if usePressed and not player.chat.open and not pauseMenu.consoleOpen then
    if p.flying then
      -- climb out on the left side (in the air: you jump out and fall)
      p.flying=false
      player.camera0Roll()
      local w=player.planeLib.world(p,{-2.2,0,0.4})
      player.x,player.z=w[1],w[3]
      player.y=p.onGround and supportHeight(w[1],w[3]) or math.max(supportHeight(w[1],w[3]),p.y)
      player.velocityY=0
      p.speed=p.onGround and p.speed or p.speed
    elseif not player.dead and not player.buggy.driving and player.nearPlane() and
      not player.nearBuggy() and not player.nearCrushButton() then
      p.flying=true
      p.soundTime=0
      local yaw,pitch=player.planeLib.angles(p)
      p.lastYaw,p.lastPitch=yaw,pitch
      camera.yaw,camera.pitch=yaw,0
      if audioReady and soundChunks.planeStart~=nil then
        MIX.Mix_Volume(38,110)
        MIX.Mix_PlayChannelTimed(38,soundChunks.planeStart,0,-1)
        player.planeAudio.startOn=true
      end
    end
  end
  if not p.flying and (p.netTaken or p.netParked) then player.updatePlaneSound(dt) return end
  local input={}
  if p.flying and not player.chat.open then
    input={
      pitch=(keys[22]~=0 and 1 or 0)-(keys[26]~=0 and 1 or 0),    -- S up, W down
      roll=(keys[7]~=0 and 1 or 0)-(keys[4]~=0 and 1 or 0),      -- D right, A left
      throttle=((keys[225]~=0 or keys[229]~=0) and 1 or 0)-((keys[224]~=0 or keys[228]~=0) and 1 or 0),
    }
  end
  p.stickRoll=(p.stickRoll or 0)+((input.roll or 0)-(p.stickRoll or 0))*math.min(1,dt*8) -- for the arms
  local result=player.planeLib.update(p,dt,input,player.groundAt,player.solidAt)
  if result=="crash" then player.crashPlane() player.updatePlaneSound(dt) return end
  player.propellerHits(dt)
  if p.flying and not player.dead then player.updatePlaneGun(dt) end
  if p.flying then
    local seat=player.planeLib.seat(p)
    player.x,player.z=seat[1],seat[3]
    player.y=seat[2]-1.0
    player.velocityY=0
    player.grounded=true
    local yaw,pitch,roll=player.planeLib.angles(p)
    if not freeCamera.active then
      camera.yaw=camera.yaw+(yaw-(p.lastYaw or yaw))
      camera.pitch=clamp(camera.pitch+(pitch-(p.lastPitch or pitch)),-1.45,1.45)
      camera.x,camera.y,camera.z=seat[1],seat[2],seat[3]
      camera.roll=roll
    else
      camera.roll=0
    end
    p.lastYaw,p.lastPitch=yaw,pitch
  end
  player.updatePlaneSound(dt)
end

-- Multiplayer: the car / plane we sit in, as text for the network
-- (multiplayer.lua parseVehicle reads it back).
function player.vehicleText()
  local car,p=player.buggy,player.plane
  if player.dead then return "-" end
  if car.driving then
    return string.format("c,%.2f,%.2f,%.2f,%.3f,%.3f,%.3f,%.2f,%d",car.x,car.y,car.z,
      car.yaw,car.pitch or 0,car.roll or 0,car.steer or 0,math.floor(car.rpm or 900))
  elseif p.flying and not p.crashed then
    return string.format("p,%.2f,%.2f,%.2f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.2f,%.2f",p.x,p.y,p.z,
      p.F[1],p.F[2],p.F[3],p.U[1],p.U[2],p.U[3],p.prop or 0,p.throttle or 0)
  end
  return "-"
end

-- Another player's car / plane: a copy of our own model moved to where
-- they say it is, with them sitting in it. nil = they're on foot.
function player.remoteVehicle(remote)
  local data=(player.network.vehicles or {})[remote.id]
  player.remoteRides=player.remoteRides or {}
  local ride=player.remoteRides[remote.id]
  if not data then player.remoteRides[remote.id]=nil return nil end
  if not ride or ride.kind~=data.kind then
    local v
    if data.kind=="car" then v=player.buggyLib.new(data.x,data.z,data.yaw,player.groundAt)
    else v=player.planeLib.new(player.planeModel,data.x,data.z,0,player.groundAt) end
    ride={kind=data.kind,vehicle=v,rider={}}
    player.remoteRides[remote.id]=ride
  end
  local v=ride.vehicle
  v.x,v.y,v.z=data.x,data.y,data.z
  if data.kind=="car" then
    v.yaw,v.pitch,v.roll,v.steer,v.rpm=data.yaw,data.pitch,data.roll,data.steer,data.rpm
    v.driving,v.engineOn,v.runTime=true,true,9
  else
    local F,U=data.F,data.U
    local fl=math.sqrt(F[1]^2+F[2]^2+F[3]^2)
    local ul=math.sqrt(U[1]^2+U[2]^2+U[3]^2)
    if fl>0.01 and ul>0.01 then
      F={F[1]/fl,F[2]/fl,F[3]/fl} U={U[1]/ul,U[2]/ul,U[3]/ul}
      -- right = up x forward (left-handed engine: same as plane.lua)
      local R={U[2]*F[3]-U[3]*F[2],U[3]*F[1]-U[1]*F[3],U[1]*F[2]-U[2]*F[1]}
      v.F,v.U,v.R=F,U,R
    end
    v.prop,v.throttle,v.flying=data.prop,data.throttle,true
  end
  ride.x,ride.y,ride.z=v.x,v.y,v.z
  -- the rider: their body, seated (no weapon in a vehicle)
  local r=ride.rider
  r.id,r.height,r.weapon=remote.id,1.8,"none"
  r.x,r.y,r.z,r.yaw=remote.x,remote.y,remote.z,remote.yaw
  r.sit=player.sitFor(data.kind,v)
  ride.sit=r.sit
  return ride
end

-- The driver / pilot sitting in this vehicle: drawn among the vehicle's own
-- parts at the depth of the hips, so the seat back behind them is drawn
-- first and the dashboard / sides in front cover the legs.
function player.seatedDriver(vehicle)
  if type(vehicle)=="table" then -- another player sitting in their vehicle
    local _,_,depth=rotatePoint(vehicle.sit.hip[1],vehicle.sit.hip[2]+0.25,vehicle.sit.hip[3])
    return {depth=depth,drawn=false,state=vehicle}
  end
  if player.dead or player.aliveRagdoll then return nil end
  if not ((vehicle=="car" and player.buggy.driving) or (vehicle=="plane" and player.plane.flying)) then
    return nil
  end
  local sit=player.sitInfo()
  local _,_,depth=rotatePoint(sit.hip[1],sit.hip[2]+0.25,sit.hip[3])
  return {depth=depth,drawn=false}
end

-- The plane's engine: the car's engine drawn where the plane model has its
-- engine (the same engine, a bit bigger), running while it flies.
function player.planeEnginePolys(p,far)
  local bm,blk=player.buggyModel,p.model.engineBlock
  local mesh=bm.engineMesh
  if not (blk and mesh and mesh.block and bm.engineBlockMid) then return {} end
  local m=p.model
  m.engineScale=m.engineScale or (blk.max[1]-blk.min[1])/math.max(1e-6,mesh.block.max[1]-mesh.block.min[1])
  p.engineLook=p.engineLook or {}
  local a=player.planeLib.world(p,{blk[1],blk[2],blk[3]})
  local on=p.flying and not p.crashed and (p.fuel or 100)>0
  return player.looseEngine(p.engineLook,p.R,p.U,p.F,m.engineScale,bm.engineBlockMid,a[1],a[2],a[3],
    on and true or false,p.throttle or 0,far)
end

function player.drawPlane(p,rider)
  p=p or player.plane
  local lib=player.planeLib
  local lighting=player.lighting
  -- shadow: the outline of the wings and body, along the sun
  local m=p.model
  local half=m.span*0.5
  local outline={{-half,m.gearH+2.6,0.3},{half,m.gearH+2.6,0.3},{-half,m.gearH+2.6,2.0},{half,m.gearH+2.6,2.0},
    {0,m.gearH,m.nose},{0,m.gearH,m.tail},{-0.6,m.gearH,m.tail},{0.6,m.gearH,m.tail}}
  local ground={}
  for i,l in ipairs(outline) do
    local w=lib.world(p,l)
    local g=player.groundAt(w[1],w[3])
    local sp=lighting.shadowPoint(w[1],w[2],w[3],g)
    sp[2]=player.groundAt(sp[1],sp[3])+0.03
    ground[i]=sp
  end
  local hull=lighting.groundHull(ground)
  local height=p.y-player.groundAt(p.x,p.z)
  if #hull>=3 and height<40 and not player.lowGraphics then fillPolygon(hull,0,10,0,math.floor(90*(1-height/40))) end
  local dx,dz=p.x-camera.x,p.z-camera.z
  local farPlane=not p.flying and dx*dx+dz*dz>30*30
  -- standing still: its shape is the same as last frame, so keep it
  -- (one kept shape for near and one for far, like the buggy)
  p.shapeCache=p.shapeCache or {}
  local cache=p.shapeCache[farPlane and 2 or 1] or {}
  p.shapeCache[farPlane and 2 or 1]=cache
  local key=string.format("%.4f,%.4f,%.4f,%.5f,%.5f,%.5f,%.5f,%.5f,%.5f,%.5f,%.5f,%.5f,%s",
    p.x,p.y,p.z,p.R[1],p.R[2],p.R[3],p.U[1],p.U[2],p.U[3],p.F[1],p.F[2],p.F[3],tostring(p.prop))
  if cache.key~=key then cache.key,cache.polys=key,lib.shape(p,farPlane) end
  local polys={}
  for i,poly in ipairs(cache.polys) do polys[i]=poly end
  for _,poly in ipairs(player.planeEnginePolys(p,farPlane or player.lowGraphics or player.viewRect~=nil)) do
    polys[#polys+1]=poly
  end
  local visible={}
  for _,poly in ipairs(polys) do
    local p1,n=poly.points[1],poly.normal
    if poly.noCull or n[1]*(camera.x-p1[1])+n[2]*(camera.y-p1[2])+n[3]*(camera.z-p1[3])>0 then
      local depth=0
      for _,q in ipairs(poly.points) do depth=depth+select(3,rotatePoint(q[1],q[2],q[3])) end
      poly.depth=depth/#poly.points
      visible[#visible+1]=poly
    end
  end
  player.sortFar(visible)
  local light,sun=player.buggyModel.light,lighting.sun
  local driver=player.seatedDriver(rider or "plane")
  for _,poly in ipairs(visible) do
    if driver and not driver.drawn and poly.depth<driver.depth then
      driver.drawn=true
      drawRiggedPlayerCharacter(driver.state)
    end
    light(poly,sun,camera.x,camera.y,camera.z)
    fillPolygon(poly.points,math.floor(poly.r),math.floor(poly.g),math.floor(poly.b),
      poly.smoke and math.floor(poly.smoke*170) or nil)
  end
  if driver and not driver.drawn then drawRiggedPlayerCharacter(driver.state) end
end

function player.drawPlaneHint()
  local p=player.plane
  if p.gone then return end
  if p.flying then
    drawDebugText("S UP  W DOWN  A/D LEFT/RIGHT  SHIFT/CTRL POWER  LOW POWER+S SLOW DOWN  E GET OUT",
      width*0.5-312,height-58,230,230,200)
    local ground=player.groundAt(p.x,p.z)
    drawDebugText(string.format("%d KM/H   HEIGHT %d M   POWER %d%%   HP %d%%   FUEL %d%%%s",
      math.floor(p.speed*3.6+0.5),math.floor(p.y-ground+0.5),math.floor(p.throttle*100+0.5),
      math.ceil(p.health or 100),math.ceil(p.fuel or 100),
      (p.fuel or 100)<=0 and "   NO FUEL - GLIDE!" or ((not p.engineOn) and "   STARTING..." or
      ((p.lift or 0)<0.5 and not p.onGround and "   STALL!" or ""))),
      width*0.5-220,height-40,255,220,120)
    drawDebugText("LEFT CLICK SHOOT",width*0.5-60,height-74,230,230,200)
    if player.refueling=="plane" then drawDebugText("REFUELING...",width*0.5-48,height*0.5+84,140,230,160) end
    local barX,barY,barW=width*0.5-100,height-24,200
    color(30,30,34)
    rect(barX,barY,barW,8)
    color(80,190,240)
    rect(barX,barY,math.floor(barW*p.throttle),8)
    if p.onGround and p.engineOn and p.throttle<0.05 then
      drawDebugText("HOLD SHIFT FOR POWER, THEN S TO TAKE OFF",width*0.5-156,height*0.5+64,140,210,255)
    end
  elseif not player.dead and not player.buggy.driving and player.nearPlane() and not player.nearBuggy() then
    player.hintText("PRESS E TO FLY",width*0.5-44,height*0.5+28,255,225,120)
  end
end

-- One flying / lying piece of the blown-up car. Hot metal glows orange.
function player.drawWreckPiece(piece)
  local polys=player.buggyWreck.piecePolys(piece)
  local visible={}
  for _,poly in ipairs(polys) do
    local p1,n=poly.points[1],poly.normal
    if poly.noCull or n[1]*(camera.x-p1[1])+n[2]*(camera.y-p1[2])+n[3]*(camera.z-p1[3])>0 then
      local depth=0
      for _,q in ipairs(poly.points) do depth=depth+select(3,rotatePoint(q[1],q[2],q[3])) end
      poly.depth=depth/#poly.points
      visible[#visible+1]=poly
    end
  end
  player.sortFar(visible)
  local light,sun=player.buggyModel.light,player.lighting.sun
  local glow=piece.heat*piece.heat
  for _,poly in ipairs(visible) do
    light(poly,sun,camera.x,camera.y,camera.z)
    local r=poly.r*0.55+(255-poly.r*0.55)*glow
    local g=poly.g*0.5+(120-poly.g*0.5)*glow
    local b=poly.b*0.5*(1-glow)+20*glow
    fillPolygon(poly.points,math.floor(math.max(0,math.min(255,r))),
      math.floor(math.max(0,math.min(255,g))),math.floor(math.max(0,math.min(255,b))))
  end
end

-- Fireball and smoke of the engine blast: round puffs facing the camera.
function player.drawWreckFire()
  local puffs={}
  for _,wreck in ipairs({player.carWreck or false,player.planeWreck or false}) do
    if wreck then
      for _,puff in ipairs(player.buggyWreck.puffs(wreck)) do puffs[#puffs+1]=puff end
    end
  end
  for _,puff in ipairs(player.damagePuffList()) do puffs[#puffs+1]=puff end
  for _,t in ipairs(player.tracers) do line3D(t.a,t.b,255,230,140) end -- bullet streaks
  if #puffs==0 then return end
  for _,puff in ipairs(puffs) do puff.depth=select(3,rotatePoint(puff[1],puff[2],puff[3])) end
  player.sortFar(puffs)
  local cy,sy=math.cos(camera.yaw),math.sin(camera.yaw)
  local cp,sp=math.cos(camera.pitch),math.sin(camera.pitch)
  local right={cy,0,-sy}
  local up={-sy*sp,cp,-cy*sp}
  for _,puff in ipairs(puffs) do
    local pts={}
    for i=0,9 do
      local a=i/10*math.pi*2
      local ca,sa=math.cos(a)*puff[4],math.sin(a)*puff[4]
      pts[#pts+1]={puff[1]+right[1]*ca+up[1]*sa,puff[2]+right[2]*ca+up[2]*sa,puff[3]+right[3]*ca+up[3]*sa}
    end
    fillPolygon(pts,puff[5],puff[6],puff[7],puff[8])
  end
end

-- The buggy: its sides that face the camera, far ones first.
function player.drawBuggy(car,rider)
  car=car or player.buggy
  local lighting=player.lighting
  local sun=lighting.sun
  -- shadow on the ground (along the sun), under the body and each tyre
  for _,shape in ipairs((car.flat or player.lowGraphics) and {} or player.buggyModel.shadowShapes(car)) do
    local ground={}
    for i,pt in ipairs(shape.points) do
      local g=player.groundAt(pt[1],pt[3])
      local sp=lighting.shadowPoint(pt[1],pt[2],pt[3],g)
      sp[2]=player.groundAt(sp[1],sp[3])+0.03
      ground[i]=sp
    end
    local hull=lighting.groundHull(ground)
    if #hull>=3 then fillPolygon(hull,0,10,0,shape.strength) end
  end
  local dx,dz=car.x-camera.x,car.z-camera.z
  -- (seen through a portal: the small half-size view needs no fine details)
  local far=player.lowGraphics or player.viewRect~=nil or (not car.driving and dx*dx+dz*dz>14*14)
  local squash=car.flat and (car.squash or 0.2) or 1
  -- parked and quiet: its shape is the same as last frame, so keep it
  -- (building the 1800 pieces again every frame is slow)
  local polys
  local still=not car.engineOn and (car.rpm or 0)<1 and #(car.smoke or {})==0 and
    (car.backfire or 0)<=0 and squash==1
  local key
  -- one kept shape for near and one for far: the view through a portal can
  -- want the other one in the same frame, and they must not replace each other
  car.shapeCache=car.shapeCache or {}
  local cache=car.shapeCache[far and 2 or 1] or {}
  car.shapeCache[far and 2 or 1]=cache
  if still then
    local parts={car.x,car.y,car.z,car.yaw,car.pitch,car.roll,car.steer or 0,car.spin or 0,
      car.engineAngle or 0,far and 1 or 0}
    for _,wheel in ipairs(car.wheels) do parts[#parts+1]=wheel.drop end
    key=table.concat(parts,",")
    if cache.key==key then polys=cache.polys end
  end
  if not polys then
    polys=player.buggyModel.shape(car,SDL.SDL_GetTicks()/1000,far)
    cache.key,cache.polys=key,key and polys or nil
  end
  if squash~=1 then
    local _,up=player.buggyLib.axes(car)
    local bx,by,bz=car.x-up[1]*0.82,car.y-up[2]*0.82,car.z-up[3]*0.82 -- bottom of the tyres
    local keep=1-squash
    for _,poly in ipairs(polys) do
      for _,q in ipairs(poly.points) do
        local h=(q[1]-bx)*up[1]+(q[2]-by)*up[2]+(q[3]-bz)*up[3]
        q[1],q[2],q[3]=q[1]-up[1]*h*keep,q[2]-up[2]*h*keep,q[3]-up[3]*h*keep
      end
    end
  end
  local visible={}
  for _,poly in ipairs(polys) do
    local p1,n=poly.points[1],poly.normal
    if poly.noCull or n[1]*(camera.x-p1[1])+n[2]*(camera.y-p1[2])+n[3]*(camera.z-p1[3])>0 then
      local depth=0
      for _,point in ipairs(poly.points) do
        local _,_,z=rotatePoint(point[1],point[2],point[3])
        depth=depth+z
      end
      poly.depth=depth/#poly.points
      visible[#visible+1]=poly
    end
  end
  player.sortFar(visible)
  -- big flat panels: the floor goes under everything when seen from above;
  -- the roof goes over everything when seen from above, under it otherwise
  local _,up=player.buggyLib.axes(car)
  local camH=(camera.x-car.x)*up[1]+(camera.y-car.y)*up[2]+(camera.z-car.z)*up[3]
  local under,first,middle,last={},{},{},{}
  for _,poly in ipairs(visible) do
    local plane=poly.plane
    -- parts lower than the floor (tyres, under the car) go behind the floor
    -- when you look down on it, so the floor edge hides them
    local low=false
    if camH>0 and not plane then
      local h=0
      for _,q in ipairs(poly.points) do
        h=h+(q[1]-car.x)*up[1]+(q[2]-car.y)*up[2]+(q[3]-car.z)*up[3]
      end
      low=h/#poly.points<0
    end
    if low then under[#under+1]=poly
    elseif plane=="floor" and camH>0 then first[#first+1]=poly
    elseif plane=="roof" then
      if camH>player.buggyModel.TOP then last[#last+1]=poly else first[#first+1]=poly end
    else middle[#middle+1]=poly end
  end
  visible={}
  for _,list in ipairs({under,first,middle,last}) do
    for _,poly in ipairs(list) do visible[#visible+1]=poly end
  end
  local light=player.buggyModel.light
  local driver=player.seatedDriver(rider or "car")
  local afterFloor=#under+#first -- the body sits above the floor: never under it
  for index,poly in ipairs(visible) do
    if driver and not driver.drawn and index>afterFloor and poly.depth<driver.depth then
      driver.drawn=true
      drawRiggedPlayerCharacter(driver.state)
    end
    light(poly,sun,camera.x,camera.y,camera.z)
    fillPolygon(poly.points,math.floor(poly.r),math.floor(poly.g),math.floor(poly.b),
      poly.smoke and math.floor(poly.smoke*170) or nil)
  end
  if driver and not driver.drawn then drawRiggedPlayerCharacter(driver.state) end
end

-- The hill (a wedge-shaped block): only the faces that face the camera.
function player.drawHill()
  if not player.maps.current.hill then return end
  local h=player.hill
  local a,b,c,d,t=h.upStart,h.upEnd,h.downStart,h.downEnd,h.height
  local faces={
    {{{a,0,h.z0},{b,t,h.z0},{b,t,h.z1},{a,0,h.z1}},{-t,b-a,0},{222,228,238}},
    {{{b,t,h.z0},{c,t,h.z0},{c,t,h.z1},{b,t,h.z1}},{0,1,0},{236,240,246}},
    {{{c,t,h.z0},{d,0,h.z0},{d,0,h.z1},{c,t,h.z1}},{t,d-c,0},{208,216,228}},
    {{{a,0,h.z0},{d,0,h.z0},{c,t,h.z0},{b,t,h.z0}},{0,0,-1},{150,128,88}},
    {{{a,0,h.z1},{d,0,h.z1},{c,t,h.z1},{b,t,h.z1}},{0,0,1},{160,138,96}},
  }
  for _,face in ipairs(faces) do
    local p1,n=face[1][1],face[2]
    if n[1]*(camera.x-p1[1])+n[2]*(camera.y-p1[2])+n[3]*(camera.z-p1[3])>0 then
      local col=face[3]
      fillPolygon(face[1],col[1],col[2],col[3])
    end
  end
  -- yellow stripes up the steep side so the slope is easy to see
  for i=1,4 do
    local z=h.z0+(h.z1-h.z0)*i/5
    line3D({a,0.01,z},{b,t+0.01,z},240,210,60)
  end
end

function player.drawBuggyHint()
  local car=player.buggy
  if player.carBannerTime and player.carBannerTime>0 then
    player.carBannerTime=player.carBannerTime-1/60
    drawDebugText("CAR PUMPED BACK UP!",width*0.5-76,height*0.5-80,255,235,120)
  end
  if car.flat and not car.exploded and (car.driving or player.nearBuggy()) then
    drawDebugText(car.inflateTime and "PUMPING THE CAR BACK UP..." or
      (car.pinnedBy and "CAR CRUSHED - WAIT FOR THE BLOCK" or "CAR IS FLAT - DRIVE IT ONTO THE AIR PUMP"),
      width*0.5-160,height*0.5+64,140,210,255)
  end
  if car.driving then
    player.hintText("W/S DRIVE  A/D STEER  SPACE BRAKE  E GET OUT",width*0.5-176,height-58,230,230,200)
    drawDebugText(string.format("%d KM/H   GEAR %s   %d RPM   HP %d%%   FUEL %d%%",math.floor(math.abs(car.speed)*3.6+0.5),
      car.speed<-0.3 and "R" or tostring(car.gear or 1),math.floor((car.rpm or 900)/10)*10,
      math.ceil(car.health or 100),math.ceil(car.fuel or 100)),
      width*0.5-170,height-40,255,220,120)
    if (car.fuel or 100)<=0 then
      drawDebugText("OUT OF FUEL - ROLL TO THE FUEL PUMP",width*0.5-140,height*0.5+84,255,140,110)
    end
    if player.refueling=="car" then drawDebugText("REFUELING...",width*0.5-48,height*0.5+84,140,230,160) end
    -- rev bar: green, then yellow, red near the limit
    local revs=math.min(1,(car.rpm or 900)/player.buggyModel.REDLINE)
    local barX,barY,barW=width*0.5-100,height-24,200
    color(30,30,34)
    rect(barX,barY,barW,8)
    local filled=math.floor(barW*revs)
    color(revs>0.85 and 235 or (revs>0.65 and 235 or 70),revs>0.85 and 50 or (revs>0.65 and 200 or 210),60)
    rect(barX,barY,filled,8)
  elseif not player.dead and player.nearBuggy() and not player.nearCrushButton() then
    player.hintText("PRESS E TO DRIVE",width*0.5-48,height*0.5+28,255,225,120)
  end
end

-- Fork and knife (slot 5) --------------------------------------------------
-- Left click: quick slash (crowbar-style hit box, shorter reach).
function player.forkKnifeSlash()
  local cfg=weaponAnimation.forkknife
  weapon.swinging=true
  weapon.swingTime=0
  weapon.swingAnimation=math.random()<weaponAnimation.swing1Chance and
    weaponAnimation.swing1 or weaponAnimation.swing2
  local _,attackBox=crowbarAttackVolume()
  attackBox.far=cfg.reach or 2.2
  local hit=false
  if crowbarBoxHitsEnemy(attackBox) then
    enemy.health=math.max(0,enemy.health-(weapon.damageByMode.forkknife or cfg.damage or 3))
    enemy.flashTime=0.12
    player.spawnBlood(enemy.x,enemy.y+0.35,enemy.z,26,2.4,math.sin(camera.yaw),math.cos(camera.yaw))
    if enemy.health<=0 then player.killEnemy() end
    attackBox.hit=true
    hit=true
  end
  weapon.attackBox=attackBox
  if hit then
    weapon.attackCooldown=cfg.attackCooldown or 0.22
    playGameSound("knifeCut")
  else
    weapon.attackCooldown=cfg.missCooldown or 0.35
    playGameSound("knifeSlice")
  end
end

-- The dead enemy body you can eat from right now (close enough, meat left).
function player.forkKnifeBody()
  local body=enemy.ragdoll
  if not body or not body.indices then return nil end
  local chest=body.nodes[body.indices.chest]
  local pelvis=body.nodes[body.indices.pelvis]
  if not chest or not pelvis then return nil end
  local x,y,z=(chest.x+pelvis.x)*0.5,(chest.y+pelvis.y)*0.5,(chest.z+pelvis.z)*0.5
  local dx,dz=x-player.x,z-player.z
  local reach=weaponAnimation.forkknife.eatReach or 2.4
  if dx*dx+dz*dz>reach*reach then return nil end
  return body,x,y,z
end

-- Where a body part of the ragdoll is right now (middle of its bone).
function player.ragdollPartPosition(body,partName)
  local part=player.ragdollParts[partName]
  if not part then return nil end
  local a=body.nodes[body.indices[part[1]]]
  local b=body.nodes[body.indices[part[2]]]
  return (a.x+b.x)*0.5,(a.y+b.y)*0.5,(a.z+b.z)*0.5,b
end

-- Is the steak on the table in reach (and not eaten up)?
function player.nearFoodTable()
  local t=player.foodTable
  local dx,dz=player.x-t.x,player.z-t.z
  return dx*dx+dz*dz<=1.7*1.7 and t.bites>0
end

-- Where the thing being eaten is right now (for blood).
function player.forkKnifeTargetPosition(state)
  if state.target=="steak" then
    local t=player.foodTable
    return t.x,t.height+0.08,t.z
  end
  local x,y,z=player.ragdollPartPosition(state.body,state.partName)
  return x,y,z
end

-- Right click, one piece at a time: the fork holds the food, the knife saws
-- a piece off, the fork takes it up to your mouth and you eat it. Food is a
-- dead enemy (a body part, with blood) or the steak on the table.
function player.updateForkKnifeEat(dt)
  local state=player.forkKnife
  local cfg=weaponAnimation.forkknife
  local buttons=tonumber(SDL.SDL_GetMouseState(nil,nil)) or 0
  local rightDown=math.floor(buttons/4)%2==1
  if player.weaponMenu.busy(rightDown) then rightDown=false end -- (the weapon picker has it)
  local rightPressed=rightDown and not state.rightHeld
  state.rightHeld=rightDown
  if state.messageTime then
    state.messageTime=state.messageTime-dt
    if state.messageTime<=0 then state.messageTime=nil end
  end
  -- eaten steak: a new one is served after a while
  local foodTable=player.foodTable
  if foodTable.respawnTime then
    foodTable.respawnTime=foodTable.respawnTime-dt
    if foodTable.respawnTime<=0 then
      foodTable.respawnTime=nil
      foodTable.bites=foodTable.maxBites
    end
  end
  -- stumps keep bleeding for a while
  local body=enemy.ragdoll
  if body and body.stumps then
    for index=#body.stumps,1,-1 do
      local stump=body.stumps[index]
      stump.time=stump.time-dt
      stump.drip=(stump.drip or 0)-dt
      if stump.drip<=0 then
        stump.drip=0.12
        local node=stump.node
        player.spawnBlood(node.x,node.y+0.05,node.z,3,0.9,0,0,0.8)
      end
      if stump.time<=0 then table.remove(body.stumps,index) end
    end
  end

  local holding=weapon.equipped and weapon.mode=="forkknife" and not player.dead
  if not holding then
    state.eatTime=nil
    state.hasBite=false
    return
  end

  if not state.eatTime then
    if rightPressed and not freeCamera.active and not player.chat.open and not weapon.swinging then
      local found=player.forkKnifeBody()
      local start
      if player.nearFoodTable() then
        start={target="steak"}
      elseif found and (found.meatLeft or 0)>0 then
        for _,name in ipairs(cfg.eatOrder) do
          if not found.eatenParts[name] then start={target="enemy",body=found,partName=name} break end
        end
      elseif found then
        state.message="NOTHING LEFT TO EAT"
        state.messageTime=1.2
      end
      if start then
        state.eatTime=0
        state.target=start.target
        state.body=start.body
        state.partName=start.partName
        state.cut,state.held,state.bitten,state.healed=false,false,false,false
        state.sawSounds=0
        state.hasBite=false
        weapon.attackBox=nil
      end
    end
    return
  end

  state.eatTime=state.eatTime+dt
  local duration=math.max(cfg.eatDuration or 3.4,0.1)
  local phase=state.eatTime/duration
  local isEnemy=state.target=="enemy"
  body=state.body
  if (isEnemy and (not body or body~=enemy.ragdoll)) or
    (not isEnemy and foodTable.bites<=0 and not state.cut) then
    state.eatTime=nil
    state.hasBite=false
    return
  end
  -- 1. fork holds the food
  if not state.held and phase>=(cfg.holdAt or 0.12) then
    state.held=true
    if isEnemy then
      local x,y,z=player.forkKnifeTargetPosition(state)
      player.spawnBlood(x,y+0.05,z,8,1.0,player.x-x,player.z-z,1.0)
    end
  end
  -- 2. knife saws (enemy: blood with every stroke)
  if phase>=(cfg.cutStart or 0.14) and phase<(cfg.cutEnd or 0.4) then
    if state.sawSounds==0 then playGameSound("knifeCut") end
    local strokes=math.floor((phase-(cfg.cutStart or 0.14))/0.06)+1
    if strokes>state.sawSounds then
      state.sawSounds=strokes
      if isEnemy then
        local x,y,z=player.forkKnifeTargetPosition(state)
        player.spawnBlood(x,y+0.08,z,14,1.6,player.x-x,player.z-z,1.3)
      end
    end
  end
  -- 3. the piece comes off onto the fork (enemy: the stump keeps bleeding)
  if not state.cut and phase>=(cfg.cutEnd or 0.4) then
    state.cut=true
    state.hasBite=true
    playGameSound("knifeSlice")
    if isEnemy then
      body.eatenParts[state.partName]=true
      body.meatLeft=math.max(0,(body.meatLeft or 1)-1)
      local x,y,z=player.forkKnifeTargetPosition(state)
      player.spawnBlood(x,y+0.1,z,40,2.2,player.x-x,player.z-z,1.6)
      local startNode=body.nodes[body.indices[player.ragdollParts[state.partName][1]]]
      body.stumps=body.stumps or {}
      body.stumps[#body.stumps+1]={node=startNode,time=4}
    else
      foodTable.bites=math.max(0,foodTable.bites-1)
    end
  end
  -- 4. at the mouth: om nom nom (enemy: with blood)
  if not state.bitten and phase>=(cfg.biteAt or 0.72) then
    state.bitten=true
    local now=SDL.SDL_GetTicks()/1000
    if now>=(state.omNomUntil or 0) then -- 3 s sound: don't stack it
      playGameSound("omNom")
      state.omNomUntil=now+2.9
    end
    if isEnemy then
      local fx,fz=math.sin(camera.yaw),math.cos(camera.yaw)
      player.spawnBlood(camera.x+fx*0.35,camera.y-0.25,camera.z+fz*0.35,24,1.4,fx,fz,0.6)
    end
  end
  if isEnemy and state.bitten and not state.healed and math.floor(state.eatTime*8)%2==0 then
    local fx,fz=math.sin(camera.yaw),math.cos(camera.yaw)
    player.spawnBlood(camera.x+fx*0.35,camera.y-0.3,camera.z+fz*0.35,2,0.6,fx,fz,0.2)
  end
  -- 5. swallowed: heal
  if not state.healed and phase>=(cfg.healAt or 0.86) then
    state.healed=true
    state.hasBite=false
    local heal=isEnemy and (cfg.heal or 15) or (cfg.steakHeal or 20)
    if playerHealth<100 then playerHealth=math.min(100,playerHealth+heal) end
    if isEnemy then
      state.message="YUM - HEALED "..heal.." HP - "..tostring(body.meatLeft or 0).." PIECES LEFT"
    elseif foodTable.bites>0 then
      state.message="TASTY STEAK - HEALED "..heal.." HP - "..foodTable.bites.." BITES LEFT"
    else
      state.message="STEAK FINISHED - A NEW ONE COMES SOON"
      foodTable.respawnTime=cfg.steakRespawn or 20
    end
    state.messageTime=1.6
  end
  if phase>=1 then
    state.eatTime=nil
    state.body=nil
    state.hasBite=false
  end
end

-- A small box: draws only the sides that face the camera.
function player.drawSolidBox(minX,minY,minZ,maxX,maxY,maxZ,r,g,b)
  local faces={
    {{minX,maxY,minZ},{maxX,maxY,minZ},{maxX,maxY,maxZ},{minX,maxY,maxZ},camera.y>maxY,1.0},
    {{minX,minY,minZ},{maxX,minY,minZ},{maxX,minY,maxZ},{minX,minY,maxZ},camera.y<minY,0.5},
    {{minX,minY,minZ},{maxX,minY,minZ},{maxX,maxY,minZ},{minX,maxY,minZ},camera.z<minZ,0.75},
    {{minX,minY,maxZ},{maxX,minY,maxZ},{maxX,maxY,maxZ},{minX,maxY,maxZ},camera.z>maxZ,0.7},
    {{minX,minY,minZ},{minX,minY,maxZ},{minX,maxY,maxZ},{minX,maxY,minZ},camera.x<minX,0.62},
    {{maxX,minY,minZ},{maxX,minY,maxZ},{maxX,maxY,maxZ},{maxX,maxY,minZ},camera.x>maxX,0.82},
  }
  for _,face in ipairs(faces) do
    if face[5] then
      local shade=face[6]
      fillPolygon({face[1],face[2],face[3],face[4]},
        math.floor(r*shade),math.floor(g*shade),math.floor(b*shade))
    end
  end
end

-- The table with a plate and the steak on it (it gets shorter as you eat it).
function player.drawFoodTable()
  local t=player.foodTable
  local cosYaw,sinYaw=math.cos(t.yaw),math.sin(t.yaw)
  -- table: legs, then the top
  local hw,hd,top=t.width*0.5,t.depth*0.5,t.height
  for _,corner in ipairs({{-1,-1},{1,-1},{1,1},{-1,1}}) do
    local lx,lz=t.x+corner[1]*(hw-0.08),t.z+corner[2]*(hd-0.08)
    player.drawSolidBox(lx-0.035,0,lz-0.035,lx+0.035,top-0.05,lz+0.035,120,78,44)
  end
  player.drawSolidBox(t.x-hw,top-0.05,t.z-hd,t.x+hw,top,t.z+hd,150,98,56)

  local triangles={}
  local function add(mesh,toWorld,textures,preserve,gamma)
    for _,triangle in ipairs(mesh) do
      local projected,depth,visible={},0,true
      for vertexIndex=1,3 do
        local x,y,z=toWorld(triangle[vertexIndex])
        local sx,sy,sz=project(x,y,z)
        if not sx then visible=false break end
        projected[vertexIndex]={sx,sy,sz}
        depth=depth+sz
      end
      if visible then
        triangles[#triangles+1]={points=projected,depth=depth/3,source=triangle,
          textures=textures,preserve=preserve,gamma=gamma}
      end
    end
  end
  local cfg=weaponAnimation.forkknife
  local size=(cfg.plate and cfg.plate.size) or 0.45
  local plateTop=top+0.02
  local model=player.plate
  if model.mesh and model.bounds then
    local b=model.bounds
    local cx,cz=(b.minX+b.maxX)*0.5,(b.minZ+b.maxZ)*0.5
    local scale=size/math.max(b.maxX-b.minX,b.maxZ-b.minZ,0.001)
    plateTop=top+(b.maxY-b.minY)*scale*0.6
    -- the plate model is flat in x/z (y is its height)
    add(model.mesh,function(v)
      local lx,lz=(v[1]-cx)*scale,(v[3]-cz)*scale
      return t.x+lx*cosYaw+lz*sinYaw,top+0.003+(v[2]-b.minY)*scale,t.z-lx*sinYaw+lz*cosYaw
    end,model.textures,false,nil)
  end
  local steak=player.steak
  if t.bites>0 and steak.mesh and steak.bounds then
    local b=steak.bounds
    -- flat side down: the thinnest axis of the model is its height
    local sizes={b.maxX-b.minX,b.maxY-b.minY,b.maxZ-b.minZ}
    local heightAxis=1
    for axis=2,3 do if sizes[axis]<sizes[heightAxis] then heightAxis=axis end end
    local lengthAxis=heightAxis==1 and 2 or 1
    local widthAxis=6-heightAxis-lengthAxis
    local mins={b.minX,b.minY,b.minZ}
    local maxs={b.maxX,b.maxY,b.maxZ}
    local scale=size*0.75/math.max(sizes[lengthAxis],sizes[widthAxis],0.001)
    -- eaten from one end: the steak gets shorter with every bite
    local left=t.bites/t.maxBites
    local cutAt=mins[lengthAxis]+sizes[lengthAxis]*left
    local lengthCenter=(mins[lengthAxis]+cutAt)*0.5
    local widthCenter=(mins[widthAxis]+maxs[widthAxis])*0.5
    add(steak.mesh,function(v)
      local along=math.min(v[lengthAxis],cutAt)
      local lx=(along-lengthCenter)*scale
      local lz=(v[widthAxis]-widthCenter)*scale
      local ly=(v[heightAxis]-mins[heightAxis])*scale
      return t.x+lx*cosYaw+lz*sinYaw,plateTop+ly,t.z-lx*sinYaw+lz*cosYaw
    end,steak.textures,true,nil)
  end
  player.sortFar(triangles)
  for _,entry in ipairs(triangles) do
    drawModelTriangle(entry.points,entry.source,entry.textures,entry.preserve,entry.gamma)
  end
end

-- First-person fork and knife: knife in the right hand, fork in the left
-- (plus the bite on the fork while eating). Each follows its own hand.
function player.drawForkKnifeView(swing,animation)
  local state=player.forkKnife
  local cfg=weaponAnimation.forkknife
  if not state.mesh then return end
  if not state.knifeMesh then
    drawWeaponModel(state.mesh,state.bounds,state.textures,cfg.knife,swing,animation,true)
    return
  end
  -- knife: slashes with the swing animation; while eating the right arm cuts
  drawWeaponModel(state.knifeMesh,state.knifeBounds,state.textures,cfg.knife,
    state.eatTime and 0 or swing,animation,true)
  -- while eating the fork crosses in front of the left arm: drawn after it
  if not state.eatTime then player.drawForkKnifeFork() end
end

function player.drawForkKnifeFork()
  local state=player.forkKnife
  local cfg=weaponAnimation.forkknife
  if not state.forkMesh then return end
  -- fork: tip turns up toward the mouth while eating
  local forkCfg=cfg.fork
  local view=forkCfg
  if state.eatTime then
    local phase=clamp(state.eatTime/math.max(cfg.eatDuration,0.001),0,1)
    local pickAt,mouthAt,backAt=cfg.pickAt or 0.53,cfg.mouthAt or 0.68,cfg.backAt or 0.9
    local up=0
    if phase<pickAt then up=0
    elseif phase<mouthAt then up=(phase-pickAt)/(mouthAt-pickAt)
    elseif phase<backAt then up=1
    else up=1-(phase-backAt)/(1-backAt) end
    up=clamp(up,0,1)
    up=up*up*(3-2*up)
    local chew=(phase>mouthAt and phase<backAt) and math.sin(state.eatTime*18)*6 or 0
    local extra=cfg.eatRotation or {x=0,y=0,z=0}
    local shift=cfg.eatMouthShift or {x=0,y=0,z=0}
    view={scale=forkCfg.scale,anchor=forkCfg.anchor,
      position={x=forkCfg.position.x+shift.x*up,y=forkCfg.position.y+chew+shift.y*up,
        z=forkCfg.position.z+(shift.z or 0)*up},
      rotation={x=forkCfg.rotation.x+extra.x*up,y=forkCfg.rotation.y+extra.y*up,
        z=forkCfg.rotation.z+extra.z*up}}
  end
  -- drawWeaponModel follows weapon.walkSway (right hand): use the left hand's
  local sx,sy,sz=weapon.walkSwayX,weapon.walkSwayY,weapon.walkSwayZ
  weapon.walkSwayX,weapon.walkSwayY,weapon.walkSwayZ=
    weapon.leftSwayX or 0,weapon.leftSwayY or 0,weapon.leftSwayZ or 0
  drawWeaponModel(state.forkMesh,state.forkBounds,state.textures,view,0,nil,true)
  -- the cut piece of the enemy on the fork tip
  local pieceMesh,pieceBounds,pieceTextures,pieceCfg
  if state.hasBite and state.target=="steak" and player.steak.mesh then
    pieceMesh,pieceBounds,pieceTextures=player.steak.mesh,player.steak.bounds,player.steak.textures
    pieceCfg=cfg.steakPiece or cfg.piece
  elseif state.hasBite and state.partName then
    pieceMesh,pieceBounds=player.combinePartMesh(state.partName)
    pieceTextures,pieceCfg=player.enemyModel.textures,cfg.piece
  end
  if pieceMesh then
    pieceCfg=pieceCfg or {}
    local offset=pieceCfg.offset or {x=0,y=0,z=0}
    local pieceView={scale=pieceCfg.scale or 0.13,anchor=view.anchor,
      rotation=pieceCfg.rotation or {x=0,y=0,z=0},
      position={x=view.position.x+offset.x,y=view.position.y+offset.y,z=view.position.z+(offset.z or 0)}}
    drawWeaponModel(pieceMesh,pieceBounds,pieceTextures,pieceView,0,nil,state.target=="steak")
  end
  weapon.walkSwayX,weapon.walkSwayY,weapon.walkSwayZ=sx,sy,sz
end

function player.drawForkKnifeHint()
  if not (weapon.equipped and weapon.mode=="forkknife") then return end
  local state=player.forkKnife
  if state.messageTime and state.message then
    drawDebugText(state.message,width*0.5-60,height*0.5+46,255,200,140)
  elseif not state.eatTime and player.nearFoodTable() then
    drawDebugText("RIGHT CLICK TO EAT THE STEAK",width*0.5-84,height*0.5+46,255,200,140)
  elseif not state.eatTime then
    local body=player.forkKnifeBody()
    if body and (body.meatLeft or 0)>0 then
      drawDebugText("RIGHT CLICK TO CUT AND EAT",width*0.5-78,height*0.5+46,255,200,140)
    end
  end
end

local function rayBoxDistance(origin,direction,minBounds,maxBounds,limit)
  return player.rayBox(origin,direction,minBounds,maxBounds,limit)
end
function player.rayBox(origin,direction,minBounds,maxBounds,limit)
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
  player.trainingShot(origin,direction)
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
  do -- a mod prop in the way: the bolt stops in it (and a barrel leaks)
    local pd,prop=player.sandbox.rayProp(origin,direction,travelDistance)
    if pd then
      travelDistance=pd
      hitEnemy=false
      player.sandbox.shoot(prop,origin,direction,pd,8)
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
      points[vertexIndex]={sx,sy,sz}
      depth=depth+sz
    end
    if visible then
      triangles[#triangles+1]={points=points,depth=depth/3,source=triangle}
    end
  end
  player.sortFar(triangles)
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
  if player.vrShot then origin,direction=player.vrShot[1],player.vrShot[2] end -- (Desk VR: from the hand)
  player.trainingShot(origin,direction)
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

  -- deathmatch: another player, nearer than walls, the enemy, props and cars
  do
    local pd,target,head=player.deathmatch.ray(origin,direction,nearestDistance)
    if pd and not player.sandbox.rayProp(origin,direction,pd) and not player.rayVehicles(origin,direction,pd,nil) then
      player.deathmatch.hit(target,player.deathmatch.DAMAGE.pistol,head,
        origin[1]+direction[1]*pd,origin[2]+direction[2]*pd,origin[3]+direction[3]*pd)
      return true
    end
  end

  -- mod props stop the bullet (and a barrel springs a leak)
  do
    local pd,prop=player.sandbox.rayProp(origin,direction,nearestDistance)
    if pd and (not enemyDistance or pd<enemyDistance) then
      player.sandbox.shoot(prop,origin,direction,pd,4)
      player.addPuff(origin[1]+direction[1]*pd,origin[2]+direction[2]*pd,origin[3]+direction[3]*pd,"spark",0.06,0.3,0,2,0)
      return true
    end
  end
  local vehicleDistance,vehicle=player.rayVehicles(origin,direction,nearestDistance,nil)
  if vehicleDistance and (not enemyDistance or vehicleDistance<enemyDistance) then
    player.hurtVehicle(vehicle,8)
    player.addPuff(origin[1]+direction[1]*vehicleDistance,origin[2]+direction[2]*vehicleDistance,
      origin[3]+direction[3]*vehicleDistance,"spark",0.06,0.3,0,2,0)
    return true
  end
  if enemyDistance and not blockedByWorld and enemyDistance<=nearestDistance then
    enemy.health=math.max(0,enemy.health-weapon.damageByMode.pistol)
    enemy.flashTime=0.12
    player.spawnBlood(enemy.x,enemy.y+0.35,enemy.z,16,2.5,math.sin(camera.yaw),math.cos(camera.yaw))
    if enemy.health<=0 then player.killEnemy() end
  end
  return true
end

-- DESK VR (weapon/vr_desk.lua) --------------------------------------------
-- Draw a model in 3D: place(x,y,z) turns each model point into camera space
-- (right, up, forward in metres). depthScale 1: real depth (walls hide it);
-- gadgets' VIEW_DEPTH: squeezed in front of the world, like your own arms.
local function vrDrawMesh(mesh,textures,place,depthScale,preserve)
  local focal=projectFocal()
  local halfW,halfH=width*0.5,height*0.5
  local list={}
  for _,triangle in ipairs(mesh) do
    local points,depth,visible={},0,true
    for i=1,3 do
      local v=triangle[i]
      local x,y,z=place(v[1],v[2],v[3])
      if z<0.05 then visible=false break end
      points[i]={halfW+x/z*focal,halfH-y/z*focal,z*depthScale}
      depth=depth+z
    end
    if visible then list[#list+1]={points=points,depth=depth,source=triangle} end
  end
  table.sort(list,function(a,b) return a.depth>b.depth end) -- far first
  for _,entry in ipairs(list) do drawModelTriangle(entry.points,entry.source,textures,preserve) end
end
-- Desk VR melee (crowbar, fork and knife, spike shield): the weapon's end
-- moved `length` along dir this frame. What it went through first is hit:
-- the enemy, a player (deathmatch), a prop or cube (pushed), the ground or a
-- block. Returns what, or nil.
function player.vrMelee(origin,dir,length,damage,playerDamage,force)
  local function at(t) return origin[1]+dir[1]*t,origin[2]+dir[2]*t,origin[3]+dir[3]*t end
  if enemy.active then
    local half=enemy.size*0.5+0.08
    local t=rayBoxDistance(origin,dir,{enemy.x-half,enemy.y-half,enemy.z-half},
      {enemy.x+half,enemy.y+half,enemy.z+half},length)
    if t then
      enemy.health=math.max(0,enemy.health-damage)
      enemy.flashTime=0.12
      local x,y,z=at(t)
      player.spawnBlood(x,y,z,20,2.2,dir[1],dir[3])
      if enemy.health<=0 then player.killEnemy() end
      return "enemy"
    end
  end
  local hd,target,head=player.deathmatch.ray(origin,dir,length)
  if hd then
    player.deathmatch.hit(target,playerDamage,head,at(hd))
    return "player"
  end
  local SB=player.sandbox
  local t,what,thing=SB.rayWorld(origin,dir,length)
  if not t then return nil end
  if what=="prop" then
    SB.shoot(thing,origin,dir,t,force)
  elseif what=="cube" and player.cubePhys then
    local b=player.cubePhys.bodies[thing]
    if b then
      player.cubePhys.wake(b)
      b.vx,b.vy,b.vz=b.vx+dir[1]*force,b.vy+dir[2]*force+0.5,b.vz+dir[3]*force
    end
  end
  if SB.fx then
    local x,y,z=at(t)
    SB.fx.puff(x,y,z,0.08,0.6,0.12,0.4,1.4) -- (a little dust where it struck)
  end
  return what
end
-- one pistol shot from a hand (always loaded: the test pistols never run dry)
local function vrFirePistol(origin,direction)
  local ammo,reload,cooldown=weapon.ammo,weapon.reloadStage,weapon.attackCooldown
  weapon.ammo,weapon.reloadStage=99,0
  player.vrShot={origin,direction}
  local ok,problem=pcall(shootPistol)
  player.vrShot=nil
  weapon.ammo,weapon.reloadStage,weapon.attackCooldown=ammo,reload,cooldown
  weapon.swinging=false
  if not ok then io.stderr:write("Desk VR shot failed: ",tostring(problem),"\n") end
end
player.vr.init({
  camera=camera,
  focal=projectFocal,
  viewDepth=function() return player.gadgets.VIEW_DEPTH end,
  setLayer=function(n) player.flushModelBatch() player.csharpRaster.setLayer(n) end,
  drawMesh=vrDrawMesh,
  -- your own first-person arms (the male_07 rig): reach = {right={x,y,z}, left=...}
  -- in camera space; returns draw(side), or nil without the rig
  arms=function(reach)
    if not (characterRig and characterRig.firstPersonArmTriangles) then return nil end
    player.flushModelBatch()
    local draw=prepareFirstPersonMale07Arms(nil,nil,reach)
    if not draw then return nil end
    return function(side)
      player.viewDepth=player.gadgets.VIEW_DEPTH -- (in front of the world, like the gadgets)
      draw(side)
      player.viewDepth=nil
    end
  end,
  pistolModel=function() return pistolMesh,pistolBounds,pistolTextures end,
  -- the pistol's magazine and the crossbow's bolt (loaded by hand in Desk VR)
  magazineModel=function() return magazineMesh,magazineBounds,magazineTextures end,
  boltModel=function() return bowMesh,bowBounds,bowTextures end,
  -- the other weapons: mesh, textures, keep-texture-brightness, the picture's turn
  weaponModel=function(id)
    local mesh,textures,preserve=player.weaponIconModel(id)
    return mesh,textures,preserve,player.weaponIconTurn[id]
  end,
  gadgets=player.gadgets,
  melee=function(...) return player.vrMelee(...) end,
  portal=function(colour) if player.portalsEnabled then player.firePortal(colour) end end,
  damage=function(kind) return weapon.damageByMode[kind] end,
  flushModels=function() player.flushModelBatch() end,
  guns=function() return player.gunModels end, -- (the revolver and shotgun: weapon/held_guns.lua)
  casing=function(...) player.casings.spawn(...) end, -- (empty cases / shells falling to the ground)
  gunRay=function(origin,direction,damage,range,force) return player.gunRay(origin,direction,damage,range,force) end,
  -- a gadget sound by name (weapon/gadgets.lua G.SOUND: revolver, shotgun, pump, shell, reload...)
  playFile=function(name)
    local path=player.gadgets.SOUND and player.gadgets.SOUND[name]
    if path then player.playFileSound(path) end
  end,
  fire=vrFirePistol,
  sound=function(name) pcall(playGameSound,name) end,
  say=function(text) player.sandbox.netSay(text) end,
  color=color,rect=rect,text=drawMenuText,
  settings=function() return player.serverList.settings end,
  saveSettings=function() player.serverList.saveSettings() end,
})

-- One bullet or shotgun pellet for the revolver and shotgun (weapon/gadgets.lua):
-- the same things the pistol hits. Returns how far it went and what it hit
-- ("enemy", "prop", "vehicle", "wall"), or nil when it hit none of them.
function player.gunRay(origin,direction,damage,limit,force)
  local nearest=limit or 45
  local enemyDistance=nil
  if enemy.active then
    local half=enemy.size*0.5
    enemyDistance=rayBoxDistance(origin,direction,
      {enemy.x-half,enemy.y-half,enemy.z-half},{enemy.x+half,enemy.y+half,enemy.z+half},nearest)
    if enemyDistance then nearest=enemyDistance end
  end
  local wall=false
  for _,cube in ipairs(cubes) do
    local half=cube[4]*0.5
    local distance=rayBoxDistance(origin,direction,
      {cube[1]-half,cube[2]-half,cube[3]-half},{cube[1]+half,cube[2]+half,cube[3]+half},nearest)
    if distance and distance<nearest then nearest,wall=distance,true end
  end
  local function at(t) return origin[1]+direction[1]*t,origin[2]+direction[2]*t,origin[3]+direction[3]*t end
  -- deathmatch: another player, nearer than walls, the enemy, props and cars
  do
    local hd,target,head=player.deathmatch.ray(origin,direction,nearest)
    if hd and not player.sandbox.rayProp(origin,direction,hd) and not player.rayVehicles(origin,direction,hd,nil) then
      player.deathmatch.hit(target,damage,head,at(hd))
      return hd,"player"
    end
  end
  local pd,prop=player.sandbox.rayProp(origin,direction,nearest)
  if pd then
    player.sandbox.shoot(prop,origin,direction,pd,force or 4)
    local x,y,z=at(pd) player.addPuff(x,y,z,"spark",0.06,0.3,0,2,0)
    return pd,"prop"
  end
  local vd,vehicle=player.rayVehicles(origin,direction,nearest,nil)
  if vd then
    player.hurtVehicle(vehicle,math.max(4,damage*0.4))
    local x,y,z=at(vd) player.addPuff(x,y,z,"spark",0.06,0.3,0,2,0)
    return vd,"vehicle"
  end
  if enemyDistance and not wall then
    enemy.health=math.max(0,enemy.health-damage)
    enemy.flashTime=0.12
    player.spawnBlood(enemy.x,enemy.y+0.35,enemy.z,math.floor(6+damage*0.4),2.5,direction[1],direction[3])
    if enemy.health<=0 then player.killEnemy() end
    return enemyDistance,"enemy"
  end
  if wall then return nearest,"wall" end
  return nil
end

-- ===================== Portals =====================
-- Left click: blue portal, right click: orange portal. Walk into one and come
-- out of the other, keeping your speed.
-- Back-face skipping: +1 / -1 = which screen winding is the front for each
-- model (the freecam body is mirrored, so it differs); nil = draw both sides.
player.playerCullSign=1
player.enemyCullSign=-1
-- Skip the back half of a character. Which screen winding is the "front"
-- changes with mirroring (freecam body, portal views, other players), so it
-- is worked out every frame: the triangles nearest the camera are always
-- front faces, and their winding tells which side to keep. (A fixed sign made
-- characters see-through from some views: it hid the front instead.)
function player.cullBackFaces(list)
  local count=#list
  if count<8 then return end
  local nearest,farthest=math.huge,-math.huge
  for index=1,count do
    local depth=list[index].depth
    if depth<nearest then nearest=depth end
    if depth>farthest then farthest=depth end
  end
  local limit=nearest+(farthest-nearest)*0.2
  local total=0
  for index=1,count do
    local entry=list[index]
    if entry.depth<=limit then total=total+entry.area end
  end
  local front=total>=0 and 1 or -1
  local kept=0
  for index=1,count do
    local entry=list[index]
    if entry.area*front>0 then
      kept=kept+1
      list[kept]=entry
    end
  end
  for index=count,kept+1,-1 do list[index]=nil end
end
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
    if t>0 and t<bestT and math.abs(x)<player.worldHalf-0.5 and math.abs(z)<player.worldHalf-0.5 then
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
  for _,triangle in ipairs(player.portalGun.mesh or {}) do -- (its glow colour changed)
    if triangle[9]==glow then triangle.shadeKey=nil end
  end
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
      local edge=player.worldHalf-1
      center[1],center[3]=clamp(center[1],-edge,edge),clamp(center[3],-edge,edge)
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
  if player.weaponMenu.busy(rightDown) then rightDown=false end -- (the weapon picker has it)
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
  if player.netWorld.mirrored() then
    -- multiplayer player: the host's enemy is the real one (net_world.lua)
    enemy.animationTime=enemy.animationTime+dt
    enemy.shotFlash=math.max(0,enemy.shotFlash-dt)
    enemy.flashTime=math.max(0,enemy.flashTime-dt)
    player.netWorld.mirrorEnemy(dt)
    return
  end
  -- (host: it goes for the nearest player, you or one who joined)
  local player=player.netWorld.enemyTarget(player)
  enemy.animationTime=enemy.animationTime+dt
  enemy.attackCooldown=math.max(0,enemy.attackCooldown-dt)
  enemy.contactCooldown=math.max(0,enemy.contactCooldown-dt)
  enemy.shotFlash=math.max(0,enemy.shotFlash-dt)
  enemy.flashTime=math.max(0,enemy.flashTime-dt)
  local toX,toZ=player.x-enemy.x,player.z-enemy.z
  local distance=math.sqrt(toX*toX+toZ*toZ)
  enemy.pathTimer=math.max(0,enemy.pathTimer-dt)

  -- Vision: a ray from the enemy's eyes to your head and to your chest. Boxes
  -- block it; if either point is visible it sees you (crouch fully behind a
  -- box to hide).
  local function rayClear(target)
    local origin={enemy.x,enemy.y+0.6,enemy.z}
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
  local function enemyCanSeePlayer()
    local bodyHeight=player.height or 1.8
    return rayClear({player.x,player.y+bodyHeight*0.92,player.z}) or
      rayClear({player.x,player.y+bodyHeight*0.55,player.z})
  end

  local wantsToShoot=enemy.brain.update(enemy,dt,{
    player=player,
    cubes=cubes,
    radius=enemy.size*0.34,
    canSeePlayer=enemyCanSeePlayer,
    playerDead=player.dead,
    noise=player.noise,
    soundBlocked=function(x,z) return not rayClear({x,player.y+0.5,z}) end,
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

-- The camera worked out once per frame (rotation of the world axes, focal,
-- lights), for fast drawers like the physics cubes.
function player.fastView()
  local v=player.fastViewData or {camera={},R={{},{},{}}}
  player.fastViewData=v
  v.SDL,v.renderer,v.width,v.height=SDL,renderer,width,height
  v.focal=height*0.5/math.tan(fov*0.5)
  v.camera.x,v.camera.y,v.camera.z=camera.x,camera.y,camera.z
  for axis=1,3 do
    local x,y,z=rotatePoint(camera.x+(axis==1 and 1 or 0),camera.y+(axis==2 and 1 or 0),camera.z+(axis==3 and 1 or 0))
    v.R[axis][1],v.R[axis][2],v.R[axis][3]=x,y,z
  end
  local sun=player.lighting.sun
  v.sun=sun
  v.sunKey=sun[1]..","..sun[2]..","..sun[3]
  v.lights=player.preparedLights and #player.preparedLights>0 or nil
  v.lightAt=player.lightAt
  v.litColor=player.flashlitColor
  v.fallback=v.fallback or function(points,r,g,b) fillPolygon(points,r,g,b) end
  v.raster=player.csharpRaster
  -- same test as player.sphereVisible, with the rotation worked out once
  v.visible=v.visible or function(x,y,z,radius)
    local R,c=v.R,v.camera
    local dx,dy,dz=x-c.x,y-c.y,z-c.z
    local cz=R[1][3]*dx+R[2][3]*dy+R[3][3]*dz
    if cz+radius<nearClipDistance then return false end
    if cz<=radius then return true end
    local cx=R[1][1]*dx+R[2][1]*dy+R[3][1]*dz
    local cy=R[1][2]*dx+R[2][2]*dy+R[3][2]*dz
    local sx=v.width*0.5+cx/cz*v.focal
    local sy=v.height*0.5-cy/cz*v.focal
    local sr=radius/cz*v.focal*1.25
    local rect=player.viewRect
    local x0,y0,x1,y1=0,0,v.width,v.height
    if rect then x0,y0,x1,y1=rect[1],rect[2],rect[3],rect[4] end
    return sx+sr>=x0 and sx-sr<=x1 and sy+sr>=y0 and sy-sr<=y1
  end
  v.depthOf=v.depthOf or function(x,y,z)
    local R,c=v.R,v.camera
    return R[1][3]*(x-c.x)+R[2][3]*(y-c.y)+R[3][3]*(z-c.z)
  end
  return v
end

-- Draws the whole 3D world from the current camera. view (optional):
-- skipCube = a block not to draw, skipGround = don't draw the ground layer.
-- Used for the normal view and for the view seen through a portal.
function player.drawWorldScene(view)
  view=view or {}
  player.prepareLights()
  drawBackground()
  -- C# layers: the ground and what lies flat on it are painted in order
  player.flushModelBatch()
  player.csharpRaster.setLayer(1)
  if not view.skipGround then
    drawGround()
    if player.maps.current.snow then player.snow.drawMarks() end -- footprints and tyre tracks in the snow
    player.maps.drawGround() -- roads, lava...
    player.gadgets.drawGround() -- paint splats
    player.sandbox.drawShadows()
    for _, cube in ipairs(cubes) do
      if cube~=view.skipCube and not cube.building and not cube.hidden then
        player.lighting.drawCubeShadow(cube[1], cube[2], cube[3], cube[4])
      end
    end
    if player.maps.current.id=="snow" then player.drawHallShadow() end
    player.drawDropZone()
    player.drawAirPump()
    player.drawBloodPools()
    player.drawGroundPortals()
    player.lighting.drawCubeShadow(player.crushButton.x,0.45,player.crushButton.z,0.5,80)
    if player.healthStation.active then
      player.lighting.drawCubeShadow(player.healthStation.x, 0.7, player.healthStation.z, 1.1, 90)
    end
  end

  -- C# layers: everything from here is an object (nearest wins)
  player.flushModelBatch()
  player.csharpRaster.setLayer(2)
  local worldObjects = {}
  if player.heldBox then
    local box=player.heldBox
    local _,_,depth=rotatePoint(box[1],box[2],box[3])
    worldObjects[#worldObjects+1]={kind="cube",object=box,depth=depth}
  end
  for _, cube in ipairs(cubes) do
    if cube~=view.skipCube and not cube.hidden and player.sphereVisible(cube[1],cube[2],cube[3],cube[4]*0.87) then
      local _, _, depth = rotatePoint(cube[1], cube[2], cube[3])
      worldObjects[#worldObjects+1] = { kind="cube", object=cube, depth=depth }
    end
  end
  for _, magazine in ipairs(ammoBlock.dropped) do
    local _, _, depth = rotatePoint(magazine.x, magazine.y, magazine.z)
    worldObjects[#worldObjects+1] = { kind="magazine", object=magazine, depth=depth }
  end
  player.casings.collect(function(casing,depth)
    worldObjects[#worldObjects+1]={kind="casing",object=casing,depth=depth}
  end)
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
  if player.healthStation.active and (not player.viewRect or
    player.sphereVisible(player.healthStation.x,0.7,player.healthStation.z,1.3)) then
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
    -- (in a portal view only what shows through the portal is drawn)
    local cull=player.viewRect and player.sphereVisible
    local button=player.crushButton
    local _,_,depth=rotatePoint(button.x,0.6,button.z)
    if not cull or cull(button.x,0.6,button.z,1) then
      worldObjects[#worldObjects+1]={kind="crushButton",depth=depth}
    end
    local pump=player.airPump
    local _,_,pumpDepth=rotatePoint(pump.tankX,0.5,pump.tankZ)
    worldObjects[#worldObjects+1]={kind="airPump",depth=pumpDepth}
    local foodTable=player.foodTable
    local _,_,tableDepth=rotatePoint(foodTable.x,foodTable.height,foodTable.z)
    if not cull or cull(foodTable.x,foodTable.height,foodTable.z,1.6) then
      worldObjects[#worldObjects+1]={kind="foodTable",depth=tableDepth}
    end
    local car=player.buggy
    if not car.exploded and not car.netTaken and (not cull or cull(car.x,car.y+0.8,car.z,5)) then
      local _,_,carDepth=rotatePoint(car.x,car.y,car.z)
      worldObjects[#worldObjects+1]={kind="buggy",depth=carDepth}
    end
    local plane=player.plane
    if not plane.gone and not plane.crashed and not plane.netTaken and player.sphereVisible(plane.x,plane.y+1.5,plane.z,6) then
      local _,_,planeDepth=rotatePoint(plane.x,plane.y+1.5,plane.z)
      worldObjects[#worldObjects+1]={kind="plane",depth=planeDepth}
    end
    for _,wreck in ipairs({player.carWreck or false,player.planeWreck or false}) do
      if wreck then
      for _,piece in ipairs(wreck.pieces) do
        if player.sphereVisible(piece.x,piece.y,piece.z,piece.radius+0.2) then
          local _,_,pieceDepth=rotatePoint(piece.x,piece.y,piece.z)
          worldObjects[#worldObjects+1]={kind="wreckPiece",object=piece,depth=pieceDepth}
        end
      end
      end
    end
    local hill=player.hill
    local _,_,hillDepth=rotatePoint((hill.upStart+hill.downEnd)*0.5,1,(hill.z0+hill.z1)*0.5)
    worldObjects[#worldObjects+1]={kind="hill",depth=hillDepth+3}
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
    local ride=remotePlayer.id~=player.network.localId and player.remoteVehicle(remotePlayer)
    if ride then
      if player.sphereVisible(ride.x,ride.y+1,ride.z,ride.kind=="plane" and 6 or 2.5) then
        worldObjects[#worldObjects+1]={kind="remoteVehicle",object=ride,
          depth=select(3,rotatePoint(ride.x,ride.y+1,ride.z))}
      end
    elseif remotePlayer.id~=player.network.localId and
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
  do
    local pump=player.fuelPump
    if player.sphereVisible(pump.x,1,pump.z,1.5) then
      local _,_,depth=rotatePoint(pump.x,1,pump.z)
      worldObjects[#worldObjects+1]={kind="fuelPump",depth=depth}
    end
  end
  for _,entry in ipairs(player.sandbox.visible()) do
    worldObjects[#worldObjects+1]={kind="sandbox",object=entry[1],depth=entry[2]}
  end
  do -- the map's buildings, lamps, the volcano...
    local mapThings={}
    player.maps.visible(mapThings)
    for _,entry in ipairs(mapThings) do worldObjects[#worldObjects+1]={kind="map",object=entry[1],depth=entry[2]} end
  end
  if player.parachute and not player.dead then
    local _,_,depth=rotatePoint(player.x,player.y+4,player.z)
    worldObjects[#worldObjects+1]={kind="parachute",depth=depth}
  end
  -- (sitting in the car / plane: the vehicle draws the body among its own parts)
  if view.showSelf and not player.dead and not player.inVehicle() and
    player.sphereVisible(player.x,player.y+0.9,player.z,1.4) then
    local _,_,depth=rotatePoint(player.x,player.y+0.9,player.z)
    if player.aliveRagdoll then depth=depth+4 end -- flat on the ground: draw first
    worldObjects[#worldObjects+1]={kind="self",depth=depth}
  end
  player.sortFar(worldObjects)

  -- physics cubes: sorted on their own, drawn in between the other things
  local physCubes=player.cubePhys
  physCubes.prepareDraw(player.fastView(),player.lowGraphics and 60 or nil)
  for _, item in ipairs(worldObjects) do
    if physCubes.pending() then
      player.flushModelBatch()
      physCubes.drawUntil(item.depth)
    end
    if item.kind == "cube" then
      local cube = item.object
      drawCube(cube[1], cube[2], cube[3], cube[4], cube.color or (cube.prop and {138,144,150}) or nil, cube)
    elseif item.kind == "shadow" then
      local shadow=item.object
      player.drawGroundShadow(shadow.x,shadow.z,shadow.size)
    elseif item.kind == "magazine" then
      ammoBlock:drawDropped(item.object)
    elseif item.kind == "casing" then
      player.casings.draw(item.object)
    elseif item.kind == "remote" then
      drawRiggedPlayerCharacter(item.object)
    elseif item.kind == "remoteVehicle" then
      local ride=item.object
      if ride.kind=="car" then player.drawBuggy(ride.vehicle,ride.rider)
      else player.drawPlane(ride.vehicle,ride.rider) end
    elseif item.kind == "ragdoll" then
      player.drawRagdoll(item.object)
    elseif item.kind == "enemyRagdoll" then
      player.drawCombineEnemy(item.object)
    elseif item.kind == "healthStation" then
      player.drawHealthStation()
    elseif item.kind == "crushButton" then
      player.drawCrushButton()
    elseif item.kind == "airPump" then
      player.drawAirPumpTank()
    elseif item.kind == "foodTable" then
      player.drawFoodTable()
    elseif item.kind == "buggy" then
      player.drawBuggy()
    elseif item.kind == "plane" then
      player.drawPlane()
    elseif item.kind == "parachute" then
      player.drawParachute()
    elseif item.kind == "fuelPump" then
      player.drawFuelPump()
    elseif item.kind == "wreckPiece" then
      player.drawWreckPiece(item.object)
    elseif item.kind == "hill" then
      player.drawHill()
    elseif item.kind == "portal" then
      player.drawPortal(item.colorName,item.object)
    elseif item.kind == "enemy" then
      drawEnemy()
    elseif item.kind == "map" then
      player.maps.draw(item.object)
    elseif item.kind == "sandbox" then
      player.sandbox.drawEntity(item.object)
    elseif item.kind == "self" then
      if player.aliveRagdoll then player.drawRagdoll(player.aliveRagdoll)
      else drawRiggedPlayerCharacter() end
    end
  end
  player.flushModelBatch()
  physCubes.drawUntil(-math.huge)
  drawCrossbowProjectiles()
  player.drawWreckFire()
  player.drawBloodParticles()
  player.drawPortalBeams()
  player.sandbox.drawWires()
  if player.maps.current.snow then player.snow.drawFlakes() end
  if view.main then player.maps.drawPost(width,height) end -- night / heat, glowing lights
  if view.main and player.maps.current.id=="training" then player.training.draw() end -- the targets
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
  -- First: which portals show a view this frame, and where on screen.
  local jobs={}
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
    if rect then jobs[#jobs+1]={name=name,entry=entry,exit=exit,rect=rect} end
  end

  -- Both on screen: each frame only one of the two views is drawn again and
  -- the other keeps last frame's picture (drawing the world again for every
  -- portal halved the frame rate). A kept picture is only used while it
  -- still fits: drawn last frame, for these portals, from about here, and
  -- the portal still inside the area that was drawn (a margin around it).
  local viewW,viewH=math.max(1,math.floor(width/2)),math.max(1,math.floor(height/2))
  local function canKeep(job)
    local view=player.portalViewTextures[job.name]
    if not view or view.texture==nil or view.w~=viewW or view.h~=viewH then return false end
    if view.frame~=(player.frameId or 0)-1 or view.entry~=job.entry or view.exit~=job.exit then return false end
    if (view.camera[1]-saved[1])^2+(view.camera[2]-saved[2])^2+(view.camera[3]-saved[3])^2>0.25 then return false end
    local area,rect=view.area,job.rect
    return rect[1]>=area[1] and rect[2]>=area[2] and rect[3]<=area[3] and rect[4]<=area[4]
  end
  if #jobs==2 then
    local turn=player.portalViewTurn=="orange" and 2 or 1
    local other=3-turn
    if canKeep(jobs[other]) then jobs[other].keep=true
    elseif canKeep(jobs[turn]) then jobs[turn].keep=true end
    player.portalViewTurn=jobs[other].keep and jobs[other].name or jobs[turn].name
  end

  for _,job in ipairs(jobs) do
    local name,entry,exit,rect=job.name,job.entry,job.exit,job.rect
    local view=player.portalViewTextures[name]
    if job.keep then
      view.frame=player.frameId or 0
      player.portalViewReady[name]=view.texture
    else
      -- half resolution: the portal view is softer but costs much less to fill
      if not view or view.w~=viewW or view.h~=viewH then
        if view and view.texture~=nil then SDL.SDL_DestroyTexture(view.texture) end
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
        -- only things inside the portal's area (and a margin, for the frame
        -- the picture is kept) are drawn
        local margin=math.floor(math.min(fullWidth,fullHeight)*0.08)
        local area={math.max(0,rect[1]-margin),math.max(0,rect[2]-margin),
          math.min(fullWidth,rect[3]+margin),math.min(fullHeight,rect[4]+margin)}
        player.viewRect={area[1]*shrinkX,area[2]*shrinkY,area[3]*shrinkX,area[4]*shrinkY}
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
        view.frame,view.entry,view.exit,view.area=player.frameId or 0,entry,exit,area
        view.camera={saved[1],saved[2],saved[3]}
        player.portalViewReady[name]=view.texture
      end
    end
  end
end

player.snow.init({
  project=project,focal=function() return height*0.5/math.tan(fov*0.5) end,
  raster=player.csharpRaster,SDL=SDL,renderer=renderer,flush=player.flushModelBatch,
  groundAt=player.groundAt,camera=camera,
})
-- a model (GLB mesh) drawn anywhere: scale, its middle, place and turn
function player.drawSandboxMesh(model,scale,mid,x,y,z,m,axes)
  -- m: its turn (3x3, row by row; a number is a yaw)
  if type(m)=="number" then local c,s=math.cos(m),math.sin(m) m={c,0,s,0,1,0,-s,0,c} end
  local m1,m2,m3,m4,m5,m6,m7,m8,m9=m[1],m[2],m[3],m[4],m[5],m[6],m[7],m[8],m[9]
  local ax,ay,az=1,2,3
  if axes then ax,ay,az=axes[1],axes[2],axes[3] end
  local list={}
  for _,triangle in ipairs(model.mesh) do
    local projected,depth,ok={},0,true
    for k=1,3 do
      local v=triangle[k]
      local lx,ly,lz=(v[ax]-mid[ax])*scale,(v[ay]-mid[ay])*scale,(v[az]-mid[az])*scale
      local sx,sy,sz=project(x+m1*lx+m2*ly+m3*lz,y+m4*lx+m5*ly+m6*lz,z+m7*lx+m8*ly+m9*lz)
      if not sx then ok=false break end
      projected[k]={sx,sy,sz}
      depth=depth+sz
    end
    if ok then list[#list+1]={projected,depth,triangle} end
  end
  table.sort(list,function(a,b) return a[2]>b[2] end)
  for _,entry in ipairs(list) do drawModelTriangle(entry[1],entry[3],model.textures,false,nil) end
end
-- MAPS: change the whole map (from the pause menu)
player.maps.init({fillPolygon=fillPolygon,rotatePoint=rotatePoint,sphereVisible=player.sphereVisible,
  camera=camera,color=color,rect=rect})
player.training.init({fillPolygon=fillPolygon,camera=camera,color=color,rect=rect,text=drawMenuText,
  player=function() return player.x,player.y,player.z end,
  puff=function(x,y,z) player.addPuff(x,y,z,"spark",0.08,0.4,0,2,0) end,
  rumble=function() player.controller.rumble() end})
-- a shot from o along d: GUN TRAINING's targets hear it
function player.trainingShot(o,d) if player.maps.current.id=="training" then player.training.shot(o,d) end end
player.netWorld.init({network=function() return player.network end,sandbox=player.sandbox,
  seconds=function() return SDL.SDL_GetTicks()/1000 end,mapId=function() return player.maps.current.id end,
  loadMap=function(id) return player.loadMap(id) end,
  enemy=enemy,cubes=function() return player.cubePhys end,
  hostVehicles=function() player.netVehicles.host() end,
  vehicleText=function() return player.netVehicles.hostText() end,
  applyVehicles=function(text) player.netVehicles.apply(text) end,
  syncVehicles=function(dt) player.netVehicles.client(dt) end,
  resetVehicles=function() player.netVehicles.reset() end,
  wreckVehicle=function(kind)
    if kind==1 and not player.buggy.exploded then player.explodeBuggy()
    elseif kind==2 and not player.plane.crashed and not player.plane.gone then player.crashPlane() end
  end,
  hurtVehicle=function(kind,amount) player.hurtVehicle(kind==1 and "car" or "plane",amount) end,
  dropCubes=function(x,y,z,yaw) player.dropPhysCubes(100,x,y,z,yaw) end,
  damagePlayer=function(amount) player.damage(amount) end,
  killEnemy=function() player.killEnemy() end,
  enemyShot=function() playGameSound("enemyPistol") end,
  hurtEnemy=function(amount)
    if not enemy.active then return end
    enemy.health=enemy.health-amount
    enemy.flashTime=0.12
    if enemy.health<=0 then player.killEnemy() end
  end,
  respawnEnemy=function(x,y,z)
    enemy.active=true
    enemy.health=100
    enemy.brain.reset(enemy)
    enemy.ragdoll=nil
    enemy.x,enemy.y,enemy.z=x,y,z
    enemy.attackCooldown=0
    enemy.walkCycle=0
  end,
  playerAt=function(id)
    for _,p in ipairs(player.network.players or {}) do
      if p.id==id then return {p.x,p.y,p.z} end
    end
  end,
  deathmatchAction=function(id,text) player.deathmatch.hostAction(id,text) end,
  deathmatchPacket=function(data) player.deathmatch.packet(data) end})
-- DEATHMATCH (weapon/deathmatch.lua): while it is on, no console and no
-- cheats (SHIELD ME, INF HEALTH, INF ARMOR CAR, WEAPON DAMAGE). They come back
-- as they were when it ends.
player.cheatFlags={"shield","infiniteHealth","carArmor"}
player.defaultDamage={}
for k,v in pairs(weapon.damageByMode) do player.defaultDamage[k]=v end
function player.lockCheats()
  for _,flag in ipairs(player.cheatFlags) do player[flag]=false end
end
player.deathmatch.init({network=function() return player.network end,
  seconds=function() return SDL.SDL_GetTicks()/1000 end,
  myName=function() return (player.serverList.settings.name or "Player"):gsub(" ","_") end,
  damagePlayer=function(amount) player.damage(amount) end,
  sendAction=function(text) player.netWorld.sendAction(text) end,
  inVehicle=function(p) return player.remoteVehicle and player.remoteVehicle(p) and true or false end,
  blood=function(x,y,z) player.spawnBlood(x,y,z,12,2.5) end,
  changed=function(active)
    if active then
      -- save the cheats as they are, then turn them off
      player.cheatsSaved={}
      for _,flag in ipairs(player.cheatFlags) do player.cheatsSaved[flag]=player[flag] end
      player.cheatsSaved.damage={}
      for k,v in pairs(weapon.damageByMode) do player.cheatsSaved.damage[k]=v end
      for k,v in pairs(player.defaultDamage) do weapon.damageByMode[k]=v end
      player.lockCheats()
      if pauseMenu.consoleOpen then pauseMenu.closeDeveloperConsole() end
      player.sandbox.netSay("DEATHMATCH: CONSOLE AND CHEATS ARE OFF")
    elseif player.cheatsSaved then
      for _,flag in ipairs(player.cheatFlags) do player[flag]=player.cheatsSaved[flag] end
      for k,v in pairs(player.cheatsSaved.damage) do weapon.damageByMode[k]=v end
      player.cheatsSaved=nil
    end
  end,
  color=function(r,g,b) color(r,g,b) end,rect=function(x,y,w,h) rect(x,y,w,h) end,
  text=function(t,x,y,scale,r,g,b) drawMenuText(t,x,y,scale,r,g,b) end})
player.twoPlayers.init({settings=function() return player.serverList.settings end,
  saveSettings=function() player.serverList.saveSettings() end,
  mice=player.vr.mice,
  size=function() return width,height end,
  -- Desk VR playing: the mice are its hands (it reads them itself)
  blockButtons=function() return player.vr.on and player.twoPlayers.playing() end,
  poly=function(points,r,g,b) fillProjectedPolygon(points,r,g,b) end,
  color=function(r,g,b) color(r,g,b) end,rect=function(x,y,w,h) rect(x,y,w,h) end,
  text=function(t,x,y,scale,r,g,b) drawMenuText(t,x,y,scale,r,g,b) end,
  flush=function() player.flushModelBatch() end,
  seconds=function() return SDL.SDL_GetTicks()/1000 end,
  quit=function() player.twoPlayersQuit=true end,
  secondClosed=function()
    player.sandbox.netSay("PLAYER 2'S WINDOW CLOSED")
    player.controller.off=false
  end,
  modeChanged=function(mode) player.applyTwoPlayers(mode) end,
  directory=function() return scriptDirectory end,
  controllerName=function() return player.controller.connected end,
  shortName=function(name) return player.vr.shortName(name) end})
-- what the mode means for Desk VR and the controller
function player.applyTwoPlayers(mode)
  local tp,vr=player.twoPlayers,player.vr
  if tp.window==2 then vr.on=false player.controller.off=false return end
  vr.load(player.serverList.settings) -- (Desk VR as you saved it)
  -- ONE CHARACTER, PLAYER 2 SPAWN MENU: no Desk VR; the spawn menu is player 2's panel
  local helper=tp.helper() and tp.p1Key and tp.p2Key
  player.sandbox.sidePanel=helper and true or false
  if not helper then player.sandbox.sideOpen=false end
  if helper then
    vr.on=false
  elseif mode=="one" and tp.p1Key and tp.p2Key then
    -- ONE CHARACTER: Desk VR, each player's mouse one arm
    vr.on=true
    vr.leftKey,vr.rightKey=tp.armKeys()
  elseif mode=="two" then
    vr.on=false
  end
  player.controller.off=mode=="two" and tp.running
end
player.sandbox.sideMouse=function() local c=player.twoPlayers.cursors[2] return c.x,c.y end
player.applyTwoPlayers(player.twoPlayers.mode)
-- TWO CHARACTERS: host here (only on this computer) and open player 2's window
function player.startTwoPlayers()
  local menu=player.menu
  player.startMenuNetwork("host")
  if player.network.role~="host" then return end
  player.network.private=true -- (not on the public server list)
  local ok,problem=player.twoPlayers.start(tonumber(player.network.port) or 27015)
  if not ok then
    menu.networkMessage=problem or "COULD NOT OPEN PLAYER 2'S WINDOW"
    menu.page="two"
    return
  end
  player.applyTwoPlayers("two")
  player.startMenuGame()
end
player.netHandover.init({network=function() return player.network end,
  setNetwork=function(net) player.network=net player.publicAnnounced=false end,
  factory=function(...) return player.networkFactory(...) end,
  serverList=player.serverList,
  say=function(text) player.sandbox.netSay(text) end,
  keepWorld=function() player.netWorld.keepWorld() end,
  makeWorldReal=function()
    player.sandbox.netBecomeHost()
    player.cubePhys.makeReal()
    player.netWorld.becameHost()
  end})
function player.loadMap(id)
  local maps=player.maps
  if not maps.byId(id) then return false end
  player.vr.reset() -- (Desk VR: the test pistols come back in front of you on the new map)
  -- the snow field's own blocks (the hall, boxes...) are kept for coming back
  if not player.snowCubes then
    player.snowCubes={}
    for i,cube in ipairs(cubes) do player.snowCubes[i]=cube end
  end
  for i=#cubes,1,-1 do cubes[i]=nil end
  if id=="snow" then
    for i,cube in ipairs(player.snowCubes) do cubes[i]=cube end
  else
    for _,cube in ipairs(maps.blocks(id)) do cubes[#cubes+1]=cube end
  end
  maps.setCurrent(id)
  player.training.reset()
  -- physics cubes, props and effects start fresh
  player.cubePhys.clear()
  if id=="snow" then player.buildCubeWall() end
  if player.cubeEnv then player.cubeEnv.staticGrid=nil end
  player.sandbox.clearAll()
  player.gadgets.clear()
  player.heldBox=nil
  -- you, the car, the plane and the enemy back at the start
  player.x,player.y,player.z=0,player.groundAt(0,0),0
  player.spawnX,player.spawnY,player.spawnZ=0,player.y,0
  player.velocityY=0
  player.buggy=player.buggyLib.new(5,-4,math.pi*0.5,player.groundAt)
  player.buggy.useHeld=true
  player.carWreck=nil
  player.plane=player.newPlane()
  player.planeWreck=nil
  enemy.x,enemy.z=3.2,9
  enemy.y=player.groundAt(enemy.x,enemy.z)+enemy.size*0.5
  if player.enemyAway and id~="training" then -- (back after GUN TRAINING)
    player.enemyAway=nil
    enemy.active=true enemy.health=100 enemy.brain.reset(enemy) enemy.ragdoll=nil
  end
  return true
end
-- every frame: the map's own things (lava burns, the volcano erupts)
function player.updateMap(dt)
  local maps=player.maps
  local fx=player.sandbox.fx
  local function damageAt(x,y,z,r,amount)
    local function near(px,py,pz) return (px-x)^2+(py-y)^2+(pz-z)^2<r*r end
    if not player.dead and near(player.x,player.y+0.9,player.z) then player.damage(amount) end
    if enemy.active and near(enemy.x,enemy.y,enemy.z) then
      enemy.health=math.max(0,enemy.health-amount) enemy.flashTime=0.12
      if enemy.health<=0 then player.killEnemy() end
    end
    local car=player.buggy
    if car and not car.exploded and car.x and near(car.x,car.y+0.5,car.z) then player.hurtVehicle("car",amount) end
  end
  maps.update(dt,{fx=fx,player={player.x,player.y,player.z},damageAt=damageAt})
  if maps.current.id=="training" then
    player.training.update(dt)
    if enemy.active then enemy.active=false player.enemyAway=true end -- (nobody shoots back while you train)
  end
  if not maps.current.lava then return end
  -- standing in lava burns (fast)
  player.lavaTick=(player.lavaTick or 0)-dt
  if player.lavaTick>0 then return end
  player.lavaTick=0.2
  if not player.dead and not player.inVehicle() and maps.lavaAt(player.x,player.z,0.2) and
    player.y<player.hillHeight(player.x,player.z)+0.4 then
    player.damage(14)
    for _=1,4 do player.addPuff(player.x+(math.random()-0.5)*0.6,player.y+0.2,player.z+(math.random()-0.5)*0.6,"fire",0.25,0.5) end
  end
  if enemy.active and maps.lavaAt(enemy.x,enemy.z,0.2) then
    enemy.health=math.max(0,enemy.health-14) if enemy.health<=0 then player.killEnemy() end
  end
  local car=player.buggy
  if car and not car.exploded and car.x and maps.lavaAt(car.x,car.z,0.5) then player.hurtVehicle("car",10) end
  -- physics cubes melt in lava
  local P=player.cubePhys
  for i=P.count-1,0,-1 do
    local b=P.bodies[i]
    if b.y<player.hillHeight(b.x,b.z)+0.8 and maps.lavaAt(b.x,b.z) then
      if fx then fx.puff(b.x,b.y,b.z,0.4,1.5,0.5,1.5,2) end
      P.remove(i)
    end
  end
end

-- How far you move this frame (nil: not at all). On the frozen lake's ice
-- you keep sliding and only slowly change speed; in its water you wade.
function player.surfaceMove(dx, dz, length, speed, dt)
  local wx, wz = 0, 0
  if length > 0 then wx, wz = dx / length * speed, dz / length * speed end
  local surface = player.grounded and not player.inVehicle() and player.maps.surfaceAt(player.x, player.z)
  if surface == "water" then wx, wz = wx * 0.42, wz * 0.42 end
  if surface == "ice" then
    local k = math.min(1, 1.1 * dt)
    player.slideX = (player.slideX or 0) + (wx - (player.slideX or 0)) * k
    player.slideZ = (player.slideZ or 0) + (wz - (player.slideZ or 0)) * k
    wx, wz = player.slideX, player.slideZ
  elseif player.grounded then
    player.slideX, player.slideZ = wx, wz
  end
  if length == 0 and surface ~= "ice" then return nil end
  if wx * wx + wz * wz < 1e-4 then return nil end
  return wx * dt, wz * dt
end

player.sandbox.init({
  waterAt=function(x,z) return player.maps.waterAt(x,z) end, -- (props float, the hovercraft rides on it)
  iceAt=function(x,z) return player.maps.current.ice and player.maps.surfaceAt(x,z)=="ice" end,
  SDL=SDL,camera=camera,dir=scriptDirectory,objLib=player.objLib,
  -- an engine prop: drawn as the car's engine (false: no engine model)
  engineLook=function(e,on,power,far)
    local bm=player.buggyModel
    if not (bm.engineMesh and bm.engineMid) then return false end
    local m=e.rot
    e.look=e.look or {}
    player.fillModelPolys(player.looseEngine(e.look,{m[1],m[4],m[7]},{m[2],m[5],m[8]},{m[3],m[6],m[9]},
      e.size or 1,bm.engineMid,e.x,e.y,e.z,on,power,far))
    return true
  end,
  lavaAt=function(x,z) return player.maps.current.lava and player.maps.lavaAt(x,z) end,
  -- an explosive barrel went off: hurts you, the enemy and the vehicles
  blast=function(x,y,z,r)
    local function hit(px,py,pz) local d=math.sqrt((px-x)^2+(py-y)^2+(pz-z)^2) return d<r and 1-d/r or 0 end
    if not player.dead then
      local k=hit(player.x,player.y+0.9,player.z)
      if k>0 then
        player.damage(math.floor(130*k^1.5))
        player.velocityY=math.max(player.velocityY or 0,9*k)
        player.grounded=false
      end
    end
    if enemy.active then
      local k=hit(enemy.x,enemy.y,enemy.z)
      if k>0 then
        enemy.health=math.max(0,enemy.health-math.floor(160*k))
        enemy.flashTime=0.2
        if enemy.health<=0 then player.killEnemy() end
      end
    end
    local car=player.buggy
    if car and not car.exploded and car.x then
      local k=hit(car.x,car.y+0.5,car.z) if k>0 then player.hurtVehicle("car",math.floor(90*k)) end
    end
    local pl=player.plane
    if pl and not pl.crashed and not pl.gone and pl.x then
      local k=hit(pl.x,pl.y+1,pl.z) if k>0 then player.hurtVehicle("plane",math.floor(90*k)) end
    end
  end,
  -- your own sound files (the barrel's: see M.SOUND in weapon/sandbox.lua)
  playFile=function(path,x,y,z) player.playFileSound(path,x,y,z) end,
  ray=player.grabRay,groundAt=player.groundAt,rotatePoint=rotatePoint,
  sphereVisible=player.sphereVisible,fillPolygon=fillPolygon,line3D=line3D,
  groundShadow=function(x,z,size) player.drawGroundShadow(x,z,size) end,
  drawMesh=player.drawSandboxMesh,low=function() return player.lowGraphics end,
  planeModel=player.planeModel, -- its propeller is the toolgun's propeller
  hillAt=player.hillHeight, -- the ground without blocks (blocks are boxes to props)
  blocks=function() return cubes end, -- the world's blocks
  phys=player.cubePhys, -- physics cubes
  models={
    steak=player.steak,plate=player.plate,
    crowbar={mesh=crowbarMesh,bounds=crowbarBounds,textures=crowbarTextures},
    pistol={mesh=pistolMesh,bounds=pistolBounds,textures=pistolTextures},
    crossbow={mesh=crossbowMesh,bounds=crossbowBounds,textures=crossbowTextures},
    pump={mesh=player.pumpMesh,bounds=player.pumpBounds,textures=player.pumpTextures},
  },
  color=color,rect=rect,text=drawMenuText,debugText=drawDebugText,
  fontScale=function() return player.pauseUI.smooth and player.pauseUI.fontSize/100 or 1 end,
  mouse=function() local mx,my=ffi.new("int[1]"),ffi.new("int[1]") SDL.SDL_GetMouseState(mx,my) return mx[0],my[0] end,
  weaponEquipped=function() return weapon.equipped end,
  unequip=function() weapon.equipped=false weapon.swinging=false weapon.attackBox=nil end,
  eTaken=function() return player.eTaken end,takeE=function() player.eTaken=true end,
  sitAt=function(x,y,z,turn)
    player.x,player.z=x,z
    player.y=y-1.0
    player.velocityY=0
    player.grounded=true
    if not freeCamera.active then
      camera.yaw=camera.yaw+turn
      camera.x,camera.y,camera.z=x,y,z
    end
  end,
  standAt=function(x,z)
    player.x,player.z=x,z
    player.y=player.groundAt(x,z)
    player.velocityY=0
  end,
  drawRider=function() if not player.dead then drawRiggedPlayerCharacter() end end,
  sound=function() if player.playGameSound then player.playGameSound("crossbowPump") end end,
})
function player.fileChunk(path)
    if not path or not audioReady then return nil end
    player.fileSounds=player.fileSounds or {}
    local cache=player.fileSounds
    if cache[path]==nil then
      local f=io.open(scriptDirectory..path,"rb")
      if f then f:close() cache[path]=loadGameSound(scriptDirectory..path,path) or false else cache[path]=false end
    end
    return cache[path] or nil
end
-- a sound file looping on its own channel at volume (0-128); 0 fades it out
function player.loopFileSound(channel,path,volume)
    local chunk=player.fileChunk(path)
    if not chunk then return end
    player.loopsOn=player.loopsOn or {}
    if volume>0 then
      if not player.loopsOn[channel] then MIX.Mix_PlayChannelTimed(channel,chunk,-1,-1) player.loopsOn[channel]=true end
      MIX.Mix_Volume(channel,math.floor(math.min(128,volume)))
    elseif player.loopsOn[channel] then
      MIX.Mix_FadeOutChannel(channel,300)
      player.loopsOn[channel]=nil
    end
end
function player.playFileSound(path,x,y,z)
    local chunk=player.fileChunk(path)
    if not chunk then return end
    local free=MIX.Mix_GroupAvailable(1)
    if free<0 then free=MIX.Mix_GroupOldest(1) end
    player.placeSound(free,x,y,z) -- (far away: quieter)
    MIX.Mix_PlayChannelTimed(free,chunk,0,-1)
end

player.heldGuns=dofile(scriptDirectory.."weapon/held_guns.lua") -- the revolver and shotgun models
-- spent shotgun shells and revolver cases on the ground (weapon/casings.lua)
player.casings=dofile(scriptDirectory.."weapon/casings.lua")
player.casings.init({
  loadGLB=loadGLBModel,camera=camera,project=project,
  shotgunPath=assetPath("model/shotgun_shells.glb"),revolverPath=assetPath("model/revolver_speedloader.glb"),
  drawTriangle=function(points,triangle,textures) drawModelTriangle(points,triangle,textures) end,
  visible=function(x,y,z,r) return player.sphereVisible(x,y,z,r) end,
  -- the ground, the hill / map ground, and the tops of blocks under it
  floor=function(x,z,y)
    local g=player.hillHeight(x,z)
    for _,cube in ipairs(cubes) do
      local half=cube[4]*0.5
      local top=cube[2]+half
      if not cube.roof and not cube.hidden and top<=y+0.04 and top>g and
        math.abs(x-cube[1])<half and math.abs(z-cube[3])<half then g=top end
    end
    return g
  end,
  blocked=function(x,y,z)
    if math.abs(x)>player.worldHalf or math.abs(z)>player.worldHalf then return true end
    for _,cube in ipairs(cubes) do
      local half=cube[4]*0.5
      if not cube.hidden and math.abs(x-cube[1])<half and math.abs(z-cube[3])<half and
        y>cube[2]-half and y<cube[2]+half-0.03 then return true end
    end
    return false
  end,
})
player.gadgets.init({
  SDL=SDL,camera=camera,casing=function(...) player.casings.spawn(...) end,
  fillPolygon=fillPolygon,sandbox=player.sandbox,phys=player.cubePhys,
  notice=function(text) player.sandbox.netSay(text) end, -- (shotgun shell messages)
  shellModel=player.casings.model("shotgun"), -- (the shells seen in the shotgun's port: fired...
  liveShellModel=player.casings.model("shotgunLive"), -- ...and not fired yet)
  speedloader=player.casings.model("speedloader"), -- (the revolver's reload)
  guns=(function() -- (kept in player.gunModels too: Desk VR holds the same models)
    player.gunModels={revolver=player.heldGuns.revolver(loadGLBModel,assetPath("model/colt_peacemaker.glb")),
      shotgun=player.heldGuns.shotgun(assetPath("model/shotgun.obj"))}
    return player.gunModels
  end)(),
  screen=function() return width,height,height*0.5/math.tan(fov*0.5) end,
  drawTriangle=function(points,triangle,textures) drawModelTriangle(points,triangle,textures,false) end,
  flushModels=function() player.flushModelBatch() end,
  fillProjected=function(points,r,g,b,a) fillProjectedPolygon(points,r,g,b,a) end,
  enemy=enemy,killEnemy=function() player.killEnemy() end,
  shootRay=function(o,d,damage,limit,force) return player.gunRay(o,d,damage,limit,force) end,
  trainShot=function(o,d) player.trainingShot(o,d) end,
  shoveEnemy=function(dx,dz) enemy.x,enemy.z=enemy.x+dx,enemy.z+dz end,
  waterAt=function(x,z) return player.maps.waterAt(x,z) end,
  unequip=function() weapon.equipped=false weapon.swinging=false weapon.attackBox=nil end,
  weaponEquipped=function() return weapon.equipped end,
  playFile=function(path,x,y,z) player.playFileSound(path,x,y,z) end,
  loop=function(path,volume) player.loopFileSound(51,path,volume) end,
  -- a rocket in flight (slot 1-4): its roar loops where the rocket is, quieter
  -- the farther it flies. start: a new rocket (seconds: its longest life);
  -- no position: the rocket is gone, the roar stops.
  rocketSound=function(slot,path,x,y,z,start,seconds)
    local channel=53+slot
    if not x then MIX.Mix_FadeOutChannel(channel,60) return end
    if start then
      local chunk=player.fileChunk(path)
      if not chunk then return end
      MIX.Mix_HaltChannel(channel)
      player.placeSound(channel,x,y,z)
      MIX.Mix_PlayChannelTimed(channel,chunk,-1,math.floor((seconds or 7)*1000)+300)
    else
      player.placeSound(channel,x,y,z)
    end
  end,
  -- flamethrower: "start" (its ignition, from the beginning), "loop" (the
  -- steady flame, fading in over the start's last moment) or "stop"
  flameSound=function(what,path)
    if what=="stop" then
      MIX.Mix_FadeOutChannel(51,120) MIX.Mix_FadeOutChannel(53,120)
      return
    end
    local chunk=player.fileChunk(path)
    if not chunk then return end
    if what=="start" then
      MIX.Mix_HaltChannel(51) MIX.Mix_HaltChannel(53)
      MIX.Mix_Volume(51,128) MIX.Mix_Volume(53,128)
      MIX.Mix_PlayChannelTimed(51,chunk,0,-1)
    else
      MIX.Mix_FadeInChannelTimed(53,chunk,-1,120,-1)
    end
  end,
  moving=function() return characterMovement end,
  color=color,rect=rect,text=drawMenuText,
  hint=function(...) return player.controller and player.controller.swapHint(...) end, -- (controller buttons)
  gunMode=function() return player.controller.gunMode() end, -- (controller gun mode: reloads by hand)
  padHint=function(text,x,y,scale,red,green,blue) -- (kept inside the screen's right edge)
    return player.controller.hint(text,math.min(x,width-player.controller.width(text,scale)-8),y,scale,red,green,blue,true)
  end,
})

player.pauseUI.init({
  maps=player.maps,
  SDL=SDL,MIX=audioReady and MIX or nil,renderer=renderer,window=window,glyphs=debugGlyphs,
  color=color,rect=rect,text=drawMenuText,flush=player.flushModelBatch,
  defer=player.csharpRaster.defer,width=function() return width end,
  settings=function() return player.serverList.settings end,
  save=function() player.serverList.saveSettings() end,
  vr=player.vr, -- (the DESK VR page: the two mouse icons)
  now=function() return SDL.SDL_GetTicks()/1000 end,
})

-- Pictures for the weapon picker: the weapon's own 3D model, seen from the
-- side and a little from above, fitted in a box on the screen.
player.weaponIcons={}
-- how each model is turned for its picture: its long side across, then
-- flipped so it points right and stands the right way up
player.weaponIconTurn={
  crowbar={flipX=false,flipY=false},pistol={flipX=true,flipY=false},crossbow={flipX=false,flipY=false},
  portalgun={axes={1,2,3},flipX=true,flipY=false},forkknife={flipX=false,flipY=false},
}
function player.weaponIconModel(id)
  if id=="crowbar" then return crowbarMesh,crowbarTextures,true end
  if id=="pistol" then return pistolMesh,pistolTextures,false end
  if id=="crossbow" then return crossbowMesh,crossbowTextures,false end
  if id=="portalgun" then return player.portalGun.mesh,player.portalGun.textures,false end
  if id=="forkknife" then return player.forkKnife.mesh,player.forkKnife.textures,true end
end
-- (worked out once: the model never changes, only where the box is)
function player.buildWeaponIcon(id)
  local mesh=player.weaponIconModel(id)
  if not mesh or #mesh==0 then return false end
  local lo,hi={math.huge,math.huge,math.huge},{-math.huge,-math.huge,-math.huge}
  for _,triangle in ipairs(mesh) do
    for k=1,3 do
      local v=triangle[k]
      for a=1,3 do
        if v[a]<lo[a] then lo[a]=v[a] end
        if v[a]>hi[a] then hi[a]=v[a] end
      end
    end
  end
  -- longest side across the screen, the next one up, the shortest into it
  local turn=player.weaponIconTurn[id] or {}
  local axes={1,2,3}
  if turn.axes then axes=turn.axes
  else table.sort(axes,function(a,b) return hi[a]-lo[a]>hi[b]-lo[b] end) end
  local sx,sy=turn.flipX and -1 or 1,turn.flipY and -1 or 1
  local yaw,pitch=0.45,0.3 -- (a little turned, a little from above)
  local cy,syaw,cp,sp=math.cos(yaw),math.sin(yaw),math.cos(pitch),math.sin(pitch)
  local mid={(lo[1]+hi[1])*0.5,(lo[2]+hi[2])*0.5,(lo[3]+hi[3])*0.5}
  local seen={}
  local minX,minY,maxX,maxY=math.huge,math.huge,-math.huge,-math.huge
  local function place(v)
    local p=seen[v]
    if p then return p end
    local x=(v[axes[1]]-mid[axes[1]])*sx
    local y=(v[axes[2]]-mid[axes[2]])*sy
    local z=v[axes[3]]-mid[axes[3]]
    x,z=x*cy-z*syaw,x*syaw+z*cy
    y,z=y*cp-z*sp,y*sp+z*cp
    p={x,y,z}
    seen[v]=p
    if x<minX then minX=x end
    if x>maxX then maxX=x end
    if y<minY then minY=y end
    if y>maxY then maxY=y end
    return p
  end
  local list={}
  for _,triangle in ipairs(mesh) do
    local a,b,c=place(triangle[1]),place(triangle[2]),place(triangle[3])
    list[#list+1]={corners={a,b,c},depth=(a[3]+b[3]+c[3])/3,source=triangle}
  end
  player.sortFar(list)
  player.weaponIcons[id]={list=list,minX=minX,minY=minY,maxX=maxX,maxY=maxY}
  return true
end
-- draws the picture of weapon id in the box (x, y, w, h); false if there is none
function player.drawWeaponIcon(id,x,y,w,h)
  if player.gadgets.drawIcon(id,x,y,w,h,function(points,r,g,b,a) fillProjectedPolygon(points,r,g,b,a) end) then
    return true
  end
  local icon=player.weaponIcons[id]
  if icon==nil then
    if not player.buildWeaponIcon(id) then player.weaponIcons[id]=false end
    icon=player.weaponIcons[id]
  end
  if not icon then return false end
  local _,textures,preserve=player.weaponIconModel(id)
  local k=math.min(w/math.max(1e-6,icon.maxX-icon.minX),h/math.max(1e-6,icon.maxY-icon.minY))
  local cx,cy=(icon.minX+icon.maxX)*0.5,(icon.minY+icon.maxY)*0.5
  local ox,oy=x+w*0.5,y+h*0.5
  local points={{0,0},{0,0},{0,0}}
  for _,entry in ipairs(icon.list) do
    for n=1,3 do
      local c=entry.corners[n]
      points[n][1],points[n][2]=ox+(c[1]-cx)*k,oy-(c[2]-cy)*k
    end
    drawModelTriangle(points,entry.source,textures,preserve)
  end
  player.flushModelBatch()
  return true
end

-- the weapon picker (1-7): what is in each slot, and taking one out
player.weaponMenu=dofile(scriptDirectory.."weapon/weapon_menu.lua")
player.credits=dofile(scriptDirectory.."weapon/credits.lua") -- (start menu: CREDITS)
player.profilePics=dofile(scriptDirectory.."weapon/profile_pictures.lua") -- website pictures (Tab list, lobby)
player.profilePics.init(SDL,IMG,renderer,player.serverList,player.csharpRaster)
player.stats=dofile(scriptDirectory.."weapon/player_stats.lua") -- (website profile: kills, deaths, play time)
player.stats.init(player.serverList)
-- round website picture of a player; a grey circle with their first letter when there is none
function player.drawProfilePicture(name,cx,cy,radius)
  player.flushModelBatch()
  if player.profilePics.draw(name,cx,cy,radius) then return true end
  player.profilePics.fan(nil,cx,cy,radius,60,72,78,255)
  local letter=tostring(name or "?"):sub(1,1):upper()
  drawMenuText(letter,cx-3,cy-6,2,225,232,228)
  return false
end
player.weaponMenu.init({
  color=color,rect=rect,text=drawMenuText,
  icon=function(id,x,y,w,h) return player.drawWeaponIcon(id,x,y,w,h) end,
  hint=function(...) return player.controller and player.controller.swapHint(...) end, -- (controller buttons)
  hintWidth=function(text,scale) local c=player.controller
    return c and c.width(c.translate(text),scale) end,
  leftDown=function() return (tonumber(SDL.SDL_GetMouseState(nil,nil)) or 0)%2==1 end,
  fontScale=function() return player.pauseUI.smooth and player.pauseUI.fontSize/100 or 1 end,
  -- the weapons you have, slot by slot
  slots=function()
    local melee={{id="crowbar",label="CROWBAR",kind="weapon",name="Crowbar",index=1}}
    if player.forkKnife.mesh then
      melee[#melee+1]={id="forkknife",label="FORK AND KNIFE",kind="weapon",name="Fork & Knife",index=5}
    end
    melee[#melee+1]={id="shield",label="SPIKE SHIELD",kind="gadget"}
    local portal={}
    if player.portalGun.mesh and player.portalsEnabled then
      portal[1]={id="portalgun",label="PORTAL GUN",kind="weapon",name="Portal Gun",index=4}
    end
    return {
      melee,
      {{id="pistol",label="PISTOL",kind="weapon",name="Pistol",index=2},{id="paint",label="PAINT GUN",kind="gadget"}},
      {{id="crossbow",label="CROSSBOW",kind="weapon",name="Crossbow",index=3},
       {id="revolver",label="REVOLVER",kind="gadget"},{id="shotgun",label="SHOTGUN",kind="gadget"}},
      portal,
      {{id="flamethrower",label="FLAMETHROWER",kind="gadget"}},
      {{id="rocket",label="ROCKET LAUNCHER",kind="gadget"}},
      {{id="physgun",label="PHYSGUN",kind="tool"},{id="toolgun",label="TOOLGUN",kind="tool"}},
    }
  end,
  -- what you hold now (id), or nil
  current=function()
    if player.vr.on then return player.vr.heldId() end -- (Desk VR: what your hands hold)
    if player.sandbox.tool then return player.sandbox.tool end
    if player.gadgets.active then return player.gadgets.active end
    if weapon.equipped then return weapon.mode end
  end,
  equip=function(it)
    if player.dead then return end
    if player.vr.on then player.vr.give(it.id) return end -- (Desk VR: into a hand)
    if it.kind=="gadget" then player.gadgets.equip(it.id) return end
    if it.kind=="tool" then player.sandbox.selectTool(it.id) return end
    if it.id=="forkknife" and (weapon.mode~="forkknife" or not weapon.equipped) then playGameSound("knifeDraw") end
    if weapon.mode~=it.id or not weapon.equipped then weapon.equipAnimationTime=0 end
    inventory.selected=it.index
    weapon.mode=it.id
    weapon.name=it.name
    weapon.equipped=true
    weapon.swinging=false
    weapon.swingAnimation=nil
    weapon.swingTime=0
    weapon.attackBox=nil
    player.gadgets.active=nil
    player.sandbox.tool=nil
  end,
})

player.controller.setGame({
  gunMode=function() return player.controllerGun and not player.vr.on end, -- (Desk VR: off, the sticks are your feet)
  pump=function(how) return player.gadgets.pump(how) end,
  -- gun mode: the learned "gun up" turn, "x,y,z" (saved; D-pad LEFT / RIGHT teaches it)
  gunAim=function() return player.serverList.settings and player.serverList.settings.padAim end,
  setGunAim=function(text)
    local saved=player.serverList.settings
    if saved then saved.padAim=text player.serverList.saveSettings() end
  end,
  weapon=function()
    if player.sandbox.tool then return player.sandbox.tool end
    if player.gadgets.active then return player.gadgets.active end
    if weapon.equipped then return weapon.mode end
  end,
})
-- Controller gun mode: your gun on screen twists like the controller in your
-- hand, round the wrist (low right). nil: no twist.
function player.gunScreenRoll()
  local roll=player.controller.gunRoll()
  if math.abs(roll)<0.01 then return nil end
  return {math.cos(roll),math.sin(roll),width*0.7,height*0.95}
end
player.controller.setDraw({color=color,rect=rect,text=drawMenuText,
  fontScale=function() return player.pauseUI.smooth and player.pauseUI.fontSize/100 or 1 end})
-- a hint on screen ("PRESS E ..."): with a controller, its buttons instead
function player.hintText(text,x,y,red,green,blue)
  if not player.controller.swapHint(text,x,y,2,red,green,blue,red+green+blue>450) then
    drawDebugText(text,x,y,red,green,blue)
  end
end

while running do
  player.twoPlayers.update(SDL.SDL_GetTicks()/1000) -- (before the controller and the events)
  if player.twoPlayersQuit then running=false end -- (player 2's window: window 1 closed)
  player.controller.update()
  while SDL.SDL_PollEvent(event) ~= 0 do
    player.controller.saw(event) -- (a real key / mouse: the keyboard hints again)
    if tonumber(event.type) == SDL_QUIT then
      running = false
    elseif tonumber(event.type) == SDL_WINDOWEVENT then
      local we = ffi.cast("SDL_WindowEvent *", event)
      if we.event == SDL_WINDOWEVENT_RESIZED or we.event == SDL_WINDOWEVENT_SIZE_CHANGED then
        width, height = we.data1, we.data2
      end
      -- hidden, minimised or in the background: macOS slows the game down,
      -- so the fps guard does not count that time
      if we.event == 2 or we.event == 7 or we.event == 13 then player.windowAway=true
      elseif we.event == 1 or we.event == 9 or we.event == 12 then player.windowAway=false end
    elseif tonumber(event.type) == 0x303 and player.chat.open and not player.menu.open then
      local textEvent=ffi.cast("SDL_TextInputEvent *",event)
      local typed=ffi.string(textEvent.text):gsub("[^ -~]","")
      if player.chat.skipSlash and player.chat.input=="" then typed=typed:gsub("^/","") end
      player.chat.skipSlash=false
      player.chat.input=(player.chat.input..typed):sub(1,60)
    elseif tonumber(event.type) == 0x303 and
      (pauseMenu.consoleOpen or player.menu.open and
        (player.menu.page=="join" or player.menu.editField~=nil)) then
      local textEvent=ffi.cast("SDL_TextInputEvent *",event)
      local typed=ffi.string(textEvent.text):gsub("[^ -~]","")
      if pauseMenu.consoleOpen then
        pauseMenu.consoleInput=(pauseMenu.consoleInput..typed):sub(1,80)
      elseif player.menu.editField~=nil then
        player.menuInsertText(typed)
      else
        typed=typed:gsub("[^%d%.]","")
        player.menu.joinAddress=(player.menu.joinAddress..typed):sub(1,15)
      end
    elseif tonumber(event.type) == 0x300 then
      local keyEvent=ffi.cast("SDL_KeyboardEvent *",event)
      if keyEvent["repeat"]==0 then
        local commandKey=require("bit").band(keyEvent.mod,0x0CC0)~=0 -- Cmd or Ctrl
        if commandKey and keyEvent.scancode==59 then -- Ctrl+F2: show / hide the fps meter
          player.fpsMeter.toggle()
        elseif player.menu.open and commandKey and keyEvent.sym==118 and
          (player.menu.editField~=nil or player.menu.page=="join") then
          player.menuPaste()
        elseif player.menu.open then
          local field=player.menu.editField
          if (field=="accountUser" or field=="accountPassword") and keyEvent.sym==8 then
            local key=field=="accountUser" and "accountUser" or "accountPassword"
            player.menu[key]=(player.menu[key] or ""):sub(1,-2)
          elseif field=="accountUser" and (keyEvent.sym==13 or keyEvent.sym==9) then
            player.menu.editField="accountPassword"
          elseif field=="accountPassword" and keyEvent.sym==9 then
            player.menu.editField="accountUser"
          elseif field=="accountPassword" and keyEvent.sym==13 then
            player.submitAccount("signin")
          elseif player.menu.editField=="name" and keyEvent.sym==8 then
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
              player.menu.editField=nil
              player.menu.accountPassword=""
              player.menu.page=(page=="join" or page=="browse") and "multiplayer" or "main"
              player.menu.networkMessage=""
            end
          end
        elseif player.weaponMenu.open and not player.chat.open and (keyEvent.sym==13 or keyEvent.sym==1073741912) then
          player.weaponMenu.confirm() -- Enter: take it out
        elseif player.weaponMenu.open and not player.chat.open and keyEvent.sym==27 then
          player.weaponMenu.close()
          pauseMenu.escapeHeld=true -- (Esc closes the picker, not opens the pause menu)
        elseif not player.chat.open and not pauseMenu.open and not pauseMenu.consoleOpen and
          keyEvent.scancode>=30 and keyEvent.scancode<=36 and not player.dead and
          not player.sandbox.menuOpen and not player.inVehicle() then
          player.weaponMenu.key(keyEvent.scancode-29) -- 1 to 7: the weapon picker
        elseif player.chat.open then
          if commandKey and keyEvent.sym==118 then
            local text=SDL.SDL_GetClipboardText()
            if text~=nil then
              local pasted=ffi.string(text):gsub("[^ -~]","")
              SDL.SDL_free(text)
              player.chat.input=(player.chat.input..pasted):sub(1,60)
            end
          elseif keyEvent.sym==13 then
            player.sendChat()
          elseif keyEvent.sym==8 then
            player.chat.input=player.chat.input:sub(1,-2)
          elseif keyEvent.sym==27 then
            player.closeChat()
          end
        elseif keyEvent.sym==47 and not pauseMenu.open and not pauseMenu.consoleOpen then
          player.openChat()
        elseif pauseMenu.consoleOpen then
          if keyEvent.sym==13 then
            pauseMenu.addConsoleLine(">"..pauseMenu.consoleInput)
            pauseMenu.executeConsoleCommand()
          elseif keyEvent.sym==8 then
            pauseMenu.consoleInput=pauseMenu.consoleInput:sub(1,-2)
          elseif keyEvent.sym==27 then
            pauseMenu.closeDeveloperConsole()
            pauseMenu.escapeHeld=true
          elseif keyEvent.scancode==53 then
            pauseMenu.closeDeveloperConsole()
          end
        elseif keyEvent.scancode==53 and not pauseMenu.open and
          not player.menu.open then
          pauseMenu.openDeveloperConsole()
        elseif keyEvent.scancode==20 and keyEvent["repeat"]==0 and not pauseMenu.open and
          not player.menu.open and not player.dead then
          player.sandbox.toggleMenu() -- Q: spawn menu
        elseif keyEvent.scancode==29 and not pauseMenu.open and not player.menu.open then
          player.sandbox.undo() -- Z: undo
        end
      end
    elseif tonumber(event.type) == SDL_MOUSEMOTION then
      local me = ffi.cast("SDL_MouseMotionEvent *", event)
      if player.menu.open then
        player.menu.mouseX,player.menu.mouseY=me.x,me.y
      elseif pauseMenu.open or pauseMenu.consoleOpen then
        pauseMenu.mouseX,pauseMenu.mouseY=me.x,me.y
      elseif player.vr.on and me.which~=0x5A then
        -- Desk VR: the real mice move your hands, not the view (the
        -- controller's right stick still looks: its movement is marked 0x5A)
      elseif player.sandbox.turningHeld() then
        player.sandbox.turnHeld(me.xrel,me.yrel) -- (physgun + E: the mouse turns the prop)
      elseif not pauseMenu.consoleOpen and not player.chat.open and not player.sandbox.menuOpen then
        local look=0.0022*(player.scopeLook or 1) -- slower through the crossbow glass
        camera.yaw = camera.yaw + me.xrel * look
        camera.pitch = clamp(camera.pitch - me.yrel * look, -1.45, 1.45)
      end
    elseif (tonumber(event.type) == SDL_MOUSEBUTTONDOWN or tonumber(event.type) == SDL_MOUSEBUTTONUP) and
      player.twoPlayers.helper() and player.twoPlayers.eventPlayer()==2 and
      not player.menu.open and not pauseMenu.open and not player.sandbox.menuOpen then
      -- TWO PLAYERS, PLAYER 2 SPAWN MENU: player 2's clicks only work the
      -- spawn menu panel (never fire, never move player 1)
      local be = ffi.cast("SDL_MouseButtonEvent *", event)
      if be.button == SDL_LEFT_MOUSE_BUTTON and be.state == 1 and player.sandbox.sideHit(be.x,be.y,width,height) then
        player.sandbox.menuClick(be.x,be.y,width,height)
      end
    elseif tonumber(event.type) == SDL_MOUSEBUTTONDOWN or tonumber(event.type) == SDL_MOUSEBUTTONUP then
      local be = ffi.cast("SDL_MouseButtonEvent *", event)
      if be.button == 3 and be.state == 1 and player.weaponMenu.open and not player.menu.open and
        not pauseMenu.open then
        player.weaponMenu.cancel() -- right click: close the picker
      end
      if be.button == SDL_LEFT_MOUSE_BUTTON then
        if be.state == 1 then
          if player.menu.open then
            player.menu.mouseX,player.menu.mouseY=be.x,be.y
            player.handleMenuClick(be.x,be.y)
          elseif pauseMenu.open then
            pauseMenu.mouseX,pauseMenu.mouseY=be.x,be.y
            local action=player.pauseUI.click(be.x,be.y,width,height)
            if action=="resume" then
              pauseMenu.open=false
              pauseMenu.suppressAttack=true
              SDL.SDL_SetRelativeMouseMode(1)
              SDL.SDL_ShowCursor(0)
              last=player.frameTicks()
            elseif action=="quit" then
              running=false
            elseif action=="leave" then
              player.leaveGame()
            elseif action and action:sub(1,4)=="map:" and not player.netWorld.canChangeMap() then
              player.sandbox.netSay("ONLY THE HOST CAN CHANGE THE MAP")
              pauseMenu.open=false
              pauseMenu.suppressAttack=true
              SDL.SDL_SetRelativeMouseMode(1)
              SDL.SDL_ShowCursor(0)
              last=player.frameTicks()
            elseif action and action:sub(1,4)=="map:" then
              -- MAPS: go to the map and back into the game
              player.loadMap(action:sub(5))
              pauseMenu.open=false
              pauseMenu.suppressAttack=true
              SDL.SDL_SetRelativeMouseMode(1)
              SDL.SDL_ShowCursor(0)
              last=player.frameTicks()
            end
          elseif player.sandbox.menuOpen then
            player.sandbox.menuClick(be.x,be.y,width,height)
          elseif player.weaponMenu.open then
            player.weaponMenu.confirm() -- left click: take it out
            pauseMenu.suppressAttack=true
          elseif not player.dead and not pauseMenu.consoleOpen and not player.chat.open then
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
  if player.chat.open then
    if player.menu.open or pauseMenu.consoleOpen then player.closeChat() else keys=player.chat.noKeys end
  end
  local escapeDown=keys[41]~=0
  if not player.menu.open and not pauseMenu.consoleOpen and
    escapeDown and not pauseMenu.escapeHeld then
    if player.sandbox.menuOpen then
      player.sandbox.setMenu(false) -- Esc closes the spawn menu first
    elseif pauseMenu.open and player.pauseUI.page~="main" then
      player.pauseUI.page="main"
    elseif not pauseMenu.open then
      -- opens after this frame is drawn: that picture stays behind the menu
      player.pauseUI.pending=true
      player.pauseUI.page="main"
    else
      pauseMenu.open=false
    end
    weapon.attackHeld=false
    weapon.swinging=false
    weapon.attackBox=nil
    if not player.pauseUI.pending then
      SDL.SDL_SetRelativeMouseMode(pauseMenu.open and 0 or 1)
      SDL.SDL_ShowCursor(pauseMenu.open and 1 or 0)
    end
    if not pauseMenu.open then pauseMenu.suppressAttack=true end
    last=player.frameTicks()
  end
  pauseMenu.escapeHeld=escapeDown

  if pauseMenu.open and not player.menu.open then
    local pausedButtons=tonumber(SDL.SDL_GetMouseState(menuMouseX,menuMouseY)) or 0
    pauseMenu.mouseX=menuMouseX[0]
    pauseMenu.mouseY=menuMouseY[0]
    player.pauseUI.hold(pauseMenu.mouseX,pauseMenu.mouseY,pausedButtons%2==1,width,height)
    if keys[40]~=0 then
      pauseMenu.open=false
      pauseMenu.suppressAttack=true
      SDL.SDL_SetRelativeMouseMode(1)
      SDL.SDL_ShowCursor(0)
      last=player.frameTicks()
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
    player.serverList.update()
    player.profilePics.update()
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
      player.netWorld.update(0)
      player.deathmatch.update(0)
      player.syncPortalSetting()
      player.updatePublicServer()
    end
    player.drawStartMenu()
  elseif pauseMenu.consoleOpen then
    pauseMenu.drawConsole()
  elseif pauseMenu.open then
    drawPauseMenu()
  else
  local modeBeforeInput=weapon.mode
  local equippedBeforeInput=weapon.equipped
  local mouseButtons=tonumber(SDL.SDL_GetMouseState(nil,nil)) or 0
  local leftMouseDown=mouseButtons%2==1
  if player.dead then
    weapon.attackHeld=false
    weapon.attackPressed=false
  elseif pauseMenu.suppressAttack or player.chat.open or player.weaponMenu.open then
    weapon.attackHeld=false
    weapon.attackPressed=false
    if not leftMouseDown and not player.chat.open then pauseMenu.suppressAttack=false end
  else
    if leftMouseDown and not weapon.attackHeld then weapon.attackPressed=true end
    weapon.attackHeld=leftMouseDown
  end
  if player.sandbox.tool or player.sandbox.menuOpen then -- the mod's tool or menu has the mouse
    weapon.attackPressed=false
    weapon.attackHeld=false
  end

  -- (1 to 7: the weapon picker, weapon/weapon_menu.lua, in the key events)
  player.weaponMenu.update(player.frameDt or 1/60)

  if not player.dead and weapon.equipped and
    (not equippedBeforeInput or modeBeforeInput~=weapon.mode) then
    weapon.equipAnimationTime=0
  end

  player.sandbox.update(player.frameDt or 1/60,keys,player.weaponMenu.busy(player.rightButtonDown()) or player.dead or player.chat.open or
    player.buggy.driving or player.plane.flying) -- Q menu props, tools and seats
  player.gadgets.update(player.frameDt or 1/60,keys,player.weaponMenu.busy(player.rightButtonDown()) or player.dead or player.chat.open or player.inVehicle() or
    player.sandbox.seat~=nil) -- flamethrower, rocket launcher, paint gun, spike shield
  player.updateModEngineSound(player.frameDt or 1/60) -- mod engines: the buggy's engine sound
  player.updateMap(player.frameDt or 1/60) -- lava, the volcano
  player.updateGrab(player.frameDt or 1/60,keys) -- E: pick up / drop a small box (first)
  local useDown=keys[8]~=0 and not player.eTaken
  if not player.dead and useDown and not player.crushButton.useHeld and
    player.nearCrushButton() and not player.inVehicle() then
    player.pressCrushButton()
  end
  player.crushButton.useHeld=useDown

  -- F: flashlight on / off (driving: the car's headlights instead)
  local flashDown=keys[9]~=0
  if flashDown and not player.flashHeld and not pauseMenu.consoleOpen and not player.chat.open then
    if player.buggy.driving then
      player.buggy.lightsOn=not player.buggy.lightsOn
    elseif player.sandbox.toggleSeatLights() then
      -- (a driver seat with LIGHT props wired to it: they switched)
    elseif not player.plane.flying then
      player.flashlightOn=not player.flashlightOn
    end
  end
  player.flashHeld=flashDown
  local reloadDown=keys[21]~=0
  if not player.dead and weapon.equipped and reloadDown and not reloadPressed then
    if weapon.mode=="crossbow" then
      startCrossbowReload() -- (sounds play as each stage starts)
    else
      startPistolReload()
    end
  end
  reloadPressed=reloadDown

  if player.inVehicle() then
    if weapon.equipped then
      player.weaponBeforeVehicle=weapon.mode
      weapon.equipped=false
    end
    weapon.attackPressed,weapon.attackHeld,weapon.swinging,weapon.attackBox=false,false,false,nil
    weapon.reloadStage=0
  elseif player.weaponBeforeVehicle then
    if not player.dead and weapon.mode==player.weaponBeforeVehicle then
      weapon.equipped=true
      weapon.equipAnimationTime=0
    end
    player.weaponBeforeVehicle=nil
  end

  local f1Down = keys[58] ~= 0
  if not player.dead and not player.airPump.inflateTime and f1Down and not freeCamera.f1Pressed then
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

  local now = player.frameTicks()
  local dt = math.min((now - last) / 1000, 0.05)
  if not player.menu.open and not pauseMenu.open and not player.windowAway then
    player.stats.play((now - last) / 1000)
  end
  last = now
  player.frameDt=dt
  if player.fpsGuard(now,player.menu.open or pauseMenu.open or player.windowAway) then running=false end -- 0-1 fps even on low graphics: leave
  player.updateProps(dt)
  player.updatePhysCubes(dt,keys)
  if player.maps.current.snow then player.snow.update(dt,player,player.buggy,player.lowGraphics) end
  player.updateAliveRagdoll(dt)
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
  player.casings.update(dt)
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

  -- no moving while dead or while the air pump show plays
  local length = (player.dead or player.airPump.inflateTime or player.inVehicle()) and 0 or
    math.sqrt(dx * dx + dz * dz)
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

    player.moveStepX, player.moveStepZ = player.surfaceMove(dx, dz, length, speed, dt) -- (ice: slide; water: wade)
    if player.moveStepX then
    local moveX = player.moveStepX
    local moveZ = player.moveStepZ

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
        if player.physBlocked(x,player.y,z,playerHeight) then return true end
        if not player.buggy.driving and
          player.insideBuggy(x,player.y+0.5,z,player.radius) and
          not player.insideBuggy(player.x,player.y+0.5,player.z,player.radius) then
          return true -- the car is solid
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

    local pumped = player.aliveRagdoll and (player.aliveRagdoll.standRise or 0) or 0
    local targetEye = player.bonesCrushed and (0.35+1.35*pumped) or (player.crouching and 1.05 or 1.7)
    player.eyeHeight = player.eyeHeight + (targetEye - player.eyeHeight) * math.min(1, dt * 12)
    local eyeHeight = player.eyeHeight
    camera.x = player.x
    camera.y = player.y + eyeHeight
    camera.z = player.z

    local floorHeight = supportHeight(player.x, player.z)
    player.grounded = math.abs(player.y - floorHeight) < 0.02

    local wantsCrouch = keys[224] ~= 0 or player.bonesCrushed -- no bones: can't stand up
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

    if not player.dead and not player.bonesCrushed and not player.inVehicle() and
      keys[44] ~= 0 and not jumpPressed then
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
      local distance=player.plane.flying and 11 or 3.6
      local forwardX=math.sin(camera.yaw)*math.cos(camera.pitch)
      local forwardY=math.sin(camera.pitch)
      local forwardZ=math.cos(camera.yaw)*math.cos(camera.pitch)
      camera.x,camera.y,camera.z=player.cameraSafe(player.x,player.y+1.5,player.z,
        player.x-forwardX*distance,math.max(0.3,player.y+1.5-forwardY*distance),
        player.z-forwardZ*distance)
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
      -- Footstep noise the enemy can hear: running is loud, crouching is quiet.
      local running=keys[225]~=0 and not player.crouching
      player.noise={x=player.x,z=player.z,id=player.footstepCount,
        radius=player.crouching and 3 or (running and 15 or 8)}
    end
  else
    player.footstepTimer=0
  end

  player.network:update(player.x,player.y,player.z,
    freeCamera.active and freeCamera.playerYaw or camera.yaw,
    (weapon.equipped and not player.dead) and weapon.mode or "none",
    player.serverList.settings.name,player.vehicleText())
  player.netHandover.update(SDL.SDL_GetTicks()/1000)
  player.netWorld.update(dt)
  player.deathmatch.update(dt)
  if player.deathmatch.active() then
    player.lockCheats() -- (deathmatch: no SHIELD ME / INF HEALTH / INF ARMOR CAR)
    if pauseMenu.consoleOpen then pauseMenu.closeDeveloperConsole() end
  end
  player.syncPortalSetting()
  player.updatePublicServer()
  player.updateChat()
  player.updateHealthStation(dt)
  player.updateBuggy(dt,keys)
  player.sandbox.applySeat() -- sitting in a mod seat: you ride along
  player.updatePlane(dt,keys)
  player.updateParachute(dt,keys)
  player.updateScope(dt)
  player.updateVehicleDamage(dt)
  player.updateFuel(dt)
  do -- the edge of the world: nobody walks or drives off it
    local edge=player.worldHalf-1
    local car=player.buggy
    player.x,player.z=clamp(player.x,-edge,edge),clamp(player.z,-edge,edge)
    if math.abs(car.x)>edge or math.abs(car.z)>edge then
      car.x,car.z=clamp(car.x,-edge,edge),clamp(car.z,-edge,edge)
      car.speed=0
    end
    if enemy.active then enemy.x,enemy.z=clamp(enemy.x,-edge,edge),clamp(enemy.z,-edge,edge) end
  end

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
    elseif weapon.mode=="forkknife" and weapon.attackHeld and not player.forkKnife.eatTime then
      player.forkKnifeSlash()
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
  player.updateForkKnifeEat(dt)
  -- DESK VR: the two mice move your hands; grab and fire (weapon/vr_desk.lua)
  if player.vr.on then
    -- your hands hold the weapons now: no first-person arms, gun or gadget
    weapon.equipped=false
    weapon.swinging=false
    player.gadgets.active=nil
    if player.sandbox.tool then player.sandbox.tool=nil end
  end
  player.vr.update(dt,not player.dead and not freeCamera.active,SDL.SDL_GetTicks()/1000)
  player.frameId=(player.frameId or 0)+1 -- (things drawn twice a frame can tell)
  weapon.attackPressed=false

  player.flushModelBatch()
  color(0, 0, 0)
  SDL.SDL_RenderClear(renderer)
  player.renderPortalViews()
  player.flushModelBatch()
  color(0, 0, 0)
  SDL.SDL_RenderClear(renderer)
  player.csharpRaster.beginFrame(width, height)
  player.sandbox.shake(true) -- (a blast close by)
  player.drawWorldScene({main=true})
  player.sandbox.shake(false)
  if not player.dead and not freeCamera.active and not player.inVehicle() and not player.sandbox.seat and
    not player.vr.on then
    -- the flamethrower, rocket launcher, revolver, shotgun... held by your own
    -- first-person arms. Drawn into the same depth buffer as the world (its
    -- own squeezed layer in front, see weapon/gadgets.lua), so the gun's parts
    -- and your hands cover each other correctly.
    player.flushModelBatch()
    player.csharpRaster.setLayer(2)
    player.viewDepth=player.gadgets.VIEW_DEPTH
    player.screenRoll=player.gunScreenRoll() -- (gun mode: the controller's twist)
    player.gadgets.drawView(characterRig and characterRig.firstPersonArmTriangles and
      function(hands) return prepareFirstPersonMale07Arms(nil,nil,hands) end or nil)
    player.flushModelBatch()
    player.screenRoll=nil
    player.viewDepth=nil
  end
  if not player.dead and not freeCamera.active then player.vr.draw() end -- Desk VR hands and pistols
  player.flushModelBatch()
  player.csharpRaster.endFrame()

  if weapon.attackBox and not freeCamera.active then
    drawAttackBox(weapon.attackBox)
  end

  if not player.dead and freeCamera.active then
    if not player.inVehicle() then drawPlayerCharacter() end -- (seated body is drawn with the world)
  elseif not player.dead and weapon.equipped and player.scoped() then
    player.drawScope() -- looking through the crossbow glass
  elseif not player.dead and weapon.equipped then
    player.screenRoll=player.gunScreenRoll() -- (gun mode: the controller's twist)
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
    elseif weapon.mode=="forkknife" then
      player.drawForkKnifeView(swing,animation)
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
    if weapon.mode=="forkknife" and player.forkKnife.eatTime then player.drawForkKnifeFork() end
    player.flushModelBatch()
    player.screenRoll=nil
  end

  if not player.dead and not freeCamera.active and not player.scoped() and not player.vr.on then drawCrosshair() end
  if not freeCamera.active then player.drawPortalHud() end
  player.drawScoreboard()
  if not player.dead and player.nearCrushButton() then
    player.hintText("PRESS E",width*0.5-24,height*0.5+28,255,225,120)
  end
  player.drawGrabHint()
  player.drawPhysHint()
  player.sandbox.drawHud(width,height)
  player.gadgets.drawHud(width,height)
  if player.maps.current.id=="training" then player.training.drawHud(width,height) end
  if not player.dead and not freeCamera.active then player.vr.drawHud(width,height) end
  player.deathmatch.drawHud(width,height) -- (deathmatch: scores, kill feed, the winner)
  if not player.dead and not player.weaponMenu.open and SDL.SDL_GetRelativeMouseMode()~=0 then
    player.controller.drawBar(width,height) -- (the controller's buttons; not over the weapon picker's hint)
  end
  if not player.dead and not freeCamera.active then player.drawForkKnifeHint() end
  player.drawBuggyHint()
  player.drawParachuteHint()
  player.drawPlaneHint()
  if player.pumpBannerTime and player.pumpBannerTime>0 then
    player.pumpBannerTime=player.pumpBannerTime-dt
    local flash=math.floor(player.pumpBannerTime*8)%2==0
    drawDebugText("BONES RESTORED!",width*0.5-45,height*0.5-60,
      flash and 255 or 140,flash and 235 or 210,flash and 120 or 255)
  end
  if player.bonesCrushed and not player.dead then
    drawDebugText(player.airPump.inflateTime and "PUMPING BONES BACK..." or
      "NO BONES - CRAWL TO THE AIR PUMP BEHIND THE CRUSHER",
      width*0.5-150,height*0.5+46,140,210,255)
  end
  drawPlayerHealth()
  player.drawChat()
  if player.dead then
    local countdown=tostring(math.max(1,math.ceil(player.respawnTimer)))
    color(20,25,30)
    rect(width*0.5-18,height-74,36,48)
    drawDebugText(countdown,width*0.5-4,height-66,245,225,170)
  end
  if weapon.equipped and weapon.mode=="pistol" then drawAmmoHud() end
  player.sandbox.drawMenu(width,height)
  if not player.dead then player.weaponMenu.draw(width,height) end
  player.fpsMeter.draw(drawDebugText,function(x,y,w,h,r,g,b) color(r,g,b) rect(x,y,w,h) end,width,height)
  player.flushModelBatch()
  if player.pauseUI.pending then
    -- Esc: keep this frame as the frozen picture behind the pause menu
    player.pauseUI.pending=false
    player.pauseUI.capture()
    pauseMenu.open=true
    SDL.SDL_SetRelativeMouseMode(0)
    SDL.SDL_ShowCursor(1)
  end
  player.pauseUI.brighten(0,0,width,height) -- SETTINGS: BRIGHTNESS
  SDL.SDL_RenderPresent(renderer)
  end
end

SDL.SDL_SetRelativeMouseMode(0)
for _,chunk in pairs(soundChunks) do
  MIX.Mix_FreeChunk(chunk)
end
if audioReady then MIX.Mix_CloseAudio() end
MIX.Mix_Quit()
pcall(player.network.goodbye,player.network) -- (host: the next host takes over at once)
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
pcall(player.stats.flush) -- last save of kills, deaths and play time
pcall(player.twoPlayers.stop) -- (TWO PLAYERS: player 2's window closes too)
if player.publicAnnounced then player.serverList.remove(true) end
IMG.IMG_Quit()
SDL.SDL_DestroyRenderer(renderer)
SDL.SDL_DestroyWindow(window)
SDL.SDL_Quit()
