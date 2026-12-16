SHELL := /bin/bash

include config.env
export SF PG_PORT PG_CONTAINER PG_VOLUME PG_IMAGE PG_USER PG_PASSWORD PG_DB

.DEFAULT_GOAL := help
LOG_DIR ?= logs
.PHONY: help prereqs tools setup duckdb-db parquet postgres smoke up down status clean reset psql duckdb psql-file duck-file run cold-run logs

help: ## Show this help
	@echo "db-lab targets (SF=$(SF), Postgres 127.0.0.1:$(PG_PORT))"
	@echo
	@grep -hE '^[a-zA-Z0-9_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[1;34m%-12s\033[0m %s\n", $$1, $$2}'
	@echo
	@echo "Override scale:  make setup SF=3      Clean everything:  make clean"
	@echo "Force rebuild:   FORCE=1 make setup"

prereqs: ## Install missing tools (podman, duckdb) via pacman
	./scripts/00_prereqs.sh --install

tools: ## Install/setup SQL CLI dev tools + configs (not nvim)
	./scripts/dev_tools_install.sh

setup: ## Generate TPC-H, Parquet variants, load Postgres, smoke test
	./scripts/00_prereqs.sh
	./scripts/01_gen_duckdb.sh
	./scripts/02_gen_parquet.sh
	./scripts/03_load_postgres.sh
	./scripts/04_smoke.sh

duckdb-db: ## Regenerate only the DuckDB TPC-H database
	./scripts/01_gen_duckdb.sh

parquet: ## Regenerate only the Parquet variants
	./scripts/02_gen_parquet.sh

postgres: ## Load (or ensure loaded) Postgres
	./scripts/03_load_postgres.sh

smoke: ## Verify row counts + variants
	./scripts/04_smoke.sh

up: ## Start the Postgres container if stopped
	@podman container exists "$(PG_CONTAINER)" 2>/dev/null || (echo "container missing: run 'make setup'"; exit 1)
	@podman start "$(PG_CONTAINER)" >/dev/null
	@echo "Postgres up on 127.0.0.1:$(PG_PORT) (container: $(PG_CONTAINER))"

down: ## Stop the Postgres container (keeps data)
	@podman stop "$(PG_CONTAINER)" >/dev/null 2>&1 && echo "stopped $(PG_CONTAINER)" || echo "$(PG_CONTAINER) already stopped"

status: ## Show container state and generated files
	@echo "SF=$(SF)"
	@podman ps -a --filter name="^$(PG_CONTAINER)$$" --format 'container: {{.Names}}  {{.Status}}  {{.Ports}}' 2>/dev/null || true
	@du -sh data/duckdb data/parquet data/csv 2>/dev/null || true
	@ls data/parquet/sf$(SF) 2>/dev/null || true

psql: ## Open psql inside the Postgres container
	@podman start "$(PG_CONTAINER)" >/dev/null 2>&1 || true
	@podman exec -it -e PGOPTIONS='-c track_io_timing=on' "$(PG_CONTAINER)" psql -U "$(PG_USER)" -d "$(PG_DB)"

duckdb: ## Open DuckDB CLI on the TPC-H database
	@duckdb -no-agent "data/duckdb/tpch_sf$(SF).duckdb"

psql-file: ## Run a SQL file in Postgres: make psql-file FILE=sql/rowstore/x.sql
	@test -n "$(FILE)" || (echo "usage: make psql-file FILE=path.sql"; exit 1)
	@podman start "$(PG_CONTAINER)" >/dev/null 2>&1 || true
	@podman exec -i -e PGOPTIONS='-c track_io_timing=on' "$(PG_CONTAINER)" psql -U "$(PG_USER)" -d "$(PG_DB)" -v ON_ERROR_STOP=1 -f - < "$(FILE)"

duck-file: ## Run a SQL file in DuckDB: make duck-file FILE=sql/colstore/x.sql
	@test -n "$(FILE)" || (echo "usage: make duck-file FILE=path.sql"; exit 1)
	@duckdb -no-agent "data/duckdb/tpch_sf$(SF).duckdb" < "$(FILE)"

run: ## Run FILE, auto-detect engine, and save the output under logs/
	@test -n "$(FILE)" || (echo "usage: make run FILE=path.sql [ENGINE=duck|pg]"; exit 1)
	@test -f "$(FILE)" || (echo "no such file: $(FILE)"; exit 1)
	@mkdir -p "$(LOG_DIR)"
	@set -o pipefail; \
	stamp=$$(date +%Y%m%d-%H%M%S); \
	base=$$(basename "$(FILE)" .sql); \
	log="$(LOG_DIR)/$$base-$$stamp.log"; \
	case "$(ENGINE)" in \
	  duck) target=duck-file ;; \
	  pg)   target=psql-file ;; \
	  *) case "$(FILE)" in \
	       sql/colstore/*|*duck*) target=duck-file ;; \
	       *) target=psql-file ;; \
	     esac ;; \
	esac; \
	{ \
	  echo "# file:   $(FILE)"; \
	  echo "# engine: $$target  (SF=$(SF))"; \
	  echo "# date:   $$(date -Is)"; \
	  echo "# commit: $$(git rev-parse --short HEAD 2>/dev/null || echo no-git)"; \
	  echo; \
	} > "$$log"; \
	echo "log: $$log"; \
	$(MAKE) --no-print-directory $$target FILE="$(FILE)" 2>&1 | tee -a "$$log"; \
	ln -sf "$$(basename "$$log")" "$(LOG_DIR)/latest.log"

cold-run: ## True cold run: drop OS page cache (sudo) + restart PG, then make run
	@test -n "$(FILE)" || (echo "usage: make cold-run FILE=path.sql [ENGINE=duck|pg]"; exit 1)
	@test -f "$(FILE)" || (echo "no such file: $(FILE)"; exit 1)
	@echo "dropping OS page caches (sudo) + restarting $(PG_CONTAINER)..."
	@sync
	@sudo sh -c 'echo 3 > /proc/sys/vm/drop_caches'
	@podman restart "$(PG_CONTAINER)" >/dev/null
	@$(MAKE) --no-print-directory run FILE="$(FILE)" ENGINE="$(ENGINE)"

logs: ## List saved run logs (newest first)
	@find "$(LOG_DIR)" -maxdepth 1 -name '*.log' ! -name 'latest.log' -printf '%T@ %p\n' 2>/dev/null \
	  | sort -rn | cut -d' ' -f2- || true

clean: ## Delete generated data + Postgres container/volume
	./scripts/reset.sh

reset: clean setup ## Clean, then rebuild from scratch
