SHELL := /bin/sh

TERRAFORM ?= terraform
SANDBOX_DIR := terraform/sandbox
TF_DATA_DIR := $(CURDIR)/$(SANDBOX_DIR)/.terraform-data
PLAN_FILE := $(CURDIR)/$(SANDBOX_DIR)/sandbox.tfplan

export TF_DATA_DIR

.PHONY: sandbox-init sandbox-validate sandbox-plan

sandbox-init:
	$(TERRAFORM) -chdir=$(SANDBOX_DIR) init -backend=false -input=false

sandbox-validate: sandbox-init
	$(TERRAFORM) -chdir=$(SANDBOX_DIR) fmt -check -diff
	$(TERRAFORM) -chdir=$(SANDBOX_DIR) validate -no-color

sandbox-plan: sandbox-validate
	$(TERRAFORM) -chdir=$(SANDBOX_DIR) plan -refresh=false -input=false -lock=false -out=$(PLAN_FILE)
	$(TERRAFORM) -chdir=$(SANDBOX_DIR) show -no-color $(PLAN_FILE)
	@printf '%s\n' 'No apply target exists. A human must review this plan and the source diff before any infrastructure-changing command.'

# ---------------------------------------------------------------------------
# Local model deployment and task corpus (issue #117)
# ---------------------------------------------------------------------------
TIER ?= 32gb
MODEL ?= series-coder:$(TIER)
REPEAT ?= 3
LABEL ?= adhoc
FORMAT_IN_LOOP ?=
RUN_FLAGS = --model $(MODEL) --repeat $(REPEAT) --label $(LABEL) $(if $(FORMAT_IN_LOOP),--format-in-loop)
TASKS := $(notdir $(wildcard tasks/*))

.PHONY: model-serve model-deploy task-run corpus-run corpus-summary

model-serve:
	./scripts/start-ollama.sh

model-deploy:
	./scripts/deploy-local-model.sh $(TIER)

task-run:
	@test -n "$(TASK)" || { echo 'Usage: make task-run TASK=<id>'; exit 2; }
	python3 -I scripts/run_task.py $(TASK) $(RUN_FLAGS)

corpus-run:
	@for t in $(TASKS); do \
	  python3 -I scripts/run_task.py $$t $(RUN_FLAGS) || exit 1; \
	done

corpus-summary:
	python3 -I scripts/summarise_runs.py --label $(LABEL)
