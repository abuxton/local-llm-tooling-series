SHELL := /bin/sh
.DEFAULT_GOAL := help

# ---------------------------------------------------------------------------
# Configuration (override on the command line, e.g. `make model-deploy TIER=48gb`)
# ---------------------------------------------------------------------------
TIER           ?= 32gb
MODEL          ?= series-coder:$(TIER)
OLLAMA         ?= ollama
OLLAMA_VERSION ?= 0.40.19
TF_VERSION     ?= 1.13.5
PYTHON         ?= python3

# Main checkout root, so .venv/.tools/logs are shared by every git worktree.
ROOT         := $(patsubst %/.git,%,$(shell git rev-parse --path-format=absolute --git-common-dir 2>/dev/null || echo $(CURDIR)/.git))
VENV         := $(ROOT)/.venv
TOOLS_DIR    := $(ROOT)/.tools
LOG_DIR      := $(ROOT)/logs
OLLAMA_PID   := $(LOG_DIR)/ollama-serve.pid
OLLAMA_LOG   := $(LOG_DIR)/ollama-serve.log
OLLAMA_URL   := http://127.0.0.1:11434
WORKTREE_DIR := .worktrees
MODULES_DIR  := modules
TEMPLATE_DIR := templates/module

# Prefer the checksum-verified Terraform in .tools/ when it exists.
TERRAFORM ?= $(if $(wildcard $(TOOLS_DIR)/terraform),$(TOOLS_DIR)/terraform,terraform)

SANDBOX_DIR := terraform/sandbox
SANDBOX_TF  := TF_DATA_DIR=$(CURDIR)/$(SANDBOX_DIR)/.terraform-data $(TERRAFORM) -chdir=$(SANDBOX_DIR)
PLAN_FILE   := $(CURDIR)/$(SANDBOX_DIR)/sandbox.tfplan

