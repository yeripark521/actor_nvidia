#!/bin/bash
# A100 at 131K actors with every design resident: build with -maxrregcount=48 (kernels above 48 registers do not fit 2,048 CTAs on
# 108 SMs), run the 131K sweep, and the 32K sweep with the same binaries to measure what the register cap costs.
cd "$(dirname "$0")/.."
NVCC=$(ls -d /usr/local/cuda-13.* | sort -V | tail -1)/bin/nvcc JOBS=8 ARCHS=80 BIN=build/rr48 EXTRA_FLAGS=-maxrregcount=48 scripts/build_all.sh | tail -3
BIN=build/rr48 scripts/occ_check.sh 2048 > results/occ_a100_131k_rr48.txt
BIN=build/rr48 scripts/sweep6.sh results/a100_rr48_scale_131072.csv 2048 2 10 '^o[123]s[012]e[12]'
BIN=build/rr48 scripts/sweep6.sh results/a100_rr48_32768.csv 512 2 5 '^o[123]s[012]e[12]'
echo "$(date +%T) rr48 DONE" >> results/a100_rr48.log
