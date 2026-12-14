-- TWO PLAYERS on one computer, each with their own mouse (main menu > TWO PLAYERS).
--
--   ONE CHARACTER   you share one body, played one of two ways:
--     DESK VR ARMS       each player's mouse is one arm (Desk VR's hands,
--                        weapon/vr_desk.lua). Choose which arm PLAYER 1 has.
--                        Walking: the keyboard or a controller.
--     PLAYER 2 SPAWN MENU  no Desk VR: player 1 plays as always (their mouse
--                        looks and fires); player 2's cursor stays on screen
--                        and works the spawn menu, a panel in the top right
--                        (weapon/sandbox.lua sidePanel) - player 1 still sees
--                        in front. Props spawn where player 1 looks.
--   TWO CHARACTERS  each player has a body of their own and a window of
--                   their own: a second copy of the game opens and joins this
--                   one (the multiplayer, over this computer only - it is not
--                   put on the public list). Two screens: player 2's window
--                   fills the second screen; one screen: split left / right.
--                   PLAYER 1  keyboard + mouse 1
--                   PLAYER 2  mouse 2 (look, fire) + a controller (walk, jump...)
--
-- Each player has their own cursor, drawn like a piece of paper, with a 1 or
-- 2 tag. The real mouse pointer is hidden: each window only listens to its
-- own player's mouse (weapon/dual_mice.lua reads each mouse on its own) and
-- the game gets that mouse's movement and clicks as if it were the only one.
local ffi = require("ffi")
local bit = require("bit")

for _, line in ipairs({
  "int SDL_GetNumVideoDisplays(void);",
  "int SDL_GetDisplayUsableBounds(int displayIndex, SDL_Rect *rect);",
  "void SDL_SetWindowPosition(SDL_Window *window, int x, int y);",
  "int SDL_ShowCursor(int toggle);",
  "int SDL_SetRelativeMouseMode(int enabled);",
  "int SDL_GetRelativeMouseMode(void);",
  "int SDL_PushEvent(void *event);",
  "void SDL_RaiseWindow(SDL_Window *window);",
  "uint32_t SDL_GetWindowFlags(SDL_Window *window);",
  "int SDL_GetWindowDisplayIndex(SDL_Window *window);",
  "int SDL_SetWindowFullscreen(SDL_Window *window, uint32_t flags);",
  "int getpid(void);",
  "int kill(int pid, int sig);",
  "int proc_pidpath(int pid, void *buffer, uint32_t buffersize);",
}) do pcall(ffi.cdef, line) end

