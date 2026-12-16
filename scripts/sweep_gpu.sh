#!/bin/bash
# Usage: sweep_gpu.sh <out.csv> <ctas> <reps> <timeout_s> <design regex>
# Machine: <ctas> x 2 warps x 32 lanes (64-thread CTAs). Appends one CSV line per repetition.
OUT=$1; CTAS=$2; REPS=$3; TO=$4; RE=$5
cd "$(dirname "$0")/.."
GPU=$(nvidia-smi --query-gpu=name --format=csv,noheader | head -1 | tr ' ' '_')
[ -s "$OUT" ] || echo "gpu,design,app,machine,actors,size,rep,status,ns" > "$OUT"
for o in 1 2 3 0; do for s in 0 1 2; do for e in 1 2 0; do
  d=o${o}s${s}e${e}
  echo "$d" | grep -Eq "$RE" || continue
  for app in hs ig rp; do
    ./build/main/fgc_$d $app $CTAS 64 16,256,4096 $REPS $TO | sed "s/^/$GPU,/" >> "$OUT"
  done
done; done; done
echo "$(date +%T) done ctas=$CTAS" >> "$OUT.log"
