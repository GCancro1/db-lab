# Dev Tools Plan — SQL Learning Lab

Goal: go through `PLAN.md` (M0–M10) with a state-of-the-art local SQL workflow:
DuckDB + Postgres (Podman) from the CLI and Neovim, with highlighting, completion,
formatting, linting, and fast query feedback.

Nothing here changes the lab architecture — `make setup` stays the source of truth.
This file is the dependency + setup reference.

**Automation:** non-Neovim setup is implemented in `scripts/dev_tools_install.sh`
(run via `make tools`). Neovim plugin/config changes stay manual.

---

## 1. Current state (as of 2026-12-16)

Already installed / present:

| Tool | Status | Notes |
|---|---|---|
| `make` (GNU 4.4.1) | ✅ | task runner for the lab |
| `podman` 6.2.1 | ✅ | runs `dblab-postgres` |
| `duckdb` 2.0.1 | ✅ | `/usr/bin/duckdb` |
| `curl` | ✅ | downloads TPC-H data / extensions |
| `nvim` 0.13.0 | ✅ | native `vim.lsp`, blink.cmp |
| Mason + mason-lspconfig | ✅ | currently lua_ls, pyright, jsonls, bashls |
| `conform.nvim` | ✅ | formatters wired for lua/python/json/rust |
| `nvim-lint` | ✅ | currently lua/luacheck only |
| `nvim-treesitter` | ✅ | **no `sql` parser yet** |
| `markview.nvim` | ✅ | nice rendering for `notebook/RESULTS.md` |
| `codecompanion.nvim` | ✅ | optional AI explain-a-plan helper |
| Node + npm | ✅ | needed for `sql-formatter` |

Installed by `scripts/dev_tools_install.sh` (non-nvim):

| Tool | Why | Priority |
|---|---|---|
| `postgresql` (host `psql`) | run/explain queries without `podman exec`; LSP/dadbod can connect directly | P0 |
| `sqlfluff` | dialect-aware **linter** for Postgres + DuckDB (also optional fixer) | P0 |
| `sql-formatter` | fast **formatter** for Postgres + DuckDB dialects (npm CLI) | P0 |
| `pgcli` | interactive Postgres REPL with completion + highlighting | P1 |
| `pgformatter` (`pg_format`) | Postgres/PgSQL-specific formatter, fast; escape hatch for PL/pgSQL | P1 |
| `hyperfine` | repeatable timing of queries/plans across warm/cold runs | P1 |
| `uv` | cleanly installs standalone Python CLI tools | P1 |
| `harlequin` (via `uv tool`) | DuckDB/Parquet TUI: schema browser, results, export | P1 |

Neovim-only (manual, see section 4):

| Tool | Why | Priority |
|---|---|---|
| Treesitter `sql` parser | SQL highlighting, indent, textobjects | P0 |
| `sqls` LSP (via Mason) | Postgres schema-aware completion/hover/diagnostics | P1 |
| `vim-dadbod` + `vim-dadbod-ui` | send buffer/selection to live Postgres from nvim | P1 |

The lab's own dependencies are already met: `make`, `podman`, `duckdb`, `curl`,
`bash`, coreutils. `scripts/00_prereqs.sh` checks those four.

---

## 2. Tool decisions (what is actually "best")

### Formatting vs linting are different jobs

| Tool | Type | Postgres + DuckDB? | Speed | Verdict |
|---|---|---|---|---|
| **`sql-formatter`** | Pure whitespace/pretty-printer | ✅ `postgresql` + `duckdb` (DuckDB since 15.6) | Fast (Node) | **Primary formatter** |
| **`sqlfluff`** (4.6) | Linter + autofix; also has `format`/`fix` | ✅ both dialects | Slower (Python, needs config) | **Primary linter**, fallback formatter |
| **`pg_format`** (`pgformatter` 5.11) | Postgres/PgSQL beautifier | PG only | Very fast | **PG-only / PL/pgSQL escape hatch** |
| `sqlfmt` (`shandy-sqlfmt`) | Black-style zero-config, dbt/Jinja-focused | via sqlglot, dbt-oriented | Fast | Only if you want zero-config one-true-style |
| `sqruff` | Rust sqlfluff-alike | Partial dialect coverage | Fastest | Watchlist; not primary yet |
| Prettier `sql` plugin | Experimental parser | PG experimental/crashy | — | Skip |
| `sqlparse` / old regex formatters | — | — | — | Skip |

Why this split:

- **`sql-formatter`** handles both dialects this lab uses, has configurable
  casing/indent, and starts fast — right for on-demand formatting in nvim.
  Caveats: doesn't support stored procedures or non-`;` delimiters; pure
  whitespace/pretty-print only (no semantic checks).
