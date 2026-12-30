#!make
# makefile-tier: lib
ifneq (,)
	$(error This Makefile requires GNU Make)
endif

# ─── Variables ────────────────────────────────────────────────────────────────
PROJECT_NAME   ?= diy-stream-deck
PYTHON         ?= python3
UV             ?= uv
# The package is not installable yet (flat layout: legal/, standards/ and
# diy_stream_deck/ are all discovered), so the environment carries the locked
# dependencies only and tests import the package from the working tree.
UV_SYNC        ?= $(UV) sync --locked --no-install-project
RUN            ?= $(UV) run --locked --no-sync

.DEFAULT_GOAL := help

.PHONY: $(shell grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | cut -d":" -f1 | tr "\n" " ")

help: ## Display this help message
	@echo "==================================================================="
	@echo "  $(PROJECT_NAME)"
	@echo "==================================================================="
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-20s\033[0m %s\n", $$1, $$2}'
	@echo "==================================================================="

# ─── Installation ─────────────────────────────────────────────────────────────

install: ## Install package dependencies
	$(UV_SYNC)

install-dev: ## Install package + dev dependencies
	$(UV_SYNC) --extra dev

dev: install-dev ## Alias for install-dev (deprecated)

pre-commit: ## Install and run pre-commit hooks
	$(UV) tool run pre-commit install
	$(UV) tool run pre-commit run --all-files

# ─── Quality ──────────────────────────────────────────────────────────────────

lint: ## Run ruff linting
	$(RUN) ruff check diy_stream_deck/ tests/

format: ## Run ruff formatter
	$(RUN) ruff format diy_stream_deck/ tests/

format-check: ## Check formatting without modifying files
	$(RUN) ruff format --check diy_stream_deck/ tests/

typecheck: ## Run mypy type checking
	$(RUN) mypy diy_stream_deck/

# ─── Quality gate ───────────────────────────────────────────────────────────────

quality-gate-baseline: ## Record the quality-gate baseline
	$(RUN) python scripts/quality_gate.py baseline

quality-gate-verify: ## Verify quality gates against the recorded baseline
	$(RUN) python scripts/quality_gate.py verify

lock-check: ## Check uv.lock is up to date with pyproject.toml
	$(UV) lock --check

ci: lock-check lint format-check typecheck test-cov ## Run the full CI gate locally


# ─── Tests ────────────────────────────────────────────────────────────────────

test: ## Run tests
	$(RUN) pytest tests/ -v

test-cov: ## Run tests with coverage report
	$(RUN) pytest tests/ -v --cov=diy_stream_deck --cov-report=term-missing --cov-report=xml --cov-fail-under=85

docker-test: ## Run tests inside Docker
	docker build --target test -f Dockerfile.test -t diy-stream-deck-test .
	@# coverage.xml is written out even when a test fails; its container paths become the checkout paths SonarCloud reads.
	docker run --rm -v "$(CURDIR)":/out diy-stream-deck-test \
		sh -c 'uv run --locked --no-sync pytest tests/ -v; code=$$?; sed "s|<source>/app|<source>$(CURDIR)|" coverage.xml > /out/coverage.xml; exit $$code'

build: clean ## Build wheel distribution package
	$(UV) build

# ─── Cleanup ──────────────────────────────────────────────────────────────────

clean: ## Clean build artifacts
	find . -type f -name "*.pyc" -delete
	find . -type d -name "__pycache__" -exec rm -rf {} + 2>/dev/null || true
	rm -rf .pytest_cache .mypy_cache .coverage coverage.xml dist build
