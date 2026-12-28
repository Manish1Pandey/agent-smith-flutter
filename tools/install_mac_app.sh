#!/bin/sh
# Builds AgentMaster as a Mac app and puts it into Applications. The app uses the course and the progress of this folder.
# Usage: tools/install_mac_app.sh          Another Flutter: FLUTTER=/path/to/flutter tools/install_mac_app.sh
set -e
root=$(cd "$(dirname "$0")/.." && pwd -P)
cd "$root/flutter_app"
"${FLUTTER:-flutter}" build macos --release
to=/Applications; [ -w "$to" ] || { to="$HOME/Applications"; mkdir -p "$to"; }
new=$(mktemp -d); trap 'rm -rf "$new"' EXIT
ditto build/macos/Build/Products/Release/AgentMaster.app "$new/AgentMaster.app"
plutil -replace AgentMasterFolder -string "$root" "$new/AgentMaster.app/Contents/Info.plist"
codesign --force --sign - --entitlements macos/Runner/Release.entitlements "$new/AgentMaster.app"
codesign --verify --deep --strict "$new/AgentMaster.app"
if pgrep -f "$to/AgentMaster.app/Contents/MacOS/" >/dev/null; then echo "AgentMaster is open. Quit it, and then run this again." >&2; exit 1; fi
rm -rf "$to/AgentMaster.app"
mv "$new/AgentMaster.app" "$to/AgentMaster.app"
echo "AgentMaster is in $to. Open it from there, from Launchpad or with Spotlight."
