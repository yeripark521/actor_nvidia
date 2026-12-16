#!/bin/bash
# 4096 actors (64 CTAs x 2 warps x 32), non-SPSC designs, best-first order.
OUT=$1; REPS=${2:-2}; TO=${3:-3}
cd "$(dirname "$0")/.."
GPU=$(nvidia-smi --query-gpu=name --format=csv,noheader | head -1 | tr ' ' '_')
for o in 1 2 3; do for s in 0 1 2; do for e in 1 2 0; do
  for app in hs ig rp; do
    ./build/main/fgc_o${o}s${s}e${e} $app 64 64 16,256,4096 $REPS $TO | sed "s/^/$GPU,/" >> "$OUT"
  done
done; done; done
echo SWEEP_DONE >> "$OUT"
