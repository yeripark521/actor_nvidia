#!/bin/bash
#SBATCH -p rg-nextgen-hpc
#SBATCH --gres=gpu:H200:1
#SBATCH -c 16
#SBATCH --mem=64G
#SBATCH -t 6:00:00
#SBATCH -J actor_h200
#SBATCH -o /nethome/ypark449/USERSCRATCH/01_git/actor_nvidia/logs/actor_h200_%j.out
# Self-contained: builds sm_90 binaries in a node-local copy (the shared bin/ belongs to the A100 run), runs the 6-app experiments,
# writes results/h200b_*.csv into the shared repo and commits them every 10 minutes. Needs no SSH session.
REPO=/nethome/ypark449/USERSCRATCH/01_git/actor_nvidia
WORK=/tmp/actor_h200_$SLURM_JOB_ID
mkdir -p $WORK && cp -r $REPO/src $REPO/scripts $WORK/ && ln -s $REPO/results $WORK/results
cd $WORK
hostname; nvidia-smi -L; ls /dev/nvidia-uvm
CUDA=$(ls -d /usr/local/cuda-1[23].* 2>/dev/null | sort -V | tail -1); [ -z "$CUDA" ] && CUDA=$(dirname $(dirname $(command -v nvcc)))
echo "CUDA=$CUDA"
$CUDA/bin/nvcc -arch=sm_90 -o $WORK/cudatest scripts/cudatest.cu && $WORK/cudatest || { echo "CUDA CHECK FAILED"; exit 1; }
NVCC=$CUDA/bin/nvcc JOBS=16 ARCHS=90 scripts/build_all.sh 2>&1 | tee $REPO/results/build_h200.log | tail -20
n=$(ls build/main | wc -l); [ "$n" = 36 ] || { echo "BUILD INCOMPLETE $n/36"; exit 1; }
(cd $REPO && scripts/autocommit.sh $SLURM_JOB_ID 600 > results/autocommit_h200.log 2>&1) &
export PATH=$(dirname $(ls $CUDA/bin/ncu /opt/nvidia/nsight-compute/*/ncu 2>/dev/null | sort -V | tail -1)):$PATH
# hs/ig/rp scale points already exist for the H200 (results/h200_scale_*.csv): only the new apps are run there
SCALE_APPS="ps pl ts" scripts/run_full.sh h200b s256 prof s4096 s32768 scale rpq256 ncu_scale
cd $REPO && git add -A .gitignore src scripts results 2>/dev/null; git diff --cached --quiet || git commit -q -m "H200 6-app run: final results ($(date '+%F %T'))

Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>"
echo ALL DONE
