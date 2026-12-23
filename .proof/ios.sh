set -euo pipefail
device=$(xcrun simctl list devices available -j | python3 -c 'import sys,json; print(next(v["udid"] for devices in json.load(sys.stdin)["devices"].values() for v in devices if v["name"].startswith("iPhone ")))')
xcrun simctl boot "$device"
(
  cd mobile/ios
  xcodegen generate
  xcodebuild -project Tucano.xcodeproj -scheme Tucano -configuration Debug -destination "platform=iOS Simulator,id=$device" -derivedDataPath "$RUNNER_TEMP/derived" CODE_SIGNING_ALLOWED=NO -quiet build
)
xcrun simctl bootstatus "$device" -b
xcrun simctl install "$device" "$RUNNER_TEMP/derived/Build/Products/Debug-iphonesimulator/Tucano.app"
source .proof/demo.sh
SIMCTL_CHILD_TUCANO_AI_OK=1 SIMCTL_CHILD_TUCANO_PAIR="$pair" SIMCTL_CHILD_TUCANO_CHAT=planning SIMCTL_CHILD_TUCANO_TAB=1 SIMCTL_CHILD_TUCANO_THEME=light xcrun simctl launch "$device" sh.tucano.ios
sleep 15
xcrun simctl io "$device" screenshot proof-images/chat.png
