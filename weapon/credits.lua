-- Credits: who made what in the game. Shown from the start menu (CREDITS).
-- The menu font only has A-Z, 0-9 and - + = _ / . , : ! ? % ( ) < > *
-- so write every line with those (no ' or & or quotes).
-- The full version, with license texts, is CREDITS.txt next to main.lua.
local M = {}

M.author = "HELLO-MAN13" -- your name or studio name, as players should see it

M.sections = {
  { title = "MADE BY ME - " .. M.author,
    items = {
      "GAME, ENGINE, MENUS AND CODE",
      "MAPS: SNOW, CITY, VOLCANO ISLAND, FROZEN LAKE",
      "BLOCK MODELS, BUGGY, BIPLANE AND ANIMATIONS",
      "SHOTGUN MODEL (MADE IN ROBLOX STUDIO)",
      "WEAPON PICKER, SANDBOX AND MULTIPLAYER",
      "LEM LOGO (LUA ENGINE MOD)",
      "CODE HELP: CLAUDE, AN AI BY ANTHROPIC",
    } },
  { title = "MADE BY VALVE",
    note = "NOT MADE BY ME. VALVE OWNS THESE (HALF-LIFE, HALF-LIFE 2, PORTAL, TF2)",
    items = {
      "COMBINE SOLDIER MODEL (HALF-LIFE 2)",
      "MALE 07 CITIZEN MODEL (HALF-LIFE 2, GARRYS MOD RIG)",
      "PORTAL GUN MODEL (PORTAL)",
      "HALF-LIFE 1 PISTOL MODEL",
      "FOOTSTEP SOUNDS: PL_STEP1, PL_STEP2",
      "CROSSBOW SOUNDS: XBOW_FIRE1, XBOW_RELOAD1, SCOCK1",
      "PISTOL SOUNDS: PL_GUN3, RELOAD1, 357_RELOAD1",
      "BEAM GUN SOUNDS: EGON_WINDUP2, EGON_RUN3, EGON_OFF1",
      "EXPLOSION SOUND: EXPLODE5",
      "OM NOM NOM SOUND (TEAM FORTRESS 2)",
    } },
  { title = "SKETCHFAB (CC-BY-4.0)",
    items = {
      "REVOLVER: COLT PEACEMAKER BY WILBRUH",
      "SKETCHFAB.COM/MIRZ1911 - CREATIVECOMMONS.ORG/LICENSES/BY/4.0",
      "CHANGED: FEWER TRIANGLES, SCREWS LEFT OUT, PARTS MOVE",
      "SHOTGUN SHELLS BY FAINCLAW (SKETCHFAB.COM/FAINCLAW)",
      "CHANGED: ONLY THE FIRED SHELL, FEWER TRIANGLES",
      "REVOLVER SPEEDLOADER BY BANDITDRAGON (SKETCHFAB.COM/BANDITDRAGON)",
      "CHANGED: ONE CARTRIDGE AS AN EMPTY CASE, PLAIN BRASS;",
      "THE WHOLE LOADER IN THE RELOAD, FEWER TRIANGLES",
    } },
  { title = "FREESOUND COMMUNITY (PIXABAY LICENSE)",
    items = {
      "AIRPLANE START PROPELLER (94940)",
      "PROP PLANE (14513)",
    } },
  { title = "DOWNLOADED ONLINE",
    note = "MAKER NOT WRITTEN DOWN YET",
    items = {
      "MODELS: BOW, CROSSBOW, CROWBAR, G19 MAGAZINE, PUMP",
      "MODELS: CAR ENGINE, DINNER PLATE, FORK AND KNIFE, STEAK, PLANE",
      "SOUNDS: CAR ENGINE, EXPLOSION3, KNIFE CUT, KNIFE DRAW, SLICE",
      "SOUNDS: BALLOON POP, CLOSE AMMO, CROWBAR CLANG AND SWING",
      "SOUNDS: FLAMETHROWER, GRASS CLANG, GRASS STEP, METAL CLANG",
      "SOUNDS: PROPELLER PLANE, RPG LAUNCH, RPG FLIGHT, RPG SHOOT",
      "SOUNDS: TANK AMMO FILL, TANK SHOOT, THRUSTER, MONITOR BEEP",
      "SOUNDS: SAM VOICE",
      "SOUNDS: REVOLVER SHOOT AND RELOAD, SHOTGUN SHOOT, PUMP, SHELL",
    } },
  { title = "FREE LIBRARIES",
    items = {
      "LUAJIT - MIT LICENSE - MIKE PALL",
      "SDL2, SDL2_IMAGE, SDL2_MIXER - ZLIB LICENSE - SAM LANTINGA AND OTHERS",
      "MONO (C SHARP ON MAC) - MIT LICENSE",
      "CURL - CURL LICENSE - DANIEL STENBERG AND OTHERS",
      "WINDOWS: MORE LIBRARIES, SEE RUNTIME/LICENSES",
    } },
}

-- One list of lines: {text, kind} with kind "title", "note", "item" or "gap".
function M.lines()
  local out = {}
  for index, section in ipairs(M.sections) do
    if index > 1 then out[#out + 1] = { "", "gap" } end
    out[#out + 1] = { section.title, "title" }
    if section.note then out[#out + 1] = { section.note, "note" } end
    for _, item in ipairs(section.items) do out[#out + 1] = { item, "item" } end
  end
  return out
end

-- Split into pages of `perPage` lines. A section starts a new page when it
-- doesn't fit on this one but would fit on an empty page.
function M.pages(perPage)
  local pages, page = {}, {}
  local function finish() if #page > 0 then pages[#pages + 1] = page; page = {} end end
  for _, section in ipairs(M.sections) do
    local lines = { { section.title, "title" } }
    if section.note then lines[#lines + 1] = { section.note, "note" } end
    for _, item in ipairs(section.items) do lines[#lines + 1] = { item, "item" } end
    local need = #lines + (#page > 0 and 1 or 0)
    if #page > 0 and #page + need > perPage and #lines <= perPage then finish() end
    if #page >= perPage - 1 then finish() end -- (no gap as the last line)
    if #page > 0 then page[#page + 1] = { "", "gap" } end
    for _, line in ipairs(lines) do
      if #page >= perPage then finish() end
      page[#page + 1] = line
    end
  end
  finish()
  return pages
end

return M
