#!/bin/bash
#SBATCH -p rg-nextgen-hpc --gres=gpu:a100:1 -c 8 --mem=32G -t 0:40:00 -J a100_prof3
#SBATCH -o logs/prof3_%j.out
# Nsight Compute for bf, pm, tm (36 designs, 256 actors, mid input). Pick a node where GPU counters are allowed:
#   sbatch -w <node> [-p rg-violet] scripts/job_prof_new3.sbatch      (violet2 worked for the other six apps)
# The first job to pass the counter check runs the profiles; the others exit.
cd $SLURM_SUBMIT_DIR
hostname; nvidia-smi --query-gpu=name,mig.mode.current --format=csv,noheader
NCU=$(command -v ncu || ls /usr/local/cuda*/bin/ncu | sort -V | tail -1)
if $NCU --metrics smsp__inst_executed.sum ./build/new3/fgc_o1s0e1 hs 4 64 16 1 10 2>&1 | grep -q ERR_NVGPUCTRPERM; then echo "NO COUNTER PERMISSION on $(hostname)"; exit 1; fi
mkdir results/prof_new3.lock 2>/dev/null || { echo "another job is profiling"; exit 0; }
PROF=results/prof_new3 BIN=build/new3 APPS="bf pm tm" scripts/profile_all.sh
echo "ncu failures: $(grep -c '^ncu,.*,[1-9][0-9]*$' results/prof_new3/status.csv)"
scripts/commit_results.sh "A100 Nsight profiles: bf, pm, tm ($(hostname))" results/prof_new3
