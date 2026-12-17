#!/bin/bash
#SBATCH -c 16 --mem=64G -t 3:00:00 -J fgc_var
#SBATCH -o logs/var_%j.out
# Shared vs per-actor queues at 4K..131K actors, repeated as ROUNDS separate processes (the variation is between processes).
# Submit with: -p rg-nextgen-hpc --gres=gpu:a100:1 --export=ALL,TAG=a100,ARCH=80   (or gpu:H200:1, TAG=h200, ARCH=90)
cd $SLURM_SUBMIT_DIR
hostname; nvidia-smi --query-gpu=name,mig.mode.current --format=csv,noheader
NVCC=${NVCC:-$(ls -d /usr/local/cuda-1[23].* | sort -V | tail -1)/bin/nvcc}; echo "NVCC=$NVCC"; $NVCC --version | tail -2
B=build/var_$TAG; mkdir -p $B
for o in 1 2 3; do $NVCC -O3 -std=c++17 -gencode arch=compute_$ARCH,code=sm_$ARCH -DFGC_SENDER=0 -DFGC_TERM=1 -DFGC_TOPO=$o -o $B/fgc_o${o}s0e1 src/fgc_apps.cu & done; wait
[ $(ls $B | wc -l) = 3 ] || { echo BUILD INCOMPLETE; exit 1; }
OUT=results/var_$TAG.csv
echo "round,design,app,machine,actors,size,rep,status,ns" > $OUT
for r in $(seq 1 ${ROUNDS:-5}); do
  for c in 64 256 512 2048; do
    for app in hs ig rp ps pl ts bf pm tm; do
      case $app in hs|ig|rp) sz=256;; *) sz=16;; esac
      for d in o1s0e1 o2s0e1 o3s0e1; do $B/fgc_$d $app $c 64 $sz 3 10 32 8 16 | sed "s/^/$r,/" >> $OUT; done
    done
    echo "$(date +%T) round=$r done ctas=$c"
  done
done
echo ALL DONE
