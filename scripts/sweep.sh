#!/bin/bash
# Sweep all designs x apps x sizes on one GPU. Usage: sweep.sh <out.csv> <reps>
# Machines: CTAs x 2 warps x 32 lanes (64-thread CTAs, as Vortex 4x4x16 has 64-thread CTAs).
OUT=$1; REPS=${2:-3}
cd "$(dirname "$0")/.."
GPU=$(nvidia-smi --query-gpu=name --format=csv,noheader | head -1 | tr ' ' '_')
echo "gpu,design,app,machine,actors,size,rep,status,ns" > "$OUT"
for M in "4 3" "64 3" "512 2"; do
  set -- $M; CTAS=$1; TO=$2
  for o in 1 2 3 0; do for s in 0 1 2; do for e in 1 2 0; do
    d=o${o}s${s}e${e}
    # SPSC with thread senders needs N^2 queues: does not fit at 32768 actors
    if [ $CTAS -ge 512 ] && [ $o -eq 0 ] && [ $s -eq 0 ]; then continue; fi
    for app in hs ig rp; do
      ./build/main/fgc_$d $app $CTAS 64 16,256,4096 $REPS $TO | sed "s/^/$GPU,/" >> "$OUT"
    done
  done; done; done
done
echo SWEEP_DONE >> "$OUT.log"
