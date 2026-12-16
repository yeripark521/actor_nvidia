#!/bin/bash
# Why does MPSC-warp beat MPSC-actor on the A100?  Interventions that change one thing:
#   base      o1s0e1 (one queue per actor)           ilv       same, warp's 32 rings interleaved (contiguous polled slots)
#   g<G>      MPSC-warp code path with receiver groups of G = 1..32 lanes      cta  o3s0e1 (64)
# Output: results/exp_group.csv (variant + the usual columns). Env: CTALIST, REPS.
cd "$(dirname "$0")/.."
OUT=results/exp_group.csv
[ -s $OUT ] || echo "variant,design,app,machine,actors,size,rep,status,ns" > $OUT
one() { # variant binary env ctas app size
  local ring=""; [ $5 = rp ] && ring="32 8 16"
  env $3 $2 $5 $4 64 $6 ${REPS:-3} 10 $ring | grep -v '^STEPS' | sed "s/^/$1,/" >> $OUT
}
for c in ${CTALIST:-64 512 4}; do
  for app in hs ig rp ps pl ts; do
    case $app in hs|ig|rp) sz=256;; *) sz=16;; esac
    one base build/fix/fgc_o1s0e1 X=1 $c $app $sz
    one ilv  build/ilv/fgc_o1s0e1   X=1 $c $app $sz
    for g in 0 1 2 3 4 5; do one g$((1<<g)) build/exp/fgc_o2s0e1 FGC_LG_GROUP=$g $c $app $sz; done
    one warp_plain build/fix/fgc_o2s0e1 X=1 $c $app $sz
    one cta  build/fix/fgc_o3s0e1 X=1 $c $app $sz
  done
  echo "$(date +%T) done ctas=$c"
done
echo EXP_WHY DONE
