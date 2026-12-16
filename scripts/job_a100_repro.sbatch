#!/bin/bash
#SBATCH -p rg-nextgen-hpc --gres=gpu:a100:1 -c 8 --mem=64G -t 6:00:00 -J a100_repro
#SBATCH -o logs/repro_%j.out
# Is the 131K / 32K aggregation result a property of the node, the CUDA version, or the register cap?
# On whatever A100 node this lands: build {13.4 default, 13.5 default, 13.5 capped} and run them alternately, two rounds.
cd $SLURM_SUBMIT_DIR
H=$(hostname -s)
build() { NVCC=/usr/local/cuda-$1/bin/nvcc JOBS=8 ARCHS=80 BIN=build/${H}_$2 EXTRA_FLAGS=$3 scripts/build_all.sh | tail -2; }
V=""
[ -x /usr/local/cuda-13.4/bin/nvcc ] && { build 13.4 c134 ""; V="c134"; }
[ -x /usr/local/cuda-13.5/bin/nvcc ] && { build 13.5 c135 ""; build 13.5 c135rr48 -maxrregcount=48; V="$V c135 c135rr48"; }
{ hostname; nvidia-smi --query-gpu=name,driver_version,persistence_mode --format=csv; } > results/repro_${H}_env.txt
for r in 1 2; do for c in 2048 512; do for v in $V; do
  BIN=build/${H}_$v scripts/sweep6.sh results/repro_${H}_${v}_r${r}_$((c*64)).csv $c 3 10 '^(o1s0e1|o1s1e1|o2s0e1)$'
done; echo "$(date +%T) done round $r ctas $c"; done; done
echo REPRO DONE
