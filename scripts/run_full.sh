#!/bin/bash
# GPU-independent run of the 6-app experiments. Usage: run_full.sh <prefix> <stage>...
# Stages: s256 (all 36 designs, 3 reps) | rpq256 (rp with 1024-slot rings) | prof (ncu+nsys, 36x6) | s4096 | s32768 (33 designs) |
#         g32768 (only the 15 designs s32768 has beyond the 18 MPSC+counter ones) | scale (1K, 16K, 131K; MPSC+counters; apps = $SCALE_APPS) |
#         ncu_scale (ncu at 4096 and 131072 actors)
# Output: results/<prefix>_*.csv, results/prof_<prefix>/ ...
cd "$(dirname "$0")/.."
P=$1; shift
SCALE_APPS=${SCALE_APPS:-"hs ig rp ps pl ts"}
APPS=${APPS:-"hs ig rp ps pl ts"}   # apps for the s256 / s4096 / s32768 / g32768 stages
MPSC18='^o[123]s[012]e[12]'
for st in "$@"; do
  echo "$(date +%T) stage $st"
  case $st in
    s256)      scripts/sweep6.sh results/${P}_256.csv 4 3 10 '.' "$APPS" ;;
    rpq256)    RP_RING=1024 scripts/sweep6.sh results/${P}_rp_q1024_256.csv 4 3 5 '^o[123]' rp ;;
    prof)      PROF=results/prof_${P} scripts/profile_all.sh ;;
    s4096)     scripts/sweep6.sh results/${P}_4096.csv 64 3 5 '^o[123]' "$APPS" ;;
    s32768)    scripts/sweep6.sh results/${P}_32768.csv 512 2 5 '^(o[123]|o0s[12])' "$APPS" ;;
    g32768)    scripts/sweep6.sh results/${P}_32768_gaps.csv 512 2 5 '^(o[123]s[012]e0|o0s[12])' ;;
    scale)     for C in 2048 256 16; do scripts/sweep6.sh results/${P}_scale_$((C*64)).csv $C 2 10 "$MPSC18" "$SCALE_APPS"; done ;;
    ncu_scale) scripts/profile_scale.sh 64 results/prof_${P}_scale; scripts/profile_scale.sh 2048 results/prof_${P}_scale ;;
  esac
done
echo "$(date +%T) run_full $P $* DONE" >> results/${P}_run_full.log
