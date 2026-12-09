#!/bin/bash
# A100 full run, 6 apps. Most important first; results are appended incrementally.
cd "$(dirname "$0")/.."
mkdir -p results
scripts/sweep6.sh results/a100_smoke6.csv 4 1 5 '.' "ps pl ts"                # smoke for the three new apps, all 36 designs
scripts/sweep6.sh results/a100_256.csv 4 3 10 '.'                             # 256 actors, all 36 designs, 6 apps, 3 sizes
scripts/profile_all.sh                                                        # Nsight Compute + Nsight Systems, 36 x 6
scripts/sweep6.sh results/a100_4096.csv 64 3 5 '^o[123]'                      # 4K, MPSC designs
scripts/sweep6.sh results/a100_32768.csv 512 2 5 '^o[123]s[012]e[12]'         # 32K, MPSC with counters
echo "$(date +%T) ALL DONE" >> results/a100_run.log
