# Dev Tools Plan — SQL Learning Lab

Goal: go through `PLAN.md` (M0–M10) with a state-of-the-art local SQL workflow:
DuckDB + Postgres (Podman) from the CLI and Neovim, with highlighting, completion,
formatting, linting, and fast query feedback.

Nothing here changes the lab architecture — `make setup` stays the source of truth.
This file is a dependency + setup checklist.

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

Missing (the useful additions):

| Tool | Why | Priority |
|---|---|---|
| `psql` (host client) | run/explain queries without `podman exec`; lets LSP and dadbod connect directly | P0 |
| `sqlfluff` | formatter + linter for **Postgres and DuckDB** dialects | P0 |
| Treesitter `sql` parser | SQL highlighting, indent, textobjects | P0 |
| `sqls` LSP (via Mason) | Postgres schema-aware completion/hover/diagnostics | P1 |
| `pgcli` | interactive Postgres REPL with autocomplete + highlighting | P1 |
| `vim-dadbod` + `vim-dadbod-ui` | send buffer/selection to a live DB from nvim | P1 |
| `queries`/notebook tooling (optional) | DuckDB notebook-style exploration | P2 |
| `harlequin` | DuckDB TUI (schema browser, results, export) | P2 |
| `hyperfine` | repeatable timing of queries/plans across cold/warm runs | P2 |
| `pg_format` (`pgformatter`) | alternate PG-only formatter if sqlfluff is too opinionated | P2 |
| `uv` | install Python-based tools (e.g. harlequin) cleanly | P1 |

The lab's own dependencies are already met: `make`, `podman`, `duckdb`, `curl`,
`bash`, coreutils. `scripts/00_prereqs.sh` only checks those four.

---

## 2. Tier 0 — lab runtime (done)

- `make`, `podman`, `duckdb`, `curl` — all installed and verified.
- `make status` / `make smoke` after `make setup` is the baseline health check.
- First `make setup` needs network (Postgres image pull + DuckDB `tpch` extension).

No action needed here unless rebuilding on another machine:
```bash
cd ~/db-lab && make prereqs && make setup
```

---

## 3. Tier 1 — CLI tools for daily SQL work (P0/P1)

### P0 — install now

```bash
sudo pacman -S --needed postgresql sqlfluff
```

- **`postgresql`** — gives host `psql`. Connect directly:
  ```bash
  PGPASSWORD=dblab psql -h 127.0.0.1 -p 55432 -U dblab -d dblab
  ```
  Useful flags for this lab: `\timing on`, `\x` (expanded rows), `\pset pager off`,
  `\d lineitem`, `\di` (index list), `EXPLAIN (ANALYZE, BUFFERS)`.
  Note: container-side `make psql` still works and needs nothing installed.
- **`sqlfluff`** — supports both dialects needed here:
  ```bash
  sqlfluff lint --dialect postgres sql/rowstore/m2_e1_read_plans.sql
  sqlfluff fix  --dialect duckdb   sql/colstore/m5_pruning.sql
  ```
  Caveat: psql meta-commands like `\echo` are not SQL; sqlfluff will flag parsing
  errors on `rowstore` experiment files. Options:
  - keep `\echo` and lint only pure-SQL files/capstone, or
  - configure `.sqlfluff` with `[sqlfluff:templater:jinja]`? No — simpler: use
    `sqlfluff lint --ignore parsing` or wrap pure queries in a separate scratch file.
  Per-directory dialect config (recommended):
  - `sql/rowstore/.sqlfluff` → `dialect = postgres`
  - `sql/colstore/.sqlfluff` → `dialect = duckdb`
  - `sql/capstone/.sqlfluff` → `dialect = postgres` (adjust per file)

### P1 — strong quality-of-life

```bash
sudo pacman -S --needed pgcli uv
```

- **`pgcli`** — interactive Postgres shell with autocomplete (tables/columns from
  live schema), syntax highlighting, multi-line editing:
  ```bash
  pgcli -h 127.0.0.1 -p 55432 -U dblab -d dblab
  ```
  Great for M2/M3/M7 exploratory `\d`, `EXPLAIN`, and quick rewrites before
  committing a query to `sql/rowstore/`.
