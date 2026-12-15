#!/bin/bash
# Builds the portable Windows game on this Mac:
#   dist/Lua3DEngine-Windows-x64.zip   (extract it, double-click Lua3DEngine.exe)
#
# No MSYS2 and no Windows PC needed. The first run downloads the Windows
# versions of LuaJIT and SDL2 (about 10 MB) from their official sites into
# .windows-build-cache/ and checks each file's fingerprint (SHA-256); later
# runs use that copy. Lua3DEngine.exe is built from tools/windows_launcher.cs
# with Mono's C# compiler (brew install mono), already used for csharp/.
#
#   ./make_windows_package.sh            build the ZIP
#   ./make_windows_package.sh --folder   also keep the unzipped folder in dist/
set -euo pipefail

GAME_DIR="$(cd -- "$(dirname -- "$0")" && pwd)"
CACHE="$GAME_DIR/.windows-build-cache"
OUT_DIR="$GAME_DIR/dist"
NAME="Lua3DEngine-Windows-x64"
ZIP="$OUT_DIR/$NAME.zip"
KEEP_FOLDER=0
[ "${1:-}" = "--folder" ] && KEEP_FOLDER=1
export PATH="$HOME/.homebrew/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"

# name | URL | SHA-256   (to update: change the URL and the fingerprint together)
DOWNLOADS=(
  "luajit.pkg.tar.zst|https://repo.msys2.org/mingw/mingw64/mingw-w64-x86_64-luajit-2.1.1791988261-1-any.pkg.tar.zst|d559881bffc105af4482eab52a34fa57963047cf45e735a5c0f8daca605c68a1"
  "SDL2.zip|https://github.com/libsdl-org/SDL/releases/download/release-2.32.10/SDL2-2.32.10-win32-x64.zip|6cf9706eefd0a4a06dc764007934d428afaf029fabdd408a9e646048c91e18fb"
  "SDL2_image.zip|https://github.com/libsdl-org/SDL_image/releases/download/release-2.8.12/SDL2_image-2.8.12-win32-x64.zip|a85aa359f0d7cf0c7e0586deee464982e4433e63fba407911dd802459f967f5f"
  "SDL2_mixer.zip|https://github.com/libsdl-org/SDL_mixer/releases/download/release-2.8.2/SDL2_mixer-2.8.2-win32-x64.zip|35ce438e9925a5a037f541528ebf1dd24e1d012b427c550b0963cc77b5f76c07"
)

fail() { echo "ERROR: $*" >&2; exit 1; }

CSC="$(command -v csc || true)"
[ -n "$CSC" ] || fail "Mono's C# compiler (csc) was not found. Install it once with: brew install mono"
command -v zip >/dev/null || fail "zip was not found."

# ---- 1. Windows runtime files (downloaded once, then reused) ----
mkdir -p "$CACHE"
for entry in "${DOWNLOADS[@]}"; do
  IFS='|' read -r file url sum <<<"$entry"
  target="$CACHE/$file"
  if [ -f "$target" ] && [ "$(shasum -a 256 "$target" | cut -d' ' -f1)" = "$sum" ]; then
    continue
  fi
  echo "Downloading $(basename "$url") ..."
  curl -fL --retry 3 -o "$target.part" "$url" || fail "Could not download $url (is the internet on?)"
  got="$(shasum -a 256 "$target.part" | cut -d' ' -f1)"
  if [ "$got" != "$sum" ]; then
    rm -f "$target.part"
    fail "$file did not match its expected fingerprint, so it was not used."
  fi
  mv "$target.part" "$target"
done

STAGE="$(mktemp -d "${TMPDIR:-/tmp}/lua3d-windows.XXXXXX")"
trap 'rm -rf "$STAGE"' EXIT
GAME="$STAGE/$NAME"
BIN="$GAME/runtime/bin"
LICENSES="$GAME/runtime/licenses"
mkdir -p "$BIN" "$LICENSES" "$STAGE/unpack"

