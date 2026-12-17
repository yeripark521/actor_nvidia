#!/usr/bin/env python3
# Drain vote (FGC_THR=16) over nine applications, mid inputs: per-actor run time over its batch-one run time.
# Each ratio pairs runs of the same job. hs ig rp ps pl ts: thr.csv; bf pm tm: thr_new3.csv (h200b_* on the GH200).
import csv, os, math, statistics, collections
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'results')
def gm(v): v = list(v); return math.exp(sum(map(math.log, v)) / len(v))
def load(f):
    t = collections.defaultdict(list)
    for x in csv.DictReader(open(f'{R}/{f}')):
        if x['status'] == 'PASS': t[(x['variant'], x['app'], int(x['actors']), x['design'])].append(int(x['ns']))
    return {k: statistics.median(v) for k, v in t.items()}
for gpu, files in (('A100', ('thr.csv', 'thr_new3.csv')), ('GH200', ('h200b_thr.csv', 'h200b_thr_new3.csv'))):
    have = [f for f in files if os.path.exists(f'{R}/{f}')]
    t = {}
    for f in have: t.update(load(f))
    print(gpu, have)
    for v in ('R8', 'T16', 'T8', 'T32'):
        x = {(a, n): t[(v, a, n, d)] / t[('R1', a, n, d)] for (vv, a, n, d) in t if vv == v and d == 'o1s0e1' and n in (4096, 32768) and ('R1', a, n, d) in t}
        if x: print(f'  {v}/R1 at 4K,32K: {gm(x.values()):.2f} ({len({a for a, _ in x})} apps)  ' + ' '.join(f'{a}={gm(y for (b, _), y in x.items() if b == a):.2f}' for a in sorted({a for a, _ in x})))
    for n in (256, 4096, 32768, 131072):
        for o in ('o2s0e1', 'o3s0e1'):
            y = {a: t[('T16', a, n, 'o1s0e1')] / t[('R8', a, n, o)] for (vv, a, m, d) in t if vv == 'T16' and m == n and ('R8', a, n, o) in t}
            if y: print(f'  {n} vote / {o}(R8): {gm(y.values()):.2f} ' + ' '.join(f'{a}={y[a]:.2f}' for a in sorted(y)))
        z = {a: t[('T16', a, n, 'o1s0e1')] / t[('R8', a, n, 'o1s0e1')] for (vv, a, m, d) in t if vv == 'T16' and m == n and ('R8', a, n, 'o1s0e1') in t}
        if z: print(f'  {n} vote / plain R8: ' + ' '.join(f'{a}={z[a]:.2f}' for a in sorted(z)))
