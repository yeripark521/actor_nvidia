#!/bin/bash
# Why is R = 8 slow for MPSC-actor? Nsight Compute, 4096 actors: o1s0e1 and o2s0e1 at R = 1 and 8, 6 apps.
cd "$(dirname "$0")/.."
OUT=results/prof_R; mkdir -p $OUT
NCU=$(command -v ncu || ls /usr/local/cuda*/bin/ncu /opt/nvidia/nsight-compute/*/ncu 2>/dev/null | sort -V | tail -1)
M="gpu__time_duration.sum,smsp__inst_executed.sum,smsp__thread_inst_executed_per_inst_executed.ratio,lts__t_requests.sum,lts__t_sectors_op_atom.sum,l1tex__t_requests.sum"
for d in o1s0e1 o2s0e1; do for app in hs ig rp ps pl ts; do for R in 1 8; do
  case $app in hs|ig|rp) sz=256;; *) sz=16;; esac
  timeout 900 $NCU --metrics $M --csv --page raw --launch-count 1 build/fix/fgc_$d $app 64 64 $sz 1 30 32 $R 16 > $OUT/${d}_${app}_R$R.csv 2> $OUT/${d}_${app}_R$R.err
done; done; done
echo PROF_R DONE
