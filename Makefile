APP := helm
BUMP ?=

.DEFAULT_GOAL := help

.PHONY: help validate fmt fmt-check lint build deploy migrate dev preview deps version clean release changelog

help: ## Show available targets
	@awk 'BEGIN {FS = ":.*##"} /^[a-zA-Z0-9_.-]+:.*##/ {printf "\033[36m%-18s\033[0m %s\n", $$1, $$2}' $(MAKEFILE_LIST)

version: ## Print the project version
	@python3 scripts/release.py --version

release: ## Prepare a patch, minor, or major release (make release BUMP=minor)
	@test -n "$(BUMP)" || { printf 'Usage: make release BUMP=patch|minor|major\n' >&2; exit 2; }
	@python3 scripts/release.py "$(BUMP)"

changelog: ## Create a missing CHANGELOG.md from Git tags and commit subjects
	@python3 scripts/release.py --bootstrap

HELM ?= helm
WRANGLER ?= npx --yes wrangler@4
PRETTIER ?= npx --yes prettier@3.9.10
FORMAT_PATHS := "charts/**/*.{yaml,yml,md}" "landingpage/**/*.{html,css,js,yml,yaml,md}"

.PHONY: all package test coverage

all: validate ## Alias for validate

validate: fmt-check lint test build ## Run formatting, chart lint, tests, and packaging

deps: ## Check Helm CLI availability and build locked chart dependencies
	@command -v $(HELM) >/dev/null || { echo 'Helm CLI is required.' >&2; exit 1; }
	@for chart in charts/*/; do if test -f "$$chart/Chart.lock"; then $(HELM) dependency build "$$chart"; fi; done

fmt: ## Format chart and landing page text files
	$(PRETTIER) --write --no-error-on-unmatched-pattern $(FORMAT_PATHS)

fmt-check: ## Check chart and landing page formatting
	$(PRETTIER) --check --no-error-on-unmatched-pattern $(FORMAT_PATHS)

lint: ## Lint Helm charts and rendered Kubernetes resources
	@set -euo pipefail; for chart in charts/*/; do $(HELM) lint "$$chart"; done
	@if command -v kube-linter >/dev/null; then set -euo pipefail; for chart in charts/*/; do $(HELM) template "$$chart" | kube-linter lint -; done; else echo 'kube-linter is not installed; Helm lint completed.'; fi

test: ## Run helm-unittest on charts with test suites
	@set -euo pipefail; found=0; for chart in charts/*/; do if compgen -G "$$chart/tests/*_test.yaml" >/dev/null; then found=1; $(HELM) unittest "$$chart"; fi; done; if [ "$$found" -eq 0 ]; then echo 'No Helm unit test suites were found.'; exit 1; fi

coverage: ## Run chart unit tests and write an LCOV coverage report
	@set -euo pipefail; mkdir -p coverage; charts=(); for chart in charts/*/; do if compgen -G "$$chart/tests/*_test.yaml" >/dev/null; then charts+=("$$chart"); fi; done; if [ "$${#charts[@]}" -eq 0 ]; then echo 'No Helm unit test suites were found.'; exit 1; fi; helm unittest --coverage-format lcov --coverage-file coverage/helm.lcov "$${charts[@]}"

package: ## Package charts and rebuild the Helm index
	@rm -rf public && mkdir -p public
	@for chart in charts/*/; do $(HELM) package "$$chart" -d public; done
	@$(HELM) repo index public
	@cp landingpage/index.html landingpage/style.css landingpage/app.js landingpage/artifacthub-repo.yml landingpage/404.html landingpage/500.html public/

build: package ## Build the static chart repository assets

dev: build ## Start the local Cloudflare Worker preview
	$(WRANGLER) dev --config wrangler.toml

preview: build ## Preview the packaged chart repository locally
	$(WRANGLER) dev --config wrangler.toml

deploy: build ## Deploy the packaged Helm repository to Cloudflare
	$(WRANGLER) deploy --config wrangler.toml

migrate: ## Helm chart repositories do not use database migrations
	@echo 'No database migrations are defined for $(APP).'

clean: ## Remove generated packages, coverage, and Wrangler cache
	rm -rf public coverage .wrangler
