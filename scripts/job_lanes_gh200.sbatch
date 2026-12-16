#!/bin/bash
#SBATCH -p rg-nextgen-hpc --gres=gpu:H200:1 -c 16 --mem=64G -t 3:00:00 -J gh200_lanes
#SBATCH -o logs/lanes_gh200_%j.out
# Active lanes per warp instruction in each runtime step (the SimX steps.csv definition: lanes / instructions of the
# instructions mapped to a "// @step" region), measured with Nsight Compute per-instruction counters. 256 actors, large input.
# GH200 variant of job_lanes.sbatch (sm_90; counters are allowed on rg-uwing).
cd $SLURM_SUBMIT_DIR
hostname; nvidia-smi --query-gpu=name,mig.mode.current --format=csv,noheader
NVCC=$(ls -d /usr/local/cuda-1[23].* /usr/local/cuda 2>/dev/null | sort -V | tail -1)/bin/nvcc
CUDABIN=$(dirname $NVCC); NCU=$(command -v ncu || ls $CUDABIN/ncu | head -1); echo "NVCC=$NVCC NCU=$NCU"
[ $(ls build/lanes_gh200 2>/dev/null | wc -l) = 14 ] || ARCH=90 OUT=build/lanes_gh200 lanes/build.sh $NVCC
# correctness of the tagged build first
for d in o1s0e1 o2s0e1 o1s1e1; do for a in hs ig rp ps pl ts bf pm tm; do
  ./build/lanes_gh200/fgc_$d $a 4 64 16 1 10 | grep -v ',PASS,' ; done; done
if $NCU --metrics smsp__inst_executed.sum ./build/lanes_gh200/fgc_o1s0e1 hs 4 64 16 1 10 2>&1 | grep -q ERR_NVGPUCTRPERM; then echo "NO COUNTER PERMISSION on $(hostname)"; exit 1; fi
mkdir results/lanes_gh200.lock 2>/dev/null || { echo "another job is measuring"; exit 0; }
O=results/lanes_gh200; mkdir -p $O/raw
cp -r lanes/src $O/src_tagged
size_of() { case $1 in hs|ig|rp) echo 4096;; ts) echo 256;; *) echo 64;; esac; }
for d in o1s0e1 o2s0e1 o3s0e1 o1s1e1 o1s2e1 o0s0e1 o0s1e1 o0s2e1 o2s1e1 o2s2e1 o3s1e1 o3s2e1 o1s0e0 o1s0e2; do
  if [ ! -f $O/raw/$d.gi.sass ]; then   # SASS with source line and inline stack, per instruction (offsets as in the Nsight source page)
    T=$(mktemp -d); (cd $T && $CUDABIN/cuobjdump -xelf all $SLURM_SUBMIT_DIR/build/lanes_gh200/fgc_$d > /dev/null 2>&1; $CUDABIN/nvdisasm -gi -c *.sm_90.cubin > $SLURM_SUBMIT_DIR/$O/raw/$d.gi.sass 2>&1); rm -rf $T
  fi
  for a in hs ig rp ps pl ts bf pm tm; do
    R=$O/raw/${d}_$a
    $NCU --section SourceCounters --section InstructionStats -k regex:^k_ --launch-count 1 -f -o $R build/lanes_gh200/fgc_$d $a 4 64 $(size_of $a) 1 30 > $R.run 2>&1
    $NCU -i $R.ncu-rep --page source --csv --print-source sass > $R.sass.csv 2> $R.err
    $NCU -i $R.ncu-rep --page raw --csv > $R.raw.csv 2>> $R.err
    rm -f $R.ncu-rep
  done
  echo "$(date +%T) $d done"
  scripts/commit_results.sh "GH200 per-instruction counters: $d" $O
done
echo ALL DONE
