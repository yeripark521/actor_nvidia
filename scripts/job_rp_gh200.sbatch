#!/bin/bash
#SBATCH -p rg-nextgen-hpc --gres=gpu:H200:1 -c 16 --mem=64G -t 3:00:00 -J gh200_rp
#SBATCH -o logs/rp_gh200_%j.out
# rp on a GH200 at the default batch, 256 / 4K / 32K actors, rerun with the REPLY-ring fix (output results/h200d_*.csv).
cd $SLURM_SUBMIT_DIR
export BIN=build/rp_gh200
hostname; nvidia-smi --query-gpu=name,driver_version --format=csv
CUDA=$(ls -d /usr/local/cuda-1[23].* | sort -V | tail -1)
NVCC=$CUDA/bin/nvcc JOBS=16 ARCHS=90 scripts/build_all.sh | tail -3
[ $(ls $BIN | wc -l) = 36 ] || { echo BUILD INCOMPLETE; exit 1; }
APPS=rp scripts/run_full.sh h200d s256 s4096 s32768
echo ALL DONE
