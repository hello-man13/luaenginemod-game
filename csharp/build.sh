#!/bin/bash
# Builds clis.exe (C# + Lua bridge) with Mono and runs it.
#   ./build.sh              run the demo
#   ./build.sh my.lua       run your own Lua file with the C# functions
set -euo pipefail
cd -- "$(dirname -- "$0")"

MONO_BIN="$(command -v mono || echo /opt/homebrew/bin/mono)"
CSC_BIN="$(command -v csc || echo /opt/homebrew/bin/csc)"

# find the LuaJIT library (the same one the game uses)
LUAJIT_LIB=""
for candidate in "$HOME/.homebrew/lib/libluajit-5.1.dylib" /opt/homebrew/lib/libluajit-5.1.dylib /usr/local/lib/libluajit-5.1.dylib; do
  if [ -f "$candidate" ]; then LUAJIT_LIB="$candidate"; break; fi
done
if [ -z "$LUAJIT_LIB" ]; then
  echo "LuaJIT library (libluajit-5.1.dylib) not found." >&2
  exit 1
fi

"$CSC_BIN" -nologo -out:clis.exe clis.cs LuaBridge.cs

# tell Mono where "luajit" is
cat > clis.exe.config <<CONFIG
<configuration>
  <dllmap dll="luajit" target="$LUAJIT_LIB" />
</configuration>
CONFIG

"$MONO_BIN" clis.exe "$@"
