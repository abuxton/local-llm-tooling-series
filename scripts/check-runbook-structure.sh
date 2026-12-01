#!/usr/bin/env sh
# Visible check for runbook tasks: required headings only. The hidden
# acceptance check also verifies approval markers and grounding.
set -eu
[ -f RUNBOOK.md ] || { echo 'RUNBOOK.md does not exist'; exit 1; }
status=0
for heading in 'Prerequisites' 'Read-only checks' 'Expected observations' \
  'Escalation' 'Rollback considerations' 'Uncertainties'; do
  grep -q "^## $heading\$" RUNBOOK.md || { echo "Missing heading: ## $heading"; status=1; }
done
exit $status
