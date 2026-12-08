#!/bin/bash
cd "$(dirname "$0")/.."
scripts/sweep_gpu.sh results/h200_4096.csv 64 3 5 '^o[123]'
scripts/sweep_gpu.sh results/h200_256.csv 4 3 10 '.'
scripts/sweep_gpu.sh results/h200_32768.csv 512 2 5 '^(o[123]|o0s[12])'
