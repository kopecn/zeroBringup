SHELL := /bin/bash
SCRIPTS := scripts
UNAME_S := $(shell uname -s)

.DEFAULT_GOAL := help

.PHONY: help open-github workstation workstation-local workstation-prod automation-host automation-host-local automation-host-prod

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) \
		| awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-23s\033[0m %s\n", $$1, $$2}'

workstation: ## Bootstrap a developer workstation
	@bash zeroBringupHostWorkstation.sh

workstation-local: ## Bootstrap a workstation with local sub-scripts
	@bash zeroBringupHostWorkstation.sh --local

workstation-prod: ## Bootstrap a workstation from the prod branch
	@bash zeroBringupHostWorkstation.sh --prod

automation-host: ## Enable an Ubuntu/macOS host for Ansible access
	@bash zeroBringupAutomationHost.sh

automation-host-local: ## Enable Ansible access with local sub-scripts
	@bash zeroBringupAutomationHost.sh --local

automation-host-prod: ## Enable Ansible access from the prod branch
	@bash zeroBringupAutomationHost.sh --prod

open-github: ## Open the GitHub repository in the default browser (macOS/Linux)
	@remote=$$(git remote | head -1); \
	[ -n "$$remote" ] || { echo "No git remote configured."; exit 1; }; \
	url=$$(git remote get-url "$$remote" | sed -e 's|git@github.com:|https://github.com/|' -e 's|\.git$$||'); \
	echo "Opening $$url"; \
	if [ "$(UNAME_S)" = "Darwin" ]; then open "$$url"; \
	elif command -v xdg-open >/dev/null 2>&1; then xdg-open "$$url"; \
	else echo "No browser opener found; visit: $$url"; fi
