#!/bin/bash
# Experiment binaries (FGC_EXP: receiver-group size knob, stuck-state dump; FGC_ILV: interleaved MPSC-actor slots). A100.
cd "$(dirname "$0")/.."
N=${NVCC:-/usr/local/cuda-13.5/bin/nvcc}; G="-gencode arch=compute_80,code=sm_80"
mkdir -p bin_exp bin_ilv
b() { $N -O3 -std=c++17 $G -DFGC_EXP $4 -DFGC_TOPO=$1 -DFGC_SENDER=$2 -DFGC_TERM=1 -o $3/fgc_o$1s$2e1 src/fgc_apps.cu 2>&1 | grep -E "error" | head -20; echo "built $3/fgc_o$1s$2e1"; }
b 1 0 bin_exp & b 2 0 bin_exp & b 3 0 bin_exp & b 1 0 bin_ilv -DFGC_ILV & wait
ls -la bin_exp bin_ilv
