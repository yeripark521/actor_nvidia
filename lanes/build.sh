#!/bin/bash
# Build the tagged copy with line tables (-lineinfo leaves the code unchanged). Usage: lanes/build.sh <nvcc> [designs...]
NVCC=$1; shift
ARCH=${ARCH:-80}; OUT=${OUT:-build/lanes}   # e.g. ARCH=90 OUT=build/lanes_gh200 for the GH200
cd "$(dirname "$0")/.."; mkdir -p $OUT
D=${@:-"o1s0e1 o2s0e1 o3s0e1 o1s1e1 o1s2e1 o0s0e1 o0s1e1 o0s2e1 o2s1e1 o2s2e1 o3s1e1 o3s2e1 o1s0e0 o1s0e2"}
for d in $D; do echo $d; done | xargs -P 8 -I{} sh -c "o=\$(echo {} | cut -c2); s=\$(echo {} | cut -c4); e=\$(echo {} | cut -c6); \
  $NVCC -O3 -std=c++17 -lineinfo -gencode arch=compute_$ARCH,code=sm_$ARCH -DFGC_TOPO=\$o -DFGC_SENDER=\$s -DFGC_TERM=\$e -Ilanes/src -o $OUT/fgc_{} lanes/src/fgc_apps.cu 2>&1 | grep -v -i warning | head -20"
ls $OUT | wc -l
