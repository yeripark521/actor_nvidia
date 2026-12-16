#!/bin/bash
# rp with 1024 ring slots per consumer (group topologies deadlock at >=1024 actors with the default 32).
# Usage: sweep_rpq.sh <out.csv> <ctas> <reps> <timeout_s> <design regex> [ring slots]
OUT=$1; CTAS=$2; REPS=$3; TO=$4; RE=$5; Q=${6:-1024}
cd "$(dirname "$0")/.."
GPU=$(nvidia-smi --query-gpu=name --format=csv,noheader | head -1 | tr ' ' '_')
[ -s "$OUT" ] || echo "gpu,design,app,machine,actors,size,rep,status,ns" > "$OUT"
for o in 1 2 3 0; do for s in 0 1 2; do for e in 1 2 0; do
  d=o${o}s${s}e${e}
  echo "$d" | grep -Eq "$RE" || continue
  ./build/main/fgc_$d rp $CTAS 64 16,256,4096 $REPS $TO $Q 8 16 | sed "s/^/$GPU,/" >> "$OUT"
done; done; done
echo "$(date +%T) done ctas=$CTAS" >> "$OUT.log"
