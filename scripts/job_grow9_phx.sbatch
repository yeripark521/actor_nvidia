#!/bin/bash
#SBATCH -A gts-ahayashi6 -q embers -p gpu-a100 --gres=gpu:a100:1 -C A100-40GB -c 8 --mem=32G -t 0:15:00 -J grow9_phx
#SBATCH -o logs/grow9_phx_%j.out
# 131K / 32K growth of the best overall design (o1s0e1, mid inputs, 32-slot rings) on all nine applications in one job.
# With the default build, ts uses 56 registers per thread: 18 CTAs per SM x 108 SMs = 1944 < 2048 CTAs at 131K actors, so it
# cannot be co-resident. ts therefore also runs from a -maxrregcount=48 build (21 CTAs per SM) at every actor count; the other
# eight applications and ts (where it fits) run from the default build. 6 rounds x 3 reps, order shuffled each round.
cd $SLURM_SUBMIT_DIR
CUDA=/usr/local/pace-apps/spack/packages/linux-rhel9-x86_64_v3/gcc-12.3.0/cuda-12.6.1-fgbhrk26npivybjj65zswagcf4zv6p2n
export PATH=$CUDA/bin:$PATH
hostname; nvidia-smi --query-gpu=name,driver_version,memory.total,clocks.max.sm --format=csv,noheader
B=build/grow9_phx_$SLURM_JOB_ID; mkdir -p $B
F="-O3 -std=c++17 -gencode arch=compute_80,code=sm_80 -Xptxas -v -DFGC_TOPO=1 -DFGC_SENDER=0 -DFGC_TERM=1"
nvcc $F -o $B/fgc_default src/fgc_apps.cu 2> $B/ptxas_default.txt || { cat $B/ptxas_default.txt; exit 1; }
nvcc $F -maxrregcount=48 -o $B/fgc_rr48 src/fgc_apps.cu 2> $B/ptxas_rr48.txt || { cat $B/ptxas_rr48.txt; exit 1; }
for b in default rr48; do echo "$b: ts $(grep -A2 "Compiling entry function '_Z4k_ts" $B/ptxas_$b.txt | grep -o 'Used [0-9]* registers')"; done
size_of() { case $1 in hs|ig|rp) echo 256;; *) echo 16;; esac; }
OUT=results/grow9_a100phx_$SLURM_JOB_ID.csv
echo "round,build,ring,design,app,machine,actors,size,rep,status,ns" > $OUT
for r in 1 2 3 4 5 6; do
  for job in $(for c in 512 1024 1536 2048; do for a in hs ig rp ps pl ts bf pm tm; do echo $c:$a:default; done; echo $c:ts:rr48; done | shuf); do
    IFS=: read c a b <<< "$job"
    $B/fgc_$b $a $c 64 $(size_of $a) 3 60 32 8 16 | sed "s/^/$r,$b,32,/" >> $OUT
  done
  echo "$(date +%T) round $r done"
done
mkdir -p results/grow9_a100phx_$SLURM_JOB_ID.ptxas && cp $B/ptxas_*.txt results/grow9_a100phx_$SLURM_JOB_ID.ptxas/
echo ALL DONE
