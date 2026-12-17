#!/bin/bash
#SBATCH -c 16 --mem=64G -t 3:00:00 -J fgc_grow
#SBATCH -o logs/grow_%j.out
# Why does run time grow differently from 32K to 131K actors on the A100 and the GH200? Best overall (o1s0e1), mid inputs.
# (a) times at 512..2048 CTAs in one job; (b) Nsight Compute counters at 512, 1024, 2048 CTAs with 32-slot rings, and at
# 512 and 2048 with 8-slot rings (L2 footprint test).
# Submit: -p rg-nextgen-hpc --gres=gpu:a100:1 --export=ALL,TAG=a100,ARCH=80   (or gpu:H200:1, TAG=h200, ARCH=90)
cd $SLURM_SUBMIT_DIR
hostname; nvidia-smi --query-gpu=name,memory.total,mig.mode.current --format=csv,noheader
nvidia-smi --query-gpu=mig.mode.current --format=csv,noheader | grep -q Enabled && { echo "MIG node: no usable CUDA device"; exit 1; }
CUDA=$(ls -d /usr/local/cuda-1[23].* | sort -V | tail -1); echo "CUDA=$CUDA"
B=build/grow_$TAG; mkdir -p $B
$CUDA/bin/nvcc -O3 -std=c++17 -gencode arch=compute_$ARCH,code=sm_$ARCH -DFGC_TOPO=1 -DFGC_SENDER=0 -DFGC_TERM=1 -o $B/fgc_o1s0e1 src/fgc_apps.cu || exit 1
APPS="hs ig rp ps pl ts bf pm tm"
size_of() { case $1 in hs|ig|rp) echo 256;; *) echo 16;; esac; }
OUT=results/grow_$TAG.csv
echo "ring,design,app,machine,actors,size,rep,status,ns" > $OUT
for r in 1 2 3; do
  for c in 512 1024 1536 2048; do
    for ring in 32 8; do
      for a in $APPS; do $B/fgc_o1s0e1 $a $c 64 $(size_of $a) 3 30 $ring 8 16 | sed "s/^/$ring,/" >> $OUT; done
    done
  done
  echo "$(date +%T) times round $r done"
done
NCU=$CUDA/bin/ncu; P=results/prof_grow_$TAG; mkdir -p $P
M="gpu__time_duration.sum,smsp__inst_executed.sum,smsp__thread_inst_executed_per_inst_executed.ratio,smsp__cycles_active.avg,smsp__warps_active.avg.per_cycle_active,lts__t_requests.sum,lts__t_sectors_op_atom.sum,lts__t_sector_hit_rate.pct,dram__bytes.sum,dram__throughput.avg.pct_of_peak_sustained_elapsed,l1tex__t_sector_hit_rate.pct"
for s in long_scoreboard membar lg_throttle wait barrier; do M="$M,smsp__average_warps_issue_stalled_${s}_per_issue_active.ratio"; done
for cfg in "512 32" "2048 32" "1024 32" "512 8" "2048 8"; do
  set -- $cfg
  for a in $APPS; do
    f=$P/o1s0e1_${a}_$1_r$2
    timeout 900 $NCU --metrics $M --csv --page raw --launch-count 1 $B/fgc_o1s0e1 $a $1 64 $(size_of $a) 1 60 $2 8 16 > $f.csv 2> $f.err
    echo "$a,$1,$2,$?" >> $P/status.csv
  done
  echo "$(date +%T) ncu ctas=$1 ring=$2 done"
  grep -l "ERR_NVGPUCTRPERM" $P/*.csv $P/*.err 2>/dev/null | head -1 | grep -q . && { echo "NO COUNTER PERMISSION on this node"; break; }
done
echo ALL DONE
