#!/bin/bash
# Seed and measure every scale of Dopuna 7 t.11 in the lab, one after another. Output: one block per scale.
set -e
P=${LAB_DSN:-postgresql://postgres:lab@localhost:54329/postgres}
cd "$(dirname "$0")/../../.."
for n in ${SCALES:-1000 5000 10000 20000 30000 50000}; do
  echo "=== users=$n"
  s=$(date +%s.%N); psql -q -v users=$n "$P" -f scripts/lab/load/seed.sql | tail -2 | head -1; e=$(date +%s.%N)
  echo "seed_seconds=$(echo "$e - $s" | bc)"
  psql -At "$P" -c "select 'db_size_mb='||pg_database_size(current_database())/1048576"
  psql -q -v iters=${ITERS:-20} "$P" -f scripts/lab/load/bench.sql | tail -6
done
