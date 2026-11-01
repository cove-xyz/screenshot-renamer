#!/bin/zsh
# Builds Screenshot Renamer.app with the Command Line Tools — no Xcode project.
#   ./build.sh            build into build/
#   ./build.sh install    build, copy to ~/Applications, (re)launch
set -euo pipefail
cd "${0:A:h}"
APP="build/Screenshot Renamer.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/Info.plist "$APP/Contents/"
[[ -f Resources/AppIcon.icns ]] && cp Resources/AppIcon.icns "$APP/Contents/Resources/"
DEVELOPER_DIR=/Library/Developer/CommandLineTools xcrun swiftc -O -parse-as-library -swift-version 5 \
  -target arm64-apple-macos27.0 Sources/*.swift -o "$APP/Contents/MacOS/ScreenshotRenamer"
codesign --force --sign - "$APP" >/dev/null
echo "built $APP"
if [[ "${1:-}" == install ]]; then
  pkill -x ScreenshotRenamer 2>/dev/null || true
  mkdir -p ~/Applications
  rm -rf ~/Applications/"Screenshot Renamer.app"
  cp -R "$APP" ~/Applications/
  open ~/Applications/"Screenshot Renamer.app"
  echo "installed ~/Applications/Screenshot Renamer.app"
fi
