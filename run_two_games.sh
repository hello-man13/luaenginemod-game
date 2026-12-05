#!/bin/sh
set -u

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd) || exit 1
cd "$SCRIPT_DIR" || exit 1

if ! command -v luajit >/dev/null 2>&1; then
  printf '%s\n' "LuaJIT was not found. Install LuaJIT, then run this script again." >&2
  exit 1
fi

LUA_GAME_INSTANCE=1 LUA_GAME_ROLE=host LUA_GAME_PORT=27015 luajit main.lua &
game1_pid=$!
LUA_GAME_INSTANCE=2 LUA_GAME_ROLE=client LUA_GAME_HOST=127.0.0.1 \
  LUA_GAME_PORT=27015 luajit main.lua &
game2_pid=$!

wait "$game1_pid"
game1_status=$?
wait "$game2_pid"
game2_status=$?

if [ "$game1_status" -ne 0 ] || [ "$game2_status" -ne 0 ]; then
  printf 'A game instance exited with an error (Game 1: %s, Game 2: %s).\n' \
    "$game1_status" "$game2_status" >&2
  exit 1
fi
