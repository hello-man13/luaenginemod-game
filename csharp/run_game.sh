#!/bin/bash
# Plays the Lua 3D game through C#, with the C# depth buffer ("auto layering"):
# small blocks no longer vanish or show through walls.
#   ./run_game.sh                    play
#   LUA_NO_CSHARP_RASTER=1 ./run_game.sh   same host, old drawing (to compare)
set -euo pipefail
cd -- "$(dirname -- "$0")"

MONO_BIN="$(command -v mono || echo /opt/homebrew/bin/mono)"
CSC_BIN="$(command -v csc || echo /opt/homebrew/bin/csc)"

LUAJIT_LIB=""
for candidate in "$HOME/.homebrew/lib/libluajit-5.1.dylib" /opt/homebrew/lib/libluajit-5.1.dylib /usr/local/lib/libluajit-5.1.dylib; do
  if [ -f "$candidate" ]; then LUAJIT_LIB="$candidate"; break; fi
done
if [ -z "$LUAJIT_LIB" ]; then
  echo "LuaJIT library (libluajit-5.1.dylib) not found." >&2
  exit 1
fi

# rebuild only when a C# file changed
if [ ! -f game.exe ] || [ -n "$(find GameHost.cs LuaBridge.cs DepthRaster.cs -newer game.exe)" ]; then
  "$CSC_BIN" -nologo -unsafe -optimize+ -out:game.exe GameHost.cs LuaBridge.cs DepthRaster.cs
fi
cat > game.exe.config <<CONFIG
<configuration>
  <dllmap dll="luajit" target="$LUAJIT_LIB" />
</configuration>
CONFIG

# SDL and friends from the same place the game normally finds them
export DYLD_LIBRARY_PATH="$(dirname "$LUAJIT_LIB")${DYLD_LIBRARY_PATH:+:$DYLD_LIBRARY_PATH}"
exec "$MONO_BIN" game.exe "$@"
