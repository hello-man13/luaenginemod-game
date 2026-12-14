-- Engine sound made in code (no sound files): a V8 burble.
-- A V8 fires 4 times per crank turn, so the note is rpm / 60 * 4 Hz. Each
-- firing is a short thump; the thumps are uneven (cross-plane burble) and a
-- little rough noise rides on them. Several loops at different rpm are made
-- and the game fades between them as the revs change.

local ffi = require("ffi")
local sound = {}

local RATE = 44100

-- One seamless loop for an engine speed. Returns (bytes, size) of a WAV file
-- in memory (16-bit stereo), ready for SDL_RWFromConstMem.
function sound.makeLoop(rpm, seconds)
  local firing = rpm / 60 * 4
  -- whole 8-firing cycles so the loop joins up without a click
  local cycles = math.max(1, math.floor(firing * (seconds or 0.6) / 8 + 0.5))
  local frames = math.floor(RATE * cycles * 8 / firing + 0.5)
  firing = cycles * 8 * RATE / frames
  local dataSize = frames * 4
  local total = 44 + dataSize
  local buffer = ffi.new("uint8_t[?]", total)
  local function u32(offset, value)
    for i = 0, 3 do buffer[offset + i] = math.floor(value / 256 ^ i) % 256 end
  end
  local function u16(offset, value)
    buffer[offset] = value % 256; buffer[offset + 1] = math.floor(value / 256) % 256
  end
  local function text(offset, s)
    for i = 1, #s do buffer[offset + i - 1] = s:byte(i) end
  end
  text(0, "RIFF"); u32(4, total - 8); text(8, "WAVE")
  text(12, "fmt "); u32(16, 16); u16(20, 1); u16(22, 2); u32(24, RATE); u32(28, RATE * 4)
  u16(32, 4); u16(34, 16)
  text(36, "data"); u32(40, dataSize)

  local samples = ffi.cast("int16_t*", buffer + 44)
  local pattern = { 1.0, 0.62, 0.9, 0.55, 0.95, 0.7, 0.8, 0.58 } -- uneven = burble
  local period = RATE / firing
  local seed = 12345
  local function noise()
    seed = (seed * 1103515245 + 12345) % 2147483648
    return seed / 1073741824 - 1
  end
  -- noise must loop too: precompute one period of it per firing slot
  local rough = {}
  for i = 0, math.floor(period) + 2 do rough[i] = noise() end
  local low = 0
  local decay = 5.5 / period
  -- two passes: the first only warms up the smoothing filter, so the end of
  -- the loop flows into its start without a click
  for pass = 1, 2 do
  for i = 0, frames - 1 do
    local pos = i / period
    local slot = math.floor(pos)
    local phase = pos - slot
    local amp = pattern[slot % 8 + 1]
    local t = phase * period
    -- thump: a fast pressure pulse that dies away, plus its overtone
    local pulse = math.exp(-t * decay) * (math.sin(phase * math.pi * 2) + 0.45 * math.sin(phase * math.pi * 4 + 0.6))
    local grit = rough[math.floor(t)] * math.exp(-t * decay * 0.6) * 0.35
    local v = (pulse + grit) * amp
    -- deep rumble at half the firing note
    v = v + 0.35 * math.sin(pos * math.pi) * (1 + 0.3 * math.sin(pos * math.pi * 0.25))
    low = low + (v - low) * 0.55 -- soften the top end
    local out = math.max(-1, math.min(1, low * 0.55))
    if pass == 2 then
      local value = math.floor(out * 26000)
      samples[i * 2] = value
      samples[i * 2 + 1] = value
    end
  end
  end
  return buffer, total
end

-- rpm of each loop the game fades between
sound.levels = { 900, 1700, 2700, 3900, 5200, 6700 }

-- How loud each loop should be for this rpm (two neighbours share it).
function sound.mix(rpm)
  local levels = sound.levels
  local volumes = {}
  for i = 1, #levels do volumes[i] = 0 end
  if rpm <= levels[1] then volumes[1] = 1 return volumes end
  if rpm >= levels[#levels] then volumes[#levels] = 1 return volumes end
  for i = 1, #levels - 1 do
    if rpm >= levels[i] and rpm < levels[i + 1] then
      local t = (rpm - levels[i]) / (levels[i + 1] - levels[i])
      volumes[i] = math.cos(t * math.pi * 0.5)
      volumes[i + 1] = math.sin(t * math.pi * 0.5)
    end
  end
  return volumes
end

return sound
