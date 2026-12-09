#!/bin/bash
# Usage: sweep6.sh <out.csv> <ctas> <reps> <timeout_s> <design regex> [apps]
# Machine: <ctas> x 2 warps x 32 lanes (64-thread CTAs). Sizes as in the SimX sweep; rp uses 1024-slot rings from 1K actors on
# (group topologies deadlock with the default 32). Appends one CSV line per repetition.
OUT=$1; CTAS=$2; REPS=$3; TO=$4; RE=$5; APPS=${6:-"hs ig rp ps pl ts"}
cd "$(dirname "$0")/.."
GPU=$(nvidia-smi --query-gpu=name --format=csv,noheader | head -1 | tr ' ' '_')
[ -s "$OUT" ] || echo "gpu,design,app,machine,actors,size,rep,status,ns" > "$OUT"
sizes_of() { case $1 in hs|ig|rp) echo 16,256,4096;; ps|pl) echo 4,16,64;; ts) echo 4,16,256;; esac; }
for o in 1 2 3 0; do for s in 0 1 2; do for e in 1 2 0; do
  d=o${o}s${s}e${e}
  echo "$d" | grep -Eq "$RE" || continue
  for app in $APPS; do
    EXTRA=""; [ "$app" = rp ] && [ $((CTAS*64)) -ge 1024 ] && EXTRA="1024 8 16"
    ./bin/fgc_$d $app $CTAS 64 $(sizes_of $app) $REPS $TO $EXTRA | sed "s/^/$GPU,/" >> "$OUT"
  done
done; done; done
echo "$(date +%T) done ctas=$CTAS apps=$APPS re=$RE" >> "$OUT.log"
