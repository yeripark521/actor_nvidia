#!/bin/bash
#SBATCH -p rg-nextgen-hpc --gres=gpu:a100:1 -c 8 --mem=64G -t 1:30:00 -J ring_l2
#SBATCH -o logs/ring_%j.out
# Is the extra slowdown at 131K actors due to the queue rings outgrowing the L2? Ring slots 4..128 at 32K and 131K
# actors (64-thread CTAs), mid input, R = 8, K = 16. Needs build/new3. Output: results/a100_ring.csv (slots first).
cd $SLURM_SUBMIT_DIR
hostname; nvidia-smi --query-gpu=name,mig.mode.current --format=csv,noheader
O=results/a100_ring.csv; echo "slots,design,app,machine,actors,size,rep,status,ns" > $O
for c in 512 2048; do
  for app in hs ps tm bf ig; do
    case $app in hs|ig) sz=256;; *) sz=16;; esac
    for q in 4 8 16 32 64 128; do for d in o1s0e1 o2s0e1; do
      build/new3/fgc_$d $app $c 64 $sz 3 20 $q 8 16 | sed "s/^/$q,/" >> $O
    done; done
  done
  echo "$(date +%T) done ctas=$c"
done
echo ALL DONE
