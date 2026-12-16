#!/bin/bash
# Can the per-actor topology (o1s0e1) deadlock too, with less room? rp, 4096 actors, ring slots x receive batch R. K = 16.
cd "$(dirname "$0")/.."
OUT=results/exp_hang_actor.csv
echo "ring,R,design,app,machine,actors,size,rep,status,ns" > $OUT
for l in 512 4096 16384; do for ring in 4 8 16 32; do for R in 1 8; do
  build/plain/fgc_o1s0e1 rp 64 64 $l 3 10 $ring $R 16 | sed "s/^/$ring,$R,/" >> $OUT
done; done; done
echo ACTOR DONE
