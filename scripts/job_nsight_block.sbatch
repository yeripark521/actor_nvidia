#!/bin/bash
#SBATCH -p rg-nextgen-hpc --gres=gpu:a100:1 -c 8 --mem=32G -t 4:00:00 -J a100_nsight_block
#SBATCH -o results/nsight_block_%j.out
# One long allocation for everything that needs Nsight Compute counters on an A100: first the bf/pm/tm profiles,
# then the per-step active lanes. Submit with -w <node> (and -p rg-violet for violet2). First-wins locks inside the
# two scripts make a second copy of this job exit harmlessly.
cd $SLURM_SUBMIT_DIR
bash scripts/job_prof_new3.sbatch
bash scripts/job_lanes.sbatch
