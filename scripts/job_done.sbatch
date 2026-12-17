#!/bin/bash
#SBATCH -p rg-nextgen-hpc --gres=gpu:a100:1 --exclude=frozone4 -c 16 --mem=64G -t 3:00:00 -J fgc_done
#SBATCH -o logs/done_%j.out
# Done markers (o1s0e0) next to the best overall (o1s0e1), same job, mid inputs: the points Fig. "gpu scaling" lacks
# (1K, 16K actors), 4K as a check, and 32K with a longer time limit.
cd $SLURM_SUBMIT_DIR
hostname; nvidia-smi --query-gpu=name,mig.mode.current --format=csv,noheader
NVCC=/usr/local/cuda-13.4/bin/nvcc; [ -x $NVCC ] || NVCC=$(ls -d /usr/local/cuda-1[23].* | sort -V | tail -1)/bin/nvcc
echo "NVCC=$NVCC"
B=build/done; mkdir -p $B
for e in 0 1; do $NVCC -O3 -std=c++17 -gencode arch=compute_80,code=sm_80 -DFGC_TOPO=1 -DFGC_SENDER=0 -DFGC_TERM=$e -o $B/fgc_o1s0e$e src/fgc_apps.cu & done; wait
[ $(ls $B | wc -l) = 2 ] || { echo BUILD INCOMPLETE; exit 1; }
OUT=results/a100_done.csv
echo "design,app,machine,actors,size,rep,status,ns" > $OUT
for c in 16 64 256 512; do
  TO=30; [ $c = 512 ] && TO=120
  for app in hs ig rp ps pl ts bf pm tm; do
    case $app in hs|ig|rp) sz=256;; *) sz=16;; esac
    for e in 1 0; do $B/fgc_o1s0e$e $app $c 64 $sz 3 $TO 32 8 16 >> $OUT; done
  done
  echo "$(date +%T) done ctas=$c"
done
echo ALL DONE
