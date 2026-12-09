#!/bin/bash
# Commit new results/scripts/sources every INTERVAL seconds (default 600) so nothing is lost if the connection drops.
# Local commits only (no push). Stops when STOP file exists or after the Slurm job $1 ends.
cd "$(dirname "$0")/.."
J=${1:-}; INTERVAL=${2:-600}
commit() {
  git add -A .gitignore src scripts results 2>/dev/null
  if ! git diff --cached --quiet; then
    n=$(git diff --cached --name-only | wc -l)
    git commit -q -m "A100 run: auto-commit of $n changed files ($(date '+%F %T'))

Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>" && echo "$(date +%T) committed $n files"
  fi
}
while :; do
  commit
  [ -e results/STOP_AUTOCOMMIT ] && break
  if [ -n "$J" ]; then s=$(squeue -h -j $J -o %T 2>/dev/null); [ -z "$s" ] && { sleep 120; s=$(squeue -h -j $J -o %T 2>/dev/null); [ -z "$s" ] && { commit; break; }; }; fi
  sleep $INTERVAL
done
