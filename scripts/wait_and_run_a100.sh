#!/bin/bash
# Usage: wait_and_run_a100.sh <jobid>. Wait for the Slurm job, check CUDA, rebuild sm_80 binaries (stop if any fail), run scripts/run_a100.sh.
J=$1; cd "$(dirname "$0")/.."; W=$PWD
# proceed only on an explicit RUNNING (an empty answer is a transient Slurm timeout, not a state change)
while :; do
  st=$(squeue -h -j $J -o %T 2>/dev/null)
  [ "$st" = RUNNING ] && break
  if [ -z "$st" ] && ! sacct -j $J -n -o State 2>/dev/null | grep -qE "PENDING|RUNNING"; then
    sleep 60; st2=$(squeue -h -j $J -o %T 2>/dev/null); [ -z "$st2" ] && { echo "job $J is gone"; exit 1; }
  fi
  sleep 20
done
echo "job $J: $(squeue -h -j $J -o '%T %N')"
CUDA=$(srun --jobid=$J --overlap bash -c 'ls -d /usr/local/cuda-13.* | sort -V | tail -1')
echo "CUDA=$CUDA"
srun --jobid=$J --overlap bash -c "hostname; ls /dev/nvidia-uvm; $CUDA/bin/nvcc -arch=sm_80 -o /tmp/cudatest_a100 $W/scripts/cudatest.cu && /tmp/cudatest_a100; ls $CUDA/bin | grep -E 'ncu|nsys'; ls -d /opt/nvidia/nsight* 2>&1" || { echo "CUDA CHECK FAILED"; exit 1; }
rm -rf build/main
srun --jobid=$J --overlap env NVCC=$CUDA/bin/nvcc JOBS=8 ARCHS=80 $W/scripts/build_all.sh 2>&1 | tee results/build_a100.log | tail -40
n=$(srun --jobid=$J --overlap bash -c "ls $W/build/main 2>/dev/null | wc -l")
if [ "$n" != 36 ]; then echo "BUILD INCOMPLETE ($n/36 binaries); see results/build_a100.log. Allocation kept, pipeline stopped."; exit 1; fi
echo "build done $(date +%T)"
srun --jobid=$J --overlap $W/scripts/run_a100.sh
echo "run done $(date +%T)"
