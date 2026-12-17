#!/bin/bash
# The A100 paper experiments (exp_report/261211_REPORT.md) on one H100, PACE Phoenix. Run inside a GPU allocation:
#   srun --jobid=<id> --overlap bash scripts/h100_paper.sh
# Resumable: each (stage, app) writes to a temp file, moves it into results/ when complete, commits it and the
# regenerated tables (exp_report/h100_tables.md), and leaves a marker in results/.h100_done/. A rerun skips finished parts.
# Parallel use: several runs in one multi-GPU allocation, one GPU each, disjoint STAGES/APPS, distinct TAG:
#   CUDA_VISIBLE_DEVICES=1 TAG=1 STAGES=rsweep APPS="bf pm tm hs" srun --jobid=<id> --overlap bash scripts/h100_paper.sh
# Stages: s256 (IV-A, 36 designs x 3 sizes x 3 reps) | gap (64 actors, CTA shapes, extra R, step split) |
#         prof (Nsight Compute + Nsight Systems, 36 designs, 256 actors, mid input) | rsweep (R = 1..16, 256/4K/32K) |
#         scale (bf/pm/tm appendix: 1K, 16K, 131K actors)
cd "$(dirname "$0")/.."
CUDA=/usr/local/cuda-13.4; export PATH=$CUDA/bin:$PATH
P=${P:-h100}; DONE=results/.${P}_done; TMP=/tmp/${P}_paper_${USER}_${TAG:-0}; mkdir -p $DONE $TMP   # P: result-file prefix; P=h100d10 reruns without touching the h100_* files
STAGES=${STAGES:-"s256 gap prof rsweep scale"}
APPS=${APPS:-"bf pm tm hs ig rp ps pl ts"}
hostname; echo "CUDA_VISIBLE_DEVICES=$CUDA_VISIBLE_DEVICES STAGES=$STAGES APPS=$APPS"; nvidia-smi --query-gpu=name,driver_version,mig.mode.current --format=csv,noheader
GPU=$(nvidia-smi --query-gpu=name --format=csv,noheader | head -1 | tr ' ' '_')

for b in bin_h100 bin_h100_steps; do
  [ "$(ls $b 2>/dev/null | wc -l)" = 36 ] && continue
  F=""; [ $b = bin_h100_steps ] && F=-DFGC_STEPS
  NVCC=$CUDA/bin/nvcc JOBS=8 ARCHS=90 BIN=$b EXTRA_FLAGS=$F scripts/build_all.sh | tail -1
  [ "$(ls $b | wc -l)" = 36 ] || { echo "BUILD FAILED: $b"; exit 1; }
done
export BIN=bin_h100

tables() { GPUP=$P PROFDIR=${P}_prof python3 scripts/paper.py > exp_report/${P}_tables.md 2> $TMP/tables.err || tail -3 $TMP/tables.err; }
finish() {  # finish <marker> <message> <files...>: tables, commit, marker
  local m=$1 msg=$2; shift 2
  tables; scripts/commit_results.sh "H100 ($P) $msg" "$@" exp_report/${P}_tables.md && touch $DONE/$m
}
done_() { [ -e $DONE/$1 ]; }
sizes() { case $1 in hs|ig|rp) echo 16,256,4096;; ps|pl|bf|pm|tm) echo 4,16,64;; ts) echo 4,16,256;; esac; }
large() { case $1 in hs|ig|rp) echo 4096;; ts) echo 256;; *) echo 64;; esac; }
H="gpu,design,app,machine,actors,size,rep,status,ns"
run() { local o=$1 d=$2 a=$3; shift 3; [ -s $o ] || echo $H > $o; ./$BIN/fgc_$d $a "$1" "$2" "$3" "$4" 10 "${@:5}" | sed "s/^/$GPU,/" >> $o; }
ALL=$(for o in 0 1 2 3; do for s in 0 1 2; do for e in 0 1 2; do echo o${o}s${s}e${e}; done; done; done)
STEPD="$(for o in 0 1 2 3; do for s in 0 1 2; do echo o${o}s${s}e1; done; done) o1s0e0 o1s0e2"

