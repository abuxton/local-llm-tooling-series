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

```sh
make model-serve                          # pinned Ollama, loopback only, cloud disabled
make model-deploy TIER=32gb               # verify, configure and smoke-test the model
make corpus-run LABEL=my-run REPEAT=3     # run every task from a clean copy
make corpus-summary LABEL=my-run
```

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
