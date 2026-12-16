#!/bin/bash
# Extra scales, MPSC designs with counters only (T0 and SPSC are N^2). hs/ig with the default ring, rp with 1024.
cd "$(dirname "$0")/.."
for C in 2048 16 256; do
  N=$((C * 64))
  for o in 1 2 3; do for s in 0 1 2; do for e in 1 2; do
    d=o${o}s${s}e${e}
    GPU=$(nvidia-smi --query-gpu=name --format=csv,noheader | head -1 | tr ' ' '_')
    OUT=results/h200_scale_$N.csv
    [ -s "$OUT" ] || echo "gpu,design,app,machine,actors,size,rep,status,ns" > "$OUT"
    for app in hs ig; do ./build/main/fgc_$d $app $C 64 16,256,4096 2 10 | sed "s/^/$GPU,/" >> "$OUT"; done
    ./build/main/fgc_$d rp $C 64 16,256,4096 2 10 1024 8 16 | sed "s/^/$GPU,/" >> "$OUT"
  done; done; done
  echo "$(date +%T) done ctas=$C" >> results/h200_scale.log
done
