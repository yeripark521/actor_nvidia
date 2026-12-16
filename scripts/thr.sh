#!/bin/bash
# Does R=8 hurt MPSC-actor because lanes wait for the busiest lane of their warp? o1s0e1 with R=8, where draining goes on
# only while >= T lanes have a message (FGC_THR), against plain R=1 / R=8 (build/fix). "cnt" builds count messages and
# lane-iterations of the drain loop (SIMT efficiency = msgs / lane_iters). Run on an A100.
cd "$(dirname "$0")/.."
N=${NVCC:-/usr/local/cuda-13.5/bin/nvcc}
F="-O3 -std=c++17 -gencode arch=compute_80,code=sm_80 -DFGC_TOPO=1 -DFGC_SENDER=0 -DFGC_TERM=1"
mkdir -p build/thr
for T in 1 8 16 32; do
  $N $F -DFGC_THR=$T -o build/thr/t$T src/fgc_apps.cu 2>&1 | grep error &
  $N $F -DFGC_THR=$T -DFGC_STEPS -DFGC_CNT -o build/thr/cnt$T src/fgc_apps.cu 2>&1 | grep error &
done; wait
OUT=results/thr.csv; CNT=results/thr_cnt.csv
echo "variant,design,app,machine,actors,size,rep,status,ns" > $OUT
echo "T,design,app,actors,size,rep,msgs,lane_iters" > $CNT
for c in 64 512; do
  for app in hs ig rp ps pl ts; do
    case $app in hs|ig|rp) sz=256;; *) sz=16;; esac
    for R in 1 8; do build/fix/fgc_o1s0e1 $app $c 64 $sz 3 10 32 $R 16 | sed "s/^/R$R,/" >> $OUT; done
    for T in 1 8 16 32; do
      build/thr/t$T $app $c 64 $sz 3 10 32 8 16 | sed "s/^/T$T,/" >> $OUT
      build/thr/cnt$T $app $c 64 $sz 1 10 32 8 16 | grep '^STEPS' | cut -d, -f2-8 | sed "s/^/$T,/" >> $CNT
    done
  done
  echo "$(date +%T) done ctas=$c"
done
echo THR DONE
