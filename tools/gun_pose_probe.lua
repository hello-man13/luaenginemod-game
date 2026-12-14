-- Gun pose recorder: hold the DualSense like a pistol and follow the steps.
-- It records what the controller's motion sensors say for each move and
-- saves it to tools/gun_pose_result.txt (Claude reads it to set up gun mode).
--
-- Run:  luajit tools/gun_pose_probe.lua

local ffi = require("ffi")
ffi.cdef [[
  int SDL_Init(uint32_t flags);
  void SDL_Quit(void);
  int SDL_SetHint(const char *name, const char *value);
  void SDL_Delay(uint32_t ms);
  uint32_t SDL_GetTicks(void);
  void SDL_GameControllerUpdate(void);
  int SDL_NumJoysticks(void);
  int SDL_IsGameController(int joystick_index);
  typedef struct _SDL_GameController SDL_GameController;
  SDL_GameController *SDL_GameControllerOpen(int joystick_index);
  const char *SDL_GameControllerName(SDL_GameController *gamecontroller);
  int SDL_GameControllerHasSensor(SDL_GameController *gamecontroller, int type);
  int SDL_GameControllerSetSensorEnabled(SDL_GameController *gamecontroller, int type, int enabled);
  int SDL_GameControllerGetSensorData(SDL_GameController *gamecontroller, int type, float *data, int num_values);
  const char *SDL_GetError(void);
]]

local SDL
for _, path in ipairs({ "/opt/homebrew/lib/libSDL2.dylib", "/usr/local/lib/libSDL2.dylib",
  (os.getenv("HOME") or "") .. "/.homebrew/lib/libSDL2.dylib", "SDL2" }) do
  local ok, lib = pcall(ffi.load, path)
  if ok then SDL = lib break end
end
assert(SDL, "SDL2 not found")

local GYRO, ACCEL = 2, 1
if SDL.SDL_Init(0x2000 + 0x200 + 0x8000) ~= 0 then error(ffi.string(SDL.SDL_GetError())) end

local pad
for _ = 1, 50 do
  for i = 0, SDL.SDL_NumJoysticks() - 1 do
    if SDL.SDL_IsGameController(i) ~= 0 then pad = SDL.SDL_GameControllerOpen(i) break end
  end
  if pad ~= nil then break end
  SDL.SDL_Delay(100)
end
assert(pad ~= nil, "No controller found: connect the DualSense and try again")
print("Controller: " .. ffi.string(SDL.SDL_GameControllerName(pad)))
assert(SDL.SDL_GameControllerHasSensor(pad, GYRO) ~= 0, "This controller has no gyroscope")
SDL.SDL_GameControllerSetSensorEnabled(pad, GYRO, 1)
SDL.SDL_GameControllerSetSensorEnabled(pad, ACCEL, 1)

local g, a = ffi.new("float[3]"), ffi.new("float[3]")
local function read()
  SDL.SDL_GameControllerUpdate()
  SDL.SDL_GameControllerGetSensorData(pad, GYRO, g, 3)
  SDL.SDL_GameControllerGetSensorData(pad, ACCEL, a, 3)
  return g[0], g[1], g[2], a[0], a[1], a[2]
end

local function countdown(text)
  print("")
  print(">>> " .. text)
  for n = 3, 1, -1 do io.write(n, "... ") io.flush() SDL.SDL_Delay(1000) end
  print("GO!")
end

-- for `seconds`: the gyro added up (total turn, radians, per axis) and the average accelerometer
local function record(seconds)
  local turn, acc, samples = { 0, 0, 0 }, { 0, 0, 0 }, 0
  local last = SDL.SDL_GetTicks()
  local stop = last + seconds * 1000
  while SDL.SDL_GetTicks() < stop do
    SDL.SDL_Delay(5)
    local now = SDL.SDL_GetTicks()
    local dt = (now - last) / 1000
    last = now
    local gx, gy, gz, ax, ay, az = read()
    turn[1], turn[2], turn[3] = turn[1] + gx * dt, turn[2] + gy * dt, turn[3] + gz * dt
    acc[1], acc[2], acc[3] = acc[1] + ax, acc[2] + ay, acc[3] + az
    samples = samples + 1
  end
  for i = 1, 3 do acc[i] = acc[i] / math.max(1, samples) end
  print("   done")
  return turn, acc
end

local function fmt(v) return string.format("%.3f,%.3f,%.3f", v[1], v[2], v[3]) end

print("")
print("Hold the controller LIKE A PISTOL, the way you play (like your picture),")
print("pointing at the screen. Each step gives you 3 seconds to get ready,")
print("then records for 3 seconds. Move SLOWLY, about 45 degrees.")

countdown("STEP 1: hold still, pointing at the screen")
local _, still = record(3)
countdown("STEP 2: slowly TURN LEFT (point at something on your left)")
local left = record(3)
countdown("STEP 3: come back and point at the screen again (not recorded)")
record(3)
countdown("STEP 4: slowly RAISE it UP (point at the ceiling)")
local raise = record(3)
countdown("STEP 5: come back and point at the screen again (not recorded)")
record(3)
countdown("STEP 6: slowly TWIST it: lean the TOP to the RIGHT, still pointing at the screen")
local twist, twisted = record(3)

local here = (debug.getinfo(1, "S").source:sub(2):match("^(.*[/\\])") or "./")
local file = io.open(here .. "gun_pose_result.txt", "w")
file:write("controller=", ffi.string(SDL.SDL_GameControllerName(pad)), "\n")
file:write("still_accel=", fmt(still), "\n")
file:write("turn_left_gyro=", fmt(left), "\n")
file:write("raise_up_gyro=", fmt(raise), "\n")
file:write("twist_right_gyro=", fmt(twist), "\n")
file:write("twisted_accel=", fmt(twisted), "\n")
file:close()
print("")
print("All done! Saved to tools/gun_pose_result.txt - tell Claude it's done.")
SDL.SDL_Quit()
