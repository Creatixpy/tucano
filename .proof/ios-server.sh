set -euo pipefail
source .proof/demo.sh
cp .proof/LiveDecisions.swift mobile/ios/Core/Tests/TucanoCoreTests/
export TUCANO_TEST_LINK="$pair"
cd mobile/ios/Core
swift test --filter 'LiveDecisions|LiveTests'
