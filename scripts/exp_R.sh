#!/bin/bash
# Is MPSC-actor's deficit on the A100 an effect of the receive batch R (SimX default 8)? o1s0e1 / o2s0e1 / o3s0e1, R = 1..16.
cd "$(dirname "$0")/.."
OUT=results/exp_R.csv
[ -s $OUT ] || echo "R,design,app,machine,actors,size,rep,status,ns" > $OUT
for c in ${CTALIST:-64 512 4 2048}; do
  for app in hs ig rp ps pl ts; do
    case $app in hs|ig|rp) sz=256;; *) sz=16;; esac
    for R in 1 2 4 8 16; do for d in o1s0e1 o2s0e1 o3s0e1; do
      build/fix/fgc_$d $app $c 64 $sz 3 10 32 $R 16 | sed "s/^/$R,/" >> $OUT
    done; done
  done
  echo "$(date +%T) done ctas=$c"
done
echo EXP_R DONE
