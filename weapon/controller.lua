-- Game controllers (PS5 DualSense, PS4 DUALSHOCK 4, Xbox and others that SDL2
-- knows). Plug one in or connect it with Bluetooth, any time.
--
-- The controller acts as a keyboard and mouse underneath, so every part of
-- the game works with it without changes:
--   * held buttons read as held keys (SDL_GetKeyboardState) and the triggers
--     as held mouse buttons (SDL_GetMouseState)
--   * presses also send key / click events (weapon slots, Q menu, menus)
--   * the right stick sends mouse movement (looking round)
--   * in menus (the mouse pointer showing) the sticks move the pointer
--
-- PLAYING                              MENUS
--   left stick    move (W A S D)         sticks       move the pointer
--   right stick   look                   CROSS        click
--   R2            fire (left click)      CIRCLE       back (Esc)
--   L2            right click (aim, the shotgun's double shot)
--   CROSS         jump (Space)           OPTIONS      pause menu (Esc)
--   CIRCLE        crouch (Ctrl)
--   SQUARE        reload (R)
--   TRIANGLE      use (E)
--   L3            run (Shift)            R3           flashlight (F)
--   D-pad LEFT / RIGHT   weapon picker: the slot before / after
--   D-pad DOWN           the next weapon in that slot
--   D-pad UP             take it out (Enter)
--   L1            spawn menu (Q)         R1           undo (Z)
-- CREATE       show / hide the controls bar (it shows a while after connecting)
-- SWING        a quick flick of the controller fires (its gyroscope, like a
--              gun); the TOUCHPAD click turns that on / off
-- CONTROLLER GUN MODE (a setting): held like a pistol, see "gun mode" below
-- Firing makes it rumble a little. With a controller, hints on screen show
-- its buttons (PRESS [triangle]) instead of keys - while it is what you use:
-- a key, a click or moving the mouse brings the keyboard hints back.

local ffi = require("ffi")

local C = { connected = nil } -- connected: the controller's name
-- usingPad: the controller was used last (hints show its buttons); the
-- keyboard or the mouse used again: false (hints show keys again)
C.usingPad = false
local MARK = 0x5A -- (on the events the controller sends: not the real keyboard / mouse)

for _, line in ipairs({ -- (one by one: one already there does not stop the rest)
  "typedef struct _SDL_GameController SDL_GameController;",
  "int SDL_InitSubSystem(uint32_t flags);",
  "int SDL_NumJoysticks(void);",
  "int SDL_IsGameController(int joystick_index);",
  "SDL_GameController *SDL_GameControllerOpen(int joystick_index);",
  "void SDL_GameControllerClose(SDL_GameController *gamecontroller);",
  "int SDL_GameControllerGetAttached(SDL_GameController *gamecontroller);",
  "int16_t SDL_GameControllerGetAxis(SDL_GameController *gamecontroller, int axis);",
  "uint8_t SDL_GameControllerGetButton(SDL_GameController *gamecontroller, int button);",
  "int SDL_GameControllerRumble(SDL_GameController *gamecontroller, uint16_t low, uint16_t high, uint32_t ms);",
  "const char *SDL_GameControllerName(SDL_GameController *gamecontroller);",
  "int SDL_PushEvent(void *event);",
  "void SDL_WarpMouseInWindow(void *window, int x, int y);",
  "int SDL_GetRelativeMouseMode(void);",
  "int SDL_GameControllerHasSensor(SDL_GameController *gamecontroller, int type);",
  "int SDL_GameControllerSetSensorEnabled(SDL_GameController *gamecontroller, int type, int enabled);",
  "int SDL_GameControllerGetSensorData(SDL_GameController *gamecontroller, int type, float *data, int num_values);",
  "int SDL_GameControllerGetNumTouchpadFingers(SDL_GameController *gamecontroller, int touchpad);",
  "int SDL_GameControllerGetTouchpadFinger(SDL_GameController *gamecontroller, int touchpad, int finger, uint8_t *state, float *x, float *y, float *pressure);",
}) do pcall(ffi.cdef, line) end

-- SDL2 numbers
local AXIS = { lx = 0, ly = 1, rx = 2, ry = 3, l2 = 4, r2 = 5 }
local BUTTON = { cross = 0, circle = 1, square = 2, triangle = 3, create = 4, ps = 5, options = 6,
  l3 = 7, r3 = 8, l1 = 9, r1 = 10, up = 11, down = 12, left = 13, right = 14, touchpad = 20 }
local GYRO, ACCEL = 2, 1 -- (SDL's sensor numbers: gyroscope, accelerometer)
local KEYDOWN, KEYUP, BUTTONDOWN, BUTTONUP, MOTION = 0x300, 0x301, 0x401, 0x402, 0x400

-- held keys while playing: button -> scancode
local HOLD = { cross = 44, circle = 224, square = 21, triangle = 8, l3 = 225, r3 = 9, options = 41 }
-- one press: button -> { scancode, key symbol }
local PRESS = { l1 = { 20, 113 }, r1 = { 29, 122 }, up = { 40, 13 }, options = { 41, 27 } }

local SDL      -- the real SDL library
local env      -- say(text)
local pad      -- the open controller
local scanAt = 0
local held = ffi.new("uint8_t[512]") -- the keys the controller holds
local merged = ffi.new("uint8_t[512]")
local buttonsHeld = 0                -- mouse button bits the triggers hold
local was = {}                       -- buttons / triggers last frame
local lookX, lookY = 0, 0            -- (parts of a pixel of mouse movement)
local slot = 1                       -- the weapon picker's slot (D-pad)
local lastTicks
local keyEvent = ffi.new("SDL_KeyboardEvent")
local buttonEvent = ffi.new("SDL_MouseButtonEvent")
local motionEvent = ffi.new("SDL_MouseMotionEvent")

local function axis(name)
  local v = SDL.SDL_GameControllerGetAxis(pad, AXIS[name]) / 32767
  if v < -1 then v = -1 end
  return v
end
local function button(name) return SDL.SDL_GameControllerGetButton(pad, BUTTON[name]) ~= 0 end

local function sendKey(scancode, sym, down)
  ffi.fill(keyEvent, ffi.sizeof(keyEvent))
  keyEvent.type, keyEvent.state, keyEvent.scancode, keyEvent.sym = down and KEYDOWN or KEYUP, down and 1 or 0,
    scancode, sym
  keyEvent["repeat"] = 0
  keyEvent.padding2 = MARK
  SDL.SDL_PushEvent(keyEvent)
end
local function sendClick(which, down, x, y)
  ffi.fill(buttonEvent, ffi.sizeof(buttonEvent))
  buttonEvent.type, buttonEvent.button, buttonEvent.state, buttonEvent.clicks = down and BUTTONDOWN or BUTTONUP,
    which, down and 1 or 0, 1
  buttonEvent.x, buttonEvent.y = x or 0, y or 0
  buttonEvent.padding1 = MARK
  SDL.SDL_PushEvent(buttonEvent)
end

-- the stick past its dead middle, 0..1 again, curved (fine aim near the middle)
local function shaped(v, dead)
  local a = math.abs(v)
  if a < dead then return 0 end
  a = (a - dead) / (1 - dead)
  return (v < 0 and -1 or 1) * a * a
end

-- Every event the game takes (main.lua): a real key, click or mouse
-- movement means the keyboard / mouse is used again.
local keyView = ffi.typeof("SDL_KeyboardEvent *")
local buttonView = ffi.typeof("SDL_MouseButtonEvent *")
local motionView = ffi.typeof("SDL_MouseMotionEvent *")
function C.saw(event)
  if not C.usingPad then return end
  local kind = tonumber(event.type)
  if kind == KEYDOWN then
    if ffi.cast(keyView, event).padding2 ~= MARK then C.usingPad = false end
  elseif kind == BUTTONDOWN then
    if ffi.cast(buttonView, event).padding1 ~= MARK then C.usingPad = false end
  elseif kind == MOTION then
    local m = ffi.cast(motionView, event)
    if m.which ~= MARK and math.abs(m.xrel) + math.abs(m.yrel) > 3 then C.usingPad = false end
  elseif kind == 0x403 then -- (the mouse wheel)
    C.usingPad = false
  end
end

-- Swing to fire: a quick flick of the controller (its gyroscope) fires like
-- R2. The touchpad click turns it on / off.
C.swingFire = true
local SWING = 7    -- turning this fast (radians a second) is a swing
local SWING_GAP = 0.3 -- seconds before the next swing can fire
local hasGyro = false
local gyro = ffi.new("float[3]")
local accel = ffi.new("float[3]")

-- CONTROLLER GUN MODE (a game setting): the controller held like a pistol
-- (its right grip the handle, the front pointing ahead):
--   point the controller   aim (the gyroscope; the right stick does not look)
--   swing it               fire (the only way to fire)
--   left stick             turned with it: LEFT forward, RIGHT back,
--                          UP right, DOWN left
--   right stick            reloading by hand:
--                            pistol    push it UP and pull it DOWN
--                            revolver  push it LEFT (it cocks itself)
--                            shotgun   push it LEFT and RIGHT (loads shells)
--   touchpad slide         shotgun: one slide pulls the pump back, the next
--                          pushes it forward (after every shot); crossbow: reload
--   R2                     crossbow: aim (the glass)
--   D-pad UP / DOWN        weapon slots: next slot / next in the same slot
--   D-pad LEFT / RIGHT     teach it your aim: point at the screen, then raise
--                          the controller up (like aiming at the ceiling). It
--                          learns which way "up" turns it, however you hold it
--                          (saved)
--   SQUARE                 take the picked weapon out
-- Melee weapons: swing.
local GUN_AIM = 1.6     -- turn on screen for each turn of the controller
-- Looking up / down: the turn you make raising the gun, learned from you
-- (D-pad LEFT / RIGHT, then raise it). An axis in the controller's own x, y, z:
-- turning round it one way is "gun up". nil: not taught yet (a guess is used)
local raiseAxis = nil
local teaching = nil -- while learning: { sum = {x,y,z}, angle, time }
-- The gun on screen copies the controller's twist (radians, + = its top
-- leans right). Twisting tips the taught "raise" axis toward the ground.
C.roll = 0
function C.gunRoll() return C.gunMode() and raiseAxis and C.roll or 0 end
local AIM_MAX = 4       -- turning faster (radians a second): a swing, not aiming
local up = nil          -- which way is up, in the controller's own axes (gravity)
local aimPause = 0      -- (no aiming just after a swing's shot)
local strokes = {}      -- the right stick's last pushes: { dir, time }
local reloadHold = 0    -- (a reload by hand holds R a moment: the game reads it held)
local SLIDE = 0.2       -- a finger moved this far on the touchpad (0..1 across): a slide
local touchFrom = nil   -- where the finger on the touchpad started (or the last slide ended)
local touchState = ffi.new("uint8_t[1]")
local touchX, touchY, touchP = ffi.new("float[1]"), ffi.new("float[1]"), ffi.new("float[1]")

-- a slide of a finger on the touchpad this frame (true once per slide)
local function slid()
  local ok, down = pcall(function()
    return SDL.SDL_GameControllerGetTouchpadFinger(pad, 0, 0, touchState, touchX, touchY, touchP) == 0 and
      touchState[0] ~= 0
  end)
  if not ok or not down then touchFrom = nil return false end
  local x, y = touchX[0], touchY[0]
  if not touchFrom then touchFrom = { x, y } return false end
  local dx, dy = x - touchFrom[1], y - touchFrom[2]
  if dx * dx + dy * dy < SLIDE * SLIDE then return false end
  touchFrom = { x, y } -- (back and forth in one touch: a slide each way)
  return true
end
local stickOut = false  -- (the right stick is pushed out: one push counted)
local game = {}         -- weapon(), gunMode(), pump(how)
function C.setGame(g)
  game = g
  local saved = game.gunAim and game.gunAim()
  local x, y, z = tostring(saved or ""):match("^(%-?[%d%.]+),(%-?[%d%.]+),(%-?[%d%.]+)$")
  if x then raiseAxis = { tonumber(x), tonumber(y), tonumber(z) } end
end
function C.rumble(low, high, ms) if pad then SDL.SDL_GameControllerRumble(pad, low or 0x6000, high or 0xA000, ms or 80) end end
function C.gunMode() return hasGyro and game.gunMode ~= nil and game.gunMode() and true or false end
local swingCool, swingHold = 0, 0 -- (the shot's click is held a moment)

local function open()
  for i = 0, SDL.SDL_NumJoysticks() - 1 do
    if SDL.SDL_IsGameController(i) ~= 0 then
      pad = SDL.SDL_GameControllerOpen(i)
      if pad ~= nil then
        local name = SDL.SDL_GameControllerName(pad)
        C.connected = name ~= nil and ffi.string(name) or "CONTROLLER"
        if env.say then env.say("CONTROLLER CONNECTED: " .. C.connected:upper()) end
        print("Controller connected: " .. C.connected)
        C.barUntil = SDL.SDL_GetTicks() + 12000 -- (the controls bar shows a while)
        C.usingPad = true
        hasGyro = SDL.SDL_GameControllerHasSensor(pad, GYRO) ~= 0 and
          SDL.SDL_GameControllerSetSensorEnabled(pad, GYRO, 1) == 0 and
          SDL.SDL_GameControllerHasSensor(pad, ACCEL) ~= 0 and
          SDL.SDL_GameControllerSetSensorEnabled(pad, ACCEL, 1) == 0
        up = nil
        print("Controller gyroscope: " .. (hasGyro and "on (swing to fire)" or "none"))
        return
      end
      pad = nil
    end
  end
end

local function letGo()
  -- (lift everything it was holding)
  for i = 0, 511 do held[i] = 0 end
  if buttonsHeld % 2 == 1 then sendClick(1, false) end
  if math.floor(buttonsHeld / 4) % 2 == 1 then sendClick(3, false) end
  buttonsHeld, was = 0, {}
end

-- realSDL: the SDL2 library (ffi). options: say(text) for a message on screen.
-- Returns the SDL library to use from now on: the same, but its keyboard and
-- mouse state include what the controller holds.
function C.init(realSDL, options)
  SDL, env = realSDL, options or {}
  local ok = pcall(function() return SDL.SDL_InitSubSystem(0x2000 + 0x200) end) -- game controller + joystick
  if not ok then return SDL end
  local proxy = setmetatable({}, { __index = function(t, k)
    local v = SDL[k]
    rawset(t, k, v)
    return v
  end })
  proxy.SDL_GetKeyboardState = function(count)
    local real = SDL.SDL_GetKeyboardState(count)
    if not pad then return real end
    for i = 0, 511 do merged[i] = (real[i] ~= 0 or held[i] ~= 0) and 1 or 0 end
    return merged
  end
  proxy.SDL_GetMouseState = function(x, y)
    local b = SDL.SDL_GetMouseState(x, y)
    if buttonsHeld == 0 then return b end
    return require("bit").bor(tonumber(b), buttonsHeld)
  end
  C.update = function()
    -- TWO PLAYERS (weapon/two_players.lua): in player 1's window the
    -- controller is player 2's - this window leaves it alone
    if C.off then
      if buttonsHeld ~= 0 or next(was) then letGo() end
      return
    end
    local now = SDL.SDL_GetTicks()
    local dt = lastTicks and math.min(0.1, (now - lastTicks) / 1000) or 0
    lastTicks = now
    if pad and SDL.SDL_GameControllerGetAttached(pad) == 0 then
      SDL.SDL_GameControllerClose(pad)
      pad = nil
      letGo()
      if env.say then env.say("CONTROLLER DISCONNECTED") end
    end
    if not pad then
      if now >= scanAt then scanAt = now + 1000 open() end
      if not pad then return end
    end
    -- (playing, not a menu: the game's own say when it has one - with two
    -- players the real pointer stays held even in the menus)
    local playing
    if C.playingNow then playing = C.playingNow() else playing = SDL.SDL_GetRelativeMouseMode() ~= 0 end
    local now2 = {}
    for name in pairs(BUTTON) do now2[name] = button(name) end
    now2.r2, now2.l2 = axis("r2") > 0.4, axis("l2") > 0.4
    -- touched: the controller is what you use now
    local active = math.abs(axis("lx")) > 0.3 or math.abs(axis("ly")) > 0.3 or math.abs(axis("rx")) > 0.3 or
      math.abs(axis("ry")) > 0.3
    for _, on in pairs(now2) do if on then active = true break end end
    if active then C.usingPad = true end
    local function pressed(name) return now2[name] and not was[name] end
    local function released(name) return was[name] and not now2[name] end
    if pressed("touchpad") and hasGyro and not C.gunMode() then -- swing to fire on / off
      C.swingFire = not C.swingFire
      if env.say then env.say(C.swingFire and "SWING TO FIRE: ON" or "SWING TO FIRE: OFF") end
    end
    if pressed("create") then -- the controls bar
      C.barOn = not (C.barOn or SDL.SDL_GetTicks() < C.barUntil)
      C.barUntil = 0
    end

    for i = 0, 511 do held[i] = 0 end
    if playing then
      local gun = C.gunMode()
      local weapon = gun and game.weapon and game.weapon() or nil
      local function tap(scancode, sym) sendKey(scancode, sym, true) sendKey(scancode, sym, false) end
      -- moving: the left stick as W A S D (gun mode: turned, held sideways)
      local lx, ly = axis("lx"), axis("ly")
      if gun then
        if lx < -0.4 then held[26] = 1 end -- left: forward
        if lx > 0.4 then held[22] = 1 end  -- right: back
        if ly < -0.4 then held[7] = 1 end  -- up: right
        if ly > 0.4 then held[4] = 1 end   -- down: left
      else
        if ly < -0.4 then held[26] = 1 end
        if ly > 0.4 then held[22] = 1 end
        if lx < -0.4 then held[4] = 1 end
        if lx > 0.4 then held[7] = 1 end
      end
      for name, scancode in pairs(HOLD) do
        if now2[name] and not (gun and name == "square") then held[scancode] = 1 end
      end
      if reloadHold > 0 then reloadHold = reloadHold - dt held[21] = 1 end
      -- (the gyroscope: how fast it turns, radians a second)
      local turnRate = 0
      if hasGyro and SDL.SDL_GameControllerGetSensorData(pad, GYRO, gyro, 3) == 0 then
        turnRate = math.sqrt(gyro[0] * gyro[0] + gyro[1] * gyro[1] + gyro[2] * gyro[2])
      else
        gyro[0], gyro[1], gyro[2] = 0, 0, 0
      end
      aimPause = math.max(0, aimPause - dt)
      if gun then
        -- aiming: point the controller. Gravity says which way is up for it,
        -- so it works however it is held: turning round "up" turns you left /
        -- right, turning round its sideways line looks up / down.
        if SDL.SDL_GameControllerGetSensorData(pad, ACCEL, accel, 3) == 0 then
          local k = up and math.min(1, dt * 4) or 1
          up = up or { 0, 0, 0 }
          for i = 1, 3 do up[i] = up[i] + (accel[i - 1] - up[i]) * k end
        end
        local ux, uy, uz = 0, 1, 0
        if up then
          local l = math.sqrt(up[1] * up[1] + up[2] * up[2] + up[3] * up[3])
          if l > 1 then ux, uy, uz = up[1] / l, up[2] / l, up[3] / l end
        end
        -- Looking up / down is turning round the line across the barrel.
        -- Taught (D-pad LEFT / RIGHT): the axis you turned round raising the
        -- gun, kept square to up. Not taught: a guess (the controller's front).
        local sx, sy, sz, sl
        if raiseAxis then
          local a = raiseAxis
          local d = a[1] * ux + a[2] * uy + a[3] * uz
          sx, sy, sz = a[1] - ux * d, a[2] - uy * d, a[3] - uz * d
          sl = math.sqrt(sx * sx + sy * sy + sz * sz)
        else
          sx, sy, sz = ux * uz, uy * uz, uz * uz - 1 -- (the guess from before: same as last version)
          sl = math.sqrt(sx * sx + sy * sy + sz * sz)
        end
        if raiseAxis then
          local a = raiseAxis
          local dot = math.max(-1, math.min(1, a[1] * ux + a[2] * uy + a[3] * uz))
          local target = math.max(-1.2, math.min(1.2, -math.asin(dot)))
          C.roll = C.roll + (target - C.roll) * math.min(1, dt * 12) -- (smooth: no shaking)
        end
        if teaching then
          -- learning: add up the turn while you raise the gun (no aiming meanwhile)
          local t = teaching
          t.sum[1], t.sum[2], t.sum[3] = t.sum[1] + gyro[0] * dt, t.sum[2] + gyro[1] * dt, t.sum[3] + gyro[2] * dt
          t.angle, t.time = t.angle + turnRate * dt, t.time + dt
          local length = math.sqrt(t.sum[1] ^ 2 + t.sum[2] ^ 2 + t.sum[3] ^ 2)
          if length > 0.45 then -- (raised about 25 degrees or more)
            raiseAxis = { t.sum[1] / length, t.sum[2] / length, t.sum[3] / length }
            teaching = nil
            if game.setGunAim then
              game.setGunAim(string.format("%.4f,%.4f,%.4f", raiseAxis[1], raiseAxis[2], raiseAxis[3]))
            end
            if env.say then env.say("GUN AIM LEARNED - POINT TO AIM") end
            aimPause = 0.3
          elseif t.time > 10 then
            teaching = nil
            if env.say then env.say("GUN AIM NOT LEARNED - TRY AGAIN (D-PAD LEFT)") end
          end
        elseif turnRate < AIM_MAX and aimPause <= 0 then
          local yaw = gyro[0] * ux + gyro[1] * uy + gyro[2] * uz
          local pitch = sl > 0.3 and (gyro[0] * sx + gyro[1] * sy + gyro[2] * sz) / sl or 0
          if math.abs(yaw) < 0.03 then yaw = 0 end -- (a still controller: no drift)
          if math.abs(pitch) < 0.03 then pitch = 0 end
          lookX = lookX + yaw * GUN_AIM / 0.0022 * dt -- (the controller's turns: the
          -- (gun up = the taught turn's way round: the view goes up, the
          -- mouse's y going down)
          lookY = lookY - pitch * GUN_AIM / 0.0022 * dt
        end
      else
        -- looking: the right stick as mouse movement (0.0022 turn per pixel)
        local rate = 3.2 / 0.0022 -- pixels a second at full tilt
        lookX = lookX + shaped(axis("rx"), 0.15) * rate * dt
        lookY = lookY + shaped(axis("ry"), 0.15) * rate * 0.8 * dt
      end
      local mx, my = lookX >= 0 and math.floor(lookX) or math.ceil(lookX),
        lookY >= 0 and math.floor(lookY) or math.ceil(lookY)
      if mx ~= 0 or my ~= 0 then
        lookX, lookY = lookX - mx, lookY - my
        ffi.fill(motionEvent, ffi.sizeof(motionEvent))
        motionEvent.type, motionEvent.xrel, motionEvent.yrel = MOTION, mx, my
        motionEvent.which = MARK
        SDL.SDL_PushEvent(motionEvent)
      end
      -- the weapon picker
      if gun then
        -- D-pad LEFT / RIGHT: teach the aim (point at the screen, raise the gun)
        if (pressed("right") or pressed("left")) and hasGyro then
          teaching = { sum = { 0, 0, 0 }, angle = 0, time = 0 }
          if env.say then env.say("POINT AT THE SCREEN, THEN RAISE THE CONTROLLER UP") end
        end
        if pressed("up") then slot = slot % 7 + 1 tap(29 + slot, 48 + slot) end
        if pressed("down") then tap(29 + slot, 48 + slot) end
        if pressed("square") then tap(40, 13) end -- (take it out: Enter)
      else
        if pressed("right") then slot = slot % 7 + 1 tap(29 + slot, 48 + slot) end
        if pressed("left") then slot = (slot + 5) % 7 + 1 tap(29 + slot, 48 + slot) end
        if pressed("down") then tap(29 + slot, 48 + slot) end
      end
      for name, key in pairs(PRESS) do
        if not (gun and name == "up") then
          if pressed(name) then sendKey(key[1], key[2], true) end
          if released(name) then sendKey(key[1], key[2], false) end
        end
      end
      if gun then
        -- reloading by hand: the right stick's pushes (and the D-pad)
        local rx, ry = axis("rx"), axis("ry")
        local far = math.max(math.abs(rx), math.abs(ry))
        if not stickOut and far > 0.7 then
          stickOut = true
          local dir = math.abs(rx) > math.abs(ry) and (rx < 0 and "left" or "right") or (ry < 0 and "up" or "down")
          strokes[#strokes + 1] = { dir, now }
          while #strokes > 2 do table.remove(strokes, 1) end
        elseif stickOut and far < 0.35 then
          stickOut = false
        end
        local a, b = strokes[#strokes - 1], strokes[#strokes]
        local function made(d1, d2) -- the last two pushes, in either order, in time
          return a and b and b[2] - a[2] < 1500 and ((a[1] == d1 and b[1] == d2) or (a[1] == d2 and b[1] == d1))
        end
        local function reload() reloadHold = 0.12 strokes = {} end
        if weapon == "pistol" and made("up", "down") then reload() end
        if weapon == "shotgun" and made("left", "right") then reload() end
        if weapon == "revolver" and b and b[1] == "left" then reload() end
        if weapon ~= "pistol" and weapon ~= "shotgun" and weapon ~= "revolver" then strokes = {} end
        -- the touchpad: a slide works the shotgun's pump (pushed forward if it
        -- is back, otherwise pulled back) or reloads the crossbow
        if slid() then
          if weapon == "shotgun" and game.pump then
            if not game.pump("forward") then game.pump("back") end
          elseif weapon == "crossbow" then
            reload()
          end
        end
        -- R2: the crossbow's glass (right click); nothing else fires by button
        local aim = weapon == "crossbow" and now2.r2
        if aim and not was.aim then sendClick(3, true) end
        if was.aim and not aim then sendClick(3, false) end
        now2.aim = aim
      else
        -- triggers: the mouse buttons (and a little rumble when firing)
        if pressed("r2") then
          sendClick(1, true)
          SDL.SDL_GameControllerRumble(pad, 0x5000, 0x9000, 70)
        end
        if released("r2") then sendClick(1, false) end
        if pressed("l2") then sendClick(3, true) end
        if released("l2") then sendClick(3, false) end
      end
      -- a swing of the controller: a shot (a click held a moment, with rumble)
      swingCool = math.max(0, swingCool - dt)
      if hasGyro and not teaching and (C.swingFire or gun) and swingCool <= 0 and swingHold <= 0 and (gun or not now2.r2) and
        turnRate > SWING then
        swingHold, swingCool = 0.08, SWING_GAP
        aimPause = SWING_GAP -- (the swing itself does not turn you)
        sendClick(1, true)
        SDL.SDL_GameControllerRumble(pad, 0x7000, 0xB000, 90)
      end
      if swingHold > 0 then
        swingHold = swingHold - dt
        if swingHold <= 0 then sendClick(1, false) end
      end
      if gun then
        buttonsHeld = (swingHold > 0 and 1 or 0) + (now2.aim and 4 or 0)
      else
        buttonsHeld = ((now2.r2 or swingHold > 0) and 1 or 0) + (now2.l2 and 4 or 0)
      end
    else
      -- menus: the sticks move the pointer, CROSS clicks, CIRCLE goes back
      if swingHold > 0 then swingHold = 0 sendClick(1, false) end -- (a swing's shot let go)
      if was.aim then sendClick(3, false) end
      local mxp, myp = ffi.new("int[1]"), ffi.new("int[1]")
      SDL.SDL_GetMouseState(mxp, myp)
      local sx = shaped(axis("lx"), 0.2) + shaped(axis("rx"), 0.2)
      local sy = shaped(axis("ly"), 0.2) + shaped(axis("ry"), 0.2)
      if sx ~= 0 or sy ~= 0 then
        SDL.SDL_WarpMouseInWindow(nil, mxp[0] + math.floor(sx * 900 * dt + 0.5), myp[0] + math.floor(sy * 900 * dt + 0.5))
      end
      if pressed("cross") then sendClick(1, true, mxp[0], myp[0]) end
      if released("cross") then sendClick(1, false, mxp[0], myp[0]) end
      buttonsHeld = now2.cross and 1 or 0
      if now2.circle or now2.options then held[41] = 1 end
      if pressed("circle") or pressed("options") then sendKey(41, 27, true) end
      if released("circle") or released("options") then sendKey(41, 27, false) end
    end
    was = now2
  end
  return proxy
end

function C.update() end

-- ---------------------------------------------------------------- button hints
-- With a controller connected, hints show its buttons instead of keys:
-- "PRESS E" becomes "PRESS [triangle]". In a hint, {NAME} is a button:
-- CROSS CIRCLE SQUARE TRIANGLE L1 R1 L2 R2 L3 R3 LS RS OPT UP DOWN LEFT
-- RIGHT DPAD.
local draw -- color(r,g,b,a), rect(x,y,w,h), text(text,x,y,scale,r,g,b), fontScale()

-- keyboard words -> buttons (whole hints first, then the pieces)
local SWAP = {
  { "SAME NUMBER: NEXT   CLICK / ENTER: TAKE IT   RIGHT CLICK: CLOSE", "{DOWN} NEXT   {UP} / {R2} TAKE IT   {L2} CLOSE" },
  { "W/S DRIVE  A/D STEER  SPACE BRAKE  E GET OUT", "{LS} DRIVE / STEER  {CROSS} BRAKE  {TRIANGLE} GET OUT" },
  { "HOLD LEFT:", "HOLD {R2}" },
  { "LEFT:", "{R2}" },
  { "RIGHT:", "{L2}" },
  { "R:", "{SQUARE}" },
  { "PRESS E", "PRESS {TRIANGLE}" },
}

-- in gun mode: firing is a swing, R2 the crossbow's glass, reloads the right stick
local GUN_SWAP = {
  { "SAME NUMBER: NEXT   CLICK / ENTER: TAKE IT   RIGHT CLICK: CLOSE", "{UP} SLOT  {DOWN} NEXT   {SQUARE} TAKE IT" },
  SWAP[2],
  { "HOLD LEFT:", "SWING:" },
  { "LEFT:", "SWING:" },
  { "RIGHT:", "{R2}" },
  { "R:", "{RS}" },
  { "PRESS E", "PRESS {TRIANGLE}" },
}

-- the hint as it reads with the controller (the same text without one)
function C.translate(text)
  if not pad or not C.usingPad then return text end
  for _, pair in ipairs(C.gunMode() and GUN_SWAP or SWAP) do
    local a, b = pair[1], pair[2]
    local i = text:find(a, 1, true)
    while i do
      text = text:sub(1, i - 1) .. b .. text:sub(i + #a)
      i = text:find(a, i + #b, true)
    end
  end
  return text
end

function C.setDraw(d) draw = d end

local function charW(scale) return 4 * scale * (draw.fontScale and draw.fontScale() or 1) end
-- text whose left edge is exactly at x (the smooth font grows a text round
-- its middle when its size is not 100%: that is undone here)
local function textAt(text, x, y, scale, r, g, b)
  local f = draw.fontScale and draw.fontScale() or 1
  if f ~= 1 then
    local oldW = #text * 4 * scale - scale
    x = x - (oldW - oldW * f) * 0.5
    y = y - (scale - scale * f) * 2.5
  end
  draw.text(text, x, y, scale, r, g, b)
end

local function iconW(name, scale)
  local size = 7 * scale + 4
  if name == "CROSS" or name == "CIRCLE" or name == "SQUARE" or name == "TRIANGLE" or name == "UP" or
    name == "DOWN" or name == "LEFT" or name == "RIGHT" or name == "DPAD" then return size end
  return #name * charW(scale) + 8 -- (a label: L1, R2, OPT...)
end

-- a filled disc, row by row
local function disc(cx, cy, r)
  for dy = -r, r do
    local h = math.floor(math.sqrt(math.max(0, r * r - dy * dy)) + 0.5)
    draw.rect(cx - h, cy + dy, h * 2, 1)
  end
end

local function icon(name, x, y, scale)
  local size = 7 * scale + 4
  local r = math.floor(size / 2)
  local cx, cy = x + r, y + r - 2
  local t = math.max(2, math.floor(size / 7)) -- line thickness
  if name == "CROSS" or name == "CIRCLE" or name == "SQUARE" or name == "TRIANGLE" then
    draw.color(24, 27, 33, 235) disc(cx, cy, r)
    local k = r * 0.5
    if name == "CROSS" then -- blue
      draw.color(110, 160, 255, 255)
      for i = -k, k do
        draw.rect(cx + i - t / 2, cy + i - t / 2, t, t)
        draw.rect(cx + i - t / 2, cy - i - t / 2, t, t)
      end
    elseif name == "CIRCLE" then -- red
      draw.color(255, 100, 100, 255)
      local ro, ri = math.floor(k + t / 2), math.floor(k - t / 2)
      for dy = -ro, ro do
        local ho = math.floor(math.sqrt(math.max(0, ro * ro - dy * dy)) + 0.5)
        local hi = math.abs(dy) < ri and math.floor(math.sqrt(ri * ri - dy * dy) + 0.5) or 0
        if hi == 0 then draw.rect(cx - ho, cy + dy, ho * 2, 1)
        else draw.rect(cx - ho, cy + dy, ho - hi, 1) draw.rect(cx + hi, cy + dy, ho - hi, 1) end
      end
    elseif name == "SQUARE" then -- pink
      draw.color(255, 135, 205, 255)
      local h = math.floor(k)
      draw.rect(cx - h, cy - h, h * 2, t) draw.rect(cx - h, cy + h - t, h * 2, t)
      draw.rect(cx - h, cy - h, t, h * 2) draw.rect(cx + h - t, cy - h, t, h * 2)
    else -- triangle, green
      draw.color(90, 225, 175, 255)
      local top, base = cy - k, cy + k * 0.75
      for yy = math.floor(top), math.floor(base) do
        local f = (yy - top) / (base - top)
        local half = f * k
        draw.rect(cx - half - t / 2, yy, t, 1) draw.rect(cx + half - t / 2, yy, t, 1)
      end
      draw.rect(cx - k, base - t + 1, k * 2, t)
    end
  elseif name == "UP" or name == "DOWN" or name == "LEFT" or name == "RIGHT" or name == "DPAD" then
    -- the D-pad: a gray cross, the arm meant in white
    local a = math.floor(size / 3)
    local x0, y0 = x, y - 2
    draw.color(24, 27, 33, 235)
    draw.rect(x0 + a - 1, y0 - 1, a + 2, size + 2) draw.rect(x0 - 1, y0 + a - 1, size + 2, a + 2)
    draw.color(130, 138, 152, 255)
    draw.rect(x0 + a, y0, a, size) draw.rect(x0, y0 + a, size, a)
    draw.color(255, 255, 255, 255)
    if name == "UP" then draw.rect(x0 + a, y0, a, a)
    elseif name == "DOWN" then draw.rect(x0 + a, y0 + size - a, a, a)
    elseif name == "LEFT" then draw.rect(x0, y0 + a, a, a)
    elseif name == "RIGHT" then draw.rect(x0 + size - a, y0 + a, a, a)
    else draw.rect(x0 + a, y0, a, size) draw.rect(x0, y0 + a, size, a) end
  else
    -- a label in a dark rounded box (L1, R2, LS ...)
    local w = iconW(name, scale)
    draw.color(24, 27, 33, 235)
    draw.rect(x + 1, y - 2, w - 2, size) draw.rect(x, y - 1, w, size - 2)
    textAt(name, x + 4, y + 1, scale, 240, 240, 240)
  end
end

-- the width of a hint (with its buttons)
function C.width(text, scale)
  local w = 0
  local i = 1
  while i <= #text do
    local a, b, name = text:find("{(%u+%d?)}", i)
    if not a then w = w + (#text - i + 1) * charW(scale) break end
    w = w + (a - i) * charW(scale) + iconW(name, scale) + 5
    i = b + 1
  end
  return w
end

-- draws a hint (already translated) at x, y; returns its width
function C.hint(text, x, y, scale, r, g, b, shadow)
  local start = x
  local i = 1
  while i <= #text do
    local a, e, name = text:find("{(%u+%d?)}", i)
    local piece = text:sub(i, (a or #text + 1) - 1)
    if #piece > 0 then
      if shadow then textAt(piece, x + 1, y + 1, scale, 25, 30, 38) end
      textAt(piece, x, y, scale, r, g, b)
      x = x + #piece * charW(scale)
    end
    if not a then break end
    icon(name, x + 1, y, scale)
    x = x + iconW(name, scale) + 5
    i = e + 1
  end
  return x - start
end

-- What a keyboard hint (drawn by `plain` at x, y) looks like with the
-- controller: its buttons, kept centred where the keyboard one was. false:
-- no controller or nothing to change (draw it the usual way).
function C.swapHint(text, x, y, scale, r, g, b, shadow)
  if not pad or not draw or not C.usingPad then return false end
  local t = C.translate(text)
  if t == text then return false end
  local centre = x + #text * charW(scale) / 2
  C.hint(t, centre - C.width(t, scale) / 2, y, scale, r, g, b, shadow)
  return true
end

-- the controls bar at the bottom (a while after connecting, CREATE shows /
-- hides it)
local BAR = {
  "{R2} FIRE  {L2} AIM  {CROSS} JUMP  {CIRCLE} CROUCH  {SQUARE} RELOAD  {TRIANGLE} USE",
  "{LS} MOVE  {RS} LOOK  {L3} RUN  {R3} LIGHT  {DPAD} WEAPONS  {L1} SPAWN  {OPT} PAUSE",
}
local GUN_BAR = {
  "SWING: FIRE  {R2} CROSSBOW AIM  {CROSS} JUMP  {CIRCLE} CROUCH  {TRIANGLE} USE",
  "{LS} MOVE  POINT: AIM  {RS} RELOAD  {TOUCH} PUMP  {DPAD} SLOTS / TEACH AIM  {OPT} PAUSE",
}
C.barUntil = 0
C.barOn = false
function C.drawBar(width, height)
  if not pad or not draw or not C.usingPad then return end
  if not C.barOn and SDL.SDL_GetTicks() > C.barUntil then return end
  local scale = 2
  local y = height - 150 -- (above the spawn menu note at the bottom left)
  for _, line in ipairs(C.gunMode() and GUN_BAR or BAR) do
    local w = C.width(line, scale)
    local x = width / 2 - w / 2
    draw.color(14, 17, 22, 170)
    draw.rect(x - 10, y - 6, w + 20, 7 * scale + 12)
    C.hint(line, x, y, scale, 235, 238, 242)
    y = y + 7 * scale + 14
  end
  textAt("CREATE: SHOW / HIDE", width / 2 - 19 * charW(1.5) / 2, y, 1.5, 170, 175, 185)
end

return C
