#!/bin/bash
# After the REPLY-ring fix: rebuild, rerun random permutation at every scale with SimX's 32-slot rings (results/a100_rpfix_*.csv),
# then the group-size / slot-layout experiment (scripts/exp_why.sh).
cd "$(dirname "$0")/.."
NVCC=/usr/local/cuda-13.5/bin/nvcc JOBS=8 ARCHS=80 BIN=build/fix scripts/build_all.sh | tail -1
scripts/build_exp.sh > /dev/null
for c in 4 64; do BIN=build/fix scripts/sweep6.sh results/a100_rpfix_$((c*64)).csv $c 3 10 '.' rp; echo "$(date +%T) rpfix $c"; done
for c in 16 256 2048; do BIN=build/fix scripts/sweep6.sh results/a100_rpfix_$((c*64)).csv $c 2 10 '^o[123]s[012]e[12]' rp; echo "$(date +%T) rpfix $c"; done
BIN=build/fix scripts/sweep6.sh results/a100_rpfix_32768.csv 512 2 5 '^(o[123]|o0s[12])' rp; echo "$(date +%T) rpfix 512"
echo RPFIX DONE
scripts/exp_why.sh
