#!/bin/bash
#SBATCH -A gts-ahayashi6 -q embers -p gpu-a100 --gres=gpu:a100:1 -c 8 --mem=64G -t 1:00:00 -J grow_phx
#SBATCH -o logs/grow_phx_%x_%j.out
# Why does the best overall design (o1s0e1, mid inputs) take 4.9x longer at 131K than at 32K actors on the A100, but 2.8x on the
# H100? Phoenix version of scripts/job_grow.sbatch (CRNCH nodes refused the hardware counters).
#   MODE=ncu   : counter-permission check first, then Nsight Compute at 512 and 2048 CTAs (32K, 131K actors), 32-slot rings,
#                and 8-slot rings for hs, ps, tm, bf; plus registers per thread and occupancy limits of the build.
#   MODE=times : wall time at 512, 1024, 1536, 2048 CTAs (32K..131K actors), 9 apps, 2 rounds x 3 reps, order shuffled.
# Submit: sbatch -J grow_ncu --export=ALL,MODE=ncu scripts/job_grow_phx.sbatch ; sbatch -J grow_times --export=ALL,MODE=times ...
cd $SLURM_SUBMIT_DIR
CUDA=/usr/local/pace-apps/spack/packages/linux-rhel9-x86_64_v3/gcc-12.3.0/cuda-12.6.1-fgbhrk26npivybjj65zswagcf4zv6p2n
export PATH=$CUDA/bin:$PATH
hostname; nvidia-smi --query-gpu=name,driver_version,memory.total,mig.mode.current,clocks.max.sm --format=csv,noheader
B=build/grow_phx_$SLURM_JOB_ID; mkdir -p $B
nvcc -O3 -std=c++17 -gencode arch=compute_80,code=sm_80 -Xptxas -v -DFGC_TOPO=1 -DFGC_SENDER=0 -DFGC_TERM=1 \
  -o $B/fgc_o1s0e1 src/fgc_apps.cu 2> $B/ptxas.txt || { cat $B/ptxas.txt; exit 1; }
grep -E 'registers|Compiling entry' $B/ptxas.txt | head -20
APPS="hs ig rp ps pl ts bf pm tm"
size_of() { case $1 in hs|ig|rp) echo 256;; *) echo 16;; esac; }
TAG=a100phx_$SLURM_JOB_ID
if [ "$MODE" = times ]; then
  OUT=results/grow_$TAG.csv
  echo "round,ring,design,app,machine,actors,size,rep,status,ns" > $OUT
  for r in 1 2; do
    for job in $(for c in 512 1024 1536 2048; do for a in $APPS; do echo $c:$a; done; done | shuf); do
      IFS=: read c a <<< "$job"
      $B/fgc_o1s0e1 $a $c 64 $(size_of $a) 3 60 32 8 16 | sed "s/^/$r,32,/" >> $OUT
    done
    echo "$(date +%T) times round $r done"
  done
elif [ "$MODE" = ncu ]; then
  P=results/prof_grow_$TAG; mkdir -p $P; cp $B/ptxas.txt $P/
  M="gpu__time_duration.sum,smsp__inst_executed.sum,smsp__thread_inst_executed_per_inst_executed.ratio,smsp__cycles_active.avg,smsp__warps_active.avg.per_cycle_active,sm__warps_active.avg.pct_of_peak_sustained_active,launch__registers_per_thread,launch__occupancy_limit_registers,launch__occupancy_limit_warps,launch__occupancy_limit_shared_mem,launch__occupancy_limit_blocks,sm__maximum_warps_per_active_cycle_pct,lts__t_requests.sum,lts__t_sectors_op_atom.sum,lts__t_sectors_op_red.sum,lts__t_sector_hit_rate.pct,dram__bytes.sum,dram__throughput.avg.pct_of_peak_sustained_elapsed,lts__throughput.avg.pct_of_peak_sustained_elapsed,l1tex__t_sector_hit_rate.pct,smsp__issue_active.avg.pct_of_peak_sustained_active"
  for s in long_scoreboard membar lg_throttle wait barrier no_instruction math_pipe_throttle short_scoreboard; do M="$M,smsp__average_warps_issue_stalled_${s}_per_issue_active.ratio"; done
  run() { f=$P/o1s0e1_$1_$2_r$3; timeout 600 ncu --metrics $M --csv --page raw --launch-count 1 $B/fgc_o1s0e1 $1 $2 64 $(size_of $1) 1 120 $3 8 16 > $f.csv 2> $f.err; echo "$1,$2,$3,$?" >> $P/status.csv; }
  run hs 512 32
  if grep -q ERR_NVGPUCTRPERM $P/o1s0e1_hs_512_r32.*; then echo "NO COUNTER PERMISSION on this node"; exit 2; fi
  echo "$(date +%T) counters OK"
  for a in $APPS; do [ $a = hs ] || run $a 512 32; run $a 2048 32; done; echo "$(date +%T) ring 32 done"
  for a in hs ps tm bf; do run $a 512 8; run $a 2048 8; done; echo "$(date +%T) ring 8 done"
fi
echo ALL DONE
