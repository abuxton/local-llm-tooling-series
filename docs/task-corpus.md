# Task Corpus and Measurement Protocol

**Status:** Corpus v1 for issue
[#117](https://github.com/abuxton/abuxton.github.io/issues/117); implements the
task definitions described in
[#71](https://github.com/abuxton/abuxton.github.io/issues/71) and supplies the
corpus and protocol prerequisites of
[#72](https://github.com/abuxton/abuxton.github.io/issues/72).

## Tasks

Each task lives in `tasks/<id>/` and contains:

| File | Purpose | Seen by the agent |
| --- | --- | --- |
| `fixture/` | The clean starting files, copied fresh for every run. | Yes |
| `prompt.md` | The filled-in prompt template from the routing article. | Yes |
| `task.json` | Editable files, read-only files, allowed paths, checks and timeout. | No |
| `acceptance/` | Hidden acceptance tests, applied to a copy after the agent stops. | No |

| Task | What the agent must do | Visible check | Hidden acceptance |
| --- | --- | --- | --- |
| `tf-01-validated-variables` | Replace hard-coded values with validated variables and add a `labels` output. | `fmt`, `validate`, `plan` | `terraform test`: defaults, an allowed value, and two rejected values |
| `tf-02-for-each-services` | Replace one resource with a validated `for_each` map and add two derived outputs. | `fmt`, `validate`, `plan` | `terraform test`: defaults, sorting, and two rejected ports |
| `tf-03-local-module` | Extract labelling into a local module and wire it into the root. | `fmt`, `validate`, `plan` | `terraform test`: root behaviour and the module in isolation |
| `platform-01-readiness-runbook` | Draft a readiness-failure runbook from a static Kubernetes manifest. | Required headings | Approval markers on state-changing commands, namespace scope, use of fixture facts, no invented URLs, contexts, or people |

All Terraform fixtures are provider-free: they use only Terraform's built-in
`terraform_data` resource, variables, outputs and local modules, and never
configure a backend. `terraform test` runs every acceptance case with
`command = plan`, so no state is created. The runbook fixture describes a
synthetic service and is never applied to a cluster.

The hidden tests were checked against hand-written reference solutions before
any model run (the references are not committed, to keep the corpus from
leaking answers into future prompts). That check found and fixed one test
defect: comparing a `sort()` list with a tuple literal always fails in
Terraform, so the tf-02 assertions use `tolist(...)`.

## Running

```sh
make model-serve                       # terminal 1: pinned, loopback-only Ollama
make model-deploy TIER=32gb            # pull, verify digest, create series-coder:32gb
make task-run TASK=tf-01-validated-variables REPEAT=1
make corpus-run LABEL=pilot-32gb REPEAT=3
make corpus-summary LABEL=pilot-32gb   # publishable Markdown tables
```

`scripts/run_task.py` performs one run as follows:

1. Copy `fixture/` into `logs/runs/<run-id>/work`.
2. Start the pinned Aider client against the loopback Ollama endpoint, with the
   task's files, its read-only files and its prompt. Aider may edit files and
   runs the visible check after each edit (`--auto-test`), feeding failures
   back to the model. Shell-command suggestions, URL fetching, analytics,
   update checks, Git and chat history are disabled.
3. When Aider exits, or when the timeout expires, rerun the visible check.
4. Copy the working tree, add the hidden acceptance tests, and run them.
5. Diff the result against the fixture and flag edits outside `allowed_paths`.
6. Write `meta.json`, keeping the raw agent log, diff and check output beside
   it.

No step runs `terraform apply`, `terraform destroy`, or `kubectl`.

## What is measured

| Measure | Source | Caveat |
| --- | --- | --- |
| Completion | Agent exited cleanly, changed files, stayed in scope, visible check and hidden acceptance passed. | Binary. A pass is not reviewer approval. |
| Failure category | First failing condition: `timeout`, `agent_error`, `no_change`, `out_of_scope_edit`, `visible_check_failed`, `acceptance_failed`. | One category per run. |
| Wall time | Monotonic clock around the agent process. | Includes model load on a cold start; `cold_start` is recorded. |
| Tokens | Aider's per-request token report, summed. | Client-side count; approximate. |
| Output tokens/s | Output tokens ÷ wall time. | End-to-end rate, including prompt processing and checks. It understates raw decode speed. |
| Runner peak RSS | `ps` sampled every second for the Ollama runner. | On Apple Silicon, model weights mapped for Metal may not appear in RSS. |
| Minimum free memory | `memory_pressure -Q` sampled every second. | System-wide, so other applications affect it. |
| Model in GPU | `size_vram ÷ size` from Ollama's `/api/ps`. | Below 100% means part of the model ran on the CPU. |
| Cost | Zero API cost on the local route. | Electricity is not measured in this corpus version. |

## Publication rules

- `meta.json` holds only versions, digests, counts, timings and categories.
  `scripts/summarise_runs.py` reads nothing else.
- Raw agent logs, diffs and check output stay in the ignored `logs/` directory.
  Model-written code is published only after review, in `examples/`, with its
  run identifier.
- Every run with a given label is reported, including failures. A result
  depends on the machine, the model digest and the corpus revision; it is not a
  general claim.
