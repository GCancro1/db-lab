#!/usr/bin/env bash
# Install and configure non-nvim SQL learning tools for db-lab.
# Handles: lab prereqs (podman/duckdb/curl), host psql, sqlfluff, sql-formatter,
# pgcli, pgformatter, hyperfine, uv + harlequin, and repo-local dialect configs.
# Does NOT touch Neovim plugins/LSP/Conform/Treesitter config.
#
# Usage: dev_tools_install.sh [--skip-lab-setup]
set -euo pipefail

source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

run_lab_setup=1
for arg in "$@"; do
  case "$arg" in
    --skip-lab-setup) run_lab_setup=0 ;;
    -h|--help)
      cat <<'EOF'
Usage: dev_tools_install.sh [--skip-lab-setup]

Installs and configures the recommended SQL CLI tools for db-lab:
  - System packages (pacman): postgresql, sqlfluff, pgcli, pgformatter,
    hyperfine, uv, nodejs, npm
  - Lab prereqs: podman, duckdb, curl (via 00_prereqs.sh --install)
  - npm global: sql-formatter (formatter for postgresql + duckdb)
  - uv tool: harlequin (DuckDB/Parquet TUI)
  - Repo-local configs: sql/*/.sqlfluff and sql/*/.sql-formatter.json

Idempotent: skips packages/tools that are already installed and preserves
existing config files. Does not modify Neovim configuration.

Options:
  --skip-lab-setup   Do not run `make setup` (only install tools/configs)
  -h, --help         Show this help
EOF
      exit 0
      ;;
    *) die "Unknown option: $arg (try --help)" ;;
  esac
done

[[ $EUID -ne 0 ]] || die "Run as your normal user (not root); the script calls sudo only when needed."
command -v pacman >/dev/null 2>&1 || die "This script targets Arch Linux (pacman not found)."
require_cmd sudo

as_root() {
  if [[ $EUID -eq 0 ]]; then "$@"; else sudo "$@"; fi
}

# --- 1. Lab prerequisites (podman, duckdb, curl) ---------------------------
log "Checking lab prerequisites (podman, duckdb, curl)..."
"$ROOT/scripts/00_prereqs.sh" --install

# --- 2. SQL CLI packages via pacman -----------------------------------------
packages=(
  postgresql    # host psql client
  sqlfluff      # dialect-aware SQL linter (+ optional fixer)
  pgcli         # interactive Postgres REPL with completion
  pgformatter   # pg_format: Postgres/PgSQL-specific formatter
  hyperfine     # repeatable timing checks
  uv            # installs standalone Python tools (harlequin)
  nodejs        # runtime for sql-formatter
  npm           # installs sql-formatter CLI
)

missing_pkgs=()
for pkg in "${packages[@]}"; do
  pacman -Q "$pkg" >/dev/null 2>&1 || missing_pkgs+=("$pkg")
done

if ((${#missing_pkgs[@]})); then
  log "Installing packages: ${missing_pkgs[*]}"
  as_root pacman -S --needed --noconfirm "${missing_pkgs[@]}"
else
  log "All pacman packages already installed."
fi

# --- 3. sql-formatter (npm global) ------------------------------------------
if command -v sql-formatter >/dev/null 2>&1; then
  log "sql-formatter already installed: $(command -v sql-formatter)"
else
  log "Installing sql-formatter globally via npm..."
  as_root npm install -g sql-formatter
fi

# --- 4. harlequin via uv tool (user-local) ----------------------------------
export PATH="$HOME/.local/bin:$PATH"
if command -v harlequin >/dev/null 2>&1; then
  log "harlequin already installed: $(command -v harlequin)"
else
  log "Installing harlequin via uv tool..."
  uv tool install harlequin
fi

# --- 5. Repo-local dialect configs ------------------------------------------
write_if_missing() {
  local file="$1" content="$2"
  if [[ -f "$file" ]]; then
    log "Keeping existing config: ${file#"$ROOT"/}"
  else
    mkdir -p "$(dirname "$file")"
    printf '%s\n' "$content" > "$file"
    log "Wrote ${file#"$ROOT"/}"
  fi
}

# sqlfluff: dialect is required; one config per SQL directory.
# Learning lab: parse/syntax errors only (style rules excluded as too noisy).
write_if_missing "$ROOT/sql/rowstore/.sqlfluff" "[sqlfluff]
dialect = postgres
exclude_rules = all"
write_if_missing "$ROOT/sql/colstore/.sqlfluff" "[sqlfluff]
dialect = duckdb
exclude_rules = all"
write_if_missing "$ROOT/sql/capstone/.sqlfluff" "[sqlfluff]
dialect = postgres
exclude_rules = all"

# sql-formatter: used by CLI via -l or -c; configs make per-directory runs easy.
write_if_missing "$ROOT/sql/rowstore/.sql-formatter.json" '{
  "language": "postgresql"
}'
write_if_missing "$ROOT/sql/colstore/.sql-formatter.json" '{
  "language": "duckdb"
}'
write_if_missing "$ROOT/sql/capstone/.sql-formatter.json" '{
  "language": "postgresql"
}'

# --- 6. Ensure the lab data/Postgres setup exists ---------------------------
if ((run_lab_setup)); then
  log "Ensuring lab setup is present (idempotent; skips existing data)..."
  (cd "$ROOT" && make setup)
else
  log "Skipping lab setup (--skip-lab-setup)."
fi

# --- 7. Verify tool availability -------------------------------------------
log "Verifying installed commands..."
required_cmds=(psql pgcli duckdb sqlfluff sql-formatter pg_format hyperfine uv harlequin podman make)
missing_cmds=()
for cmd in "${required_cmds[@]}"; do
  if command -v "$cmd" >/dev/null 2>&1; then
    printf '    ok   %-15s %s\n' "$cmd" "$(command -v "$cmd")"
  else
    printf '    MISS %-15s\n' "$cmd"
    missing_cmds+=("$cmd")
  fi
done

# Quick smoke checks that do not need the DB container.
printf 'select a, b from t where x = 1;\n' | sql-formatter -l postgresql >/dev/null
printf 'select a, b from t where x = 1;\n' | sql-formatter -l duckdb >/dev/null

if [[ "$PATH" != *"$HOME/.local/bin"* ]]; then
  warn "$HOME/.local/bin is not in PATH; add it to use harlequin directly."
fi

((${#missing_cmds[@]} == 0)) || die "Missing after install: ${missing_cmds[*]}"

log "Non-nvim SQL tools ready."
cat <<'EOF'

Manual Neovim steps (not handled by this script):
  1. nvim-treesitter: add "sql" to the install list / :TSUpdate sql
  2. conform.nvim: use sql-formatter for sql, choosing dialect by path:
       sql/colstore/** -> sql-formatter -l duckdb
       other sql/**    -> sql-formatter -l postgresql
  3. nvim-lint: add sql = { "sqlfluff" } (uses the per-directory .sqlfluff)
  4. optional LSP: :MasonInstall sqls and configure the Postgres connection
EOF
