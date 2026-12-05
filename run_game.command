#!/bin/bash
set -u

SCRIPT_DIR="$(cd -- "$(dirname -- "$0")" && pwd)" || exit 1
cd "$SCRIPT_DIR" || exit 1

export PATH="$HOME/.homebrew/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
export DYLD_LIBRARY_PATH="$HOME/.homebrew/lib:/opt/homebrew/lib:/usr/local/lib${DYLD_LIBRARY_PATH:+:$DYLD_LIBRARY_PATH}"

if ! command -v luajit >/dev/null 2>&1; then
  printf '%s\n' "LuaJIT was not found. Install LuaJIT and SDL2, SDL2_image, and SDL2_mixer, then try again."
  read -r -p "Press Return to close this window..."
  exit 1
fi

unset LUA_GAME_ROLE LUA_GAME_HOST LUA_GAME_PORT LUA_GAME_INSTANCE
luajit main.lua
game_status=$?
if [ "$game_status" -ne 0 ]; then
  printf '\nGame exited with status %s.\n' "$game_status"
fi
read -r -p "Press Return to close this window..."
exit "$game_status"
