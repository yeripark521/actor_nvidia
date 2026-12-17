#!/bin/bash
#SBATCH -A gts-ahayashi6 -q embers -p gpu-a100 --gres=gpu:a100:1 -c 8 --mem=64G -t 1:00:00 -J bestR_phx
#SBATCH -o logs/bestR_phx_%j.out
# Why does the A100 "each topology at its best R" ratio (per-warp or per-CTA over per-actor) span 1.07-1.62 across
# 256/4K/32K actors when the reruns on frozone2/4 and the H100 stay near 1.4?
# o1s0e1, o2s0e1, o3s0e1 x R = 1, 8 x 9 apps (large input) x 256 / 4K / 32K actors. Several rounds, order shuffled
# in each round, so a slow period of the node hits random cells instead of one R or one design.
# Output: results/a100phx_bestR_<jobid>.csv (round, R, sm clock and temperature before each run added).
cd $SLURM_SUBMIT_DIR
export PATH=/usr/local/pace-apps/spack/packages/linux-rhel9-x86_64_v3/gcc-12.3.0/cuda-12.6.1-fgbhrk26npivybjj65zswagcf4zv6p2n/bin:$PATH; nvcc --version | tail -1
hostname; nvidia-smi --query-gpu=name,driver_version,mig.mode.current,clocks.max.sm,power.limit --format=csv
BIN=build/bestR_phx; mkdir -p $BIN
for d in "1 0 1" "2 0 1" "3 0 1"; do set -- $d
  nvcc -O3 -std=c++17 -gencode arch=compute_80,code=sm_80 -DFGC_TOPO=$1 -DFGC_SENDER=$2 -DFGC_TERM=$3 \
    -o $BIN/fgc_o$1s$2e$3 src/fgc_apps.cu 2>&1 | grep -vi warning | head -5 &
done; wait
[ $(ls $BIN | wc -l) = 3 ] || { echo BUILD FAILED; exit 1; }
OUT=results/a100phx_bestR_${SLURM_JOB_ID}.csv
echo "gpu,host,round,R,sm_mhz,temp_c,design,app,machine,actors,size,rep,status,ns" > $OUT
GPU=$(nvidia-smi --query-gpu=name --format=csv,noheader | head -1 | tr ' ' '_')
declare -A LARGE=([hs]=4096 [ig]=4096 [rp]=4096 [ts]=256 [ps]=64 [pl]=64 [bf]=64 [pm]=64 [tm]=64)
for round in 1 2 3 4; do
  for job in $(for c in 4 64 512; do for a in hs ps tm ig pl pm rp ts bf; do for d in o1s0e1 o2s0e1 o3s0e1; do for r in 1 8; do
                 echo $c:$a:$d:$r; done; done; done; done | shuf); do
    IFS=: read c a d r <<< "$job"
    q=$(nvidia-smi --query-gpu=clocks.sm,temperature.gpu --format=csv,noheader,nounits | head -1 | tr -d ' ')
    ./$BIN/fgc_$d $a $c 64 ${LARGE[$a]} 2 60 32 $r 16 | sed "s/^/$GPU,$(hostname -s),$round,$r,$q,/" >> $OUT
  done
  echo "$(date +%T) round $round done"
done
echo ALL DONE
