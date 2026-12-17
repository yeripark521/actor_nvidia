#!/usr/bin/env python3
# A100: each queue topology at its own best receive batch (thread senders, global counters), nine apps, large inputs.
# Source (2026-12-17): results/a100phx_bestR_17271019.csv, PACE Phoenix A100-PCIE-40GB (same model as frozone2), job
# scripts/job_bestR_phx.sbatch: batches 1 and 8, 4 rounds x 2 repetitions = 8 per point, order shuffled in every round, one
# process per point and round. Median of the 8.
# Not used any more:
#   - a100_Rsweep_* (first sweep, R = 1..16): its 256-actor runs of bf, pm, tm, hs, ig overlapped other A100 jobs on the node
#     and slowed per-actor queues at batch 1 only (hs batch 1 / batch 8: 0.94, against 0.53 in the reruns, 0.50 on the H100).
#   - a100_repro_frozone2/4_* (2 repetitions in one process): agree with this run within its round-to-round spread, which is
#     large on the A100 (per-warp / per-actor 1.27-1.51 between single rounds), so 8 repetitions are used instead.
import csv, collections, statistics, math
def gm(v): return math.exp(sum(map(math.log, v)) / len(v))
APPS = 'hs ps tm ig pl pm rp ts bf'.split()
MID = {a: 256 if a in ('hs', 'ig', 'rp') else 16 for a in APPS}
LARGE = {a: 4096 if a in ('hs', 'ig', 'rp') else 256 if a == 'ts' else 64 for a in APPS}
SRC = 'results/a100phx_bestR_17271019.csv'
v = collections.defaultdict(list)
for x in csv.DictReader(open(SRC)):
    if x['status'] == 'PASS': v[(x['app'], int(x['R']), int(x['actors']), int(x['size']), x['design'])].append(int(x['ns']))
t = {k: statistics.median(y) for k, y in v.items()}
for n in (256, 4096, 32768):
    best = lambda a, o: min(t[(a, r, n, LARGE[a], f'o{o}s0e1')] for r in (1, 8))
    print((1, 8), n, 'large', 'per-warp %.2f per-CTA %.2f' % tuple(gm([best(a, o) / best(a, 1) for a in APPS]) for o in (2, 3)))
