#!/bin/bash
# Wait for job $1 to run, check CUDA init, then run smoke test on it.
J=$1; cd "$(dirname "$0")/.."
until [ "$(squeue -h -j $J -o %T)" != "PENDING" ]; do sleep 20; done
echo "job $J: $(squeue -h -j $J -o '%T %N')"
srun --jobid=$J --overlap bash -c 'hostname; nvidia-smi -L; ls /dev/nvidia-uvm 2>&1; cd '"$PWD"'; /usr/local/cuda-13.5/bin/nvcc -arch=sm_80 -o /tmp/cudatest_$$ scripts/cudatest.cu && /tmp/cudatest_$$' || exit 1
srun --jobid=$J --overlap $PWD/scripts/smoke.sh 5 > results/smoke_a100.csv 2>&1
echo "smoke done"; awk -F, '{print $7}' results/smoke_a100.csv | sort | uniq -c
