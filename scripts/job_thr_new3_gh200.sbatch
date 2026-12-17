#!/bin/bash
#SBATCH -p rg-nextgen-hpc --gres=gpu:H200:1 -c 16 --mem=64G -t 2:00:00 -J thr_new3_gh200
#SBATCH -o logs/thr_new3_gh200_%j.out
# Warp-vote drain experiment (261209 section 4.8) on bf, pm, tm, GH200 (CRNCH "H200" nodes): same scripts' settings (size 16, T=16, 3 reps).
# Builds its own binaries from the current source into build/thr_new3_gh200; all variants run back to back on one GH200.
cd $SLURM_SUBMIT_DIR
hostname; nvidia-smi --query-gpu=name,mig.mode.current --format=csv,noheader
NVCC=$(ls -d /usr/local/cuda-1[23].* | sort -V | tail -1)/bin/nvcc; echo "NVCC=$NVCC"
B=build/thr_new3_gh200; mkdir -p $B
F="-O3 -std=c++17 -gencode arch=compute_90,code=sm_90 -DFGC_SENDER=0 -DFGC_TERM=1"
for o in 1 2 3; do $NVCC $F -DFGC_TOPO=$o -o $B/fgc_o${o}s0e1 src/fgc_apps.cu & done
for T in 1 8 16 32; do
  $NVCC $F -DFGC_TOPO=1 -DFGC_THR=$T -o $B/t$T src/fgc_apps.cu &
  $NVCC $F -DFGC_TOPO=1 -DFGC_THR=$T -DFGC_STEPS -DFGC_CNT -o $B/cnt$T src/fgc_apps.cu &
done; wait
[ $(ls $B | wc -l) = 11 ] || { echo BUILD INCOMPLETE; exit 1; }
OUT=results/h200b_thr_new3.csv; CNT=results/h200b_thr_new3_cnt.csv
echo "variant,design,app,machine,actors,size,rep,status,ns" > $OUT
echo "T,design,app,actors,size,rep,msgs,lane_iters" > $CNT
for c in 4 64 512 2048; do
  for app in bf pm tm; do
    for R in 1 8; do for d in o1s0e1 o2s0e1 o3s0e1; do $B/fgc_$d $app $c 64 16 3 10 32 $R 16 | sed "s/^/R$R,/" >> $OUT; done; done
    for T in 1 8 16 32; do
      $B/t$T $app $c 64 16 3 10 32 8 16 | sed "s/^/T$T,/" >> $OUT
      $B/cnt$T $app $c 64 16 1 10 32 8 16 | grep '^STEPS' | cut -d, -f2-8 | sed "s/^/$T,/" >> $CNT
    done
  done
  echo "$(date +%T) done ctas=$c"
done
echo ALL DONE
