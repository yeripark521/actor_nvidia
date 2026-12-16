#!/bin/bash
# Same node, same nvcc: default build vs -maxrregcount=48, alternating, to separate the effect of the register cap from node/compiler.
cd "$(dirname "$0")/.."
export NVCC=/usr/local/cuda-13.5/bin/nvcc
JOBS=8 ARCHS=80 BIN=build/plain scripts/build_all.sh | tail -3
nvidia-smi --query-gpu=name,persistence_mode,clocks.sm,clocks.max.sm --format=csv > results/a100_ab_env.txt; hostname >> results/a100_ab_env.txt
for round in 1 2; do for B in plain rr48; do for c in 512 2048; do
  BIN=build/$B scripts/sweep6.sh results/a100_ab_${B}_r${round}_$((c*64)).csv $c 3 10 '^(o1s0e1|o1s1e1|o2s0e1)$'
done; done; done
echo "$(date +%T) AB DONE" >> results/a100_ab.log
