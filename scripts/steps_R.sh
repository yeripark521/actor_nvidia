#!/bin/bash
# Per-step time split of o1s0e1 at R = 1 vs 8, 4096 actors, 6 apps.
cd "$(dirname "$0")/.."
mkdir -p build/stepsfix
/usr/local/cuda-13.5/bin/nvcc -O3 -std=c++17 -gencode arch=compute_80,code=sm_80 -DFGC_STEPS -DFGC_TOPO=1 -DFGC_SENDER=0 -DFGC_TERM=1 -o build/stepsfix/fgc_o1s0e1 src/fgc_apps.cu 2>&1 | grep error
OUT=results/steps_R.csv
echo "R,design,app,actors,size,rep,loop,main,claim,publish,recv,handler,term,done" > $OUT
for app in hs ig rp ps pl ts; do case $app in hs|ig|rp) sz=256;; *) sz=16;; esac
  for R in 1 8; do build/stepsfix/fgc_o1s0e1 $app 64 64 $sz 3 10 32 $R 16 | grep '^STEPS' | sed "s/^STEPS/$R/" >> $OUT; done
done
