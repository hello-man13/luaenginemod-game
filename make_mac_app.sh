#!/bin/bash
# Builds "Lua3D Engine.app" next to this script.
#
# Why: macOS only shows the "Allow incoming network connections?" question
# (needed to HOST multiplayer) for a real app, and remembers your answer for
# that app. Running "luajit main.lua" from Terminal never gets the question.
#
# The app's main program is a copy of LuaJIT itself, so macOS sees the app as
# the program receiving connections. LUA_INIT tells it to start main.lua.
# Run this again if you move the game folder or update LuaJIT.
set -euo pipefail

GAME_DIR="$(cd -- "$(dirname -- "$0")" && pwd)"
APP="$GAME_DIR/Lua3D Engine.app"
export PATH="$HOME/.homebrew/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"

LUAJIT="$(command -v luajit || true)"
if [ -z "$LUAJIT" ]; then
  echo "LuaJIT was not found. Install it first (brew install luajit)." >&2
  exit 1
fi
LUAJIT="$(realpath "$LUAJIT")"

# C# depth buffer ("auto layering"): the game loads csharp/DepthRaster.dll
# with Mono when it can. Rebuild it if Mono's C# compiler is here.
CSC="$(command -v csc || true)"
if [ -n "$CSC" ]; then
  (cd "$GAME_DIR/csharp" && "$CSC" -nologo -unsafe -optimize+ -target:library -out:DepthRaster.dll DepthRaster.cs)
fi
if [ -f "$GAME_DIR/csharp/DepthRaster.dll" ]; then
  echo "C# depth buffer: on (needs Mono on this Mac; without it the game draws the old way)"
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$LUAJIT" "$APP/Contents/MacOS/Lua3D Engine"
chmod +x "$APP/Contents/MacOS/Lua3D Engine"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Lua3D Engine</string>
  <key>CFBundleDisplayName</key><string>Lua3D Engine</string>
  <key>CFBundleIdentifier</key><string>local.lua3d.engine</string>
  <key>CFBundleExecutable</key><string>Lua3D Engine</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>11.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>LSEnvironment</key>
  <dict>
    <key>LUA_INIT</key><string>@$GAME_DIR/main.lua</string>
  </dict>
</dict>
</plist>
PLIST

# Free local signature (no Apple account needed) so macOS can recognise the
# app and remember your Allow answer.
codesign --force --deep --sign - "$APP"

echo "Built: $APP"
echo "Double-click it to play. The first time you open Multiplayer, macOS asks"
echo "to allow incoming connections: click Allow (it remembers your answer)."
