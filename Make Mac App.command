#!/bin/bash
# Double-click this file to build "Lua3D Engine.app" in this folder.
# (It just runs make_mac_app.sh for you, in a Terminal window.)
cd -- "$(dirname -- "$0")" || exit 1
chmod +x make_mac_app.sh 2>/dev/null
./make_mac_app.sh
status=$?
echo
if [ "$status" -eq 0 ]; then
  echo "Done! Double-click \"Lua3D Engine.app\" in this folder to play."
else
  echo "Something went wrong (see the message above)."
fi
read -r -p "Press Return to close this window..."
exit "$status"
