-- The weapon picker: seven slots along the top of the screen, each an orange
-- cube with its number. Under the open slot, shiny white boxes: the weapons
-- you have in it.
--
--   1 to 7        open that slot (its first weapon is picked); the same number
--                 again goes down the list, and from the last one back up to
--                 the top
--   LEFT CLICK / ENTER   take the picked one out (the picker closes)
--   RIGHT CLICK / ESC    close it without changing anything
--
-- It stays open until you do one of those (it never closes by itself).
-- The slot of what you hold is a wide orange cube with its picture; the slot
-- of the weapon you used last is the same, in bright gray.
-- main.lua says what is in each slot (env.slots) and how to take one out
-- (env.equip).
local W = { open = false }
local env -- color, rect, text, fontScale, slots, equip, current
local slot, row = 1, 1 -- the picked one (slot 1-7, row in it)
local anim = 0         -- 0 closed .. 1 open (slides in)
local pickAnim = 0     -- a little bounce when the pick moves
W.eatRight = false     -- (the right click that closed it is not a weapon's right click)
W.eatLeft = false      -- (the click that took a weapon out does not fire it)
local held, last       -- what you hold now, and the weapon you used before it

function W.init(e) env = e end

local function column(n)
  local all = env.slots()
  return all[n] or {}
end

-- a number key (1-7)
function W.key(n)
  local list = column(n)
  if W.open and slot == n then
    if #list > 0 then row = row % #list + 1 end
  else
    W.open, slot, row = true, n, 1
    -- (open on what you hold, if it is in this slot)
    local cur = env.current()
    for i, it in ipairs(list) do if it.id == cur then row = i end end
    if W.open and anim < 0.01 then anim = 0.01 end
  end
  pickAnim = 1
end

function W.close() W.open = false end

-- left click / Enter: take it out
function W.confirm()
  local list = column(slot)
  local it = list[row]
  W.open = false
  W.eatLeft = true -- (kept until the left button is let go)
  if it then env.equip(it) end
end

-- right click: close (and keep that click from the weapon)
function W.cancel()
  W.open = false
  W.eatRight = true
end

-- the picker is open, or the click that closed it is still held
function W.busy(rightDown)
  if W.eatRight and not rightDown then W.eatRight = false end
  if W.eatLeft and not (env.leftDown and env.leftDown()) then W.eatLeft = false end
  return W.open or W.eatRight or W.eatLeft
end

function W.update(dt)
  -- remember the weapon you used last (whatever way you changed weapon)
  local cur = env.current()
  if cur ~= held then
    if held and cur then last = held end
    held = cur
  end
  anim = W.open and math.min(1, anim + dt * 9) or math.max(0, anim - dt * 9)
  pickAnim = math.max(0, pickAnim - dt * 6)
  -- the slot lost what was picked (a weapon went away): stay in the list
  local n = #column(slot)
  if row > math.max(1, n) then row = math.max(1, n) end
end

-- ---------- drawing ----------
local function box(x, y, w, h, r, g, b, a) env.color(r, g, b, a) env.rect(x, y, w, h) end
local function textW(t, s) return (#t * 4 * s - s) * (env.fontScale and env.fontScale() or 1) end
local function centred(t, cx, y, s, r, g, b)
  -- (the font size setting grows text round its middle: start where 100 % would)
  local raw = #t * 4 * s - s
  env.text(t, cx - raw / 2, y, s, r, g, b)
end

-- the cube's colours: side, top, front, light band, shine line
local ORANGE = { { 190, 85, 20 }, { 255, 185, 90 }, { 245, 130, 30 }, { 255, 160, 60 }, { 255, 215, 150 } }
local GRAY = { { 130, 132, 138 }, { 232, 233, 236 }, { 196, 198, 203 }, { 214, 216, 220 }, { 248, 248, 250 } }
-- an orange cube (a little 3D: top and side faces), w wide and s tall
-- (pal: GRAY for the bright gray one)
local function cubeShape(x, y, w, s, lit, alpha, pal)
  pal = pal or ORANGE
  local d = math.floor(s * 0.22) -- depth of the top / side
  local k = lit and 1 or 0.78
  local function c(i, kk)
    local q = pal[i]
    kk = kk or k
    return math.floor(q[1] * kk), math.floor(q[2] * kk), math.floor(q[3] * kk)
  end
  -- side (right) and top faces
  for i = 0, d - 1 do
    local r, g, b = c(1) box(x + w + i, y - i, 1, s, r, g, b, alpha)
    r, g, b = c(2) box(x + i + 1, y - i - 1, w, 1, r, g, b, alpha)
  end
  -- front face, with a soft light band
  local r, g, b = c(3) box(x, y, w, s, r, g, b, alpha)
  r, g, b = c(4) box(x, y, w, math.floor(s * 0.35), r, g, b, alpha)
  local q = pal[5]
  box(x + 3, y + 3, w - 6, 2, q[1], math.floor(q[2] * (pal == ORANGE and k or 1)), math.floor(q[3] * (pal == ORANGE and k or 1)), alpha)
end
-- with its number in the middle
local function cube(x, y, s, n, lit, alpha)
  cubeShape(x, y, s, s, lit, alpha)
  centred(tostring(n), x + s / 2, y + s / 2 - 7, 3, 255, 255, 255)
end

-- a shiny white box (picked: bigger glow and an orange edge)
local function whiteBox(x, y, w, h, picked, alpha)
  if picked then
    box(x - 4, y - 4, w + 8, h + 8, 255, 150, 40, math.floor(alpha * 0.55))
    box(x - 2, y - 2, w + 4, h + 4, 255, 170, 60, alpha)
  end
  box(x, y, w, h, picked and 252 or 228, picked and 252 or 230, picked and 255 or 236, alpha)
  -- shine: a bright upper half and a white line along the top
  box(x, y, w, math.floor(h * 0.45), 255, 255, 255, math.floor(alpha * (picked and 0.9 or 0.6)))
  box(x + 4, y + 3, w - 8, 2, 255, 255, 255, alpha)
  -- a soft shadow line at the bottom
  box(x, y + h - 3, w, 3, picked and 225 or 196, picked and 225 or 200, picked and 232 or 210, alpha)
end

function W.draw(width, height)
  if anim <= 0 then return end
  local all = env.slots()
  local a = math.floor(255 * anim)
  local cw, gap = 150, 10
  local s = 40
  local total = 7 * cw + 6 * gap
  local x0 = math.floor((width - total) / 2)
  local y0 = math.floor(20 - (1 - anim) * 40)
  local cur = env.current()
  for n = 1, 7 do
    local x = x0 + (n - 1) * (cw + gap)
    local list = all[n] or {}
    local open = W.open and n == slot
    local holding, used
    for _, it in ipairs(list) do
      if it.id == cur then holding = it end
      if it.id == last and last ~= cur then used = it end
    end
    local shown = holding or used -- (what you hold wins if both are in this slot)
    if shown then
      -- the slot of what you hold: a wide orange cube with its picture, the
      -- number and the dots (how many it has) at its left. The slot of the
      -- weapon you used last: the same, in bright gray.
      local gray = not holding
      local w = cw - 16
      cubeShape(x + 4, y0 + 10, w, s, true, a, gray and GRAY or ORANGE)
      if gray then
        centred(tostring(n), x + 4 + 13 + 1, y0 + 16 + 1, 3, 120, 122, 128) -- (a shadow, so white reads on gray)
      end
      centred(tostring(n), x + 4 + 13, y0 + 16, 3, 255, 255, 255)
      for i = 1, #list do
        local filled = list[i].id == shown.id
        local dx, dy = x + 9 + (i - 1) * 7, y0 + 10 + s - 9
        if gray then
          box(dx, dy, 5, 5, filled and 90 or 255, filled and 92 or 255, filled and 98 or 255, a)
        else
          box(dx, dy, 5, 5, filled and 120 or 255, filled and 40 or 240, filled and 10 or 225, a)
        end
      end
      local holding = shown
      if env.icon and anim > 0.6 then env.icon(holding.id, x + 4 + 30, y0 + 13, w - 36, s - 6) end
    else
      cube(x + 4, y0 + 10, s, n, open, a)
      -- how many weapons the slot has: small dots beside the cube
      for i = 1, #list do
        local dx, dy = x + s + 20 + (i - 1) * 13, y0 + 10 + s - 11
        box(dx - 1, dy - 1, 10, 10, 30, 30, 36, a)
        box(dx, dy, 8, 8, 245, 245, 245, a)
      end
    end
    if open then
      local y = y0 + 10 + s + 14
      if #list == 0 then
        whiteBox(x, y, cw, 34, false, math.floor(a * 0.6))
        centred("EMPTY", x + cw / 2, y + 12, 2, 150, 150, 160)
      end
      for i, it in ipairs(list) do
        local picked = i == row
        local wasLast = it.id == last and it.id ~= cur
        local h = picked and (wasLast and 118 or 106) or 64
        local bounce = picked and math.floor(pickAnim * 4) or 0
        whiteBox(x, y - bounce, cw, h, picked, a)
        -- the weapon's picture, then its name under it
        local ph = picked and 58 or 32
        if env.icon and anim > 0.6 then env.icon(it.id, x + 10, y - bounce + 5, cw - 20, ph) end
        local scale = textW(it.label, 2) <= cw - 12 and 2 or 1.5
        local ty = y - bounce + ph + 12
        centred(it.label, x + cw / 2, ty, scale, picked and 40 or 70, picked and 40 or 72, picked and 46 or 80)
        if picked then
          if wasLast then
            centred("USED LAST", x + cw / 2, ty + 16, 1.5, 120, 122, 128)
            centred("CLICK / ENTER", x + cw / 2, ty + 30, 1.5, 200, 110, 40)
          else
            centred(it.id == cur and "IN YOUR HANDS" or "CLICK / ENTER", x + cw / 2, ty + 18, 1.5,
              it.id == cur and 230 or 200, it.id == cur and 120 or 110, it.id == cur and 20 or 40)
          end
        elseif it.id == cur then
          box(x + 6, y + 6, 8, 8, 255, 140, 30, a) -- (in your hands)
        end
        if wasLast then
          box(x + 5, y - bounce + 5, 10, 10, 110, 112, 118, a) -- (used last: a gray mark)
          box(x + 6, y - bounce + 6, 8, 8, 200, 202, 207, a)
        end
        y = y + h + 6
      end
    end
  end
  if W.open then
    local help = "SAME NUMBER: NEXT   CLICK / ENTER: TAKE IT   RIGHT CLICK: CLOSE"
    local hw = (env.hintWidth and env.hintWidth(help, 1.5) or textW(help, 1.5)) + 24
    box(width / 2 - hw / 2, height - 178, hw, 24, 20, 22, 28, 200)
    -- (with a controller: its buttons, see main.lua)
    if not (env.hint and env.hint(help, width / 2 - textW(help, 1.5) / 2, height - 170, 1.5, 245, 245, 245)) then
      centred(help, width / 2, height - 170, 1.5, 245, 245, 245)
    end
  end
end

return W
