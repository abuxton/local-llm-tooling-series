# Local LLM Tooling Series

This repository records reproducible local and hybrid LLM experiments for
Terraform and platform-engineering tasks. It accompanies the [research and
design article](https://github.com/abuxton/abuxton.github.io/issues/69).

The repository starts with the approved [research and design
record](docs/research-design.md) and the
[version-pinned baseline environment](docs/baseline-environment.md). The
subsequent milestones add a reusable task workflow and a measured evaluation
report.

## Quick start

Run `make` on its own to list every task. The usual flow:

```sh
make setup                           # check tools, install aider in .venv, start Ollama, build the model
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

You can also use the model in other ways:

| Command | What it does |
| --- | --- |
| `make ask PROMPT="..." [FILE=main.tf]` | Sends one prompt, optionally with a file's contents attached |
| `make chat` | Opens an interactive chat in the terminal |
| `make task DIR=modules/x TASK=prompt.md` | Runs aider without interaction, using a prompt file |
| `make llm-up` / `llm-down` / `llm-status` / `llm-logs` | Starts, stops, inspects or tails the Ollama server |

The model is defined in [`ollama/Modelfile`](ollama/Modelfile): `series-coder:32gb`, built
on `qwen3-coder:30b`. To use a different model, override it, e.g.
`make agent MODEL=qwen3-coder:30b`. `make terraform` installs the pinned Terraform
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
| 25 October 2026 | Evaluation and lessons learned | [#72](https://github.com/abuxton/abuxton.github.io/issues/72) |
