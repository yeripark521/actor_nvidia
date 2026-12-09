#!/bin/bash
# Smoke test: every design on hs/ig/rp at 256 actors. Usage: scripts/smoke.sh [timeout_s]
cd "$(dirname "$0")/.."; T=${1:-5}
for b in bin/fgc_o*; do for app in hs ig rp; do
  timeout $((T+20)) $b $app 4 64 16 1 $T 2>&1 | tail -1
done; done
