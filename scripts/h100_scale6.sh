#!/bin/bash
# o1s0e1 (default build bin_h100, R=8) at 32K and 131K actors (APPS, default the six SimX apps), mid input, 3 reps, 30 s timeout,
# both machine sizes in one job so the 131K/32K ratio comes from one node. Output: $OUT (default results/h100_scale6.csv)
cd "$(dirname "$0")/.."
hostname; nvidia-smi --query-gpu=name,driver_version,mig.mode.current --format=csv,noheader
GPU=$(nvidia-smi --query-gpu=name --format=csv,noheader | head -1 | tr ' ' '_')
BD=bin_h100; [ -x $BD/fgc_o1s0e1 ] || { echo "missing $BD/fgc_o1s0e1"; exit 1; }
TMP=$(mktemp /tmp/h100_scale6_XXXX.csv)
echo "gpu,design,app,machine,actors,size,rep,status,ns" > $TMP
for app in ${APPS:-hs ig rp ps pl ts}; do
  case $app in hs|ig|rp) sz=256;; *) sz=16;; esac
  for c in 512 2048; do $BD/fgc_o1s0e1 $app $c 64 $sz 3 30 32 8 16 | sed "s/^/$GPU,/" >> $TMP; done
  echo "$(date +%T) done $app"
done
OUT=${OUT:-results/h100_scale6.csv}; mv $TMP $OUT
scripts/commit_results.sh "H100 o1s0e1 32K and 131K actors: ${APPS:-6 apps}, $(hostname -s) job ${SLURM_JOB_ID:-?}" $OUT
echo SCALE6 DONE
