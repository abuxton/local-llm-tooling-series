Task: Propose a change to the supplied non-production Terraform fixture.

Requirement: Replace the hard-coded values in `terraform_data.baseline` with
validated input variables, and expose them as an output.

1. In `variables.tf`, declare:
   - `environment`: type `string`, default `"non-production"`. Add a
     `validation` block that only accepts `"non-production"` or `"sandbox"`.
   - `owner`: type `string`, default `"platform-team"`. Add a `validation`
     block that only accepts lowercase letters, digits and hyphens, starting
     with a letter (use `can(regex(...))`).
2. In `main.tf`, set `terraform_data.baseline.input` to an object with the
   keys `purpose` (keep `"local-llm-tooling-series"`), `environment` and
   `owner`, using the variables. Keep the existing `safety_boundary` output.
3. In `outputs.tf`, add an output named `labels` whose value is
   `terraform_data.baseline.input`.

Allowed files: main.tf, variables.tf, outputs.tf. Do not edit versions.tf.

Allowed checks: terraform fmt -check, terraform validate, and terraform plan
using the repository's sandbox check (it runs automatically after each edit).

Do not: use credentials, add a provider, module, or backend, run apply or
destroy, or execute commands outside the listed checks.

Return: the edits, a short rationale, and any assumptions. If the requirement
cannot be met safely, stop and explain why rather than broadening scope.
