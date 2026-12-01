#!/usr/bin/env sh
# Pull the pinned base model, verify its manifest digest, create the derived
# model for a memory tier, and run a one-line smoke test.
#
# Usage: scripts/deploy-local-model.sh [32gb|48gb]
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TIER=${1:-32gb}
BASE_MODEL=qwen3-coder:30b
LOCAL_MODEL="series-coder:$TIER"
ENDPOINT=${OLLAMA_ENDPOINT:-http://127.0.0.1:11434}
MODELFILE="$ROOT/config/ollama/Modelfile.$TIER"

[ -f "$MODELFILE" ] || { printf 'Unknown tier: %s\n' "$TIER" >&2; exit 2; }

expected_digest=$(awk -v m="$BASE_MODEL" '$1 == m { print $2 }' "$ROOT/config/ollama/models.lock")
[ -n "$expected_digest" ] || { printf '%s is not in models.lock\n' "$BASE_MODEL" >&2; exit 1; }

curl --silent --fail "$ENDPOINT/api/version" >/dev/null || {
  printf 'Ollama is not reachable at %s. Run scripts/start-ollama.sh first.\n' "$ENDPOINT" >&2
  exit 1
}

ollama pull "$BASE_MODEL"

actual_digest=$(curl --silent --fail "$ENDPOINT/api/tags" | python3 -I -c '
import json, sys
name = sys.argv[1]
for model in json.load(sys.stdin)["models"]:
    if model["name"] == name:
        print("sha256:" + model["digest"])
' "$BASE_MODEL")

if [ "$actual_digest" != "$expected_digest" ]; then
  printf 'Digest mismatch for %s\n  expected %s\n  actual   %s\n' \
    "$BASE_MODEL" "$expected_digest" "$actual_digest" >&2
  printf 'The registry tag moved. Review the new artifact before updating models.lock.\n' >&2
  exit 1
fi
printf 'Verified %s %s\n' "$BASE_MODEL" "$actual_digest"

ollama create "$LOCAL_MODEL" -f "$MODELFILE"
ollama show "$LOCAL_MODEL" --parameters

printf 'Smoke test (loads the model; the first call is slow)...\n'
start=$(date +%s)
curl --silent --fail "$ENDPOINT/v1/chat/completions" \
  -H 'Content-Type: application/json' \
  -d "{\"model\":\"$LOCAL_MODEL\",\"messages\":[{\"role\":\"user\",\"content\":\"Reply with the single word: ready\"}]}" |
  python3 -I -c 'import json,sys; print(json.load(sys.stdin)["choices"][0]["message"]["content"].strip())'
printf 'Smoke test completed in %ss\n' "$(( $(date +%s) - start ))"
ollama ps
