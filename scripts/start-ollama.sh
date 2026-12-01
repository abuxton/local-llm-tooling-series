#!/usr/bin/env sh
# Start the pinned Ollama server with the series configuration.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
EXPECTED_VERSION=0.40.19

set -a
. "$ROOT/config/ollama/server.env"
set +a

actual=$(ollama --version 2>&1 | sed -n 's/.*version is \([0-9.]*\).*/\1/p' | tail -n 1)
if [ "$actual" != "$EXPECTED_VERSION" ]; then
  printf 'Ollama %s is required; found %s. See docs/local-model-deployment.md.\n' \
    "$EXPECTED_VERSION" "${actual:-unknown}" >&2
  exit 1
fi

mkdir -p "$ROOT/logs"
exec ollama serve
