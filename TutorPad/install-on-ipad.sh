#!/bin/zsh
# Builds TutorPad and installs it on the iPad plugged into this Mac (or paired over Wi-Fi).
# Run it again whenever the free 7-day signature runs out.
set -euo pipefail
cd "${0:A:h}"

JSON=$(mktemp)
xcrun devicectl list devices --json-output "$JSON" >/dev/null
read -r UDID DEVMODE NAME < <(python3 -I -c '
import json, sys
for d in json.load(open(sys.argv[1]))["result"]["devices"]:
    hw, props = d.get("hardwareProperties", {}), d.get("deviceProperties", {})
    if hw.get("deviceType") == "iPad" and hw.get("udid") and hw.get("reality") == "physical":
        print(hw["udid"], props.get("developerModeStatus", "unknown"), props.get("name", "iPad")); break
' "$JSON")
rm -f "$JSON"
if [[ -z "${UDID:-}" ]]; then
  echo "No iPad found. Plug it in, unlock it, and tap Trust." >&2
  exit 1
fi
if [[ "$DEVMODE" == "disabled" ]]; then
  echo "Developer Mode is off on $NAME. Turn it on in Settings > Privacy & Security > Developer Mode, let it restart, tap Turn On, then run this again." >&2
  exit 1
fi
echo "Installing on $NAME…"

xcodegen generate --quiet
xcodebuild -project TutorPad.xcodeproj -scheme TutorPad -configuration Debug \
  -destination "id=$UDID" -derivedDataPath build/device -clonedSourcePackagesDirPath build/spm \
  -allowProvisioningUpdates -allowProvisioningDeviceRegistration build -quiet

xcrun devicectl device install app --device "$UDID" build/device/Build/Products/Debug-iphoneos/TutorPad.app
xcrun devicectl device process launch --device "$UDID" dev.tutorpad.TutorPad.JYM2RUS977 \
  || echo "Installed. If it says the developer isn't trusted: Settings > General > VPN & Device Management > trust your Apple ID, then open Tutor."
