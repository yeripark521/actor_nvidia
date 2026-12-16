#!/bin/bash
#SBATCH -p rg-nextgen-hpc --gres=gpu:a100:1 --exclude=frozone4 -c 8 --mem=64G -t 8:00:00  # frozone4: MIG mode
# One of the three new apps (bf, pm, tm; vortex-actor ab6de5998) on one A100, same matrix as the other six apps.
# Needs the 36 binaries in build/new3 (BIN=build/new3 scripts/build_all.sh). Results are committed when the app is done.
# Usage: APP=bf sbatch -J a100_bf -o logs/new3_bf_%j.out scripts/job_new3.sbatch   Output: results/a100_<app>_*.csv
cd $SLURM_SUBMIT_DIR
export BIN=build/new3
hostname; nvidia-smi --query-gpu=name,driver_version,mig.mode.current --format=csv
[ $(ls $BIN | wc -l) = 36 ] || { echo BUILD MISSING; exit 1; }
P=results/a100_$APP
S() { scripts/sweep6.sh "$@" "$APP"; echo "$(date +%T) done $1"; }
S ${P}_smoke.csv 4 1 5 '.'
S ${P}_256.csv 4 3 10 '.'
S ${P}_4096.csv 64 3 5 '^o[123]'
S ${P}_32768.csv 512 2 5 '^o[123]s[012]e[12]'
for C in 16 256 2048; do S ${P}_scale_$((C*64)).csv $C 2 10 '^o[123]s[012]e[12]'; done
# receive batch R = 1 (report section 4.7)
for C in 4 64 512; do RT="32 1 16" S ${P}_R1_$((C*64)).csv $C 3 10 '^o[123]s[012]e[12]'; done
echo "PASS=$(cat ${P}_*.csv | grep -c ,PASS,) FAIL=$(cat ${P}_*.csv | grep -c ,FAIL,) TIMEOUT=$(cat ${P}_*.csv | grep -c ,TIMEOUT,) NOT_CORESIDENT=$(cat ${P}_*.csv | grep -c ,NOT_CORESIDENT,)"
scripts/commit_results.sh "A100 results: $APP" ${P}_*.csv
echo ALL DONE