- **`sqlfluff`** is the strongest SQL *linter*: real parser per dialect, rule
  codes, `fix`/`format`, CI-friendly. Its "formatter" is rule-driven, needs a
  dialect config, Python startup is slower, and it gets noisy on psql
  meta-commands (`\echo`, `\d`, `\timing`). Keep it for lint/CI, not `<leader>ff`.
- **`pg_format`** is excellent for Postgres-only files and PL/pgSQL, but can't
  handle the DuckDB/Parquet half of the lab — optional escape hatch only.
- **`sqlfmt`** and **`sqruff`** are worth knowing, not needed for this repo.

### Client / explorer / benchmarking

- **`psql`** — canonical Postgres client; `\d`, `\di`, `\timing`, `\x`,
  `EXPLAIN (ANALYZE, BUFFERS)`. Host install avoids `podman exec` for ad hoc work.
- **`pgcli`** — schema-aware REPL autocomplete for exploratory M2–M4/M7 work.
- **`duckdb` CLI** — canonical DuckDB/Parquet client (`DESCRIBE`, `.schema`,
  `EXPLAIN ANALYZE`, `parquet_metadata()`).
- **`harlequin`** — TUI for DuckDB/Parquet browsing and result inspection
  (M5/M8/M9). Good complement to the duckdb CLI.
- **`hyperfine`** — wall-clock timing checks across repeated runs; pair with
  engine-native `EXPLAIN ANALYZE`, never instead of it.
- **Optional/later:** `lazysql` / `usql` (universal CLI), DuckDB `ui` extension
  (`INSTALL ui; LOAD ui;`), `explain.dalibo.com` or `explain.depesz.com` for
  sharing Postgres plans. Not installed by default.

---

## 3. CLI tools and configs (handled by script)

### Automated setup

```bash
cd ~/db-lab
./scripts/dev_tools_install.sh          # or: make tools
# options:
./scripts/dev_tools_install.sh --skip-lab-setup   # tools only, skip `make setup`
```

What the script does (idempotent):

1. Runs `scripts/00_prereqs.sh --install` (podman, duckdb, curl).
2. Installs Arch packages via pacman:
   `postgresql sqlfluff pgcli pgformatter hyperfine uv nodejs npm`
3. Installs `sql-formatter` globally via `npm install -g sql-formatter`.
4. Installs `harlequin` via `uv tool install harlequin` (user-local `~/.local/bin`).
5. Writes repo-local dialect configs if missing (keeps existing ones):
   - `sql/rowstore/.sqlfluff` → `dialect = postgres`, `exclude_rules = all`
   - `sql/colstore/.sqlfluff` → `dialect = duckdb`, `exclude_rules = all`
   - `sql/capstone/.sqlfluff` → `dialect = postgres`, `exclude_rules = all`
   (learning-lab setting: report only parse/syntax errors, no style noise)
   - matching `.sql-formatter.json` files (`language`: `postgresql` / `duckdb`)
6. Runs `make setup` (idempotent; skips already-generated data) unless
   `--skip-lab-setup` was passed.
7. Verifies all commands exist and smoke-tests `sql-formatter` with both dialects.

The script does **not** touch Neovim config or install `sqls`/Treesitter/plugins.

### Manual CLI usage

```bash
# Postgres client (host)
PGPASSWORD=dblab psql -h 127.0.0.1 -p 55432 -U dblab -d dblab

# Better interactive Postgres REPL
pgcli -h 127.0.0.1 -p 55432 -U dblab -d dblab

# DuckDB CLI (note -no-agent when run from agent/scripts)
duckdb -no-agent data/duckdb/tpch_sf1.duckdb

# Format (pure SQL or visual selection; not psql meta-command files)
sql-formatter -l postgresql < sql/rowstore/m0_orientation.sql > /tmp/out.sql
sql-formatter -l duckdb sql/colstore/m5_pruning.sql --fix
# or from a sql subdir using its .sql-formatter.json:
(cd sql/colstore && sql-formatter -c .sql-formatter.json file.sql --fix)

# Lint (uses per-directory .sqlfluff automatically; syntax/parse errors only)
sqlfluff lint sql/rowstore/m2_e1_read_plans.sql
sqlfluff lint sql/colstore/m5_pruning.sql
# Parse warnings on \echo/\d lines are expected for psql script files;
# lint pure query files or use --ignore parsing when needed.

# Postgres-only formatter (PL/pgSQL, procedures)
pg_format file.sql > file.formatted.sql

# DuckDB/Parquet TUI
harlequin data/duckdb/tpch_sf1.duckdb
harlequin 'data/parquet/sf1/lineitem_hive/**/*.parquet'

# Repeatable timing
hyperfine --warmup 3 'make duck-file FILE=sql/colstore/m5_pruning.sql'
```

