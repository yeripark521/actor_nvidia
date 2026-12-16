#!/bin/bash
# rp hang with the default 32-slot rings: which receiver-group sizes hang, and is it a deadlock? Dumps every actor's state at the
# timeout (results/hang/*.bin, read by scripts/waitfor.py). 10 s and 60 s timeouts tell a deadlock from a slow run.
cd "$(dirname "$0")/.."
mkdir -p results/hang
OUT=results/exp_hang.csv
[ -s $OUT ] || echo "variant,timeout_s,design,app,machine,actors,size,rep,status,ns" > $OUT
one() { # variant binary lg_group ctas l ring timeout
  local tag=$1_c$4_l$5_q$6_t$7
  env FGC_LG_GROUP=$3 FGC_DUMP=results/hang/$tag.bin $2 rp $4 64 $5 1 $7 $6 8 16 | sed "s/^/$1,$7,/" >> $OUT
}
for l in 256 512 4096; do
  for g in 0 1 2 3 4 5; do one g$((1<<g)) build/exp/fgc_o2s0e1 $g 64 $l 32 10; done
  one actor build/exp/fgc_o1s0e1 5 64 $l 32 10
  one cta   build/exp/fgc_o3s0e1 5 64 $l 32 10
done
one g32 build/exp/fgc_o2s0e1 5 64 4096 32 60
one g32 build/exp/fgc_o2s0e1 5 16 4096 32 10
one g32 build/exp/fgc_o2s0e1 5 2048 4096 1024 10
echo HANG DONE
