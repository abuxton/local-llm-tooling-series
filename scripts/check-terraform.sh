#!/usr/bin/env sh
# Visible check for Terraform tasks. Run from the task working copy.
# The agent sees this check's output after every edit; it never applies.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
if [ -z "${TERRAFORM:-}" ]; then
  if [ -x "$ROOT/.tools/terraform" ]; then TERRAFORM="$ROOT/.tools/terraform"; else TERRAFORM=terraform; fi
fi
: "${TF_DATA_DIR:=$(pwd)/.terraform-data}"
export TF_DATA_DIR TF_IN_AUTOMATION=1 CHECKPOINT_DISABLE=1

"$TERRAFORM" fmt -check -diff -recursive
"$TERRAFORM" init -backend=false -input=false -no-color >/dev/null
"$TERRAFORM" validate -no-color
"$TERRAFORM" plan -refresh=false -input=false -lock=false -no-color
