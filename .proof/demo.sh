mkdir -p proof-images
node .proof/seed.mjs "$RUNNER_TEMP/demo.json" &
server=$!
trap 'kill "$server" || true' EXIT
for n in {1..80}; do
  test -s "$RUNNER_TEMP/demo.json" && break
  sleep 1
done
pair=$(node -p '"http://127.0.0.1:7337/?token="+require(process.argv[1]).token' "$RUNNER_TEMP/demo.json")
echo "::add-mask::$pair"
