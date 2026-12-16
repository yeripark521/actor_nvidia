#!/bin/bash
#SBATCH -p rg-nextgen-hpc --gres=gpu:H200:1 -c 16 --mem=64G -t 8:00:00 -J gh200_new3
#SBATCH -o logs/new3_gh200_%j.out
# bf, pm, tm on a GH200 (the CRNCH "H200" nodes), same matrix as job_new3.sbatch. Builds sm_90 into build/new3_gh200
# and commits the results of each app when that app is done. Output: results/h200b_<app>_*.csv
cd $SLURM_SUBMIT_DIR
export BIN=build/new3_gh200
hostname; nvidia-smi --query-gpu=name,driver_version --format=csv
CUDA=$(ls -d /usr/local/cuda-1[23].* 2>/dev/null | sort -V | tail -1)
NVCC=$CUDA/bin/nvcc JOBS=16 ARCHS=90 scripts/build_all.sh | tail -3
[ $(ls $BIN | wc -l) = 36 ] || { echo BUILD INCOMPLETE; exit 1; }
for APP in bf pm tm; do
  P=results/h200b_$APP
  S() { scripts/sweep6.sh "$@" "$APP"; echo "$(date +%T) done $1"; }
  S ${P}_smoke.csv 4 1 5 '.'
  S ${P}_256.csv 4 3 10 '.'
  S ${P}_4096.csv 64 3 5 '^o[123]'
  S ${P}_32768.csv 512 2 5 '^o[123]s[012]e[12]'
  for C in 16 256 2048; do S ${P}_scale_$((C*64)).csv $C 2 10 '^o[123]s[012]e[12]'; done
  for C in 4 64 512; do RT="32 1 16" S ${P}_R1_$((C*64)).csv $C 3 10 '^o[123]s[012]e[12]'; done
  scripts/commit_results.sh "GH200 results: $APP" ${P}_*.csv
done
echo ALL DONE
