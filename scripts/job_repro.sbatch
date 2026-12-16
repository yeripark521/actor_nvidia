#!/bin/bash
#SBATCH -p rg-nextgen-hpc --gres=gpu:a100:1 -c 8 --mem=32G -t 3:00:00
#SBATCH -o logs/repro_%x_%j.out
# Reproduction of the A100 results of 261211_REPORT.md with the same binaries (build/new3), on a different GPU or node.
#   sbatch -w <node> -J repro_<node> scripts/job_repro.sbatch      Output: results/a100_repro_<host>_*.csv
cd $SLURM_SUBMIT_DIR
export BIN=build/new3; H=$(hostname -s)
hostname; nvidia-smi --query-gpu=name,uuid,mig.mode.current --format=csv,noheader
[ $(ls $BIN | wc -l) = 36 ] || { echo BUILD MISSING; exit 1; }
# 1. 256 actors, all 36 designs, 9 apps, 3 reps
for a in hs ig rp ps pl ts bf pm tm; do scripts/sweep6.sh results/a100_repro_${H}_${a}_256.csv 4 3 10 '.' "$a"; echo "$(date +%T) $a 256 done"; done
scripts/commit_results.sh "Reproduction run on $H: 256 actors, all designs" results/a100_repro_${H}_*_256.csv
# 2. receive batch R = 1 and 8, eight representative designs, 256 / 4K / 32K actors
D='^(o1s0e1|o1s0e2|o1s1e1|o1s2e1|o2s0e1|o2s0e2|o3s0e1|o3s0e2)$'
for C in 4 64 512; do for R in 1 8; do
  for a in hs ig rp ps pl ts bf pm tm; do RT="32 $R 16" scripts/sweep6.sh results/a100_repro_${H}_R${R}_$((C*64))_$a.csv $C 2 10 "$D" "$a"; done
  echo "$(date +%T) R=$R $((C*64)) actors done"
done; done
scripts/commit_results.sh "Reproduction run on $H: receive batch" results/a100_repro_${H}_R*.csv
echo ALL DONE
