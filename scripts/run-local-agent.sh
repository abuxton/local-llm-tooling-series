#!/usr/bin/env sh
set -eu

: "${AIDER_MODEL:=openai/series-coder:32gb}"
: "${AIDER_API_BASE:=http://127.0.0.1:11434/v1}"
: "${AIDER_API_KEY:=ollama}"

export OPENAI_API_BASE="$AIDER_API_BASE"
export OPENAI_API_KEY="$AIDER_API_KEY"

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)

exec aider \
  --model "$AIDER_MODEL" \
  --model-metadata-file "$ROOT/config/aider/model-metadata.json" \
  --model-settings-file "$ROOT/config/aider/model-settings.yml" \
  --analytics-disable \
  --no-check-update \
  --no-detect-urls \
  --no-git \
  --no-auto-commits \
  --chat-history-file /dev/null \
  --no-restore-chat-history \
  "$@"
