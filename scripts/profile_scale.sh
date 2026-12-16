#!/bin/bash
# Nsight Compute at larger scale: 5 key designs x 6 apps. Usage: profile_scale.sh <ctas> [outdir]   (64 CTAs = 4096 actors, 2048 = 131072)
cd "$(dirname "$0")/.."
C=${1:-64}; OUT=${2:-results/prof_scale}; mkdir -p $OUT
NCU=$(command -v ncu || ls /usr/local/cuda*/bin/ncu /opt/nvidia/nsight-compute/*/ncu 2>/dev/null | sort -V | tail -1)
[ -z "$NCU" ] && { echo "no ncu"; exit 1; }
STALLS="long_scoreboard short_scoreboard barrier membar lg_throttle no_instruction wait math_pipe_throttle mio_throttle drain selected dispatch_stall branch_resolving sleeping imc_miss tex_throttle misc not_selected"
M="gpu__time_duration.sum,smsp__inst_executed.sum,smsp__inst_issued.sum,smsp__thread_inst_executed_per_inst_executed.ratio,smsp__cycles_active.avg,lts__t_requests.sum,lts__t_sectors_op_atom.sum,lts__t_sectors_op_red.sum,lts__t_sector_hit_rate.pct,dram__bytes.sum,l1tex__t_sector_hit_rate.pct"
for s in $STALLS; do M="$M,smsp__average_warps_issue_stalled_${s}_per_issue_active.ratio"; done
size_of() { case $1 in hs|ig|rp) echo 256;; ps|pl|ts) echo 16;; esac; }
for d in o1s0e1 o2s0e1 o3s0e1 o1s1e1 o1s2e1; do for app in hs ig rp ps pl ts; do
  # rp with the group topologies hangs at 131K actors even with 1024-slot rings (see REPORT section 6)
  [ "$app" = rp ] && [ $((C*64)) -ge 131072 ] && [[ $d == o2* || $d == o3* ]] && continue
  EXTRA=""; [ "$app" = rp ] && EXTRA="1024 8 16"
  timeout 900 $NCU --metrics $M --csv --page raw --launch-count 1 ./build/main/fgc_$d $app $C 64 $(size_of $app) 1 30 $EXTRA > $OUT/${d}_${app}_${C}.csv 2> $OUT/${d}_${app}_${C}.err
  echo "$d,$app,$C,$?" >> $OUT/status.csv
done; done
echo "$(date +%T) done ctas=$C" >> $OUT/status.log
