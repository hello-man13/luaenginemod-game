#!/bin/bash
# Double-click this file to build the Windows game ZIP (dist/Lua3DEngine-Windows-x64.zip).
# (It just runs make_windows_package.sh for you, in a Terminal window.)
cd -- "$(dirname -- "$0")" || exit 1
chmod +x make_windows_package.sh 2>/dev/null
./make_windows_package.sh
status=$?
echo
if [ "$status" -eq 0 ]; then
  echo "Done! Send dist/Lua3DEngine-Windows-x64.zip to the Windows PC."
  open dist 2>/dev/null
else
  echo "Something went wrong (see the message above)."
fi
read -r -p "Press Return to close this window..."
exit "$status"
