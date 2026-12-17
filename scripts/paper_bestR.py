#!/usr/bin/env python3
# A100: each queue topology at its own best receive batch (thread senders, global counters), nine apps, mid and large inputs,
# from the single-node batch sweep a100_Rsweep_<app>_R<r>_<actors>.csv. "R in {1,8}" matches what the GH200 ran.
import csv, collections, statistics, math
def gm(v): return math.exp(sum(map(math.log, v)) / len(v))
APPS = 'hs ps tm ig pl pm rp ts bf'.split()
MID = {a: 256 if a in ('hs', 'ig', 'rp') else 16 for a in APPS}
LARGE = {a: 4096 if a in ('hs', 'ig', 'rp') else 256 if a == 'ts' else 64 for a in APPS}
t = {}
for a in APPS:
    for r in (1, 2, 4, 8, 16):
        for n in (256, 4096, 32768):
            v = collections.defaultdict(list)
            for x in csv.DictReader(open(f'results/a100_Rsweep_{a}_R{r}_{n}.csv')):
                if x['status'] == 'PASS': v[(int(x['size']), x['design'])].append(int(x['ns']))
            for (s, d), y in v.items(): t[(a, r, n, s, d)] = statistics.median(y)
for rs in ((1, 8), (1, 2, 4, 8, 16)):
    for n in (256, 4096, 32768):
        for lab, sz in (('mid', MID), ('large', LARGE)):
            best = lambda a, o: min(t[(a, r, n, sz[a], f'o{o}s0e1')] for r in rs if (a, r, n, sz[a], f'o{o}s0e1') in t)
            print(rs, n, lab, 'per-warp %.2f per-CTA %.2f' % tuple(gm([best(a, o) / best(a, 1) for a in APPS]) for o in (2, 3)))
