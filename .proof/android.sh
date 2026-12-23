set -euo pipefail
export DEMO_ARCHIVE=1
source .proof/demo.sh
adb reverse tcp:7337 tcp:7337
adb reverse tcp:8081 tcp:8081
adb install -g mobile/android/android/app/build/outputs/apk/debug/app-debug.apk
export EXPO_PUBLIC_TUCANO_PAIR="$pair" EXPO_PUBLIC_TUCANO_NOTIFY=planning
(cd mobile/android && npx expo start --localhost --port 8081) > "$RUNNER_TEMP/metro.log" 2>&1 &
for n in {1..120}; do
  if curl -fsS http://127.0.0.1:8081/status 2>/dev/null | grep -q 'packager-status:running'; then break; fi
  sleep 1
done
adb shell am start -W -n sh.tucano.android/.MainActivity >/dev/null
python3 .proof/phone.py
