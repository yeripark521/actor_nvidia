#!/bin/bash
#SBATCH -p rg-nextgen-hpc --gres=gpu:a100:1 --exclude=frozone2 -c 8 --mem=64G -t 2:00:00 -J a100_R
#SBATCH -o results/reproR_%j.out
# Reproduce on a second A100 node: o1s0e1/e2 and o2s0e1/e2 (+ warp sender) at R = 1 and 8, 256 / 4K / 32K, 6 apps.
cd $SLURM_SUBMIT_DIR
H=$(hostname -s); B=bin_${H}_R
NVCC=/usr/local/cuda-13.5/bin/nvcc JOBS=8 ARCHS=80 BIN=$B scripts/build_all.sh | tail -1
nvidia-smi --query-gpu=name,driver_version,mig.mode.current --format=csv
for c in 64 4 512; do for R in 1 8; do
  RT="32 $R 16" BIN=$B scripts/sweep6.sh results/reproR_${H}_R${R}_$((c*64)).csv $c 3 10 '^(o1s0e1|o1s0e2|o2s0e1|o2s0e2|o3s0e1|o1s1e1)$'
done; echo "$(date +%T) done $c"; done
echo REPRO_R DONE