Caveat for all formatters: psql meta-commands (`\echo`, `\d`, `\timing`,
`\pset`) are not SQL. Format a visual selection / scratch buffer of the query
statements, or keep those files out of format-on-save.

---

## 4. Neovim setup (manual — all edits via `~/dotfiles`)

Per AGENTS.md: edit files under `~/dotfiles/.config/nvim/`, then
`cd ~/dotfiles && stow --restow .`, and view files via the tmux-nvim flow.
The installer script intentionally skips everything in this section.

### 4.1 Treesitter SQL parser (P0)

In `lua/plugins/treesitter.lua`, add `"sql"` to the `install({...})` list.
Then `:TSUpdate sql` / restart nvim. Gives syntax highlighting + indentation
for `.sql` buffers. `"markdown"` / `"markdown_inline"` are already present for
`RESULTS.md`.

### 4.2 Formatting / linting (P0)

**`lua/plugins/conform.lua`** — `sql-formatter` is wired via a custom
`sql_formatter` formatter override whose args pick the dialect from the path:

```lua
formatters_by_ft = {
  sql = { "sql_formatter" },
  -- ...
},
formatters = {
  sql_formatter = {
    args = function(_, ctx)
      if ctx.filename:find("/sql/colstore/", 1, true) then
        return { "-l", "duckdb" }
      end
      return { "-l", "postgresql" }
    end,
  },
},
```

`sqlfluff` remains available as an alternate/fallback formatter, but its real
job here is linting.

**`lua/plugins/lint.lua`** — `sql = { "sqlfluff" }` is in `linters_by_ft`, and
`try_lint` passes the SQL buffer directory as `cwd` so sqlfluff finds the
nearest per-directory `.sqlfluff` dialect file even when nvim is opened at the
repo root. Without that `cwd`, stdin linting fails with "No dialect was
specified".

Note: style rules are disabled in this learning lab (`exclude_rules = all`);
sqlfluff still catches parse/syntax errors (`PRS`) and dialect mismatches.
For production-style linting later, remove `exclude_rules = all` or allowlist
specific rules (e.g. `rules = LT01,CP01`).

### 4.3 LSP (P1)

Two realistic options:

1. **`sqls` (Postgres, schema-aware)** — install via
   `:MasonInstall sqls` or `go install github.com/sqls-server/sqls@v0.2.48`
   (the latter puts it in `~/.local/bin` if `GOBIN=$HOME/.local/bin`).
   `lsp.lua` configures the Postgres connection and uses `root_dir` markers
   `.sqlfluff` / `.git` so it attaches inside `sql/<store>/`:
   ```lua
   vim.lsp.config("sqls", {
     settings = {
       sqls = {
         connections = {
           {
             driver = "postgresql",
             dataSourceName = "host=127.0.0.1 port=55432 user=dblab password=dblab dbname=dblab sslmode=disable",
           },
         },
       },
     },
   })
   vim.lsp.enable("sqls")
   ```
   Caveats: `sqls` introspection needs the Postgres container **up**
   (`make up`); it does not support DuckDB, so colstore files fall back to
   Treesitter/sqlfluff only. Avoid hardcoding the password in a tracked dotfile
   if that matters — env var expansion or a local override is safer.

2. **`sqlfluff lsp`** — SQLFluff 4.x ships an LSP server (`sqlfluff lsp`).
   Dialect-agnostic for both stores; wire it with `vim.lsp.config` /
   `vim.lsp.start` (custom client cmd/filename since it's not a built-in
   lspconfig server name). Gives diagnostics, not schema completion.
   Use alone if `sqls` is noisy; both if you want completion + dialect lint.

DuckDB has no mature schema-aware LSP; rely on:
- Treesitter highlighting/indent
- `sqlfluff lint` (`dialect = duckdb` from `.sqlfluff`)
- DuckDB CLI `DESCRIBE`, `.schema`, `duckdb -c` for schema inspection
- `harlequin` or the optional `duckdb` `ui` extension for visual exploration

### 4.4 Running queries from Neovim (installed)

**`lua/plugins/dadbod.lua`** wires `tpope/vim-dadbod`,
`kristijanhusak/vim-dadbod-ui`, and `vim-dadbod-completion`, with lab
connections preconfigured in `vim.g.dbs`:
- `dblab-postgres` → `postgresql://dblab:dblab@127.0.0.1:55432/dblab`
- `dblab-duckdb` → `duckdb:~/db-lab/data/duckdb/tpch_sf1.duckdb` (dadbod has a
  native DuckDB adapter in this version; verified query execution)

**`lua/plugins/blink.lua`** wires the completion source:
- provider `dadbod` (`module = "vim_dadbod_completion.blink"`)
- `sources.per_filetype.sql = { "lsp", "dadbod", "snippets", "buffer" }`

Try it:
- `:DBUI` — browser with both lab connections
- open a connection/table in DBUI, write query, press `<Leader>S` to execute
  selection/current query (DBUI default mapping)
