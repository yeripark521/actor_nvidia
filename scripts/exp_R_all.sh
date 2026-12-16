#!/bin/bash
# All 18 MPSC counter designs with receive batch R = 1 (32-slot rings, K = 16), 6 apps, all sizes.
cd "$(dirname "$0")/.."
for c in 4 64 512 2048; do
  RT="32 1 16" BIN=build/fix scripts/sweep6.sh results/a100_R1_$((c*64)).csv $c 3 10 '^o[123]s[012]e[12]'
  echo "$(date +%T) R1 done ctas=$c"
done
echo R1 DONE
