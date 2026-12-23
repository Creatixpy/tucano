set -euo pipefail
device=$(xcrun simctl list devices available -j | python3 -c 'import sys,json; print(next(v["udid"] for devices in json.load(sys.stdin)["devices"].values() for v in devices if v["name"].startswith("iPhone ")))')
xcrun simctl boot "$device" || xcrun simctl bootstatus "$device" -b
source .proof/demo.sh
result="$RUNNER_TEMP/result.xcresult"
finish() {
  if [ -d "$result" ]; then
    xcrun xcresulttool export attachments --path "$result" --output-path "$RUNNER_TEMP/attachments" >/dev/null 2>&1 || :
    python3 .proof/collect.py || :
  fi
  xcrun simctl io "$device" screenshot proof-images/end.png || :
  kill "$server" || true
}
trap finish EXIT
sed "s|DEMO_LINK|$pair|" .proof/DecisionFlow.swift > mobile/ios/UITests/DecisionFlow.swift
(
  cd mobile/ios
  xcodegen generate
  xcodebuild test -project Tucano.xcodeproj -scheme Tucano -destination "platform=iOS Simulator,id=$device" -configuration Debug -derivedDataPath "$RUNNER_TEMP/derived" -only-testing:TucanoUITests/DecisionFlow/testDecisions -parallel-testing-enabled NO -resultBundlePath "$result" -testLanguage en -testRegion US -quiet
)
python3 - <<'PY'
import os,json,sqlite3
from pathlib import Path
demo=json.loads((Path(os.environ['RUNNER_TEMP'])/'demo.json').read_text())
db=sqlite3.connect('file:'+demo['home']+'/tucano.db?mode=ro',uri=True)
assert not db.execute("SELECT 1 FROM conversations WHERE name='release'").fetchone()
assert json.loads(db.execute("SELECT run FROM messages WHERE id='m-channel'").fetchone()[0])['proposals'][0]['state']=='undone'
assert db.execute("SELECT state FROM approvals WHERE id='permission'").fetchone()[0]=='approved'
assert 'issues' in str(db.execute("SELECT ask_first FROM agents WHERE handle='lia'").fetchone()[0])
print("Channel applied and undone, access granted with ask-before-use.")
PY
