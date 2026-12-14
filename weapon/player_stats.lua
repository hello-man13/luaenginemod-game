-- Player stats for the website profile page: kills, deaths and play time.
-- Only counted while signed in. Saved to the account every 2 minutes and when
-- the game closes (supabase_player_stats.sql: add_my_stats).

local M = {}

local serverList
local pending = { kills = 0, deaths = 0, seconds = 0 }
local owner          -- username the pending amounts belong to
local sending = false
local nextSend = 0

local function signedInName()
  local account = serverList and serverList.account
  if not (account and account.accessToken) then return nil end
  return tostring(account.username or ""):lower()
end

-- the amounts belong to whoever is signed in now (forget them on a switch)
local function ready()
  local name = signedInName()
  if not name then return false end
  if name ~= owner then
    owner = name
    pending.kills, pending.deaths, pending.seconds = 0, 0, 0
  end
  return true
end

function M.init(list)
  serverList = list
end

function M.kill()
  if ready() then pending.kills = pending.kills + 1 end
end

function M.death()
  if ready() then pending.deaths = pending.deaths + 1 end
end

-- seconds of real play (not the menu or pause)
function M.play(seconds)
  if seconds > 0 and ready() then
    pending.seconds = pending.seconds + math.min(seconds, 1)
  end
end

local function send(force)
  if sending or not ready() then return end
  local kills, deaths = pending.kills, pending.deaths
  local seconds = math.floor(pending.seconds)
  if kills == 0 and deaths == 0 and seconds < (force and 1 or 30) then return end
  sending = true
  local started = serverList.rpc("add_my_stats",
    { p_kills = kills, p_deaths = deaths, p_seconds = seconds },
    function(result)
      sending = false
      if result == true then
        pending.kills = math.max(0, pending.kills - kills)
        pending.deaths = math.max(0, pending.deaths - deaths)
        pending.seconds = math.max(0, pending.seconds - seconds)
      else
        -- offline, or the SQL isn't run yet: keep them and try later
        nextSend = os.time() + 60
      end
    end)
  if not started then sending = false end
end

-- call every frame
function M.update()
  if os.time() >= nextSend then
    nextSend = os.time() + 120
    send(false)
  end
end

-- the game is closing: send what's left (the request finishes on its own)
function M.flush()
  sending = false
  send(true)
end

M.pending = pending -- (for tests)
return M
