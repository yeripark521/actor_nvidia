#!/bin/bash
# Usage: sweep6.sh <out.csv> <ctas> <reps> <timeout_s> <design regex> [apps]
# Machine: <ctas> x 2 warps x 32 lanes (64-thread CTAs). Sizes and ring slots as in the SimX sweep (32; rp's
# REPLY ring holds every dart in flight, fgc_apps.cu). RP_RING overrides rp's ring size. Appends one CSV line per repetition.
OUT=$1; CTAS=$2; REPS=$3; TO=$4; RE=$5; APPS=${6:-"hs ig rp ps pl ts"}
cd "$(dirname "$0")/.."
GPU=$(nvidia-smi --query-gpu=name --format=csv,noheader | head -1 | tr ' ' '_')
[ -s "$OUT" ] || echo "gpu,design,app,machine,actors,size,rep,status,ns" > "$OUT"
# From 65536 actors on, graph apps use only the two smaller sizes (host-side graph generation for 8M+ rows takes minutes per run).
sizes_of() {
  local big=$((CTAS*64 >= 65536))
  case $1 in hs|ig|rp) echo 16,256,4096;; ps|pl|bf|pm|tm) [ $big = 1 ] && echo 4,16 || echo 4,16,64;; ts) [ $big = 1 ] && echo 4,16 || echo 4,16,256;; esac
}
for o in 1 2 3 0; do for s in 0 1 2; do for e in 1 2 0; do
  d=o${o}s${s}e${e}
  echo "$d" | grep -Eq "$RE" || continue
  for app in $APPS; do
    EXTRA=""; [ "$app" = rp ] && [ -n "$RP_RING" ] && EXTRA="$RP_RING 8 16"
    [ -n "$RT" ] && EXTRA="$RT"   # "ring R K" for every app
    ./${BIN:-build/main}/fgc_$d $app $CTAS 64 $(sizes_of $app) $REPS $TO $EXTRA | sed "s/^/$GPU,/" >> "$OUT"
  done
done; done; done
echo "$(date +%T) done ctas=$CTAS apps=$APPS re=$RE" >> "$OUT.log"