for ST in $STAGES; do case $ST in
s256) for a in $APPS; do done_ s256_$a && continue
  T=$TMP/${P}_paper_${a}_256.csv; rm -f $T
  scripts/sweep6.sh $T 4 3 10 '.' "$a"; mv $T results/
  finish s256_$a "256 actors, all designs: $a" results/${P}_paper_${a}_256.csv
done ;;
gap) for a in $APPS; do done_ gap_$a && continue
  rm -f $TMP/${P}_paper_${a}_*; Q=$TMP/${P}_paper_$a
  for d in $ALL; do run ${Q}_64.csv $d $a 1 64 $(sizes $a) 2; done
  for shape in "8 32" "2 128" "1 256" "2 32"; do for d in $ALL; do run ${Q}_shape.csv $d $a $shape $(large $a) 2; done; done
  for R in 1 2 4 8 16; do for d in o0s2e1 o1s0e0 o1s1e0 o1s2e0; do run ${Q}_Rx$R.csv $d $a 4 64 $(sizes $a) 2 32 $R 16; done; done
  S=${Q}_steps.csv; echo "gpu,design,app,actors,size,rep,loop,main,claim,publish,recv,handler,term,done" > $S; TM=${Q}_steps_time.csv; echo $H > $TM
  for d in $STEPD; do
    ./bin_h100_steps/fgc_$d $a 4 64 $(large $a) 2 20 | while IFS= read -r line; do
      case $line in STEPS,*) echo "$GPU,${line#STEPS,}" >> $S ;; *) echo "$GPU,$line" >> $TM ;; esac
    done
  done
  mv ${Q}_* results/
  finish gap_$a "64 actors, shapes, extra R, step split: $a" results/${P}_paper_${a}_*.csv
done ;;
prof)
  if ncu --metrics smsp__inst_executed.sum ./$BIN/fgc_o1s0e1 hs 4 64 16 1 10 2>&1 | grep -q ERR_NVGPUCTRPERM; then
    echo "NO COUNTER PERMISSION on $(hostname): Nsight Compute skipped, Nsight Systems only"; NONCU=1; fi
  for a in $APPS; do done_ prof_$a && continue
    PROF=$TMP/prof_$a; rm -rf $PROF
    PROF=$PROF APPS=$a scripts/profile_all.sh > $TMP/prof_$a.out 2>&1
    mkdir -p results/${P}_prof/ncu results/${P}_prof/nsys
    [ -z "$NONCU" ] && cp $PROF/ncu/*.csv results/${P}_prof/ncu/
    cp $PROF/nsys/*.txt results/${P}_prof/nsys/; cp $PROF/status.csv results/${P}_prof/status_$a.csv
    mkdir -p $TMP/nsys_rep; mv $PROF/nsys/*.nsys-rep $TMP/nsys_rep/ 2>/dev/null   # reports are large and gitignored
    finish prof_$a "Nsight profiles: $a" results/${P}_prof
  done ;;
rsweep) for a in $APPS; do done_ rsweep_$a && continue
  rm -f $TMP/${P}_Rsweep_${a}_*
  for C in 4 64 512; do for R in 1 2 4 8 16; do
    RT="32 $R 16" scripts/sweep6.sh $TMP/${P}_Rsweep_${a}_R${R}_$((C*64)).csv $C 2 10 '^o[123]s[012]e[12]' "$a"
  done; done
  mv $TMP/${P}_Rsweep_${a}_* results/
  finish rsweep_$a "R sweep: $a" results/${P}_Rsweep_${a}_*.csv
done ;;
scale) for a in bf pm tm; do done_ scale_$a && continue
  rm -f $TMP/${P}_${a}_scale_*
  for C in 16 256 2048; do scripts/sweep6.sh $TMP/${P}_${a}_scale_$((C*64)).csv $C 2 10 '^o[123]s[012]e[12]' "$a"; done
  mv $TMP/${P}_${a}_scale_* results/
  finish scale_$a "bf/pm/tm scale (1K, 16K, 131K actors): $a" results/${P}_${a}_scale_*.csv
done ;;
esac; echo "$(date +%T) stage $ST done"; done
echo ALL DONE
