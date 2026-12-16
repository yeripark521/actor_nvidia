#!/bin/bash
# The hanging rp cases again, with the REPLY ring floor of fgc_rp/main.cpp (32-slot THROW rings, as SimX). Env: B (binary dir).
cd "$(dirname "$0")/.."
OUT=results/exp_hang_fixed.csv
echo "variant,design,app,machine,actors,size,rep,status,ns" > $OUT
one() { v=$1; bin=$2; shift 2; env $E $bin rp "$@" | sed "s/^/$v,/" >> $OUT; }
for l in 512 4096 16384; do
  for g in 0 1 2 3 4 5; do E=FGC_LG_GROUP=$g one g$((1<<g)) build/exp/fgc_o2s0e1 64 64 $l 3 10 32 8 16; done
  E=X=1 one actor build/exp/fgc_o1s0e1 64 64 $l 3 10 32 8 16
  E=X=1 one actor_R1 build/exp/fgc_o1s0e1 64 64 $l 3 10 32 1 16
  E=X=1 one cta build/exp/fgc_o3s0e1 64 64 $l 3 10 32 8 16
done
for c in 16 512 2048; do
  E=X=1 one g32 build/exp/fgc_o2s0e1 $c 64 4096 3 10 32 8 16
  E=X=1 one cta build/exp/fgc_o3s0e1 $c 64 4096 3 10 32 8 16
  E=X=1 one actor build/exp/fgc_o1s0e1 $c 64 4096 3 10 32 8 16
done
echo FIX DONE