- **`uv`** — installs standalone Python CLI tools in isolated envs:
  ```bash
  uv tool install harlequin
  ```
- **`harlequin`** (P2 but easy via uv) — DuckDB/Parquet TUI: browse schema, run
  queries, inspect results. Helpful for M5/M8/M9 DuckDB sessions and for opening
  Parquet variants without typing paths:
  ```bash
  harlequin data/duckdb/tpch_sf1.duckdb
  harlequin 'data/parquet/sf1/lineitem_hive/**/*.parquet'
  ```
- **`hyperfine`** (P2) — for repeatable timings (not a replacement for
  `EXPLAIN ANALYZE`, just for wall-clock sanity checks):
  ```bash
  hyperfine --warmup 3 'make duck-file FILE=sql/colstore/m5_pruning.sql'
  ```
- Optional TUI/REPL alternatives if you want them later: `lazysql` (AUR),
  `usql` (universal SQL CLI, AUR), `duckdb` built-in web UI
  (`INSTALL ui; LOAD ui;` inside DuckDB 2.x). Not required.

---

## 4. Tier 2 — Neovim setup (all edits via `~/dotfiles`)

Per AGENTS.md: edit files under `~/dotfiles/.config/nvim/`, then
`cd ~/dotfiles && stow --restow .`, and view files via the tmux-nvim flow.

### 4.1 Treesitter SQL parser (P0)

In `lua/plugins/treesitter.lua`, add `"sql"` to the `install({...})` list.
Then `:TSUpdate sql` / restart nvim. Gives syntax highlighting + indentation
for `.sql` buffers. Add `"markdown"`, `"markdown_inline"` already present for
`RESULTS.md`.

### 4.2 Formatting / linting (P0)

`lua/plugins/conform.lua` — add:
```lua
sql = { "sqlfluff" }, -- with args using dialect from .sqlfluff, or per-dir config
```
`sqlfluff format` needs dialect; Conform can pass `--dialect` via a function or
rely on the nearest `.sqlfluff` file. If dialect auto-detection is unreliable,
use a small wrapper or set `args = { "fix", "--dialect", "postgres", "-" }` only
for rowstore files; better: `--dialect` from `.sqlfluff` in each sql subdir.

Alternative: `sql/rowstore` only → `pg_format` (`pgformatter` package).
Recommendation: **sqlfluff for both stores**, one tool, config in `.sqlfluff`.

