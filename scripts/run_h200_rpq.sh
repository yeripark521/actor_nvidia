#!/bin/bash
cd "$(dirname "$0")/.."
scripts/sweep_rpq.sh results/h200_rp_q1024_4096.csv 64 3 5 '^o[123]'
scripts/sweep_rpq.sh results/h200_rp_q1024_256.csv 4 3 5 '^o[123]'
scripts/sweep_rpq.sh results/h200_rp_q1024_32768.csv 512 2 5 '^o[123]s[012]e[12]'
