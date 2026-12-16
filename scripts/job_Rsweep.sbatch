#!/bin/bash
#SBATCH -p rg-nextgen-hpc --gres=gpu:a100:1 --exclude=frozone4 -c 8 --mem=64G -t 8:00:00 -J a100_Rsweep  # frozone4: MIG mode
#SBATCH -o logs/Rsweep_%j.out
# Receive batch R = 1, 2, 4, 8, 16: 18 MPSC counter designs, 9 apps, 3 sizes, 256 / 4K / 32K actors, one A100.
# Needs build/new3. Commits after each app. Output: results/a100_Rsweep_<app>_R<r>_<actors>.csv
cd $SLURM_SUBMIT_DIR
export BIN=build/new3
hostname; nvidia-smi --query-gpu=name,driver_version,mig.mode.current --format=csv
[ $(ls $BIN | wc -l) = 36 ] || { echo BUILD MISSING; exit 1; }
for APP in bf pm tm hs ig rp ps pl ts; do
  for C in 4 64 512; do for R in 1 2 4 8 16; do
    RT="32 $R 16" scripts/sweep6.sh results/a100_Rsweep_${APP}_R${R}_$((C*64)).csv $C 2 10 '^o[123]s[012]e[12]' "$APP"
  done; echo "$(date +%T) done $APP ctas=$C"; done
  scripts/commit_results.sh "A100 R sweep: $APP" results/a100_Rsweep_${APP}_*.csv
done
echo ALL DONE
