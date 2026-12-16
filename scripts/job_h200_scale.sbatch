#!/bin/bash
#SBATCH -p rg-nextgen-hpc
#SBATCH --gres=gpu:H200:1
#SBATCH -c 16
#SBATCH --mem=64G
#SBATCH -t 4:00:00
#SBATCH -J actor_h200_scale
#SBATCH -o /nethome/ypark449/USERSCRATCH/01_git/actor_nvidia/logs/actor_h200scale_%j.out
# GH200: hs/ig/rp at 1K / 16K / 131K actors (appends to results/h200b_scale_*.csv, which so far hold only ps/pl/ts). Self-contained.
# Builds from a source snapshot taken at submission time.
REPO=/nethome/ypark449/USERSCRATCH/01_git/actor_nvidia
SNAP=/nethome/ypark449/USERSCRATCH/01_git/actor_nvidia_snap_gh200
WORK=/tmp/actor_h200scale_$SLURM_JOB_ID
mkdir -p $WORK && cp -r $SNAP/src $SNAP/scripts $WORK/ && ln -s $REPO/results $WORK/results
cd $WORK
hostname; nvidia-smi -L
CUDA=$(ls -d /usr/local/cuda-1[23].* 2>/dev/null | sort -V | tail -1)
NVCC=$CUDA/bin/nvcc JOBS=16 ARCHS=90 scripts/build_all.sh 2>&1 | tee $REPO/results/build_h200scale.log | tail -20
n=$(ls build/main | wc -l); [ "$n" = 36 ] || { echo "BUILD INCOMPLETE $n/36"; exit 1; }
(cd $REPO && scripts/autocommit.sh $SLURM_JOB_ID 600 > results/autocommit_h200scale.log 2>&1) &
SCALE_APPS="hs ig rp" scripts/run_full.sh h200b scale
cd $REPO && git add -A src scripts results 2>/dev/null; git diff --cached --quiet || git commit -q -m "GH200: hs/ig/rp scale points (1K/16K/131K)

Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>"
echo ALL DONE
