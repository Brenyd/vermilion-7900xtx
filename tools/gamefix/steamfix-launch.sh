#!/bin/bash
# Steam launch option for old Feral ports that die in SteamAPI_Init on macOS 26:
#   /Users/<you>/gpu/steamfix-launch.sh %command%
# Steam passes the .app bundle; this runs its executable with steamportfix.dylib loaded (see steamportfix.c beside this script).
app="$1"; shift
exe="$app"
if [ -d "$app" ]; then
  name=$(/usr/libexec/PlistBuddy -c "Print :CFBundleExecutable" "$app/Contents/Info.plist") || exit 1
  exe="$app/Contents/MacOS/$name"
fi
export DYLD_INSERT_LIBRARIES="$(dirname "$0")/steamportfix.dylib${DYLD_INSERT_LIBRARIES:+:$DYLD_INSERT_LIBRARIES}"
exec "$exe" "$@"
