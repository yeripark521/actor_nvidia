#!/bin/bash
#SBATCH -p rg-nextgen-hpc --gres=gpu:H200:1 -c 16 --mem=64G -t 3:00:00 -J gh200_prof3
#SBATCH -o logs/prof3_gh200_%j.out
# Nsight Compute / Systems for bf, pm, tm on a GH200 (counters are allowed there). Uses the sm_90 binaries of
# job_new3_gh200.sbatch; submit with --dependency=afterany:<that job> so it starts when the sweep has finished.
cd $SLURM_SUBMIT_DIR
hostname; nvidia-smi --query-gpu=name --format=csv,noheader
[ -d build/new3_gh200 ] || { echo "build/new3_gh200 missing"; exit 1; }
PROF=results/prof_new3_gh200 BIN=build/new3_gh200 APPS="bf pm tm" scripts/profile_all.sh
echo "ncu failures: $(grep -c '^ncu,.*,[1-9][0-9]*$' results/prof_new3_gh200/status.csv)"
scripts/commit_results.sh "GH200 Nsight profiles: bf, pm, tm ($(hostname))" results/prof_new3_gh200
