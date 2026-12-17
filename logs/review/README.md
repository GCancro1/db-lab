# Experiment review logs

One log per lab SQL file, generated in module order by:

```bash
cd ~/db-lab
./scripts/run_all.sh
```

- **Run mode:** warm `make run` (no OS page-cache drop). Plan shape, rows,
  buffer counts, `Data Read`, and `Rows Removed by Filter` are deterministic;
  only timing and the `hit`/`read` split depend on cache state.
- **Cold runs:** `COLD=1 ./scripts/run_all.sh` uses `make cold-run`, which asks
  for `sudo` to drop OS page caches and restarts Postgres for every file. Use it
  selectively (e.g. `make cold-run FILE=...`) for cold timing baselines, not for
  all 44 files.
- **Naming:** `<experiment>.<engine>.log` — `rowstore` = Postgres,
  `colstore` = DuckDB, `capstone` = M10 mystery queries.
- **Note:** M10 logs are the unmodified mystery queries; solutions were not
  applied. All other experiment files clean up indexes/partition tables at the
  end, so the Postgres baseline (PK indexes only) is restored after the run.
