set -euo pipefail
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
for n in {1..20}; do
  adb shell uiautomator dump /sdcard/screen.xml >/dev/null 2>&1 || true
  if adb exec-out cat /sdcard/screen.xml | grep -qi 'release review'; then break; fi
  sleep 4
done
sleep 4
adb exec-out screencap -p > proof-images/chat.png
tail -c 1800 "$RUNNER_TEMP/metro.log"
