#!/bin/bash
# Build the tagged copy with line tables (-lineinfo leaves the code unchanged). Usage: lanes/build.sh <nvcc> [designs...]
NVCC=$1; shift
cd "$(dirname "$0")/.."; mkdir -p bin_lanes
D=${@:-"o1s0e1 o2s0e1 o3s0e1 o1s1e1 o1s2e1 o0s0e1 o0s1e1 o0s2e1 o2s1e1 o2s2e1 o3s1e1 o3s2e1 o1s0e0 o1s0e2"}
for d in $D; do echo $d; done | xargs -P 8 -I{} sh -c "o=\$(echo {} | cut -c2); s=\$(echo {} | cut -c4); e=\$(echo {} | cut -c6); \
  $NVCC -O3 -std=c++17 -lineinfo -gencode arch=compute_80,code=sm_80 -DFGC_TOPO=\$o -DFGC_SENDER=\$s -DFGC_TERM=\$e -Ilanes/src -o bin_lanes/fgc_{} lanes/src/fgc_apps.cu 2>&1 | grep -v -i warning | head -20"
ls bin_lanes | wc -l
