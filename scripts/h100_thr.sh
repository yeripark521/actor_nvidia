#!/bin/bash
# Warp-vote drain (FGC_THR, see thr.sh) on one H100, all nine apps: o1s0e1 at R=1 and R=8 (default build) and the
# T16 build (-DFGC_THR=16) at R=8, back to back per (machine, app). 4K and 32K actors, mid input, 3 reps.
# Run inside an H100 allocation.
#   CUDA 13.4 (default): R1/R8 use bin_h100/fgc_o1s0e1 (the binary of the existing H100 data); output results/h100_thr.csv
#   CUDAV=13.5: R1/R8 and T16 are all rebuilt with 13.5;                                     output results/h100_thr_cu135.csv
cd "$(dirname "$0")/.."
CUDAV=${CUDAV:-13.4}; CUDA=/usr/local/cuda-$CUDAV; export PATH=$CUDA/bin:$PATH
hostname; nvidia-smi --query-gpu=name,driver_version,mig.mode.current --format=csv,noheader
[ -x $CUDA/bin/nvcc ] || { echo "NO CUDA $CUDAV on $(hostname)"; exit 1; }
nvcc --version | tail -1
NV="nvcc -O3 -std=c++17 -gencode arch=compute_90,code=sm_90 -DFGC_TOPO=1 -DFGC_SENDER=0 -DFGC_TERM=1"
if [ $CUDAV = 13.4 ]; then BD=bin_h100; BT=bin_h100_thr; OUT=${OUT:-results/h100_thr.csv}
else BD=bin_h100_cu${CUDAV/./}; BT=$BD; OUT=${OUT:-results/h100_thr_cu${CUDAV/./}.csv}; mkdir -p $BD; rm -f $BD/fgc_o1s0e1
  $NV -o $BD/fgc_o1s0e1 src/fgc_apps.cu 2>&1 | grep -iv warning; fi
mkdir -p $BT; rm -f $BT/t16
$NV -DFGC_THR=16 -o $BT/t16 src/fgc_apps.cu 2>&1 | grep -iv warning
for b in $BD/fgc_o1s0e1 $BT/t16; do [ -x $b ] || { echo "BUILD FAILED: $b"; exit 1; }; done
TMP=$(mktemp /tmp/h100_thr_XXXX.csv)
echo "variant,design,app,machine,actors,size,rep,status,ns" > $TMP
for c in 64 512; do
  for app in hs ig rp ps pl ts bf pm tm; do
    case $app in hs|ig|rp) sz=256;; *) sz=16;; esac
    for R in 1 8; do $BD/fgc_o1s0e1 $app $c 64 $sz 3 10 32 $R 16 | sed "s/^/R$R,/" >> $TMP; done
    $BT/t16 $app $c 64 $sz 3 10 32 8 16 | sed "s/^/T16,/" >> $TMP
  done
  echo "$(date +%T) done ctas=$c"
done
mv $TMP $OUT
scripts/commit_results.sh "H100 warp-vote drain (R1, R8, T16), 9 apps, 4K/32K actors, CUDA $CUDAV, $(hostname -s) job ${SLURM_JOB_ID:-?}" $OUT
echo "THR DONE -> $OUT"
