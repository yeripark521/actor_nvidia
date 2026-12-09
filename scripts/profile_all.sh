#!/bin/bash
# Nsight Compute + Nsight Systems on every design x app (256 actors = 4 CTAs x 64 threads, smallest SimX size, 1 repetition).
# Output: results/prof/ncu/<design>_<app>.csv, results/prof/nsys/<design>_<app>.{nsys-rep,txt}; results/prof/status.csv
cd "$(dirname "$0")/.."
find_tool() { command -v "$1" || ls /usr/local/cuda*/bin/$1 /usr/local/cuda*/nsight-*/$1 /usr/local/cuda*/nsight-*/*/$1 /opt/nvidia/nsight-*/$1 /opt/nvidia/nsight-*/*/$1 /opt/nvidia/nsight-*/*/*/$1 2>/dev/null | sort -V | tail -1; }
NCU=$(find_tool ncu); NSYS=$(find_tool nsys)
echo "ncu=$NCU nsys=$NSYS"
mkdir -p results/prof/ncu results/prof/nsys; ST=results/prof/status.csv; echo "tool,design,app,rc" > $ST
size_of() { case $1 in hs|ig|rp) echo 256;; ps|pl|ts) echo 16;; esac; }
STALLS="long_scoreboard short_scoreboard barrier membar lg_throttle no_instruction wait math_pipe_throttle mio_throttle drain selected dispatch_stall branch_resolving sleeping imc_miss tex_throttle misc not_selected"
M="gpu__time_duration.sum,smsp__inst_executed.sum,smsp__inst_issued.sum,smsp__thread_inst_executed_per_inst_executed.ratio,smsp__cycles_active.avg,lts__t_requests.sum,lts__t_sectors_op_atom.sum,lts__t_sectors_op_red.sum,lts__t_sector_hit_rate.pct,dram__bytes.sum,l1tex__t_sector_hit_rate.pct"
for s in $STALLS; do M="$M,smsp__average_warps_issue_stalled_${s}_per_issue_active.ratio"; done
MODE=metrics
if [ -n "$NCU" ]; then
  # permission / metric-name probe
  if ! $NCU --metrics $M --csv --page raw ./bin/fgc_o1s0e1 hs 4 64 16 1 10 > results/prof/ncu_probe.txt 2>&1; then
    echo "ncu metric probe failed; falling back to sections"; head -20 results/prof/ncu_probe.txt; MODE=sections
  fi
fi
for b in bin/fgc_o*; do d=${b#bin/fgc_}; for app in hs ig rp ps pl ts; do
  sz=$(size_of $app)
  if [ -n "$NCU" ]; then
    if [ "$MODE" = metrics ]; then
      $NCU --metrics $M --csv --page raw --launch-count 1 $b $app 4 64 $sz 1 10 > results/prof/ncu/${d}_$app.csv 2> results/prof/ncu/${d}_$app.err
    else
      $NCU --section SpeedOfLight --section WarpStateStats --section InstructionStats --section MemoryWorkloadAnalysis --csv --launch-count 1 $b $app 4 64 $sz 1 10 > results/prof/ncu/${d}_$app.csv 2> results/prof/ncu/${d}_$app.err
    fi
    echo "ncu,$d,$app,$?" >> $ST
  fi
  if [ -n "$NSYS" ]; then
    $NSYS profile -o results/prof/nsys/${d}_$app --force-overwrite true -t cuda,nvtx,osrt --stats=true $b $app 4 64 $sz 1 10 > results/prof/nsys/${d}_$app.txt 2>&1
    echo "nsys,$d,$app,$?" >> $ST
  fi
done; done
echo "$(date +%T) profile done" >> results/prof/status.log
