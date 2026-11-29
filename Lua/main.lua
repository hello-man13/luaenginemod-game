-- LuaJIT + SDL2 software 3D demo (no Love2D and no LuaSDL2 binding)
-- Run with: luajit main.lua

local ffi = require("ffi")
local scriptPath = debug.getinfo(1, "S").source:sub(2)
local scriptDirectory = scriptPath:match("^(.*[/\\])") or ""
local weaponAnimation = dofile(scriptDirectory .. "weapon/animation.lua")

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

int SDL_Init(Uint32 flags);
void SDL_Quit(void);
SDL_Window *SDL_CreateWindow(const char *title, int x, int y, int w, int h, Uint32 flags);
void SDL_DestroyWindow(SDL_Window *window);
void SDL_SetWindowTitle(SDL_Window *window, const char *title);
SDL_Renderer *SDL_CreateRenderer(SDL_Window *window, int index, Uint32 flags);
void SDL_DestroyRenderer(SDL_Renderer *renderer);
void SDL_SetWindowSize(SDL_Window *window, int w, int h);
void SDL_GetWindowSize(SDL_Window *window, int *w, int *h);
int SDL_PollEvent(void *event);
int SDL_RenderSetLogicalSize(SDL_Renderer *renderer, int w, int h);
void SDL_RenderPresent(SDL_Renderer *renderer);
int SDL_SetRenderDrawColor(SDL_Renderer *renderer, Uint8 r, Uint8 g, Uint8 b, Uint8 a);
int SDL_RenderClear(SDL_Renderer *renderer);
int SDL_RenderFillRect(SDL_Renderer *renderer, const void *rect);
int SDL_RenderDrawLine(SDL_Renderer *renderer, int x1, int y1, int x2, int y2);
int SDL_RenderDrawPoint(SDL_Renderer *renderer, int x, int y);
int SDL_RenderGeometry(SDL_Renderer *renderer, SDL_Texture *texture, const SDL_Vertex *vertices, int num_vertices, const int *indices, int num_indices);
SDL_RWops *SDL_RWFromConstMem(const void *mem, int size);
SDL_RWops *SDL_RWFromFile(const char *file, const char *mode);
SDL_Texture *SDL_CreateTextureFromSurface(SDL_Renderer *renderer, SDL_Surface *surface);
void SDL_FreeSurface(SDL_Surface *surface);
void SDL_DestroyTexture(SDL_Texture *texture);
const char *SDL_GetError(void);
int SDL_SetRelativeMouseMode(int enabled);
Uint32 SDL_GetMouseState(int *x, int *y);
void SDL_StopTextInput(void);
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

local home = os.getenv("HOME") or ""
local SDL = ffi.load(home .. "/.homebrew/lib/libSDL2.dylib")
local IMG = ffi.load(home .. "/.homebrew/lib/libSDL2_image.dylib")
local MIX = ffi.load(home .. "/.homebrew/lib/libSDL2_mixer.dylib")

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

local window = SDL.SDL_CreateWindow("Lua 3D Engine", 0x2FFF0000, 0x2FFF0000,
  1280, 720, SDL_WINDOW_SHOWN + SDL_WINDOW_RESIZABLE)
if window == nil then
  io.stderr:write("SDL_CreateWindow failed\n")
  SDL.SDL_Quit()
  return
end

local renderer = SDL.SDL_CreateRenderer(window, -1, SDL_RENDERER_ACCELERATED)
if renderer == nil then
  io.stderr:write("SDL_CreateRenderer failed\n")
  SDL.SDL_DestroyWindow(window)
  SDL.SDL_Quit()
  return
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
  x = 0,
  y = 0,
  z = -8,
  radius = 0.35,
  height = 1.8,
  standingHeight = 1.8,
  crouchingHeight = 1.1,
  crouching = false,
  velocityY = 0,
  grounded = true,
  bonusJumpAvailable = false,
}

local jumpPressed = false
local onePressed = false
local twoPressed = false
local freeCamera = {
  active = false,
  f1Pressed = false,
  modelX = 0,
  modelY = 0,
  modelZ = 0,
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
}
local playerHealth = 100

local inventory = {
  slots = { "Crowbar", "Pistol" },
  selected = 1,
}

local weapon = {
  name = "Crowbar",
  mode = "crowbar",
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
  reloadStage = 0,
  reloadTime = 0,
  reload1Duration = 0.58,
  reload2Duration = 0.22,
}

local function clamp(v, lo, hi)
  if v < lo then return lo end
  if v > hi then return hi end
  return v
end

