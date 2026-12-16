#!/bin/bash
# Same cells as thr.sh: MPSC-warp / MPSC-CTA (R = 1, 8) next to the vote-drain o1s0e1 (T=16, R=8), on one node, back to back.
cd "$(dirname "$0")/.."
OUT=${OUT:-results/thr_vs.csv}
BF=${BF:-build/fix}; BT=${BT:-build/thr}
echo "variant,design,app,machine,actors,size,rep,status,ns" > $OUT
for c in ${CTALIST:-64 512}; do
  for app in hs ig rp ps pl ts; do
    case $app in hs|ig|rp) sz=256;; *) sz=16;; esac
    for R in 1 8; do for d in o1s0e1 o2s0e1 o3s0e1; do
      $BF/fgc_$d $app $c 64 $sz 3 10 32 $R 16 | sed "s/^/R$R,/" >> $OUT
    done; done
    $BT/t16 $app $c 64 $sz 3 10 32 8 16 | sed "s/^/T16,/" >> $OUT
  done
  echo "$(date +%T) done ctas=$c"
done