local T = { mode = "off", p1Key = nil, p2Key = nil, p1Arm = "left", oneStyle = "arms" }
-- which window this is: 1 the one you started (player 1, or both players),
-- 2 player 2's own window (started by window 1)
T.window = tonumber(os.getenv("LUA_TWO_PLAYER")) == 2 and 2 or 1
T.running = false -- (window 1: player 2's window is open)
if T.window == 2 then T.mode, T.p2Key = "two", os.getenv("LUA_TWO_P2") end

local env, mice, real, proxy, sdlWindow
local MARK = { 0x5B, 0x5C }      -- (on the mouse events made from player 1's / 2's mouse)
local SPEED = 0.9                -- cursor pixels per mouse step
local READER = "players"         -- (our share of the mice's movement, see dual_mice.take)
local cursors = { { x = 200, y = 200, mask = 0, held = {} }, { x = 400, y = 200, mask = 0, held = {} } }
T.cursors = cursors
local current = 1                -- whose cursor SDL_GetMouseState tells about now
local relWanted, showWanted = false, true
local childPid, parentPid = nil, tonumber(os.getenv("LUA_TWO_PARENT"))
local nextCheck = 0
local raiseUntil, nextRaise = 0, 0
local nextScan = 0

-- the mice: looked for again while one we need is missing (every 3 s)
local function scanIfMissing(now)
  local missing = #mice.mice == 0 or (T.p1Key and T.window == 1 and not mice.find(T.p1Key)) or
    (T.p2Key and not mice.find(T.p2Key))
  if missing and now >= nextScan then
    nextScan = now + 3
    mice.scan()
    if #mice.mice == 0 then mice.scan() end -- (macOS sometimes lists nothing the first time)
  end
end -- (window 1 takes the keyboard back from player 2's new window)
local motionEvent, buttonEvent

-- ---------- settings ----------
function T.load(s)
  s = s or {}
  T.mode = (s.tp == "one" or s.tp == "two") and s.tp or "off"
  T.p1Key = s.tpP1 ~= "" and s.tpP1 or nil
  T.p2Key = s.tpP2 ~= "" and s.tpP2 or nil
  T.p1Arm = s.tpArm == "right" and "right" or "left"
  T.oneStyle = s.tpOne == "helper" and "helper" or "arms"
  if T.window == 2 then
    T.mode = "two"
    T.p2Key = os.getenv("LUA_TWO_P2") or T.p2Key
  end
end
local function save()
  if T.window == 2 then return end -- (player 2's window never writes the settings)
  local s = env.settings()
  if not s then return end
  s.tp, s.tpP1, s.tpP2, s.tpArm, s.tpOne = T.mode, T.p1Key or "", T.p2Key or "", T.p1Arm, T.oneStyle
  env.saveSettings()
end

local function keyOf(n) return n == 1 and T.p1Key or T.p2Key end

-- the players whose cursors are in this window
local function here()
  if T.window == 2 then return { 2 } end
  if T.mode == "one" then return { 1, 2 } end
  return { 1 }
end

-- ONE CHARACTER, PLAYER 2 SPAWN MENU (in window 1)
function T.helper() return T.window == 1 and T.mode == "one" and T.oneStyle == "helper" end
-- whose mouse sent the event the game is handling now (1 or 2)
function T.eventPlayer() return current end
-- can player n's cursor be seen now? (playing hides it - except player 2's
-- when they work the spawn menu)
local function cursorShown(n) return not relWanted or (n == 2 and T.helper()) end

-- Are the two players' mice in charge of this window now?
function T.active()
  if T.window == 2 then return T.p2Key ~= nil end
  if not T.p1Key or not T.p2Key then return false end
  return T.mode == "one" or (T.mode == "two" and T.running)
end

-- ---------- the real pointer: hidden, held in window 1 ----------
local function applyPointer()
  if T.active() then
    real.SDL_ShowCursor(0)
    -- (window 1 keeps the real pointer, so the keyboard stays there;
    -- window 2 never takes it)
    real.SDL_SetRelativeMouseMode(T.window == 2 and 0 or 1)
  else
    real.SDL_ShowCursor(showWanted and 1 or 0)
    real.SDL_SetRelativeMouseMode(relWanted and 1 or 0)
  end
end
local wasActive = false

-- ---------- SDL, through us ----------
-- proxySDL: the SDL table the game uses (weapon/controller.lua's); realSDL:
-- the SDL2 library itself; window: this game's window.
function T.install(proxySDL, realSDL, window)
  proxy, real, sdlWindow = proxySDL, realSDL, window
  motionEvent = ffi.new("SDL_MouseMotionEvent")
  buttonEvent = ffi.new("SDL_MouseButtonEvent")
  relWanted = real.SDL_GetRelativeMouseMode() ~= 0
  local poll = proxy.SDL_PollEvent
  proxy.SDL_PollEvent = function(ev)
    current = here()[1]
    if not T.active() then return poll(ev) end
    while true do
      local got = poll(ev)
      if got == 0 then return 0 end
      local kind = tonumber(ffi.cast("SDL_Event *", ev).type)
      if kind < 0x400 or kind > 0x403 then return got end
      local mark
      if kind == 0x400 then mark = ffi.cast("SDL_MouseMotionEvent *", ev).which
      elseif kind ~= 0x403 then
        local b = ffi.cast("SDL_MouseButtonEvent *", ev)
        mark = b.padding1 == 0x5A and 0x5A or b.which
      end
      if mark == 0x5A then return got end                -- (the controller's)
      if mark == MARK[1] then current = 1 return got end -- (player 1's mouse)
      if mark == MARK[2] then current = 2 return got end -- (player 2's mouse)
      -- anything else: the real pointer (every mouse at once) - not used
    end
  end
  local mouseState = proxy.SDL_GetMouseState
  proxy.SDL_GetMouseState = function(x, y)
    local b = tonumber(mouseState(x, y)) or 0
    if not T.active() then return b end
    local realButtons = tonumber(real.SDL_GetMouseState(nil, nil)) or 0
    local padButtons = bit.band(b, bit.bnot(realButtons)) -- (what a controller holds)
    local c = cursors[current]
    if x ~= nil then x[0] = math.floor(c.x) end
    if y ~= nil then y[0] = math.floor(c.y) end
    if env.blockButtons() then return padButtons end
    return bit.bor(padButtons, c.mask)
  end
  proxy.SDL_SetRelativeMouseMode = function(on)
    relWanted = on ~= 0 and on ~= false
    if T.active() then applyPointer() return 0 end
    return real.SDL_SetRelativeMouseMode(relWanted and 1 or 0)
  end
  proxy.SDL_GetRelativeMouseMode = function()
    if T.active() then return relWanted and 1 or 0 end
    return real.SDL_GetRelativeMouseMode()
  end
  proxy.SDL_ShowCursor = function(v)
    if v == -1 then return showWanted and 1 or 0 end
    showWanted = v == 1
    if T.active() then return real.SDL_ShowCursor(0) end
    return real.SDL_ShowCursor(v)
  end
  -- the paper cursors go on top of every picture, just before it is shown
  local present = proxy.SDL_RenderPresent
  proxy.SDL_RenderPresent = function(renderer)
    if T.active() and (not relWanted or T.helper()) then T.drawCursors() end
    return present(renderer)
  end
end

-- is this computer's game playing right now? (not a menu: the pointer is held)
function T.playing() return relWanted end

-- ---------- every frame: the mice become cursors, movement and clicks ----------
local RAW_TO_SDL = { 1, 3, 2 } -- (dual_mice: 1 left 2 right 3 middle; SDL: 1 left 2 middle 3 right)

local function push(n, kind, dx, dy, button, down)
  local c = cursors[n]
  if kind == "move" then
    ffi.fill(motionEvent, ffi.sizeof(motionEvent))
    motionEvent.type, motionEvent.which = 0x400, MARK[n]
    motionEvent.x, motionEvent.y = math.floor(c.x), math.floor(c.y)
    motionEvent.xrel, motionEvent.yrel = dx, dy
    motionEvent.state = c.mask
    real.SDL_PushEvent(motionEvent)
  else
    ffi.fill(buttonEvent, ffi.sizeof(buttonEvent))
    buttonEvent.type = down and 0x401 or 0x402
    buttonEvent.which, buttonEvent.button, buttonEvent.state, buttonEvent.clicks = MARK[n], button, down and 1 or 0, 1
    buttonEvent.x, buttonEvent.y = math.floor(c.x), math.floor(c.y)
    real.SDL_PushEvent(buttonEvent)
  end
end

function T.update(now)
  local active = T.active()
  if active ~= wasActive then
    wasActive = active
    applyPointer()
    -- the cursors start where the pointer was / spread over the window
    local w, h = env.size()
    cursors[1].x, cursors[1].y = w * 0.4, h * 0.5
    cursors[2].x, cursors[2].y = w * 0.6, h * 0.5
    if T.window == 2 then cursors[2].x = w * 0.5 end
  end
  -- window 1 closed: player 2's window closes too; player 2's window closed:
  -- window 1 goes back to one player
  if now >= nextCheck then
    nextCheck = now + 1
    if T.window == 2 and parentPid and ffi.C.kill(parentPid, 0) ~= 0 then env.quit() end
    if T.window == 1 and childPid and ffi.C.kill(childPid, 0) ~= 0 then
      childPid, T.running = nil, false
      env.secondClosed()
    end
  end
  if T.window == 1 and T.running and now < raiseUntil and now >= nextRaise then
    nextRaise = now + 0.4
    if bit.band(real.SDL_GetWindowFlags(sdlWindow), 0x200) == 0 then real.SDL_RaiseWindow(sdlWindow) end -- (no keyboard focus)
  end
  if T.mode ~= "off" then scanIfMissing(now) end
  if not active then return end
  mice.poll(now)
  local w, h = env.size()
  local block = env.blockButtons()
  for _, n in ipairs(here()) do
    local c, key = cursors[n], keyOf(n)
    local dx, dy = mice.take(key, READER)
    if cursorShown(n) then
      c.x = math.max(0, math.min(w - 1, c.x + dx * SPEED))
      c.y = math.max(0, math.min(h - 1, c.y + dy * SPEED))
    end
    -- (player 2's cursor while player 1 plays: it only moves the cursor, it
    -- never turns player 1's view)
    local onlyCursor = relWanted and n == 2 and T.helper()
    if (dx ~= 0 or dy ~= 0) and not block and not onlyCursor then push(n, "move", dx, dy) end
    local mask = 0
    for raw = 1, 3 do
      local down = mice.button(key, raw)
      local sdl = RAW_TO_SDL[raw]
      if down then mask = mask + bit.lshift(1, sdl - 1) end
      if down ~= (c.held[raw] or false) then
        c.held[raw] = down
        if not block then push(n, "button", 0, 0, sdl, down) end
      end
    end
    c.mask = mask
  end
end

-- ---------- the paper cursors ----------
-- an arrow cut out of paper: a soft shadow, a dark edge, off-white paper with
-- a folded corner, and the player's tag (1 blue, 2 orange)
local ARROW = { { 0, 0 }, { 0, 19 }, { 4.5, 14.5 }, { 8, 22 }, { 11.5, 20.5 }, { 8, 13 }, { 14, 13 } }
local TAG = { { 90, 150, 255 }, { 255, 150, 60 } }
local function shape(x, y, s, dx, dy)
  local pts = {}
  for i, p in ipairs(ARROW) do pts[i] = { x + p[1] * s + dx, y + p[2] * s + dy } end
  return pts
end
function T.drawCursors()
  local s = 2.0
  for _, n in ipairs(here()) do
    local c = cursors[n]
    if not cursorShown(n) then goto nextCursor end
    local x, y = math.floor(c.x), math.floor(c.y)
    env.poly(shape(x, y, s, 3, 4), 40, 36, 32)          -- shadow
    for _, o in ipairs({ { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 } }) do
      env.poly(shape(x, y, s, o[1], o[2]), 70, 62, 52)   -- the paper's edge
    end
    env.poly(shape(x, y, s, 0, 0), 246, 240, 226)       -- the paper
    -- a folded corner: a darker triangle at the arrow's foot
    env.poly({ { x + 8 * s, y + 13 * s }, { x + 14 * s, y + 13 * s }, { x + 10 * s, y + 16 * s } }, 214, 205, 186)
    -- the tag
    local t = TAG[n]
    local tx, ty = x + math.floor(15 * s), y + math.floor(17 * s)
    env.color(70, 62, 52) env.rect(tx - 1, ty - 1, 22, 24)
    env.color(t[1], t[2], t[3]) env.rect(tx, ty, 20, 22)
    env.text(tostring(n), tx + 4, ty + 3, 2, 25, 22, 20)
    ::nextCursor::
  end
  env.flush()
end

-- ---------- choosing ----------
function T.setMode(mode)
  if T.window == 2 then return end
  if T.mode == "two" and mode ~= "two" then T.stop() end
  T.mode = mode
  save()
  env.modeChanged(mode)
end
function T.assign(n, key)
  if n == 1 then
    if T.p2Key == key then T.p2Key = T.p1Key end
    T.p1Key = key
  else
    if T.p1Key == key then T.p1Key = T.p2Key end
    T.p2Key = key
  end
  save()
  env.modeChanged(T.mode)
end
function T.swap() T.p1Key, T.p2Key = T.p2Key, T.p1Key save() env.modeChanged(T.mode) end
function T.swapArms() T.p1Arm = T.p1Arm == "left" and "right" or "left" save() env.modeChanged(T.mode) end
function T.setOneStyle(style) T.oneStyle = style save() env.modeChanged(T.mode) end
-- ONE CHARACTER: the arms' mice (left, right)
function T.armKeys()
  if T.p1Arm == "left" then return T.p1Key, T.p2Key end
  return T.p2Key, T.p1Key
end

-- ---------- TWO CHARACTERS: player 2's window ----------
local function quote(text) return "'" .. tostring(text):gsub("'", "'\\''") .. "'" end

-- where the two windows go: two screens, one each (player 2 on the one
-- player 1's window is not on); one screen, halves
function T.layout()
  local count = real.SDL_GetNumVideoDisplays()
  local r = ffi.new("SDL_Rect")
  local TITLE = 28 -- (the window's title bar)
  if count >= 2 then
    local mineIndex = math.max(0, real.SDL_GetWindowDisplayIndex(sdlWindow))
    real.SDL_GetDisplayUsableBounds(mineIndex, r)
    local a = { r.x, r.y + TITLE, r.w, r.h - TITLE }
    real.SDL_GetDisplayUsableBounds(mineIndex == 0 and 1 or 0, r)
    return a, { r.x, r.y + TITLE, r.w, r.h - TITLE }, count
  end
  real.SDL_GetDisplayUsableBounds(0, r)
  local half = math.floor(r.w / 2)
  return { r.x, r.y + TITLE, half, r.h - TITLE }, { r.x + half, r.y + TITLE, r.w - half, r.h - TITLE }, count
end

-- window 1: open player 2's window (this game is hosting on `port`)
function T.start(port)
  if T.window == 2 or T.running then return false end
  if not T.p1Key or not T.p2Key then return false, "PICK A MOUSE FOR EACH PLAYER" end
  local mine, theirs, screens = T.layout()
  local windowed = ""
  if screens < 2 then
    -- one screen: two halves side by side (no fullscreen)
    real.SDL_SetWindowFullscreen(sdlWindow, 0)
    real.SDL_SetWindowPosition(sdlWindow, mine[1], mine[2])
    real.SDL_SetWindowSize(sdlWindow, mine[3], mine[4])
    windowed = "LUA_WINDOWED=1 "
  end
  -- this very program (luajit, or the app's copy of it), with main.lua
  local buffer = ffi.new("char[4096]")
  local exe = ffi.C.proc_pidpath(ffi.C.getpid(), buffer, 4096) > 0 and ffi.string(buffer) or "luajit"
  local command = string.format(
    -- (only the game goes in the background - "&" after "cd ... &&" would put
    -- the whole line there, and its shell would keep this pipe open)
    "cd %s || exit 1; env -u LUA_INIT LUA_TWO_PLAYER=2 LUA_TWO_P2=%s LUA_TWO_PARENT=%d LUA_GAME_ROLE=client " ..
    "LUA_GAME_HOST=127.0.0.1 LUA_GAME_PORT=%d LUA_GAME_INSTANCE=2 LUA_WINDOW=%d,%d,%d,%d %s%s main.lua " ..
    "</dev/null >%s 2>&1 & echo $!",
    quote(env.directory() ~= "" and env.directory() or "."), quote(T.p2Key), ffi.C.getpid(), port, theirs[1], theirs[2], theirs[3], theirs[4], windowed,
    quote(exe), quote(os.getenv("LUA_TWO_LOG") or "/dev/null")) -- (LUA_TWO_LOG: a file for player 2's window's messages)
  local pipe = io.popen(command)
  local pid = pipe and tonumber((pipe:read("*a") or ""):match("%d+"))
  if pipe then pipe:close() end
  if not pid then return false, "COULD NOT OPEN PLAYER 2'S WINDOW" end
  childPid, T.running = pid, true
  raiseUntil = env.seconds() + 5
  return true
end

-- window 1: close player 2's window
function T.stop()
  if childPid then pcall(ffi.C.kill, childPid, 15) end
  childPid, T.running = nil, false
end

-- ---------- the TWO PLAYERS page ----------
local boxes = {}
local listen -- { player, since, start = { key -> travel } }

local function inside(b, px, py) return b and px and px >= b.x and px <= b.x + b.w and py >= b.y and py <= b.y + b.h end

local function button(id, label, x, y, w, mx, my, on, off)
  local b = { x = x, y = y, w = w, h = 40 }
  boxes[id] = not off and b or nil
  local hovered = not off and inside(b, mx, my)
  if on then env.color(60, 140, 110) elseif hovered then env.color(66, 133, 117) else env.color(30, 45, 49) end
  env.rect(b.x, b.y, b.w, b.h)
  local r, g, bl = 245, 245, 238
  if off then r, g, bl = 120, 125, 130 end
  env.text(label, b.x + (b.w - (#label * 8 - 2)) * 0.5, b.y + 14, 2, r, g, bl)
end

local function card(n, x, y, w, mx, my, now)
  local key = keyOf(n)
  local mouse = key and mice.find(key)
  local listening = listen and listen.player == n
  local b = { x = x, y = y, w = w, h = 130 }
  boxes["p" .. n] = b
  local hovered = inside(b, mx, my)
  if listening and math.floor(now * 3) % 2 == 0 then env.color(70, 90, 60)
  elseif hovered then env.color(52, 82, 86) else env.color(30, 45, 49) end
  env.rect(b.x, b.y, b.w, b.h)
  local t = TAG[n]
  env.color(t[1], t[2], t[3]) env.rect(x, y, w, 6)
  local label = "PLAYER " .. n
  env.text(label, x + (w - (#label * 8 - 2)) * 0.5, y + 16, 2, t[1], t[2], t[3])
  -- a small paper mouse, green while it moves
  local moving = mouse and mouse.moved and now - mouse.moved < 0.25
  local mx0 = math.floor(x + w * 0.5 - 16)
  if moving then env.color(110, 210, 130) elseif mouse then env.color(240, 234, 220) else env.color(100, 100, 100) end
  env.rect(mx0, y + 40, 32, 44)
  env.color(70, 62, 52) env.rect(mx0 + 15, y + 40, 2, 16)
  local maxChars = math.max(4, math.floor((w - 12) / 8))
  local name, r, g, bl
  if listening then name, r, g, bl = "MOVE THAT MOUSE NOW", 255, 230, 120
  elseif mouse then name, r, g, bl = env.shortName(mouse.name), 235, 240, 230
  elseif key then name, r, g, bl = "UNPLUGGED", 255, 200, 110
  else name, r, g, bl = "NOT SET - CLICK", 255, 200, 110 end
  name = name:sub(1, maxChars)
  env.text(name, x + (w - (#name * 8 - 2)) * 0.5, y + 94, 2, r, g, bl)
  local hint = (listening and "" or "CLICK TO CHANGE"):sub(1, maxChars)
  env.text(hint, x + (w - (#hint * 8 - 2)) * 0.5, y + 112, 2, 150, 165, 165)
end

-- draw the page: x, y top left, w wide; mx, my the pointer
function T.drawPage(x, y, w, mx, my, now)
  boxes = {}
  scanIfMissing(now)
  mice.poll(now)
  -- waiting for "move the mouse for this player"
  if listen then
    if now - listen.since > 12 then listen = nil
    else
      for _, m in ipairs(mice.mice) do
        if m.travel - (listen.start[m.key] or m.travel) > 250 then
          T.assign(listen.player, m.key)
          listen = nil
          break
        end
      end
    end
  end
  env.text("TWO PLAYERS", x, y, 3, 170, 213, 201)
  local bw = math.floor((w - 24) / 3)
  button("off", "OFF", x, y + 44, bw, mx, my, T.mode == "off")
  button("one", "ONE CHARACTER", x + bw + 12, y + 44, bw, mx, my, T.mode == "one")
  button("two", "TWO CHARACTERS", x + (bw + 12) * 2, y + 44, bw, mx, my, T.mode == "two")
  local about = {
    off = "ONE PLAYER, ONE MOUSE (AS ALWAYS)",
    one = "ONE BODY: EACH PLAYER'S MOUSE IS ONE ARM (DESK VR)",
    two = "EACH PLAYER HAS A BODY AND A WINDOW OF THEIR OWN",
  }
  env.text(about[T.mode], x, y + 98, 2, 215, 220, 220)
  -- the two mice
  local cw = math.floor((w - 12) / 2)
  card(1, x, y + 126, cw, mx, my, now)
  card(2, x + cw + 12, y + 126, cw, mx, my, now)
  button("swap", "SWAP PLAYERS", x, y + 266, w, mx, my, false)
  local ly = y + 320
  local function line(text, r, g, b) env.text(text, x, ly, 2, r or 215, g or 220, b or 220) ly = ly + 22 end
  if #mice.mice < 2 then line("PLUG IN A SECOND MOUSE", 255, 200, 110) end
  if mice.problem then line(mice.problem, 255, 200, 110) end
  if T.mode == "one" then
    local hw = math.floor((w - 12) / 2)
    button("styleArms", "DESK VR ARMS", x, ly, hw, mx, my, T.oneStyle == "arms")
    button("styleHelper", "PLAYER 2 SPAWN MENU", x + hw + 12, ly, hw, mx, my, T.oneStyle == "helper")
    ly = ly + 52
    if T.oneStyle == "arms" then
      local leftKey = T.armKeys()
      local p1Left = leftKey == T.p1Key
      line("PLAYER 1: " .. (p1Left and "LEFT" or "RIGHT") .. " ARM    PLAYER 2: " .. (p1Left and "RIGHT" or "LEFT") .. " ARM")
      button("arms", "SWAP ARMS", x, ly + 4, 200, mx, my, false)
      ly = ly + 54
      line("WALK: KEYBOARD OR A CONTROLLER    EACH ARM: GRAB AND FIRE")
    else
      line("PLAYER 1: PLAYS AS ALWAYS - KEYBOARD + MOUSE 1")
      line("PLAYER 2: CURSOR 2 WORKS THE SPAWN MENU IN THE TOP RIGHT")
      line("PROPS SPAWN WHERE PLAYER 1 LOOKS - PLAYER 1 STILL SEES IN FRONT")
    end
  elseif T.mode == "two" then
    local _, _, screens = T.layout()
    line(screens >= 2 and "2 SCREENS: PLAYER 2'S WINDOW GOES ON SCREEN 2" or
      "1 SCREEN: SPLIT - PLAYER 1 LEFT, PLAYER 2 RIGHT")
    line("PLAYER 1: KEYBOARD + MOUSE 1")
    local pad = env.controllerName()
    line("PLAYER 2: MOUSE 2 + " .. (pad and env.shortName(pad) or "A CONTROLLER (NONE CONNECTED)"),
      pad and 215 or 255, pad and 220 or 200, pad and 220 or 110)
    button("start", T.running and "PLAYING" or "START", x, ly + 6, 200, mx, my, T.running,
      T.running or not T.p1Key or not T.p2Key)
    if T.running then button("stop", "CLOSE PLAYER 2", x + 212, ly + 6, 220, mx, my, false) end
    ly = ly + 56
  end
  button("back", "BACK", x, ly + 8, 200, mx, my, false)
end

-- a click on the page: "back", "start" or nil
function T.click(px, py)
  for _, mode in ipairs({ "off", "one", "two" }) do
    if inside(boxes[mode], px, py) then T.setMode(mode) return nil end
  end
  for n = 1, 2 do
    if inside(boxes["p" .. n], px, py) then
      if listen and listen.player == n then listen = nil
      else
        local start = {}
        for _, m in ipairs(mice.mice) do start[m.key] = m.travel end
        listen = { player = n, since = env.seconds(), start = start }
      end
      return nil
    end
  end
  if inside(boxes.swap, px, py) then T.swap() return nil end
  if inside(boxes.arms, px, py) then T.swapArms() return nil end
  if inside(boxes.styleArms, px, py) then T.setOneStyle("arms") return nil end
  if inside(boxes.styleHelper, px, py) then T.setOneStyle("helper") return nil end
  if inside(boxes.start, px, py) then return "start" end
  if inside(boxes.stop, px, py) then T.stop() env.secondClosed() return nil end
  if inside(boxes.back, px, py) then listen = nil return "back" end
  return nil
end

-- e: settings(), saveSettings(), mice (weapon/dual_mice.lua), size() -> w, h,
-- blockButtons(), poly(points, r,g,b), color, rect, text, flush(), seconds(),
-- quit(), secondClosed(), modeChanged(mode), directory(), controllerName(),
-- shortName(name)
function T.init(e)
  env, mice = e, e.mice
  T.load(e.settings())
end

return T
