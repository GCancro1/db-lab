#!/usr/bin/env bash
# Run lab experiments in module order and save stable, reviewable logs under
# logs/review/<experiment>.<engine>.log (copied from each `make run` log).
#
# Usage:
#   ./scripts/run_all.sh            # run every experiment in canonical order
#   ./scripts/run_all.sh FILE...    # run only the given SQL files
#   COLD=1 ./scripts/run_all.sh     # use `make cold-run` (needs sudo password)
#
# Default is `make run` (warm OS/PG caches); plans, buffer counts, and
# `Data Read` are identical either way, only timing/hit-vs-read split moves.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

OUT="logs/review"
mkdir -p "$OUT"

files=()
if [[ $# -gt 0 ]]; then
  files=("$@")
else
  files=(
    sql/rowstore/m0_orientation.sql
    sql/colstore/m0_orientation.sql

    sql/rowstore/m1_e1_aggregate_scan.sql
    sql/rowstore/m1_e2_projection.sql
    sql/rowstore/m1_e3_count.sql
    sql/colstore/m1_e1_aggregate_scan.sql
    sql/colstore/m1_e2_projection.sql
    sql/colstore/m1_e3_count.sql

    sql/rowstore/m2_e1_read_plans.sql
    sql/rowstore/m2_e2_estimate_lie.sql

    sql/rowstore/m3_e1_selectivity.sql
    sql/rowstore/m3_e2_range_crossover.sql
    sql/rowstore/m3_e3_index_blockers.sql
    sql/rowstore/m3_e4_index_only.sql

    sql/rowstore/m4_e1_composite_prefix.sql
    sql/rowstore/m4_e2_order_by.sql
    sql/rowstore/m4_e3_partial.sql

    sql/colstore/m5_e1_column_pruning.sql
    sql/colstore/m5_e2_partition_pruning.sql
    sql/colstore/m5_e3_zone_maps.sql
    sql/colstore/m5_e4_cluster_prefix.sql

    sql/rowstore/m6_e1_partition_key.sql
    sql/rowstore/m6_e2_granularity.sql
    sql/rowstore/m6_e3_pruning_rules.sql
    sql/colstore/m6_e4_parquet_pieces.sql

    sql/rowstore/m7_e1_join_plans.sql
    sql/rowstore/m7_e2_join_key_index.sql
    sql/rowstore/m7_e3_filter_pushdown.sql
    sql/rowstore/m7_e4_grain_fanout.sql
    sql/rowstore/m7_e5_bad_estimate.sql

    sql/colstore/m8_e1_build_side.sql
    sql/colstore/m8_e2_skew.sql

    sql/rowstore/m9_e1_hash_aggregate.sql
    sql/rowstore/m9_e2_count_distinct.sql
    sql/rowstore/m9_e3_rollup.sql
    sql/rowstore/m9_e4_agg_before_join.sql
    sql/colstore/m9_e1_hash_aggregate.sql
    sql/colstore/m9_e2_count_distinct.sql
    sql/colstore/m9_e3_rollup.sql
    sql/colstore/m9_e4_agg_before_join.sql

    sql/capstone/mystery_pg_1.sql
    sql/capstone/mystery_pg_2.sql
    sql/capstone/mystery_duck_1.sql
    sql/capstone/mystery_duck_2.sql
  )
fi

[[ $# -gt 0 ]] || rm -f "$OUT"/*.log

target=run
[[ "${COLD:-0}" == "1" ]] && target=cold-run

for f in "${files[@]}"; do
  [[ -f "$f" ]] || { echo "missing: $f" >&2; exit 1; }
  base=$(basename "$f" .sql)
  case "$f" in
    sql/rowstore/*)  tag=rowstore ;;
    sql/colstore/*)  tag=colstore ;;
    sql/capstone/*)  tag=capstone  ;;
    *)               tag=other     ;;
  esac
  out="$OUT/${base}.${tag}.log"
  printf '\n=== %s -> %s\n' "$f" "$out"
  make --no-print-directory "$target" FILE="$f" >/dev/null
  cp -L logs/latest.log "$out"
done

echo
echo "Done. Review logs in $OUT/"
ls -lh "$OUT"
