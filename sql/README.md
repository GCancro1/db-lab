# SQL files

Experiment files are added module by module. Convention:

- `rowstore/mN_*.sql` — run with `make psql-file FILE=sql/rowstore/...` (Postgres).
- `colstore/mN_*.sql` — run with `make duck-file FILE=sql/colstore/...` (DuckDB).
- `capstone/` — the unlabeled slow queries for M10.

Each file header carries the loop: **Question → Predict → Run → Observe → Change one thing → Re-run**.
