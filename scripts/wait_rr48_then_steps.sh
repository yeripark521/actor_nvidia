#!/bin/bash
# After the rr48 sweeps finish on job $1, run the step-time split on the same A100 (256, 4K, 32K actors).
J=$1; cd "$(dirname "$0")/.."
until grep -q "rr48 DONE" results/a100_rr48.log 2>/dev/null; do [ -z "$(squeue -h -j $J -o %T 2>/dev/null)" ] && sleep 60 && [ -z "$(squeue -h -j $J -o %T)" ] && exit 1; sleep 60; done
srun --jobid=$J --overlap scripts/run_steps.sh a100 4 64 512
