#!/bin/bash
# Build all 36 designs. Usage: scripts/build_all.sh [gencode-arch list, default "80"] ; env NVCC, JOBS
NVCC=${NVCC:-nvcc}; JOBS=${JOBS:-2}; ARCHS=${ARCHS:-80}
GEN=""; for a in $ARCHS; do GEN="$GEN -gencode arch=compute_$a,code=sm_$a"; done
cd "$(dirname "$0")/.."; BIN=${BIN:-build/main}; mkdir -p $BIN
for o in 0 1 2 3; do for s in 0 1 2; do for e in 0 1 2; do echo $o $s $e; done; done; done | \
  xargs -P $JOBS -n 3 sh -c "$NVCC -O3 -std=c++17 $GEN $EXTRA_FLAGS -DFGC_TOPO=\$0 -DFGC_SENDER=\$1 -DFGC_TERM=\$2 -o $BIN/fgc_o\$0s\$1e\$2 src/fgc_apps.cu 2>&1 | grep -v -i warning | head -30"
ls $BIN | wc -l
