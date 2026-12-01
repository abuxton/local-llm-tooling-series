# Deploying and Configuring the Local Coding Model

**Status:** Model configuration for issue
[#117](https://github.com/abuxton/abuxton.github.io/issues/117). Supersedes
the model and runtime pins in [baseline-environment.md](baseline-environment.md),
which remain valid for the 11 October baseline revision.

## Why the baseline model changed

The [design record](research-design.md) selected "a quantized code-capable
mixture-of-experts model that fits with headroom in 48 GB of unified memory".
The baseline then pinned `qwen2.5-coder:7b`, a small dense model. It is useful
as a smoke test, but it is not the model the design describes. This revision
corrects that.

`qwen3-coder:30b` (Qwen3-Coder-30B-A3B-Instruct) is a mixture-of-experts code
model: about 30 billion parameters in total, of which about 3 billion are
active for each token. The total sets the memory cost; the active count sets
most of the per-token compute. That combination suits unified-memory Macs:
the weights must fit, but generation runs closer to the speed of a small
model.

| Candidate | Why not the primary |
| --- | --- |
| `qwen2.5-coder:7b` | Fits anywhere, but is a small dense model. Kept as a low-memory fallback. |
| `devstral:24b` | Dense 24B model: similar memory to the MoE choice, with every parameter active per token. |
| `gpt-oss:20b` | A general reasoning model rather than a code-specialised one. A reasonable comparison condition. |
| `qwen3-coder:480b` | Far beyond a workstation's memory. |

## Pinned components

| Component | Pin | Verification |
| --- | --- | --- |
| Runtime | [Ollama v0.40.19](https://github.com/ollama/ollama/releases/tag/v0.40.19) | `ollama-darwin.tgz` SHA-256 `c335802128e9ac33fc0599fa9da661c3d44fbe0dc0176bb6a2f4134386205942`; `scripts/start-ollama.sh` refuses any other version. |
| Base model | `qwen3-coder:30b` | Manifest digest in [`config/ollama/models.lock`](../config/ollama/models.lock), checked by `scripts/deploy-local-model.sh`. |
| Derived models | `series-coder:32gb`, `series-coder:48gb` | Built from [`config/ollama/Modelfile.*`](../config/ollama). |
| Agent client | `aider-chat==0.86.1` on Python 3.12 | [`requirements-agent.txt`](../requirements-agent.txt). Install with `uv venv --python 3.12 .venv` or an equivalent Python 3.12 venv. |
| Terraform | v1.13.5 | Download the `darwin_arm64` zip and `SHA256SUMS` from `releases.hashicorp.com`, verify, and unpack into the ignored `.tools/` directory. |

What the pinned base model reports (`ollama show qwen3-coder:30b`, 1 December
2026):

| Property | Value |
| --- | --- |
| Manifest digest | `sha256:06c1097efce0431c2045fe7b2e5108366e43bee1b4603a7aded8f21689e90bca` |
| Architecture | `qwen3moe`, 30.5B parameters |
| Quantization | Q4_K_M, 18.6 GB on disk |
| Maximum context | 262,144 tokens (the derived models use far less; see below) |
| Capabilities | completion, tools |
| Publisher sampling defaults | temperature 0.7, top_k 20, top_p 0.8, repeat_penalty 1.05 (kept unchanged) |
| Licence | Apache License 2.0 (`ollama show --license`) |

The weights are downloaded from the Ollama registry and never committed or
redistributed here.

## Server configuration

[`config/ollama/server.env`](../config/ollama/server.env) holds every server
setting. Each variable appears in `ollama serve --help` for the pinned
release:

| Setting | Value | Reason |
| --- | --- | --- |
| `OLLAMA_HOST` | `127.0.0.1:11434` | Loopback only. Nothing else on the network can reach the model. |
| `OLLAMA_NO_CLOUD` | `1` | Disables Ollama's cloud inference and web search, so a `-cloud` model tag cannot quietly send a prompt off the machine. |
| `OLLAMA_MAX_LOADED_MODELS`, `OLLAMA_NUM_PARALLEL` | `1` | One model and one request at a time: predictable memory use and comparable timings. |
| `OLLAMA_KEEP_ALIVE` | `15m` | Repeated runs reuse a loaded model; the harness records cold starts. |
| `OLLAMA_FLASH_ATTENTION`, `OLLAMA_KV_CACHE_TYPE` | `1`, `q8_0` | Halves KV-cache memory compared with the f16 default. |

## Context window: an explicit decision

Agents reach Ollama through its OpenAI-compatible `/v1` endpoint, which has no
per-request context-length parameter. Whatever the server's default is becomes
the agent's context window, and that default depends on detected memory: the
pinned release logged `default_num_ctx=32768` on this host. A runtime upgrade
or a different machine could change it silently.

The derived models fix it instead:

| Tier | Modelfile | `num_ctx` | Rationale |
| --- | --- | --- | --- |
| 32 GB | `Modelfile.32gb` | 16,384 | Metal reported 25.0 GiB usable. About 19 GB of weights plus a 16K q8 KV cache leaves room for macOS, an editor and Terraform. |
| 48 GB | `Modelfile.48gb` | 32,768 | The design's reference profile. |

The corpus prompts and files are small, so 16K is enough for these tasks. A
larger repository or Aider's repository map would need the 48 GB tier.
[`config/aider/model-metadata.json`](../config/aider/model-metadata.json)
tells Aider the same limits, so it does not assume a cloud-sized window.

## Deploy

```sh
# 1. Install the pinned runtime (or a package manager build of exactly 0.40.19).
curl --fail --location --output ollama-darwin.tgz \
  https://github.com/ollama/ollama/releases/download/v0.40.19/ollama-darwin.tgz
printf '%s  %s\n' \
  'c335802128e9ac33fc0599fa9da661c3d44fbe0dc0176bb6a2f4134386205942' \
  ollama-darwin.tgz | shasum -a 256 --check

# 2. Start it with the series configuration (leave this running).
make model-serve

# 3. Pull, verify the digest, build the derived model and smoke-test it.
make model-deploy TIER=32gb     # or TIER=48gb

# 4. Use it interactively, or through the corpus harness.
./scripts/run-local-agent.sh
make corpus-run LABEL=my-run
```

`deploy-local-model.sh` stops if the registry tag resolves to a different
digest from the lock file. That is deliberate: a moved tag is a different
model, and adopting it needs a review and a new lock entry.

## Verify the data boundary

After deployment, these commands should show what is and is not reachable:

```sh
lsof -nP -iTCP:11434 -sTCP:LISTEN   # expect 127.0.0.1:11434 only
ollama ps                            # expect series-coder:<tier>, 100% GPU
```

The local route keeps prompts on the machine, but it is not a privacy
guarantee. Model downloads, Python package installs, Git remotes, editor
extensions and any future cloud comparison are separate data paths. Aider's
analytics, update checks and URL fetching are disabled in both
`run-local-agent.sh` and the corpus harness.

## Sources

- [Ollama v0.40.19 release](https://github.com/ollama/ollama/releases/tag/v0.40.19),
  accessed 1 December 2026: runtime artifact and SHA-256 digests.
- [Ollama model library: qwen3-coder](https://ollama.com/library/qwen3-coder),
  accessed 1 December 2026: available tags and model sizes.
- [Ollama Modelfile reference](https://docs.ollama.com/modelfile),
  accessed 1 December 2026: `FROM` and `PARAMETER num_ctx`.
- [Aider: advanced model settings](https://aider.chat/docs/config/adv-model-settings.html),
  accessed 1 December 2026: the model metadata and settings files.
- [Terraform v1.13.5 release](https://releases.hashicorp.com/terraform/1.13.5/),
  accessed 1 December 2026: binary and `SHA256SUMS`.
