#!/bin/bash
# Commit only the given files (local commit, no push). A directory lock serializes jobs that finish at the same time.
# Usage: commit_results.sh <message> <file>...
cd "$(dirname "$0")/.."
M=$1; shift
for i in $(seq 120); do mkdir results/.commit.lock 2>/dev/null && break; sleep 5; done
git add -- "$@" && git commit -q -m "$M ($(date '+%F %T'))

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>" -- "$@" && echo "$(date +%T) committed: $M"
rc=$?   # callers mark a part done only on success
rmdir results/.commit.lock
exit $rc
