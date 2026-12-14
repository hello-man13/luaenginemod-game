-- Frames-per-second meter and guard.
--
--   Ctrl+F2 (or Cmd+F2) shows / hides the meter:
--     gold   (over 1000 fps)  AN RICH MAN!?
--     purple (over 500 fps)   AMAZING GAMER...
--     blue   (100 fps and up) PERFECT FOR GAMER
--     green  (50 fps and up)  NORMAL
--     yellow (11 - 49 fps)    THATS FINE - JUST RUN NORMAL
--     red    (10 fps or less) YOU ARE RUNNING OUT OF FPS...
--
-- The guard always runs, shown or not:
--   * red for 2 seconds in a row: shadows and heavy graphics are turned off
--     (player.lowGraphics) and a message says so
--   * back out of red (yellow or green) for 3 seconds in a row: shadows and
--     graphics are turned back on (if it goes red again, they go off again)
--   * still 0 - 1 fps for 3 seconds after that: you leave the game
-- "LOW GRAPHICS" and the red warnings blink.
-- The first seconds after starting (loading) and paused time don't count.

local meter = {
  show = false,
  fps = 60,
  lowered = false, -- shadows and graphics turned off by the guard
  message = nil, messageTime = 0, messageRed = true,
  clock = 0, -- for blinking
}

local GREEN_AT, RED_AT, LEAVE_AT = 50, 10, 1.5
local RED_HOLD, LEAVE_HOLD, GRACE, BACK_HOLD = 2, 3, 4, 3

local frames, windowTime = 0, 0
local lastTicks
local redTime, deadTime, playTime, loweredTime = 0, 0, 0, 0
local redFrames, deadFrames = 0, 0
local okTime, okFrames = 0, 0 -- out of red while lowered

function meter.toggle() meter.show = not meter.show end

function meter.level()
  if meter.fps >= GREEN_AT then return "green"
  elseif meter.fps > RED_AT then return "yellow" end
  return "red"
end

-- Call once per frame with SDL's millisecond clock. playing: in the game
-- (not in a menu or paused). Returns "lower" (turn off shadows/graphics),
-- "raise" (turn them back on), "leave" (leave the game) or nil.
function meter.update(ticks, playing)
  local real = lastTicks and (ticks - lastTicks) / 1000 or 0
  lastTicks = ticks
  if real > 0 and real < 5 then meter.clock = meter.clock + real end
  if meter.messageTime > 0 then meter.messageTime = meter.messageTime - real end
  -- one frame of 5 s or more is a pause (window dragged, computer asleep),
  -- not a slow game
  if real >= 5 then playing = false end
  if not playing or real <= 0 then
    -- menus, pause, loading: start counting again afterwards
    frames, windowTime, redTime, deadTime = 0, 0, 0, 0
    redFrames, deadFrames, okTime, okFrames = 0, 0, 0, 0
    playTime = 0
    return nil
  end
  playTime = playTime + real
  frames, windowTime = frames + 1, windowTime + real
  if windowTime >= 0.5 then
    meter.fps = frames / windowTime
    frames, windowTime = 0, 0
  elseif real >= 0.5 then
    meter.fps = 1 / real -- one very slow frame says enough by itself
  end
  if playTime < GRACE then return nil end

  if meter.fps <= RED_AT then redTime, redFrames = redTime + real, redFrames + 1
  else redTime, redFrames = 0, 0 end
  if meter.lowered then loweredTime = loweredTime + real end
  if not meter.lowered and redTime >= RED_HOLD and redFrames >= 3 then
    meter.lowered = true
    loweredTime = 0
    okTime, okFrames = 0, 0
    meter.message = "YOU ARE RUNNING OUT OF FPS... SHADOWS AND GRAPHICS TURNED OFF"
    meter.messageTime, meter.messageRed = 5, true
    return "lower"
  end
  -- lowered, but out of red again: count quietly, and after 3 seconds in a
  -- row turn shadows and graphics back on
  if meter.lowered and meter.fps > RED_AT then okTime, okFrames = okTime + real, okFrames + 1
  else okTime, okFrames = 0, 0 end
  if meter.lowered and okTime >= BACK_HOLD and okFrames >= 3 then
    meter.lowered = false
    okTime, okFrames, redTime, redFrames, deadTime, deadFrames = 0, 0, 0, 0, 0, 0
    meter.message = "FPS IS BACK - SHADOWS AND GRAPHICS TURNED ON"
    meter.messageTime, meter.messageRed = 4, false
    return "raise"
  end
  -- even with shadows and graphics off it hardly moves: leave
  if meter.lowered and loweredTime >= 1 and meter.fps <= LEAVE_AT then
    deadTime, deadFrames = deadTime + real, deadFrames + 1
  else
    deadTime, deadFrames = 0, 0
  end
  if deadTime >= LEAVE_HOLD and deadFrames >= 3 then
    deadTime, deadFrames = 0, 0
    return "leave"
  end
  return nil
end

-- drawText(text, x, y, r, g, b); box(x, y, w, h, r, g, b)
function meter.draw(drawText, box, width, height)
  local blinkOn = math.floor(meter.clock / 0.4) % 2 == 0
  if meter.show then
    local level = meter.level()
    local r, g, b, words
    local shown = math.floor(meter.fps + 0.5)
    if shown > 1000 then r, g, b, words = 255, 200, 40, "AN RICH MAN!?"
    elseif shown > 500 then r, g, b, words = 200, 120, 255, "AMAZING GAMER..."
    elseif shown >= 100 then r, g, b, words = 70, 210, 255, "PERFECT FOR GAMER"
    elseif level == "green" then r, g, b, words = 90, 230, 110, "NORMAL"
    elseif level == "yellow" then r, g, b, words = 245, 215, 70, "THATS FINE - JUST RUN NORMAL"
    else r, g, b, words = 245, 75, 60, "YOU ARE RUNNING OUT OF FPS..." end
    local text = string.format("%d FPS", math.floor(meter.fps + 0.5))
    local w = math.max(#text, #words) * 8 + 16
    local boxH = 34
    box(width - w - 10, 10, w, boxH, 18, 22, 26)
    box(width - w - 10, 10, 4, boxH, r, g, b)
    drawText(text, width - w, 15, r, g, b)
    -- the red warning and LOW GRAPHICS blink (the number and box stay)
    if level ~= "red" or blinkOn then drawText(words, width - w, 29, r, g, b) end
    if meter.lowered and blinkOn then drawText("LOW GRAPHICS", width - w, boxH + 14, 200, 200, 200) end
  end
  if meter.message and meter.messageTime > 0 and (blinkOn or not meter.messageRed) then
    local w = #meter.message * 8
    local r, g, b = 245, 75, 60
    if not meter.messageRed then r, g, b = 90, 230, 110 end
    drawText(meter.message, math.floor((width - w) * 0.5), math.floor(height * 0.28), r, g, b)
  end
end

return meter