local function color(r, g, b, a)
  SDL.SDL_SetRenderDrawColor(renderer, r, g, b, a or 255)
end

local function rect(x, y, w, h)
  local r = ffi.new("SDL_Rect", math.floor(x), math.floor(y), math.max(1, math.ceil(w)), math.max(1, math.ceil(h)))
  SDL.SDL_RenderFillRect(renderer, r)
end

local function line(x1, y1, x2, y2)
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

local function line3D(a, b, r, g, b2)
  local ax, ay = project(a[1], a[2], a[3])
  local bx, by = project(b[1], b[2], b[3])
  if ax and bx then
    color(r, g, b2)
    line(ax, ay, bx, by)
  end
end

local function fillProjectedPolygon(projected, r, g, b)
  if #projected < 3 then return end
  color(r, g, b)
  local count = #projected
  local yMin = math.floor(projected[1][2])
  local yMax = math.floor(projected[1][2])
  for _, point in ipairs(projected) do
    yMin = math.min(yMin, math.floor(point[2]))
    yMax = math.max(yMax, math.floor(point[2]))
  end

  yMin = math.max(0, yMin)
  yMax = math.min(height - 1, yMax)
  for y = yMin, yMax do
    local intersections = {}
    for i = 1, count do
      local j = i % count + 1
      local ax, ay = projected[i][1], projected[i][2]
      local bx, by = projected[j][1], projected[j][2]
      if (ay <= y and by > y) or (by <= y and ay > y) then
        intersections[#intersections + 1] = ax + (y - ay) * (bx - ax) / (by - ay)
      end
    end

    table.sort(intersections)
    for i = 1, #intersections - 1, 2 do
      local x1 = math.max(0, math.floor(intersections[i]))
      local x2 = math.min(width - 1, math.ceil(intersections[i + 1]))
      if x2 >= x1 then
        rect(x1, y, x2 - x1 + 1, 1)
      end
    end
  end
end

local function fillPolygon(points, r, g, b)
  local projected = {}
  for _, point in ipairs(points) do
    local px, py = project(point[1], point[2], point[3])
    if not px then return end
    projected[#projected + 1] = { px, py }
  end
  fillProjectedPolygon(projected, r, g, b)
end

local function drawBackground()
  color(95, 160, 220)
  rect(0, 0, width, height * 0.56)

  color(205, 225, 238)
  rect(0, height * 0.56, width, height * 0.44)

  color(255, 220, 120)
  local sx, sy, sr = width * 0.78, height * 0.16, 38
  for y = -sr, sr do
    for x = -sr, sr do
      if x*x + y*y <= sr*sr then
        rect(sx + x, sy + y, 1, 1)
      end
    end
  end
end

local function drawGround()
  fillPolygon({{-40, 0, -40}, {40, 0, -40}, {40, 0, 40}, {-40, 0, 40}}, 55, 145, 65)

  local tileSize = 4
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
  local shades={1.0,0.82,0.9,1.08,0.94,0.76}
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
  local palette=enemy.flashTime>0 and {255,220,210} or {205,48,42}
  drawCube(enemy.x,enemy.y,enemy.z,enemy.size,palette)
  drawCube(enemy.x+enemy.size*0.48,enemy.y+0.12,enemy.z-enemy.size*0.18,0.34,{48,53,58})
  drawCube(enemy.x+enemy.size*0.48,enemy.y+0.23,enemy.z-enemy.size*0.43,0.22,{70,76,80})
  if enemy.shotFlash>0 then
    drawCube(enemy.x+enemy.size*0.48,enemy.y+0.23,enemy.z-enemy.size*0.58,0.18,{255,210,65})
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
    rect(x,y,barWidth*enemy.health/6,barHeight)
  end
end

local drawModelTriangle
local pistolMesh,pistolBounds,pistolTextures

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
    }
  end
end
local function drawPistol(swing, animation)
  do
  local ok, err = pcall(function()
    local magMesh,magBounds,magTextures=loadGLBModel(assetPath("g19_magazine.glb"),"magazine",true)
    ammoBlock:setModel(magMesh,magBounds,magTextures,function(p,t,tx) drawModelTriangle(p,t,tx) end)
  end)
  if not ok then print("MAGAZINE MODEL ERROR: " .. tostring(err)) end
end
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
  local cfg = weaponAnimation.pistol
  animation = animation or cfg.recoil
  local debugMuzzle = false  -- true = flash stays on + magenta tip marker
  do
    local f5 = SDL.SDL_GetKeyboardState(nil)[62] ~= 0
    if f5 and not cfg._f5Held then
      local ok, fresh = pcall(dofile, scriptDirectory .. "weapon/animation.lua")
      if ok and fresh.pistol then
        cfg.muzzle = fresh.pistol.muzzle
        print("muzzle reloaded")
      else
        print("reload failed: " .. tostring(fresh))
      end
    end
    cfg._f5Held = f5
  end
  local x = width*cfg.anchor.x + cfg.position.x + animation.move.x*swing
  local y = height*cfg.anchor.y + cfg.position.y + animation.move.y*swing
  local depthOffset = cfg.position.z + animation.move.z*swing

  if weapon.reloadStage==1 then
    y=y+math.sin(math.min(1,weapon.reloadTime/weapon.reload1Duration)*math.pi)*48
  elseif weapon.reloadStage==2 then
    y=y-math.sin(math.min(1,weapon.reloadTime/weapon.reload2Duration)*math.pi)*18
  end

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

  color(20,25,29)
  rect(width-94,height-38,82,24)
  for round=1,weapon.magazineSize do
    color(round<=weapon.ammo and 226 or 65,round<=weapon.ammo and 179 or 73,round<=weapon.ammo and 74 or 76)
    rect(width-88+(round-1)*12,height-32,8,12)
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
SDL.SDL_SetRelativeMouseMode(1)

local last = SDL.SDL_GetTicks()
local running = true

local function playerTouchesCube(x, feetY, z)
  for _, cube in ipairs(cubes) do
    local cx, cy, cz, size = cube[1], cube[2], cube[3], cube[4]
    local h = size * 0.5

    local overlapsX = x + player.radius > cx-h and x - player.radius < cx+h
    local overlapsZ = z + player.radius > cz-h and z - player.radius < cz+h
    local overlapsY = feetY + player.height > cy-h and feetY < cy+h

    if overlapsX and overlapsZ and overlapsY then
      return true
    end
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
  local highest = 0
  for _, cube in ipairs(cubes) do
    local cx, cy, cz, size = cube[1], cube[2], cube[3], cube[4]
    local h = size * 0.5
    local insideX = x + player.radius > cx-h and x - player.radius < cx+h
    local insideZ = z + player.radius > cz-h and z - player.radius < cz+h
    if insideX and insideZ then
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

  if player.y < 0 then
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

local function loadGLBModel(path,label,applyNodeTransforms)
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
    local function visitNode(nodeIndex,parentMatrix)
      local node=document.nodes[nodeIndex+1]
      if not node then return end
      local localMatrix=node.matrix or identityMatrix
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
      for materialIndex,material in ipairs(document.materials or {}) do
        local pbr=material.pbrMetallicRoughness
        local textureInfo=pbr and pbr.baseColorTexture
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
              local texture=SDL.SDL_CreateTextureFromSurface(renderer,surface)
              SDL.SDL_FreeSurface(surface)
              if texture ~= nil then
                modelTextures[materialIndex-1]=texture
              else
                io.stderr:write("Could not create SDL texture for GLB material ", materialIndex-1, "\n")
              end
            else
              io.stderr:write("Could not decode GLB base-color image for material ", materialIndex-1, "\n")
            end
          end
        end
      end
      local textureCount=0
      for _ in pairs(modelTextures) do textureCount=textureCount+1 end
      io.stdout:write("Loaded ", textureCount, " ",label or "GLB"," base-color textures\n")

      local modelMesh={}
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

          for vertexIndex=0,position.count-1 do
            local x=floatPtr[vertexIndex*3]
            local y=floatPtr[vertexIndex*3+1]
            local z=floatPtr[vertexIndex*3+2]
            vertices[vertexIndex+1]={x,y,z}
            minX,maxX=math.min(minX,x),math.max(maxX,x)
            minY,maxY=math.min(minY,y),math.max(maxY,y)
            minZ,maxZ=math.min(minZ,z),math.max(maxZ,z)
          end

          local indices=document.accessors[primitive.indices+1]
          local indexView=document.bufferViews[indices.bufferView+1]
          local indexOffset=(indexView.byteOffset or 0)+(indices.byteOffset or 0)
          local triangles={}
          local materialIndex=primitive.material or -1
          local function addTriangle(a,b,c)
            triangles[#triangles+1]={
              vertices[a+1],vertices[b+1],vertices[c+1],materialIndex,
              uvs[a+1] or {0,0},uvs[b+1] or {0,0},uvs[c+1] or {0,0},meshIndex-1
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

      if applyNodeTransforms then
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
            transformedMesh[#transformedMesh+1]=transformedTriangle
          end
        end
        modelMesh=transformedMesh
      end
      local modelBounds={minX=minX,minY=minY,minZ=minZ,maxX=maxX,maxY=maxY,maxZ=maxZ}
      return modelMesh,modelBounds,modelTextures
    end
    binHeader=binHeader+8+chunkLength
  end
end

crowbarMesh,crowbarBounds,crowbarTextures=loadGLBModel(assetPath("crowbar.glb"),"crowbar")
pistolMesh,pistolBounds,pistolTextures=loadGLBModel(assetPath("half_life_1_pistol.glb"),"pistol",true)

if crowbarMesh and #crowbarMesh == 0 then
  do
  local ok, err = pcall(function()
    local magMesh,magBounds,magTextures=loadGLBModel(assetPath("g19_magazine.glb"),"magazine",true)
    ammoBlock:setModel(magMesh,magBounds,magTextures,function(p,t,tx) drawModelTriangle(p,t,tx) end)
  end)
  if not ok then print("MAGAZINE MODEL ERROR: " .. tostring(err)) end
end
    crowbarMesh = nil
  end

drawModelTriangle=function(points,triangle,textures)
  local texture=textures and textures[triangle[4]]
  if texture then
    local vertices=ffi.new("SDL_Vertex[3]")
    for vertexIndex=1,3 do
      local vertex=vertices[vertexIndex-1]
      local uv=triangle[vertexIndex+4]
      vertex.position.x=points[vertexIndex][1]
      vertex.position.y=points[vertexIndex][2]
      vertex.color.r,vertex.color.g,vertex.color.b,vertex.color.a=255,255,255,255
      vertex.tex_coord.x=uv[1]
      vertex.tex_coord.y=uv[2]
    end
    if SDL.SDL_RenderGeometry(renderer,texture,vertices,3,nil,0)==0 then
      return
    end
  end

  local red,green,blue=156,96,38
  if triangle[4]==1 then red,green,blue=92,96,102 end
  fillProjectedPolygon(points,red,green,blue)
end

local function drawCrowbarTriangle(points,triangle)
  drawModelTriangle(points,triangle,crowbarTextures)
end

local function drawCrowbarModel(swing,animation)
  if not crowbarMesh or not crowbarBounds then return end
  animation=animation or weaponAnimation.swing1

  local centerX=(crowbarBounds.minX+crowbarBounds.maxX)*0.5
  local centerY=(crowbarBounds.minY+crowbarBounds.maxY)*0.5
  local centerZ=(crowbarBounds.minZ+crowbarBounds.maxZ)*0.5
  local sizeX=crowbarBounds.maxX-crowbarBounds.minX
  local sizeY=crowbarBounds.maxY-crowbarBounds.minY
  local sizeZ=crowbarBounds.maxZ-crowbarBounds.minZ
  local scale=(height*weaponAnimation.scale)/math.max(sizeX,sizeY,sizeZ)
  local pose=weaponAnimation.rotation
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
  local screenCenterX=width*weaponAnimation.anchor.x+weaponAnimation.position.x+
    swingMove.x*swing
  local screenCenterY=height*weaponAnimation.anchor.y+weaponAnimation.position.y+
    swingMove.y*swing
  local depthOffset=weaponAnimation.position.z+swingMove.z*swing

  for _,triangle in ipairs(crowbarMesh) do
    local projected={}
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
    end

    drawCrowbarTriangle(projected,triangle)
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

local function drawRightArm(swing,animation)
  animation=animation or weaponAnimation.swing1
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

local function drawCrowbarWorldModel()
  if not crowbarMesh or not crowbarBounds then return end

  local centerX=(crowbarBounds.minX+crowbarBounds.maxX)*0.5
  local centerY=(crowbarBounds.minY+crowbarBounds.maxY)*0.5
  local centerZ=(crowbarBounds.minZ+crowbarBounds.maxZ)*0.5
  local sizeX=crowbarBounds.maxX-crowbarBounds.minX
  local sizeY=crowbarBounds.maxY-crowbarBounds.minY
  local sizeZ=crowbarBounds.maxZ-crowbarBounds.minZ
  local scale=2.2/math.max(sizeX,sizeY,sizeZ)
  local visibleTriangles={}

  for _,triangle in ipairs(crowbarMesh) do
    local projected={}
    local depth=0
    local visible=true
    for vertexIndex=1,3 do
      local vertex=triangle[vertexIndex]
      local x=freeCamera.modelX+(vertex[1]-centerX)*scale
      local y=freeCamera.modelY+(vertex[2]-centerY)*scale
      local z=freeCamera.modelZ+(vertex[3]-centerZ)*scale
      local screenX,screenY,screenZ=project(x,y,z)
      if not screenX then
        visible=false
        break
      end
      projected[vertexIndex]={screenX,screenY}
      depth=depth+screenZ
    end

    if visible then
      visibleTriangles[#visibleTriangles+1]={
        points=projected,
        depth=depth/3,
        source=triangle,
      }
    end
  end

  table.sort(visibleTriangles,function(a,b) return a.depth>b.depth end)
  for _,triangle in ipairs(visibleTriangles) do
    drawCrowbarTriangle(triangle.points,triangle.source)
  end
end

local function drawPlayerCharacter()
  local characterTriangles={}
  local playerCosYaw=math.cos(freeCamera.playerYaw)
  local playerSinYaw=math.sin(freeCamera.playerYaw)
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
          player.x+tiltedX*playerCosYaw+localZ*playerSinYaw,
          player.y+centerY+tiltedY,
          player.z-tiltedX*playerSinYaw+localZ*playerCosYaw,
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
    local visible=true
    for vertexIndex=1,3 do
      local screenX,screenY,screenZ=project(triangle[vertexIndex][1],triangle[vertexIndex][2],triangle[vertexIndex][3])
      if not screenX then
        visible=false
        break
      end
      projected[vertexIndex]={screenX,screenY}
      depth=depth+screenZ
    end
    if visible then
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

local crowbarClangSound = assetPath("crowbar-clang.wav")
local crowbarClangVariationSound = assetPath("crowbarclang2.wav")
local crowbarSwingSound = assetPath("crowbar-swing.wav")
local pistolFireSound = assetPath("pl_gun3.wav")
local pistolReloadStartSound = assetPath("357_reload1.wav")
local pistolReloadFinishSound = assetPath("reload1.wav")
math.randomseed(os.time()+tonumber(SDL.SDL_GetTicks()))
local soundStatus = {swing=false,clang=false}
local soundChunks = {}
local debugGlyphs = {
  A={"010","101","111","101","101"},
  C={"111","100","100","100","111"},
  D={"110","101","101","101","110"},
  E={"111","100","110","100","111"},
  G={"111","100","101","101","111"},
  I={"111","010","010","010","111"},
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
  W={"101","101","101","111","101"},
  ["3"]={"110","001","011","001","110"},
}
local reloadPressed = false

local function updateAudioWindowTitle()
  local swingText=soundStatus.swing and "GREEN" or "RED"
  local clangText=soundStatus.clang and "GREEN" or "RED"
  SDL.SDL_SetWindowTitle(window,"Lua 3D Engine | Swing: "..swingText.." | Clang: "..clangText)
end

local function setSoundStatus(kind,success)
  soundStatus[kind]=success
  updateAudioWindowTitle()
end
updateAudioWindowTitle()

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

if audioReady then
  soundChunks.swing=loadGameSound(crowbarSwingSound,"swing")
  soundChunks.clang=loadGameSound(crowbarClangSound,"clang")
  soundChunks.clang2=loadGameSound(crowbarClangVariationSound,"clang variation")
  soundChunks.pistol=loadGameSound(pistolFireSound,"pistol fire")
  soundChunks.reloadStart=loadGameSound(pistolReloadStartSound,"pistol reload start")
  soundChunks.reloadFinish=loadGameSound(pistolReloadFinishSound,"pistol reload finish")
end

local function playGameSound(kind,statusKind)
  statusKind=statusKind or kind
  local chunk=soundChunks[kind]
  if not audioReady or chunk==nil then
    setSoundStatus(statusKind,false)
    io.stderr:write("Sound unavailable: ",kind," audio could not be played\n")
    return
  end
  local channel=MIX.Mix_PlayChannelTimed(-1,chunk,0,-1)
  local success=channel>=0
  setSoundStatus(statusKind,success)
  if not success then
    io.stderr:write("Could not start ",kind," sound: ",ffi.string(SDL.SDL_GetError()),"\n")
  end
  return success
end

local function startPistolReload()
  if weapon.mode~="pistol" or weapon.reloadStage>0 or weapon.ammo>=weapon.magazineSize then return end
  weapon.reloadStage=1
  weapon.reloadTime=0
  weapon.attackPressed=false
  weapon.attackHeld=false
  playGameSound("reloadStart")
end

local function drawDebugText(text,x,y,red,green,blue)
  color(red,green,blue)
  for characterIndex=1,#text do
    local glyph=debugGlyphs[text:sub(characterIndex,characterIndex)]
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

local function drawAudioDebug()
  color(17,25,30)
  rect(12,12,104,48)
  color(soundStatus.swing and 55 or 210,soundStatus.swing and 190 or 65,soundStatus.swing and 95 or 65)
  rect(20,20,12,12)
  drawDebugText("SWING",40,19,235,238,240)
  color(soundStatus.clang and 55 or 210,soundStatus.clang and 190 or 65,soundStatus.clang and 95 or 65)
  rect(20,40,12,12)
  drawDebugText("CLANG",40,39,235,238,240)
end

local pauseMenu = {open=false,escapeHeld=false,suppressAttack=false,mouseX=0,mouseY=0}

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
    local glyph=debugGlyphs[text:sub(characterIndex,characterIndex)]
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

local function drawPauseMenu()
  local buttons=pauseMenuButtons()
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

local function shootPistol()
  if weapon.reloadStage>0 or weapon.ammo<=0 then return end
  weapon.muzzleFlash=0.07
  weapon.attackCooldown=0.24
  weapon.ammo=weapon.ammo-1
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
    enemy.health=enemy.health-2
    enemy.flashTime=0.12
    if enemy.health<=0 then enemy.active=false end
  end
end

local function updateEnemy(dt)
  if not enemy.active then return end
  enemy.attackCooldown=math.max(0,enemy.attackCooldown-dt)
  enemy.contactCooldown=math.max(0,enemy.contactCooldown-dt)
  enemy.shotFlash=math.max(0,enemy.shotFlash-dt)
  enemy.flashTime=math.max(0,enemy.flashTime-dt)
  local toX,toZ=player.x-enemy.x,player.z-enemy.z
  local distance=math.sqrt(toX*toX+toZ*toZ)
  local stopDistance=5.5
  if distance>stopDistance then
    local step=math.min(distance-stopDistance,1.15*dt)
    enemy.x=enemy.x+toX/distance*step
    enemy.z=enemy.z+toZ/distance*step
  end

  if distance<=14 and enemy.attackCooldown<=0 then
    enemy.attackCooldown=1.15
    enemy.shotFlash=0.10
    local origin={enemy.x,enemy.y+0.23,enemy.z-enemy.size*0.55}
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
      if not blocked then playerHealth=math.max(0,playerHealth-8) end
    end
  end

  if distance<=enemy.size*0.5+player.radius and enemy.contactCooldown<=0 then
    playerHealth=math.max(0,playerHealth-12)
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

while running do
  
  while SDL.SDL_PollEvent(event) ~= 0 do
    if tonumber(event.type) == SDL_QUIT then
      running = false
    elseif tonumber(event.type) == SDL_WINDOWEVENT then
      local we = ffi.cast("SDL_WindowEvent *", event)
      if we.event == SDL_WINDOWEVENT_RESIZED or we.event == SDL_WINDOWEVENT_SIZE_CHANGED then
        width, height = we.data1, we.data2
      end
    elseif tonumber(event.type) == SDL_MOUSEMOTION then
      local me = ffi.cast("SDL_MouseMotionEvent *", event)
      if pauseMenu.open then
        pauseMenu.mouseX,pauseMenu.mouseY=me.x,me.y
      else
        camera.yaw = camera.yaw + me.xrel * 0.0022
        camera.pitch = clamp(camera.pitch - me.yrel * 0.0022, -1.45, 1.45)
      end
    elseif tonumber(event.type) == SDL_MOUSEBUTTONDOWN or tonumber(event.type) == SDL_MOUSEBUTTONUP then
      local be = ffi.cast("SDL_MouseButtonEvent *", event)
      if be.button == SDL_LEFT_MOUSE_BUTTON then
        if be.state == 1 then
          if pauseMenu.open then
            pauseMenu.mouseX,pauseMenu.mouseY=be.x,be.y
            local buttons=pauseMenuButtons()
            if pointInRect(be.x,be.y,buttons.resume) then
              pauseMenu.open=false
              pauseMenu.suppressAttack=true
              SDL.SDL_SetRelativeMouseMode(1)
              last=SDL.SDL_GetTicks()
            elseif pointInRect(be.x,be.y,buttons.quit) then
              running=false
            end
          else
            weapon.equipped = true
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
  if escapeDown and not pauseMenu.escapeHeld then
    pauseMenu.open=not pauseMenu.open
    weapon.attackHeld=false
    weapon.swinging=false
    weapon.attackBox=nil
    SDL.SDL_SetRelativeMouseMode(pauseMenu.open and 0 or 1)
    if not pauseMenu.open then pauseMenu.suppressAttack=true end
    last=SDL.SDL_GetTicks()
  end
  pauseMenu.escapeHeld=escapeDown

  if pauseMenu.open then
    SDL.SDL_GetMouseState(menuMouseX,menuMouseY)
    pauseMenu.mouseX=menuMouseX[0]
    pauseMenu.mouseY=menuMouseY[0]
    if keys[40]~=0 then
      pauseMenu.open=false
      pauseMenu.suppressAttack=true
      SDL.SDL_SetRelativeMouseMode(1)
      last=SDL.SDL_GetTicks()
    elseif keys[20]~=0 then
      running=false
    end
  end

  if pauseMenu.open then
    drawPauseMenu()
  else
  local mouseButtons=tonumber(SDL.SDL_GetMouseState(nil,nil)) or 0
  local leftMouseDown=mouseButtons%2==1
  if pauseMenu.suppressAttack then
    weapon.attackHeld=false
    weapon.attackPressed=false
    if not leftMouseDown then pauseMenu.suppressAttack=false end
  else
    if leftMouseDown and not weapon.attackHeld then weapon.attackPressed=true end
    weapon.attackHeld=leftMouseDown
  end

  if weapon.attackHeld then
    weapon.equipped=true
  end

  local oneDown = keys[30] ~= 0
  if oneDown and not onePressed then
    inventory.selected = 1
    weapon.mode = "crowbar"
    weapon.name = "Crowbar"
    weapon.equipped = true
  end
  onePressed = oneDown

  local twoDown=keys[31]~=0
  if twoDown and not twoPressed then
    inventory.selected=2
    weapon.mode="pistol"
    weapon.name="Pistol"
    weapon.equipped=true
  end
  twoPressed=twoDown

  local reloadDown=keys[21]~=0
  if reloadDown and not reloadPressed then startPistolReload() end
  reloadPressed=reloadDown

  local f1Down = keys[58] ~= 0
  if f1Down and not freeCamera.f1Pressed then
    freeCamera.active = not freeCamera.active
    if freeCamera.active then
      freeCamera.playerYaw = camera.yaw
      local forwardX,forwardZ=math.sin(freeCamera.playerYaw),math.cos(freeCamera.playerYaw)
      local rightX,rightZ=math.cos(freeCamera.playerYaw),-math.sin(freeCamera.playerYaw)
      camera.x=player.x+forwardX*4
      camera.y=player.y+1.4
      camera.z=player.z+forwardZ*4
      camera.yaw=freeCamera.playerYaw+math.pi
      freeCamera.modelX=player.x+rightX*0.85
      freeCamera.modelY=player.y+1.0
      freeCamera.modelZ=player.z+rightZ*0.85
    else
      camera.yaw=freeCamera.playerYaw
    end
  end
  freeCamera.f1Pressed = f1Down

  local now = SDL.SDL_GetTicks()
  local dt = math.min((now - last) / 1000, 0.05)
  last = now
  weapon.attackCooldown = math.max(0,weapon.attackCooldown-dt)
  weapon.muzzleFlash=math.max(0,weapon.muzzleFlash-dt)
  if weapon.reloadStage>0 then
    weapon.reloadTime=weapon.reloadTime+dt
    if weapon.reloadStage==1 and weapon.reloadTime>=weapon.reload1Duration then
      weapon.reloadStage=2
      weapon.reloadTime=0
      playGameSound("reloadFinish")
    elseif weapon.reloadStage==2 and weapon.reloadTime>=weapon.reload2Duration then
      weapon.reloadStage=0
      weapon.reloadTime=0
      weapon.ammo=weapon.magazineSize
    end
  end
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

  local length = math.sqrt(dx * dx + dz * dz)
  local speed = (keys[225] ~= 0) and 8 or 4

  updateEnemy(dt)

  if freeCamera.active then
    if length > 0 then
      camera.x = camera.x + dx / length * speed * dt
      camera.z = camera.z + dz / length * speed * dt
    end
    local vertical = (keys[44] ~= 0 and 1 or 0) - (keys[224] ~= 0 and 1 or 0)
    camera.y = camera.y + vertical * speed * dt
  else
    camera.x = player.x
    camera.z = player.z

    if length > 0 then
    local moveX = dx / length * speed * dt
    local moveZ = dz / length * speed * dt

    local substeps = math.max(1, math.ceil(math.max(math.abs(moveX), math.abs(moveZ)) / 0.12))
    local stepX = moveX / substeps
    local stepZ = moveZ / substeps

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

          if insideX and insideZ and playerTop > cy-h and playerBottom < cy+h then
            return true
          end
        end
        return false
      end

      if not blocked(nextX, player.z) then player.x = nextX end
      if not blocked(player.x, nextZ) then player.z = nextZ end
    end

    camera.x = player.x
    camera.z = player.z
    end

    local eyeHeight = player.crouching and 1.05 or 1.7
    camera.x = player.x
    camera.y = player.y + eyeHeight
    camera.z = player.z

    local floorHeight = supportHeight(player.x, player.z)
    player.grounded = math.abs(player.y - floorHeight) < 0.02

    local wantsCrouch = keys[224] ~= 0
    if wantsCrouch then
      player.crouching = true
      player.height = player.crouchingHeight
    elseif player.crouching and headRoomFits(player.y) then
      player.crouching = false
      player.height = player.standingHeight
    end

    if keys[44] ~= 0 and not jumpPressed then
      if player.grounded then
        player.velocityY = 7.8
        player.grounded = false
        player.bonusJumpAvailable = true
        jumpPressed = true
      elseif wantsCrouch and player.bonusJumpAvailable then
        player.velocityY = 11.0
        player.bonusJumpAvailable = false
        jumpPressed = true
      end
    end

    if keys[44] == 0 then
      jumpPressed = false
    end

    updatePlayerVertical(dt)
  end

  if not freeCamera.active and weapon.attackCooldown<=0 then
    if weapon.mode=="pistol" and weapon.attackPressed then
      shootPistol()
    elseif weapon.mode=="crowbar" and weapon.attackHeld then
      weapon.swinging=true
      weapon.swingTime=0
      local randomValue=math.random()
      weapon.swingAnimation=randomValue<weaponAnimation.swing1Chance and
        weaponAnimation.swing1 or weaponAnimation.swing2
      local hit,attackBox=crowbarAttackVolume()
      if crowbarBoxHitsEnemy(attackBox) then
        enemy.health=enemy.health-2
        enemy.flashTime=0.12
        if enemy.health<=0 then enemy.active=false end
        attackBox.hit=true
        hit=true
      end
      weapon.attackBox=attackBox
      if hit then
        weapon.attackCooldown=0.3
        local clangSound=math.random(1,5)==1 and "clang2" or "clang"
        playGameSound(clangSound,"clang")
      else
        weapon.attackCooldown=0.5
        playGameSound("swing")
      end
    end
  end
  weapon.attackPressed=false

  color(0, 0, 0)
  SDL.SDL_RenderClear(renderer)
  drawBackground()
  drawGround()

  table.sort(cubes, function(a, b)
    local _, _, az = rotatePoint(a[1], a[2], a[3])
    local _, _, bz = rotatePoint(b[1], b[2], b[3])
    return az > bz
  end)

  for _, cube in ipairs(cubes) do
    drawCube(cube[1], cube[2], cube[3], cube[4])
  end
  drawEnemy()

  if weapon.attackBox and not freeCamera.active then
    drawAttackBox(weapon.attackBox)
  end

  if freeCamera.active then
    drawPlayerCharacter()
    drawCrowbarWorldModel()
  elseif weapon.equipped then
    if weapon.swinging then
      weapon.swingTime = weapon.swingTime + dt
      local animation=weapon.swingAnimation or weaponAnimation.swing1
      if weapon.swingTime > animation.duration then weapon.swinging = false end
    end

    local animation=weapon.swingAnimation or weaponAnimation.swing1
    local swing = weapon.swinging and math.sin((weapon.swingTime / animation.duration) * math.pi) or 0
    drawRightArm(swing,animation)
    if weapon.mode=="pistol" then
      drawPistol(swing)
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
  end

  drawPlayerHealth()
  drawAudioDebug()
  SDL.SDL_RenderPresent(renderer)
  end
end

SDL.SDL_SetRelativeMouseMode(0)
for _,chunk in pairs(soundChunks) do
  MIX.Mix_FreeChunk(chunk)
end
if audioReady then MIX.Mix_CloseAudio() end
MIX.Mix_Quit()
for _,texture in pairs(crowbarTextures or {}) do
  SDL.SDL_DestroyTexture(texture)
end
for _,texture in pairs(pistolTextures or {}) do
  SDL.SDL_DestroyTexture(texture)
end
IMG.IMG_Quit()
SDL.SDL_DestroyRenderer(renderer)
SDL.SDL_DestroyWindow(window)
SDL.SDL_Quit()
          if weapon.mode=="crowbar" then weapon.swinging = false end