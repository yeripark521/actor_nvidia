#!/bin/bash
# One sbatch part of the driver-615.71.10 rerun (prefix h100d10) of h100_paper.sh. Refuses to run on another driver, so
# every h100d10 file comes from the same driver. Usage (sbatch --wrap): STAGES=... APPS=... TAG=... bash scripts/h100d10_job.sh
cd "$(dirname "$0")/.."
DRV=${DRV:-615.71.10}
d=$(nvidia-smi --query-gpu=driver_version --format=csv,noheader | head -1)
[ "$d" = "$DRV" ] || { echo "$(hostname -s): driver $d, not $DRV; nothing run"; exit 3; }
P=h100d10 exec bash scripts/h100_paper.sh
