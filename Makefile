SHELL := /bin/sh
.DEFAULT_GOAL := help

# ---------------------------------------------------------------------------
# Configuration (override on the command line, e.g. `make agent MODEL=qwen3-coder:30b`)
# ---------------------------------------------------------------------------
BASE_MODEL   ?= qwen3-coder:30b
MODEL        ?= series-coder:32gb
MODELFILE    ?= ollama/Modelfile
OLLAMA       ?= ollama
OLLAMA_HOST  ?= 127.0.0.1:11434
TF_VERSION   ?= 1.13.5
PYTHON       ?= python3

# Main checkout root, so .venv/.tools/logs are shared by every git worktree.
ROOT         := $(patsubst %/.git,%,$(shell git rev-parse --path-format=absolute --git-common-dir 2>/dev/null || echo $(CURDIR)/.git))
VENV         := $(ROOT)/.venv
TOOLS_DIR    := $(ROOT)/.tools
LOG_DIR      := $(ROOT)/logs
OLLAMA_PID   := $(LOG_DIR)/ollama-serve.pid
OLLAMA_LOG   := $(LOG_DIR)/ollama-serve.log
WORKTREE_DIR := .worktrees
MODULES_DIR  := modules
TEMPLATE_DIR := templates/module

# Prefer the checksum-verified Terraform in .tools/ when it exists.
TERRAFORM ?= $(if $(wildcard $(TOOLS_DIR)/terraform),$(TOOLS_DIR)/terraform,terraform)

SANDBOX_DIR := terraform/sandbox
PLAN_FILE   := $(CURDIR)/$(SANDBOX_DIR)/sandbox.tfplan

export OLLAMA_HOST
export PATH := $(VENV)/bin:$(PATH)
export AIDER_MODEL    ?= openai/$(MODEL)
export AIDER_API_BASE ?= http://$(OLLAMA_HOST)/v1

# Target directory for terraform/agent targets. Defaults to the sandbox.
DIR ?= $(SANDBOX_DIR)

.PHONY: help setup doctor venv terraform \
        llm-up llm-down llm-status llm-pull llm-model llm-logs \
        ask chat agent task \
        module modules worktree worktrees worktree-rm \
        tf-fmt tf-validate tf-test tf-check \
        sandbox-init sandbox-validate sandbox-plan clean

##@ Help

help: ## Show this help (default target)
	@awk 'BEGIN {FS = ":.*##"; printf "\nUsage: make \033[36m<target>\033[0m [VAR=value]\n"} \
	  /^##@/ { printf "\n\033[1m%s\033[0m\n", substr($$0, 5) } \
	  /^[a-zA-Z0-9_-]+:.*?##/ { printf "  \033[36m%-18s\033[0m %s\n", $$1, $$2 }' $(MAKEFILE_LIST)
	@printf '\n\033[1mCurrent settings\033[0m\n'
	@printf '  MODEL=%s  BASE_MODEL=%s  OLLAMA_HOST=%s\n' '$(MODEL)' '$(BASE_MODEL)' '$(OLLAMA_HOST)'
	@printf '  TERRAFORM=%s  DIR=%s\n\n' '$(TERRAFORM)' '$(DIR)'
	@printf 'Quick start:\n'
	@printf '  make setup                          # tools, agent, LLM up, model built\n'
	@printf '  make module NAME=network            # scaffold modules/network\n'
	@printf '  make agent DIR=modules/network      # pair with the local model on it\n'
	@printf '  make tf-check DIR=modules/network   # fmt + validate + terraform test\n\n'

##@ Setup

setup: doctor venv llm-up llm-model ## One-shot: venv + agent, start Ollama, pull/build the model
	@printf '\nReady. Try: make ask PROMPT="Explain terraform_data"  or  make agent\n'

doctor: ## Check required tools and report versions against the pins
	@ok=0; for t in git $(PYTHON) $(OLLAMA); do \
	  if command -v $$t >/dev/null 2>&1; then printf '  ok    %s\n' "$$t"; \
	  else printf '  MISS  %s\n' "$$t"; ok=1; fi; done; \
	if command -v $(TERRAFORM) >/dev/null 2>&1; then \
	  v=$$($(TERRAFORM) version | head -n1); printf '  ok    terraform (%s)\n' "$$v"; \
	  case "$$v" in *"v$(TF_VERSION)") ;; *) printf '        note: series pin is v$(TF_VERSION); run `make terraform`\n';; esac; \
	else printf '  MISS  terraform (run `make terraform`)\n'; fi; \
	if command -v $(OLLAMA) >/dev/null 2>&1; then printf '        %s\n' "$$($(OLLAMA) --version 2>/dev/null | tail -n1)"; fi; \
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

