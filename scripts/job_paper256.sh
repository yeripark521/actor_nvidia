#!/bin/bash
# 256 actors, all 36 designs, 9 apps, 3 sizes, 3 reps on one A100 with the fixed source (one consistent set for the paper
# comparison). Run after job_paper.sh in the same allocation. Needs build/new3.
cd "$(dirname "$0")/.."
export BIN=build/new3
for a in hs ig rp ps pl ts bf pm tm; do
  scripts/sweep6.sh results/a100_paper_${a}_256.csv 4 3 10 '.' "$a"
  scripts/commit_results.sh "A100 256 actors, all designs: $a" results/a100_paper_${a}_256.csv
  echo "$(date +%T) $a 256 done"
done
echo ALL DONE
