#!/bin/bash
# Print registers / shared memory / occupancy of every design x app at <ctas> CTAs (default 2048 = 131K actors). No kernel runs
# beyond one tiny repetition. Usage: occ_check.sh [ctas]   (env BIN, default bin)
cd "$(dirname "$0")/.."
C=${1:-2048}; BIN=${BIN:-build/main}
for o in 1 2 3; do for s in 0 1 2; do for e in 1 2; do for app in hs ig rp ps pl ts; do
  EXTRA=""; [ $app = rp ] && EXTRA="1024 8 16"
  sz=4; case $app in hs|ig|rp) sz=16;; esac
  FGC_OCC=1 timeout 300 $BIN/fgc_o${o}s${s}e${e} $app $C 64 $sz 1 5 $EXTRA 2>&1 >/dev/null | grep '^occ'
done; done; done; done
