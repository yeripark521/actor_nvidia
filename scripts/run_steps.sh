#!/bin/bash
# Per-step time split (clock64, build with -DFGC_STEPS) for the 5 key designs x 6 apps. Usage: run_steps.sh <prefix> <ctas...>
# Output: results/<prefix>_steps.csv (cycles summed over threads) and results/<prefix>_steps_time.csv (wall ns of the same runs).
cd "$(dirname "$0")/.."
P=$1; shift
ST=results/${P}_steps.csv; TM=results/${P}_steps_time.csv
[ -s $ST ] || echo "gpu,design,app,actors,size,rep,loop,main,claim,publish,recv,handler,term,done" > $ST
[ -s $TM ] || echo "gpu,design,app,machine,actors,size,rep,status,ns" > $TM
GPU=$(nvidia-smi --query-gpu=name --format=csv,noheader | head -1 | tr ' ' '_')
size_of() { case $1 in hs|ig|rp) echo 256;; ps|pl|ts) echo 16;; esac; }
for C in "$@"; do for d in o1s0e1 o2s0e1 o3s0e1 o1s1e1 o1s2e1; do for app in hs ig rp ps pl ts; do
  EXTRA=""; [ $app = rp ] && [ $((C*64)) -ge 1024 ] && EXTRA="1024 8 16"
  ./${BIN:-build/steps}/fgc_$d $app $C 64 $(size_of $app) 2 10 $EXTRA | while IFS= read -r line; do
    case $line in STEPS,*) echo "$GPU,${line#STEPS,}" >> $ST ;; *) echo "$GPU,$line" >> $TM ;; esac
  done
done; done; done
echo "$(date +%T) steps done $*" >> results/${P}_steps.log