- `<Leader>W` saves query permanently; `<Leader>E` edits bind parameters
- `:DBUIAddConnection` adds more connections (stored in
  `stdpath("data") .. "/db_ui"`)
- `:DB postgresql://dblab:dblab@127.0.0.1:55432/dblab select 1` also works

Keep both:
- **Repo-backed experiments**: `make psql-file FILE=...` / `make duck-file FILE=...`
  (what the course loop uses; plans/queries are saved and reviewable).
- **Ad hoc exploration**: `pgcli` / `psql` / `duckdb` REPL or dadbod buffer.

Note: the `dblab-postgres` connection URL contains the lab-only default
password; keep it lab-local and don't reuse real credentials.

### 4.5 Notes / results (already good)

- `notebook/RESULTS.md` with `markview.nvim` — use for Predict → Run → Measure
  → Change one thing → Re-run records (M0–M10).
- Optionally `:set spell` and snippets for the file header template already
  used in `sql/rowstore/*.sql`.

---

## 5. Recommended order

1. Run `make tools` / `./scripts/dev_tools_install.sh` — installs all CLI tools,
   writes dialect configs, ensures lab setup.
2. Manual nvim changes:
   - add `sql` to Treesitter install list
   - wire Conform: `sql-formatter` with path-based `-l postgresql` / `-l duckdb`
   - wire nvim-lint: `sqlfluff`
   - optional: `sqls` LSP via Mason + connection config, dadbod/dadbod-ui
3. Start lessons with `make psql`, `make duckdb`, `pgcli`, `harlequin`.

---

## 6. Verification checklist

- [ ] `make tools` completes and all commands verify
- [ ] `make status` works and Postgres container is up (`make up` if needed)
- [ ] `sql-formatter -l postgresql` and `-l duckdb` both format a sample query
- [ ] `.sqlfluff` and `.sql-formatter.json` exist under `sql/{rowstore,colstore,capstone}`
- [ ] `sqlfluff lint sql/rowstore/...` and `sql/colstore/...` use right dialect
- [ ] `pgcli`/`psql` connects to `127.0.0.1:55432` as `dblab`
- [ ] `duckdb -no-agent data/duckdb/tpch_sf1.duckdb -c 'SHOW TABLES'` works
- [ ] `harlequin data/duckdb/tpch_sf1.duckdb` opens
- [ ] `hyperfine` available for repeated timings
- [ ] `make psql-file` / `make duck-file` still the canonical experiment loop
- [ ] nvim: SQL highlighted, `<leader>ff` formats via sql-formatter, sqlfluff lint active
- [ ] optional: `:Mason` shows `sqls` installed; LSP attaches on `.sql` (Postgres files)

---

## 7. Tool → module mapping

| Module | Most useful tools |
|---|---|
| M0 Orientation | `make psql`, `make duckdb`, `psql` `\timing`, DuckDB `.timer` |
| M1 Storage layout | `psql` / `duckdb` CLI, `sql-formatter`, `pgcli` |
| M2 Postgres plans | `psql` `EXPLAIN (ANALYZE, BUFFERS)`, `pgcli`, (web: explain.dalibo.com) |
| M3 Indexes | `psql` `\di`, `\d`, `pgcli` autocomplete |
| M4 Composite indexes | `psql`, `sqls` LSP hover/completion (nvim) |
| M5 Column pruning | `duckdb`, `harlequin`, `parquet_metadata()` queries |
| M6 Partitioning | `psql` `\d+`, `duckdb` listing Parquet dirs |
| M7 Joins (PG) | `psql` plans, `pgcli`, dadbod for interactive variants |
| M8 Joins (DuckDB) | `duckdb` `EXPLAIN ANALYZE`, `harlequin` |
| M9 Aggregation | `duckdb`/`psql`, `hyperfine` for timing comparisons |
| M10 Capstone | `sql/` files + `sql-formatter`/`sqlfluff`, `psql`/`duckdb`, results in `RESULTS.md` |

---

## 8. Notes / constraints

- Keep generated data out of git (`data/` already ignored).
- Neovim config changes must be made in `~/dotfiles/.config/nvim/...` and
  restowed; do not edit `~/.config/nvim` symlinks directly.
- Postgres credentials in `config.env` are lab-only defaults; don't reuse them.
- `make psql-file` and `make duck-file` are the reproducible path — local IDE
  tools are for exploration; always land the experiment SQL in `sql/` so the
  loop and git history stay meaningful.
- DB engines: Postgres 18 (row store) + DuckDB 2.0.1 (column store/Parquet);
  SQL dialect differences matter (date functions, casts, `EXPLAIN` syntax) —
  the per-directory `.sqlfluff` / `.sql-formatter.json` configs encode this.