# Task corpus (see docs/task-corpus.md)
REPEAT         ?= 3
LABEL          ?= adhoc
FORMAT_IN_LOOP ?=
RUN_FLAGS = --model $(MODEL) --repeat $(REPEAT) --label $(LABEL) $(if $(FORMAT_IN_LOOP),--format-in-loop)
TASKS := $(notdir $(wildcard tasks/*))

export PATH := $(VENV)/bin:$(PATH)
export AIDER_MODEL ?= openai/$(MODEL)

# Target directory for terraform/agent targets. Defaults to the sandbox.
DIR ?= $(SANDBOX_DIR)

.PHONY: help setup doctor venv terraform \
        model-serve model-up model-down model-status model-deploy model-logs \
        ask chat agent agent-run \
        task-run corpus-run corpus-summary tasks \
        module modules worktree worktrees worktree-rm \
        tf-fmt tf-validate tf-test tf-check \
        sandbox-init sandbox-validate sandbox-plan clean

##@ Help

help: ## Show this help (default target)
	@awk 'BEGIN {FS = ":.*##"; printf "\nUsage: make \033[36m<target>\033[0m [VAR=value]\n"} \
	  /^##@/ { printf "\n\033[1m%s\033[0m\n", substr($$0, 5) } \
	  /^[a-zA-Z0-9_-]+:.*?##/ { printf "  \033[36m%-18s\033[0m %s\n", $$1, $$2 }' $(MAKEFILE_LIST)
	@printf '\n\033[1mCurrent settings\033[0m\n'
	@printf '  TIER=%s  MODEL=%s  TERRAFORM=%s  DIR=%s\n\n' '$(TIER)' '$(MODEL)' '$(TERRAFORM)' '$(DIR)'
	@printf 'Quick start:\n'
	@printf '  make setup                          # tools, agent, Ollama up, model deployed\n'
	@printf '  make module NAME=network            # scaffold modules/network\n'
	@printf '  make agent DIR=modules/network      # pair with the local model on it\n'
	@printf '  make tf-check DIR=modules/network   # fmt + validate + terraform test\n\n'

##@ Setup

setup: doctor venv model-up model-deploy ## One-shot: venv + agent, start Ollama, deploy the model
	@printf '\nReady. Try: make ask PROMPT="Explain terraform_data"  or  make agent\n'

doctor: ## Check required tools and report versions against the pins
	@ok=0; for t in git curl $(PYTHON) $(OLLAMA); do \
	  if command -v $$t >/dev/null 2>&1; then printf '  ok    %s\n' "$$t"; \
	  else printf '  MISS  %s\n' "$$t"; ok=1; fi; done; \
	if command -v $(OLLAMA) >/dev/null 2>&1; then \
	  v=$$($(OLLAMA) --version 2>&1 | sed -n 's/.*version is \([0-9.]*\).*/\1/p' | tail -n1); \
	  printf '        ollama %s' "$$v"; [ "$$v" = "$(OLLAMA_VERSION)" ] && echo || printf '  (pin is %s; see docs/local-model-deployment.md)\n' '$(OLLAMA_VERSION)'; fi; \
	if command -v $(TERRAFORM) >/dev/null 2>&1; then \
	  v=$$($(TERRAFORM) version | head -n1); printf '  ok    terraform (%s)\n' "$$v"; \
	  case "$$v" in *"v$(TF_VERSION)") ;; *) printf '        note: series pin is v$(TF_VERSION); run `make terraform`\n';; esac; \
	else printf '  MISS  terraform (run `make terraform`)\n'; fi; \
	if [ -x "$(VENV)/bin/aider" ]; then printf '  ok    aider (%s)\n' "$$($(VENV)/bin/aider --version 2>/dev/null)"; \
	else printf '  MISS  aider (run `make venv`)\n'; fi; \
	exit $$ok

venv: $(VENV)/bin/aider ## Create .venv and install the pinned agent (aider)

$(VENV)/bin/aider: $(ROOT)/requirements-agent.txt
	$(PYTHON) -m venv $(VENV)
	$(VENV)/bin/python -m pip install --quiet --upgrade pip
	$(VENV)/bin/python -m pip install --quiet --requirement $(ROOT)/requirements-agent.txt
	@touch $@

terraform: ## Download the pinned Terraform into .tools/ and verify its checksum
	@scripts/install-terraform.sh "$(TF_VERSION)" "$(TOOLS_DIR)"

##@ Local model (docs/local-model-deployment.md)

model-serve: ## Run pinned Ollama in the foreground (loopback only, cloud disabled)
	./scripts/start-ollama.sh

model-up: ## Run model-serve in the background (no-op if Ollama is already reachable)
	@mkdir -p $(LOG_DIR)
	@if curl -fsS "$(OLLAMA_URL)/api/version" >/dev/null 2>&1; then \
	  echo "Ollama already running at $(OLLAMA_URL)"; \
	else \
	  echo "Starting Ollama (log: $(OLLAMA_LOG))"; \
	  nohup ./scripts/start-ollama.sh >>"$(OLLAMA_LOG)" 2>&1 & echo $$! >"$(OLLAMA_PID)"; \
	  i=0; until curl -fsS "$(OLLAMA_URL)/api/version" >/dev/null 2>&1; do \
	    i=$$((i+1)); [ $$i -gt 30 ] && { echo "Ollama did not start; see $(OLLAMA_LOG)"; exit 1; }; sleep 1; done; \
	  echo "Ollama up at $(OLLAMA_URL)"; \
	fi

model-down: ## Stop the Ollama server started by `make model-up`
	@if [ -f "$(OLLAMA_PID)" ]; then kill "$$(cat $(OLLAMA_PID))" 2>/dev/null || true; rm -f "$(OLLAMA_PID)"; echo "Stopped."; \
	else echo "No pid file; Ollama was not started by make model-up (brew services / app?)."; fi

model-status: ## Show server version, installed models and loaded models
	@curl -fsS "$(OLLAMA_URL)/api/version" 2>/dev/null && echo || { echo "Ollama not reachable at $(OLLAMA_URL) (run make model-up)"; exit 1; }
	@$(OLLAMA) list
	@echo; $(OLLAMA) ps

model-deploy: ## Pull + digest-verify the base model, build series-coder:TIER, smoke test
	./scripts/deploy-local-model.sh $(TIER)

model-logs: ## Tail the Ollama server log
	tail -f $(OLLAMA_LOG)

##@ Use the model

ask: ## One-shot prompt: make ask PROMPT="..." [FILE=path to include]
	@[ -n "$(PROMPT)" ] || { echo 'Usage: make ask PROMPT="..." [FILE=main.tf]'; exit 2; }
	@if [ -n "$(FILE)" ]; then printf '%s\n\n```\n%s\n```\n' "$(PROMPT)" "$$(cat $(FILE))" | $(OLLAMA) run $(MODEL); \
	else $(OLLAMA) run $(MODEL) "$(PROMPT)"; fi

chat: ## Interactive chat with MODEL in the terminal
	$(OLLAMA) run $(MODEL)

agent: venv ## Interactive aider session in DIR (default: sandbox). e.g. DIR=modules/foo
	cd "$(DIR)" && $(CURDIR)/scripts/run-local-agent.sh $(ARGS)

agent-run: venv ## Non-interactive aider run: make agent-run DIR=modules/foo PROMPT_FILE=x.md
	@[ -f "$(PROMPT_FILE)" ] || { echo 'Usage: make agent-run DIR=<dir> PROMPT_FILE=<prompt.md>'; exit 2; }
	cd "$(DIR)" && $(CURDIR)/scripts/run-local-agent.sh --yes-always --message-file "$(abspath $(PROMPT_FILE))" $(ARGS)
	@printf '\nReview the diff, then: make tf-check DIR=%s\n' '$(DIR)'

##@ Task corpus (docs/task-corpus.md)

tasks: ## List corpus task ids
	@printf '%s\n' $(TASKS)

task-run: ## Run one corpus task: make task-run TASK=<id> [REPEAT=3 LABEL=adhoc]
	@test -n "$(TASK)" || { echo 'Usage: make task-run TASK=<id>'; exit 2; }
	python3 -I scripts/run_task.py $(TASK) $(RUN_FLAGS)

corpus-run: ## Run every corpus task from a clean copy [REPEAT=3 LABEL=adhoc]
	@for t in $(TASKS); do \
	  python3 -I scripts/run_task.py $$t $(RUN_FLAGS) || exit 1; \
	done

corpus-summary: ## Summarise runs for LABEL
	python3 -I scripts/summarise_runs.py --label $(LABEL)

##@ Workspaces

module: ## Scaffold modules/NAME from templates/module
	@[ -n "$(NAME)" ] || { echo 'Usage: make module NAME=<name>'; exit 2; }
	@[ ! -e "$(MODULES_DIR)/$(NAME)" ] || { echo "$(MODULES_DIR)/$(NAME) already exists"; exit 1; }
	@mkdir -p $(MODULES_DIR)/$(NAME)
	@cp -R $(TEMPLATE_DIR)/. $(MODULES_DIR)/$(NAME)/
	@find $(MODULES_DIR)/$(NAME) -type f -exec sed -i.bak 's/__MODULE_NAME__/$(NAME)/g' {} \; -exec rm -f {}.bak \;
	@echo "Created $(MODULES_DIR)/$(NAME). Next: make agent DIR=$(MODULES_DIR)/$(NAME)"

modules: ## List modules under ./modules
	@ls -1 $(MODULES_DIR) 2>/dev/null || echo "(none)"

worktree: ## Isolated git worktree in .worktrees/NAME on branch work/NAME [BASE=HEAD]
	@[ -n "$(NAME)" ] || { echo 'Usage: make worktree NAME=<name> [BASE=main]'; exit 2; }
	git worktree add -b "work/$(NAME)" "$(WORKTREE_DIR)/$(NAME)" $(or $(BASE),HEAD)
	@printf '\nWorktree ready. Work there with:\n  cd %s/%s && make module NAME=%s && make agent DIR=modules/%s\n' \
	  '$(WORKTREE_DIR)' '$(NAME)' '$(NAME)' '$(NAME)'

worktrees: ## List git worktrees
	@git worktree list

worktree-rm: ## Remove .worktrees/NAME (branch work/NAME is kept)
	@[ -n "$(NAME)" ] || { echo 'Usage: make worktree-rm NAME=<name>'; exit 2; }
	git worktree remove "$(WORKTREE_DIR)/$(NAME)"

##@ Terraform checks (offline; no apply target exists)

tf-fmt: ## terraform fmt (rewrite) in DIR
	$(TERRAFORM) -chdir="$(DIR)" fmt -recursive

tf-validate: ## fmt -check + init -backend=false + validate in DIR
	$(TERRAFORM) -chdir="$(DIR)" fmt -check -diff -recursive
	TF_DATA_DIR="$(abspath $(DIR))/.terraform" $(TERRAFORM) -chdir="$(DIR)" init -backend=false -input=false >/dev/null
	TF_DATA_DIR="$(abspath $(DIR))/.terraform" $(TERRAFORM) -chdir="$(DIR)" validate -no-color

tf-test: ## terraform test in DIR (plan-only tests; see templates/module/tests)
	TF_DATA_DIR="$(abspath $(DIR))/.terraform" $(TERRAFORM) -chdir="$(DIR)" init -backend=false -input=false >/dev/null
	TF_DATA_DIR="$(abspath $(DIR))/.terraform" $(TERRAFORM) -chdir="$(DIR)" test -no-color

tf-check: tf-validate tf-test ## Full offline check of DIR: fmt, validate, test

sandbox-init:
	$(SANDBOX_TF) init -backend=false -input=false

sandbox-validate: sandbox-init ## Validate the safe sandbox fixture
	$(SANDBOX_TF) fmt -check -diff
	$(SANDBOX_TF) validate -no-color

sandbox-plan: sandbox-validate ## Plan the sandbox (refresh off, local plan file, never applied)
	$(SANDBOX_TF) plan -refresh=false -input=false -lock=false -out=$(PLAN_FILE)
	$(SANDBOX_TF) show -no-color $(PLAN_FILE)
	@printf '%s\n' 'No apply target exists. A human must review this plan and the source diff before any infrastructure-changing command.'

##@ Housekeeping

clean: ## Remove Terraform caches and plan files (keeps .venv, .tools, logs)
	find . -path ./.worktrees -prune -o \( -name .terraform -o -name .terraform-data \) -type d -prune -exec rm -rf {} +
	find . -path ./.worktrees -prune -o -name '*.tfplan' -type f -exec rm -f {} +
