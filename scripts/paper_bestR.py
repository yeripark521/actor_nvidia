#!/usr/bin/env python3
# A100: each queue topology at its own best receive batch (thread senders, global counters), nine apps, mid and large inputs.
# Source (2026-12-17): the batch-1 / batch-8 rerun on frozone2, a100_repro_frozone2_R<r>_<actors>_<app>.csv.
# The first batch sweep (a100_Rsweep_*, R = 1..16) is no longer used: its 256-actor runs of bf, pm, tm, hs, ig overlapped other
# A100 jobs on the same node, which slowed per-actor queues at batch 1 only (hs batch 1 / batch 8: 0.94 against 0.53 in both
# reruns and 0.50 on the H100), and its two repetitions per point left 32K actors to chance. Both reruns (frozone2, frozone4)
# agree with each other and with the H100. Only batches 1 and 8 were rerun.
import csv, collections, statistics, math
def gm(v): return math.exp(sum(map(math.log, v)) / len(v))
APPS = 'hs ps tm ig pl pm rp ts bf'.split()
MID = {a: 256 if a in ('hs', 'ig', 'rp') else 16 for a in APPS}
LARGE = {a: 4096 if a in ('hs', 'ig', 'rp') else 256 if a == 'ts' else 64 for a in APPS}
HOST = 'frozone2'
t = {}
for a in APPS:
    for r in (1, 8):
        for n in (256, 4096, 32768):
            v = collections.defaultdict(list)
            for x in csv.DictReader(open(f'results/a100_repro_{HOST}_R{r}_{n}_{a}.csv')):
                if x['status'] == 'PASS': v[(int(x['size']), x['design'])].append(int(x['ns']))
            for (s, d), y in v.items(): t[(a, r, n, s, d)] = statistics.median(y)
for n in (256, 4096, 32768):
    for lab, sz in (('mid', MID), ('large', LARGE)):
        best = lambda a, o: min(t[(a, r, n, sz[a], f'o{o}s0e1')] for r in (1, 8) if (a, r, n, sz[a], f'o{o}s0e1') in t)
        print((1, 8), n, lab, 'per-warp %.2f per-CTA %.2f' % tuple(gm([best(a, o) / best(a, 1) for a in APPS]) for o in (2, 3)))
