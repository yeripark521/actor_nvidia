#!/bin/bash
# SimX experiments of the paper draft that had no A100 counterpart. Run on a compute node with one A100 (inside an
# allocation: srun --jobid=<id> --overlap bash scripts/job_paper.sh). Needs build/new3. Commits after each app.
#   64 actors (Sec. V-A) | CTA-size shapes (analog of Sec. V-C) | SPSC and done-marker receive batch (Sec. VI-A)
#   per-step time split at the large input (Sec. IV-B, IV-C) | Nsight Compute for bf, pm, tm
cd "$(dirname "$0")/.."
NVCC=/usr/local/cuda-13.4/bin/nvcc
hostname; nvidia-smi --query-gpu=name,mig.mode.current --format=csv
NVCC=$NVCC JOBS=8 ARCHS=80 BIN=build/steps2 EXTRA_FLAGS=-DFGC_STEPS scripts/build_all.sh | tail -1
GPU=$(nvidia-smi --query-gpu=name --format=csv,noheader | head -1 | tr ' ' '_')
H="gpu,design,app,machine,actors,size,rep,status,ns"
sizes() { case $1 in hs|ig|rp) echo 16,256,4096;; ps|pl|bf|pm|tm) echo 4,16,64;; ts) echo 4,16,256;; esac; }
large() { case $1 in hs|ig|rp) echo 4096;; ts) echo 256;; *) echo 64;; esac; }
# run <out.csv> <design> <app> <ctas> <block> <sizes> <reps> [ring R K]
run() { local o=$1 d=$2 a=$3; shift 3; [ -s $o ] || echo $H > $o; ./build/new3/fgc_$d $a "$1" "$2" "$3" "$4" 10 "${@:5}" | sed "s/^/$GPU,/" >> $o; }
ALL=$(for o in 0 1 2 3; do for s in 0 1 2; do for e in 0 1 2; do echo o${o}s${s}e${e}; done; done; done)
STEPD="$(for o in 0 1 2 3; do for s in 0 1 2; do echo o${o}s${s}e1; done; done) o1s0e0 o1s0e2"
for a in bf pm tm hs ig rp ps pl ts; do
  P=results/a100_paper_$a
  for d in $ALL; do run ${P}_64.csv $d $a 1 64 $(sizes $a) 2; done
  echo "$(date +%T) $a 64 actors done"
  for shape in "8 32" "2 128" "1 256" "2 32"; do   # 256 actors (4 x 64 is the main run), and 64 actors as 2 x 32
    for d in $ALL; do run ${P}_shape.csv $d $a $shape $(large $a) 2; done
  done
  echo "$(date +%T) $a shapes done"
  for R in 1 2 4 8 16; do for d in o0s2e1 o1s0e0 o1s1e0 o1s2e0; do run ${P}_Rx$R.csv $d $a 4 64 $(sizes $a) 2 32 $R 16; done; done
  echo "$(date +%T) $a extra R done"
  ST=${P}_steps.csv; [ -s $ST ] || echo "gpu,design,app,actors,size,rep,loop,main,claim,publish,recv,handler,term,done" > $ST
  TM=${P}_steps_time.csv; [ -s $TM ] || echo $H > $TM
  for d in $STEPD; do
    ./build/steps2/fgc_$d $a 4 64 $(large $a) 2 20 | while IFS= read -r line; do
      case $line in STEPS,*) echo "$GPU,${line#STEPS,}" >> $ST ;; *) echo "$GPU,$line" >> $TM ;; esac
    done
  done
  echo "$(date +%T) $a steps done"
  scripts/commit_results.sh "A100 paper-gap experiments: $a" ${P}_*.csv
done
for a in bf pm tm; do
  PROF=results/prof_new3 BIN=build/new3 APPS=$a scripts/profile_all.sh > logs/prof_new3_$a.out 2>&1
  [ -f results/prof_new3/status.csv ] && cp results/prof_new3/status.csv results/prof_new3/status_$a.csv
  scripts/commit_results.sh "A100 Nsight profiles: $a" results/prof_new3
  echo "$(date +%T) $a profiles done"
done
echo ALL DONE