# LuaJIT (MSYS2's Windows build: luajit.exe + lua51.dll, needs only Windows' own DLLs)
mkdir -p "$STAGE/unpack/luajit"
tar -xf "$CACHE/luajit.pkg.tar.zst" -C "$STAGE/unpack/luajit"
cp "$STAGE/unpack/luajit/mingw64/bin/luajit.exe" "$STAGE/unpack/luajit/mingw64/bin/lua51.dll" "$BIN/"
if [ -d "$STAGE/unpack/luajit/mingw64/share/licenses/luajit" ]; then
  cp -R "$STAGE/unpack/luajit/mingw64/share/licenses/luajit" "$LICENSES/LuaJIT"
fi

# SDL2, SDL2_image, SDL2_mixer (official SDL builds; the "optional" DLLs add
# extra picture/sound formats)
for lib in SDL2 SDL2_image SDL2_mixer; do
  mkdir -p "$STAGE/unpack/$lib" "$LICENSES/$lib"
  unzip -q "$CACHE/$lib.zip" -d "$STAGE/unpack/$lib"
  find "$STAGE/unpack/$lib" -name '*.dll' -exec cp {} "$BIN/" \;
  find "$STAGE/unpack/$lib" \( -name 'README*' -o -name 'LICENSE*' \) -exec cp {} "$LICENSES/$lib/" \;
done

# ---- 2. Lua3DEngine.exe (the launcher) ----
echo "Building Lua3DEngine.exe ..."
"$CSC" -nologo -optimize+ -target:winexe -platform:anycpu \
  -r:System.Windows.Forms.dll \
  -out:"$GAME/Lua3DEngine.exe" "$GAME_DIR/tools/windows_launcher.cs" >/dev/null \
  || fail "Could not build Lua3DEngine.exe (see the message above)."

# C# depth buffer ("auto layering"); Windows runs it with its own .NET Framework.
mkdir -p "$GAME/csharp"
if ! "$CSC" -nologo -unsafe -optimize+ -target:library -out:"$GAME/csharp/DepthRaster.dll" \
     "$GAME_DIR/csharp/DepthRaster.cs" >/dev/null 2>&1; then
  if [ -f "$GAME_DIR/csharp/DepthRaster.dll" ]; then
    cp "$GAME_DIR/csharp/DepthRaster.dll" "$GAME/csharp/"
  else
    rmdir "$GAME/csharp"   # the game draws the old way without it
  fi
fi

# ---- 3. The game itself ----
cp "$GAME_DIR/main.lua" "$GAME_DIR/CREDITS.txt" "$GAME/"
cp -R "$GAME_DIR/weapon" "$GAME_DIR/assets" "$GAME/"
# public server list address (the same file the Mac version reads).
# player_settings.txt is NOT copied: it holds this computer's private keys.
[ -f "$GAME_DIR/supabase_config.lua" ] && cp "$GAME_DIR/supabase_config.lua" "$GAME/"
find "$GAME" \( -name '.DS_Store' -o -name '._*' \) -delete

cat > "$GAME/README (Windows).txt" <<'TEXT'
Lua 3D Engine for Windows (64-bit)

1. Extract the whole ZIP (right-click > Extract All). Do not run it from inside the ZIP.
2. Double-click Lua3DEngine.exe in the extracted folder.

If Windows says "Windows protected your PC", click "More info" and then "Run anyway"
(the game is not signed with a paid certificate).
The first time you host a multiplayer game, Windows asks about the firewall: click Allow.
If the game stops with an error, the details are in game_log.txt in this folder.
TEXT

# ---- 4. ZIP ----
mkdir -p "$OUT_DIR"
rm -f "$ZIP"
(cd "$STAGE" && zip -qrX "$ZIP" "$NAME")
if [ "$KEEP_FOLDER" -eq 1 ]; then
  rm -rf "$OUT_DIR/$NAME"
  cp -R "$GAME" "$OUT_DIR/$NAME"
fi

echo
echo "Created: $ZIP ($(du -h "$ZIP" | cut -f1 | tr -d ' '))"
echo "On Windows: extract the ZIP, then double-click Lua3DEngine.exe."
