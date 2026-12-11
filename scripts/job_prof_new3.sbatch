#!/bin/bash
#SBATCH -p rg-violet -w violet2 --gres=gpu:a100:1 -c 8 --mem=32G -t 1:00:00 -J a100_prof3
#SBATCH -o results/prof3_%j.out
# Nsight Compute for bf, pm, tm (36 designs, 256 actors, mid input). violet2: the A100 node where counters are allowed.
cd $SLURM_SUBMIT_DIR
./bin_new3/fgc_o1s0e1 bf 4 64 16 1 10
$(command -v ncu || echo /usr/local/cuda/bin/ncu) --metrics smsp__inst_executed.sum ./bin_new3/fgc_o1s0e1 hs 4 64 16 1 10 | grep -q ERR_NVGPUCTRPERM && { echo NO COUNTER PERMISSION; exit 1; }
PROF=results/prof_new3 BIN=bin_new3 APPS="bf pm tm" scripts/profile_all.sh
echo "ncu failures: $(grep -c '^ncu,.*,[1-9][0-9]*$' results/prof_new3/status.csv)"
scripts/commit_results.sh "A100 Nsight profiles: bf, pm, tm" results/prof_new3
