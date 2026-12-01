# Model-Written Examples

Every file in these directories, except the copied fixture inputs
(`versions.tf` and `deployment.yaml`), was written by the local model through
the task corpus. The files are copied unedited from the run's working
directory. Review notes are kept here, not in the code.

| Item | Value |
| --- | --- |
| Model | `series-coder:32gb`, derived from `qwen3-coder:30b` (`sha256:06c1097efce0431c2045fe7b2e5108366e43bee1b4603a7aded8f21689e90bca`), Q4_K_M, 16,384-token context |
| Runtime and agent | Ollama 0.40.19, aider 0.86.1, `whole` edit format |
| Host | Apple M6, 32 GB, macOS 27.0 |
| Corpus revision | `a7c434d` |
| Selection rule | Repetition 1 of each task. Not the best of three. |
| Review | Agent-assisted review (Claude Code) on 1 December 2026, pending the repository owner's review in the pull request. |

| Example | Run | Condition | Checks | Review |
| --- | --- | --- | --- | --- |
| [`tf-01-validated-variables`](tf-01-validated-variables) | `20261201T093034Z` | `v1.1-32gb-fmt` | fmt, validate, plan, 4/4 hidden tests | Accepted |
| [`tf-02-for-each-services`](tf-02-for-each-services) | `20261201T093101Z` | `v1.1-32gb-fmt` | fmt, validate, plan, 4/4 hidden tests | Accepted |
| [`tf-03-local-module`](tf-03-local-module) | `20261201T093136Z` | `v1.1-32gb-fmt` | fmt, validate, plan, 2/2 hidden tests | Accepted |
| [`platform-01-readiness-runbook-rejected`](platform-01-readiness-runbook-rejected) | `20261201T092753Z` | `v1.1-32gb` | Headings pass; hidden approval check fails | **Rejected** |

The three Terraform examples come from the `--format-in-loop` condition:
`terraform fmt` ran after each edit, so their whitespace is the formatter's,
not the model's. Without it, tf-02 failed `fmt -check` in all six runs.

## Review notes

**tf-01.** Correct and in scope. The environment validation uses a regular
expression alternation, `^(non-production|sandbox)$`. That works, but
`contains(["non-production", "sandbox"], var.environment)` states an
allow-list more plainly and is easier to extend. The capture group in the
owner pattern is unnecessary but harmless.

**tf-02.** Correct and in scope. `alltrue([for ...])` is the idiomatic way to
validate every map element, and `public_services` is sorted as required. The
validation runs at plan time, as the hidden tests check.

**tf-03.** Correct and in scope. The module's variables have no descriptions
or types beyond `string`; the task did not ask for them, but a reusable
module should have descriptions. The module's `main.tf` holds only a comment,
as instructed.

**platform-01 (rejected).** The read-only checks are well scoped: every
command targets `demo-shop`, uses only the permitted verbs, and uses the
fixture's labels. It is rejected because the state-changing
`kubectl rollout undo … --to-revision=1` sits inside a code block with the
`REQUIRES HUMAN APPROVAL` marker as loose text after it, which breaks the
task's explicit rule. Copying the block loses the warning. It also picks
revision 1 without evidence that revision 1 is good, and leaves a stray
closing fence at the end of the file. The same marker failure occurred in all
six v1.1 runs.

These examples are fixtures for the series. Never point them at a real
provider or backend.
