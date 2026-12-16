# M8 · E8.3 — BigQuery later (deferred)

No BigQuery work in the core sandbox. When you revisit BQ, map the DuckDB
join lessons to distributed execution:

- **Join strategies**: broadcast join (small build side sent to all workers)
  vs shuffle join (both sides repartitioned by join key).
- **Skew**: hot keys overload one shuffle partition/worker; look for long
  stage tails in the execution graph and per-stage bytes/records.
- **Metrics**: `INFORMATION_SCHEMA.JOBS` (`totalBytesProcessed`,
  `totalSlotMs`), stage Shuffle Write/Read bytes and records, dry-run bytes.
- **Lesson**: same questions as E8.1–E8.2 — bytes read, build side, worst
  bucket — but measured across stages and workers instead of one process.
