#!/bin/bash
#SBATCH -p rg-nextgen-hpc --gres=gpu:a100:1 --exclude=frozone4 -c 4 --mem=8G -t 0:15:00 -J lanes_static
#SBATCH -o results/lanes_static_%j.out
# SASS with source line and inline stack (nvdisasm -gi) of the tagged build; no GPU counters needed.
cd $SLURM_SUBMIT_DIR
C=/usr/local/cuda-13.4/bin; mkdir -p results/lanes/static
for d in o1s0e1 o2s0e1 o1s1e1; do
  T=$(mktemp -d); (cd $T && $C/cuobjdump -xelf all $SLURM_SUBMIT_DIR/bin_lanes/fgc_$d > /dev/null 2>&1; $C/nvdisasm -gi -c *.sm_80.cubin > $SLURM_SUBMIT_DIR/results/lanes/static/$d.gi.sass 2>&1); rm -rf $T
done
ls -la results/lanes/static; cp -r lanes/src results/lanes/static/src_tagged
