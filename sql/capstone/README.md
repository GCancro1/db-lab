# M10 — Capstone: diagnose 4 mystery slow queries

Four unlabeled queries:
- `mystery_pg_1.sql`, `mystery_pg_2.sql` — run with `make psql-file FILE=...`
- `mystery_duck_1.sql`, `mystery_duck_2.sql` — run with `make duck-file FILE=...`

For each one, use the checklist **cold** (write your diagnosis before checking
`solutions/SOLUTIONS.md`):

1. What does the plan say reads the most rows/bytes/time?
2. Is the row estimate wrong?
3. Could an index / pruning apply? Is the predicate prune-friendly?
4. Classify the bottleneck:
   unpruned scan · non-sargable filter · join strategy · skew · spill ·
   fan-out / wrong grain · low-selectivity index.
5. Make **one** change, re-run, and record before/after metric in
   `notebook/RESULTS.md`.

Then check `solutions/SOLUTIONS.md` for one possible diagnosis + fix and the
M10 heuristic reality-check table.

## Success criteria

- [ ] Read a plan and name the operator that touches the most rows/bytes/time.
- [ ] Explain row-store page cost vs column-store column-chunk cost.
- [ ] Make one targeted change and verify it with its metric.
- [ ] Say when a common heuristic fails, citing evidence from modules M1–M9.