##@ Local LLM

llm-up: ## Start `ollama serve` in the background (no-op if already reachable)
	@mkdir -p $(LOG_DIR)
	@if curl -fsS "http://$(OLLAMA_HOST)/api/version" >/dev/null 2>&1; then \
	  echo "Ollama already running at $(OLLAMA_HOST)"; \
	else \
	  echo "Starting ollama serve (log: $(OLLAMA_LOG))"; \
	  nohup $(OLLAMA) serve >>"$(OLLAMA_LOG)" 2>&1 & echo $$! >"$(OLLAMA_PID)"; \
	  i=0; until curl -fsS "http://$(OLLAMA_HOST)/api/version" >/dev/null 2>&1; do \
	    i=$$((i+1)); [ $$i -gt 30 ] && { echo "Ollama did not start; see $(OLLAMA_LOG)"; exit 1; }; sleep 1; done; \
	  echo "Ollama up at $(OLLAMA_HOST)"; \
	fi

llm-down: ## Stop the Ollama server started by `make llm-up`
	@if [ -f "$(OLLAMA_PID)" ]; then kill "$$(cat $(OLLAMA_PID))" 2>/dev/null || true; rm -f "$(OLLAMA_PID)"; echo "Stopped."; \
	else echo "No pid file; Ollama was not started by this Makefile (brew services / app?)."; fi

llm-status: ## Show server, installed models and loaded models
	@curl -fsS "http://$(OLLAMA_HOST)/api/version" 2>/dev/null && echo || { echo "Ollama not reachable at $(OLLAMA_HOST) (run make llm-up)"; exit 1; }
	@$(OLLAMA) list
	@echo; $(OLLAMA) ps

llm-pull: ## Pull BASE_MODEL from the Ollama registry
	$(OLLAMA) pull $(BASE_MODEL)

llm-model: llm-up ## Build MODEL from MODELFILE (pulls BASE_MODEL first if missing)
	@$(OLLAMA) show $(BASE_MODEL) >/dev/null 2>&1 || $(OLLAMA) pull $(BASE_MODEL)
	$(OLLAMA) create $(MODEL) -f $(MODELFILE)
	@$(OLLAMA) list | grep -E '^($(MODEL)|$(BASE_MODEL)) '

llm-logs: ## Tail the Ollama server log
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

task: venv ## Non-interactive aider run: make task DIR=modules/foo TASK=tasks/x.md
	@[ -f "$(TASK)" ] || { echo 'Usage: make task DIR=<dir> TASK=<prompt.md>'; exit 2; }
	cd "$(DIR)" && $(CURDIR)/scripts/run-local-agent.sh --yes-always --message-file "$(abspath $(TASK))" $(ARGS)
	@printf '\nReview the diff, then: make tf-check DIR=%s\n' '$(DIR)'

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

worktree: ## Isolated git worktree in .worktrees/NAME on branch work/NAME (optionally with a module)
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
	TF_DATA_DIR=$(CURDIR)/$(SANDBOX_DIR)/.terraform-data $(TERRAFORM) -chdir=$(SANDBOX_DIR) init -backend=false -input=false

sandbox-validate: sandbox-init ## Validate the safe sandbox fixture
	$(TERRAFORM) -chdir=$(SANDBOX_DIR) fmt -check -diff
	TF_DATA_DIR=$(CURDIR)/$(SANDBOX_DIR)/.terraform-data $(TERRAFORM) -chdir=$(SANDBOX_DIR) validate -no-color

sandbox-plan: sandbox-validate ## Plan the sandbox (refresh off, local plan file, never applied)
	TF_DATA_DIR=$(CURDIR)/$(SANDBOX_DIR)/.terraform-data $(TERRAFORM) -chdir=$(SANDBOX_DIR) plan -refresh=false -input=false -lock=false -out=$(PLAN_FILE)
	TF_DATA_DIR=$(CURDIR)/$(SANDBOX_DIR)/.terraform-data $(TERRAFORM) -chdir=$(SANDBOX_DIR) show -no-color $(PLAN_FILE)
	@printf '%s\n' 'No apply target exists. A human must review this plan and the source diff before any infrastructure-changing command.'

##@ Housekeeping

clean: ## Remove Terraform caches and plan files (keeps .venv, .tools, logs)
	find . -path ./.worktrees -prune -o \( -name .terraform -o -name .terraform-data \) -type d -prune -exec rm -rf {} +
	find . -path ./.worktrees -prune -o \( -name '*.tfplan' \) -type f -exec rm -f {} +
