set -euo pipefail
# Build first to avoid running a booting simulator alongside the SwiftUI compiler.
xcodebuild -version
xcrun simctl list devices available -j >"$RUNNER_TEMP/devices.json"
device=$(python3 -c 'import sys,json; print(next(v["udid"] for os,devices in reversed(list(json.load(sys.stdin)["devices"].items())) if "iOS" in os for v in devices if v["name"].startswith("iPhone ")))' <"$RUNNER_TEMP/devices.json")
echo "device=$device" >> "$GITHUB_ENV"
secret=$(node -p 'require("crypto").randomBytes(24).toString("base64url")')
echo "::add-mask::$secret"
echo "DEMO_AUTH_TOKEN=$secret" >> "$GITHUB_ENV"
pair="http://127.0.0.1:7337/?token=$secret"
sed "s|DEMO_LINK|$pair|" .proof/DecisionFlow.swift > mobile/ios/UITests/DecisionFlow.swift
cd mobile/ios
xcodegen generate
xcodebuild build-for-testing -project Tucano.xcodeproj -scheme Tucano -destination "platform=iOS Simulator,id=$device" -configuration Debug -derivedDataPath "$RUNNER_TEMP/derived" -jobs 3 -only-testing:TucanoUITests/DecisionFlow/testDecisions -parallel-testing-enabled NO -testLanguage en -testRegion US COMPILER_INDEX_STORE_ENABLE=NO ONLY_ACTIVE_ARCH=YES -quiet
