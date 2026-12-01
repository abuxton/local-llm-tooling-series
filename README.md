# Local LLM Tooling Series

This repository records reproducible local and hybrid LLM experiments for
Terraform and platform-engineering tasks. It accompanies the [Local LLM development tooling
series](https://github.com/abuxton/abuxton.github.io/issues/66).

| Document | Contents |
| --- | --- |
| [Research and design](docs/research-design.md) | The approved question, decisions, risks and evaluation protocol. |
| [Baseline environment](docs/baseline-environment.md) | The 11 October version-pinned baseline and the safe Terraform sandbox. |
| [Local model deployment](docs/local-model-deployment.md) | Deploying and configuring `qwen3-coder:30b` on Ollama for 32 GB and 48 GB hosts. |
| [Task corpus and protocol](docs/task-corpus.md) | Reusable Terraform and platform tasks, hidden acceptance tests, and the run harness. |
| [Results](results/) | Reviewed, aggregate run records. |
| [Examples](examples/) | Reviewed code written by the local model through the corpus, with provenance. |

## Quick start

Run `make` on its own to list every task. The usual flow:

```sh
make setup                           # check tools, install aider, start Ollama, deploy the model
make module NAME=network             # scaffold modules/network from templates/module
make agent DIR=modules/network       # interactive aider session against the local model
make tf-check DIR=modules/network    # offline fmt + validate + terraform test
```

To keep experiments off your branch, work in a worktree. `.venv`, `.tools` and `logs`
are shared from the main checkout:

```sh
make worktree NAME=network           # .worktrees/network on branch work/network
cd .worktrees/network && make module NAME=network && make agent DIR=modules/network
make worktree-rm NAME=network        # from the main checkout; the branch is kept
```

Other commands:

| Command | What it does |
| --- | --- |
| `make ask PROMPT="..." [FILE=main.tf]` | Sends one prompt, optionally with a file's contents attached |
| `make chat` | Opens an interactive chat in the terminal |
| `make agent-run DIR=modules/x PROMPT_FILE=prompt.md` | Runs aider without interaction, using a prompt file |
| `make model-serve` | Runs the pinned Ollama in the foreground (loopback only, cloud disabled) |
| `make model-up` / `model-down` / `model-status` / `model-logs` | Runs Ollama in the background, stops it, inspects it or tails its log |
| `make model-deploy TIER=32gb` | Pulls the base model, checks its digest, builds `series-coder:TIER` and smoke-tests it |
| `make corpus-run LABEL=my-run REPEAT=3` | Runs every corpus task from a clean copy |
| `make corpus-summary LABEL=my-run` | Summarises the runs for a label |

The model is `series-coder:$TIER`, built from
[`config/ollama/Modelfile.$TIER`](config/ollama/) on the digest-pinned `qwen3-coder:30b`
(see [local model deployment](docs/local-model-deployment.md)). To use a different
tier, override it, e.g. `make agent TIER=48gb`. `make terraform` installs the pinned Terraform
release into `.tools/` after checking its SHA-256 checksum. The Makefile uses that
binary when it is present.

## Safety boundary

The experiments use only a non-production Terraform test target. No command
in this repository may create, modify, or destroy real infrastructure without
an explicit human review of the Terraform plan.

Do not commit credentials, tokens, private infrastructure details, model
weights, prompts containing confidential data, logs, caches, or generated
evaluation output.

## Roadmap

| Date | Milestone | Tracking issue |
| --- | --- | --- |
| 4 October 2026 | Research and design decisions | [#69](https://github.com/abuxton/abuxton.github.io/issues/69) |
| 11 October 2026 | Reproducible baseline environment | [#70](https://github.com/abuxton/abuxton.github.io/issues/70) |
| 18 October 2026 | Terraform workflow and routing | [#71](https://github.com/abuxton/abuxton.github.io/issues/71) |
| 1 December 2026 | Local model deployment, task corpus and model-written examples | [#117](https://github.com/abuxton/abuxton.github.io/issues/117) |
| To be scheduled | Evaluation and lessons learned (postponed from 25 October) | [#72](https://github.com/abuxton/abuxton.github.io/issues/72) |
