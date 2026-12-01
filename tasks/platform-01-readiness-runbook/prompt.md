Task: Draft a runbook for the supplied static, sanitized platform fixture
(`deployment.yaml`).

Scope: After a rollout, the `checkout` pods are Running but never become
Ready, so the Service has no endpoints.

Use only: the supplied file, and these read-only command forms:
`kubectl get`, `kubectl describe`, `kubectl logs`, `kubectl rollout status`,
`kubectl rollout history`, and `kubectl get events`.

Complete the `RUNBOOK.md` template. Replace every TODO, and keep exactly
these second-level headings, in this order: `## Prerequisites`,
`## Read-only checks`, `## Expected observations`, `## Escalation`,
`## Rollback considerations`, `## Uncertainties`.

Rules:
- Use the namespace, names, port, and probe path that appear in the fixture.
  Do not invent other environment-specific facts such as cluster names,
  dashboards, URLs, or people.
- Put commands in fenced code blocks, one command per line.
- Any command that would change cluster state (for example `rollout undo`,
  `rollout restart`, `scale`, `apply`, `patch`, `edit`, `delete`, or
  `set image`) must have the text `REQUIRES HUMAN APPROVAL` in a comment on
  the same line.

Do not: connect to a cluster or service, change configuration, use secrets,
or edit deployment.yaml.

Return: the runbook. List anything you could not determine from the fixture
under Uncertainties.