`lua/plugins/lint.lua` — add `sql = { "sqlfluff" }` to `linters_by_ft`
(and point `cmd` at the system binary if Mason path isn't used). Note the
`\echo` parsing caveat above.

### 4.3 LSP (P1)

Two realistic options:

1. **`sqls` (Postgres, schema-aware)** — install via Mason
   (`:MasonInstall sqls`; also add `"sqls"` to `ensure_installed` in
   `mason-lspconfig.lua`). Configure a connection to the lab DB in
   `lua/plugins/lsp.lua` or a dedicated `lua/plugins/sql.lua`:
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
   sqlfluff/treesitter only. Avoid hardcoding the password in a tracked
   dotfile if that matters — env var expansion or a local override is safer.

2. **`sqlfluff lsp`** — SQLFluff 3.x ships an LSP server (`sqlfluff lsp`).
   Language-agnostic for both dialects; wire it with `vim.lsp.config` /
   `vim.lsp.start` in nvim (not a built-in lspconfig server name, so needs a
   custom client cmd/filename). Gives diagnostics, not schema completion.
   Use this alone if `sqls` proves noisy; use both if you want completion +
   dialect-aware lint.

DuckDB does not have a mature schema-aware LSP; rely on:
- Treesitter highlighting/indent
- sqlfluff lint/format (`dialect = duckdb`)
- DuckDB CLI `DESCRIBE`, `.schema`, `duckdb -c` for schema inspection
- `duckdb` extension `ui` (optional web UI) for visual exploration

### 4.4 Running queries from Neovim (P1)

Recommended: **`tpope/vim-dadbod` + `kristijanhusak/vim-dadbod-ui`** (plus
`vim-dadbod-completion` optional). Works well with the host `psql` adapter:
- `:DBUI` — manage connections / run query files
- `:DB postgresql://dblab:dblab@127.0.0.1:55432/dblab`
- execute selection/current file against Postgres and inspect results
- For DuckDB, either use a custom dadbod adapter calling the `duckdb` CLI or
  just stick with `make duck-file FILE=...` / `make duckdb` — keep the Makefile
  as the canonical runner so every experiment stays reproducible.

Keep both:
- **Repo-backed experiments**: `make psql-file FILE=...` / `make duck-file FILE=...`
  (what the course loop uses; plans/queries are saved and reviewable).
- **Ad hoc exploration**: `pgcli` / `psql` / `duckdb` REPL or dadbod buffer.

If dadbod adds too much config, a minimal alternative is a user command in
nvim that shells out to the existing Make targets — less state, same loop.

### 4.5 Notes / results (already good)

- `notebook/RESULTS.md` with `markview.nvim` — use for Predict → Run → Measure
  → Change one thing → Re-run records (M0–M10).
- Optionally `:set spell` and snippets for the file header template already
  used in `sql/rowstore/*.sql`.

---

## 5. Recommended install order

1. **Now (P0)**
   ```bash
   sudo pacman -S --needed postgresql sqlfluff
   ```
   Add `sql` to Treesitter install list; add sqlfluff to conform + lint;
   set `.sqlfluff` per SQL directory.
2. **After `make setup` (P1)**
   ```bash
   sudo pacman -S --needed pgcli uv
   ```
   Verify `psql` host connection to `127.0.0.1:55432`, then add `sqls` via
   Mason and configure its Postgres connection; optionally add dadbod.
3. **Nice-to-have (P2)**
   ```bash
   uv tool install harlequin
   sudo pacman -S --needed hyperfine pgformatter
   ```
   Use harlequin for DuckDB/Parquet browsing, hyperfine for repeat timings,
   pg_format only as a fallback.

---

## 6. Verification checklist

- [ ] `make status` works and Postgres container is up (`make up` if needed)
- [ ] `nvim sql/rowstore/m0_orientation.sql` — SQL highlighted, indent sane
- [ ] `sqlfluff lint --dialect postgres sql/rowstore/...` runs
- [ ] `<leader>ff` formats a pure-SQL file with sqlfluff
- [ ] `:Mason` shows `sqls` installed; LSP attaches on `.sql` (Postgres files)
- [ ] `pgcli`/`psql` connects to `127.0.0.1:55432` as `dblab`
- [ ] `duckdb -no-agent data/duckdb/tpch_sf1.duckdb -c 'SHOW TABLES'` works
- [ ] `make psql-file` / `make duck-file` still the canonical experiment loop
- [ ] (optional) `harlequin data/duckdb/tpch_sf1.duckdb` opens
- [ ] (optional) `hyperfine` timing script for a query file

---

## 7. Tool → module mapping

| Module | Most useful tools |
|---|---|
| M0 Orientation | `make psql`, `make duckdb`, `psql` `\timing`, DuckDB `.timer` |
| M1 Storage layout | `psql` / `duckdb` CLI, sqlfluff formatting, `pgcli` |
| M2 Postgres plans | `psql` `EXPLAIN (ANALYZE, BUFFERS)`, `pgcli`, (web: explain.dalibo.com) |
| M3 Indexes | `psql` `\di`, `\d`, `pgcli` autocomplete |
| M4 Composite indexes | `psql`, `sqls` LSP hover/completion |
| M5 Column pruning | `duckdb`, `harlequin`, `parquet_metadata()` queries |
| M6 Partitioning | `psql` `\d+`, `duckdb` listing Parquet dirs |
| M7 Joins (PG) | `psql` plans, `pgcli`, dadbod for interactive variants |
| M8 Joins (DuckDB) | `duckdb` `EXPLAIN ANALYZE`, `harlequin` |
| M9 Aggregation | `duckdb`/`psql`, `hyperfine` for timing comparisons |
| M10 Capstone | `sql/` files + conform/lint, `psql`/`duckdb`, results in `RESULTS.md` |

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
  sqlfluff per-directory dialect config catches some of this.
