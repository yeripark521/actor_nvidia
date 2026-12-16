#!/bin/bash
# Re-export the per-instruction counters from the saved .ncu-repz files (the job scripts looked for .ncu-rep, so the
# .sass.csv / .raw.csv files held only an error message). Needs ncu, no GPU counters. Usage: export_lanes.sh results/lanes ...
cd "$(dirname "$0")/.."
NCU=$(command -v ncu || ls /usr/local/cuda*/bin/ncu | sort -V | tail -1); echo "NCU=$NCU"
for d in "$@"; do
  ls $d/raw/*.ncu-repz | xargs -P 8 -I{} sh -c 'f={}; R=${f%.ncu-repz}
    '"$NCU"' -i $f --page source --csv --print-source sass > $R.sass.csv 2> $R.err
    '"$NCU"' -i $f --page raw --csv > $R.raw.csv 2>> $R.err'
  echo "$d exported; bad=$(grep -l 'Could not open\|ERROR' $d/raw/*.sass.csv | wc -l)"
done
