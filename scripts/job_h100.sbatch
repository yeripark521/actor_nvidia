#!/bin/bash
#SBATCH -p rg-violet
#SBATCH --gres=gpu:h100:1
#SBATCH -c 16
#SBATCH --mem=64G
#SBATCH -t 6:00:00
#SBATCH -J actor_h100
#SBATCH -o /nethome/ypark449/USERSCRATCH/01_git/actor_nvidia/logs/actor_h100_%j.out
# H100: 6 apps, most important stages first (32K and the 1K/16K/131K scale points, then 256, 4K). Self-contained (node-local build
# from a source snapshot taken at submission), results/h100_*.csv, committed every 10 minutes.
REPO=/nethome/ypark449/USERSCRATCH/01_git/actor_nvidia
SNAP=/nethome/ypark449/USERSCRATCH/01_git/actor_nvidia_snap_h100
WORK=/tmp/actor_h100_$SLURM_JOB_ID
mkdir -p $WORK && cp -r $SNAP/src $SNAP/scripts $WORK/ && ln -s $REPO/results $WORK/results
cd $WORK
hostname; nvidia-smi -L; nvidia-smi --query-gpu=name,driver_version,memory.total --format=csv
CUDA=$(ls -d /usr/local/cuda-1[23].* 2>/dev/null | sort -V | tail -1); [ -z "$CUDA" ] && CUDA=$(dirname $(dirname $(command -v nvcc)))
echo "CUDA=$CUDA"
$CUDA/bin/nvcc -arch=sm_90 -o $WORK/cudatest scripts/cudatest.cu && $WORK/cudatest || { echo "CUDA CHECK FAILED"; exit 1; }
NVCC=$CUDA/bin/nvcc JOBS=16 ARCHS=90 scripts/build_all.sh 2>&1 | tee $REPO/results/build_h100.log | tail -20
n=$(ls build/main | wc -l); [ "$n" = 36 ] || { echo "BUILD INCOMPLETE $n/36"; exit 1; }
(cd $REPO && scripts/autocommit.sh $SLURM_JOB_ID 600 > results/autocommit_h100.log 2>&1) &
export PATH=$(dirname $(ls $CUDA/bin/ncu /opt/nvidia/nsight-compute/*/ncu 2>/dev/null | sort -V | tail -1)):$PATH
scripts/run_full.sh h100 s32768 scale s256 s4096 rpq256 ncu_scale
cd $REPO && git add -A src scripts results 2>/dev/null; git diff --cached --quiet || git commit -q -m "H100 6-app run: results ($(date '+%F %T'))

Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>"
echo ALL DONE
