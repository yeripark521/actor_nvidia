#!/usr/bin/env python3
"""Summaries of results/h100_thr.csv and results/h100_scale6.csv: geomean over apps of per-app median times.
Only PASS rows enter medians; every other row is listed. An app enters a ratio only if both sides have PASS rows
at every machine size pooled."""
import os, csv, math, statistics as st, sys
from collections import defaultdict
gm = lambda v: math.exp(sum(map(math.log, v)) / len(v)) if v else float("nan")

def load(path, key):
    med, bad = defaultdict(list), []
    for r in csv.DictReader(open(path)):
        if r['status'] != 'PASS': bad.append(r); continue
        med[(r[key], r['app'], int(r['actors']))].append(int(r['ns']))
    return {k: st.median(v) for k, v in med.items()}, bad

TH = os.environ.get('THR', 'results/h100_thr.csv'); m, bad = load(TH, 'variant')
apps = sorted({k[1] for k in m}, key='hs ig rp ps pl ts bf pm tm'.split().index)
print(f'## {TH} (o1s0e1, mid input; per-app median ns, 3 reps)\n')
print('| app | actors | R1 | R8 | T16 | R8/R1 | T16/R1 |\n|---|---|---|---|---|---|---|')
for a in apps:
    for n in (4096, 32768):
        g = lambda v: m.get((v, a, n))
        f = lambda x: '-' if x is None else f'{x:.0f}'
        q = lambda x, y: '-' if x is None or y is None else f'{x/y:.2f}'
        print(f'| {a} | {n} | {f(g("R1"))} | {f(g("R8"))} | {f(g("T16"))} | {q(g("R8"), g("R1"))} | {q(g("T16"), g("R1"))} |')
print()
for v in ('R8', 'T16'):
    for ns, lab in (((4096,), '4K'), ((32768,), '32K'), ((4096, 32768), 'pooled 4K+32K')):
        ok = [a for a in apps if all((v, a, n) in m and ('R1', a, n) in m for n in ns)]
        r = [m[(v, a, n)] / m[('R1', a, n)] for a in ok for n in ns]
        print(f'{v}/R1 {lab}: {gm(r):.3f} over {len(ok)} apps ({len(r)} cells)')
print(f'\nnon-PASS rows: {len(bad)}'); [print(' ', ','.join(b.values())) for b in bad]

import os; SC = os.environ.get('SCALE', 'results/h100_scale6.csv')
m, bad = load(SC, 'design')
print(f'\n## {SC} (o1s0e1, R=8, mid input; per-app median ns, 3 reps)\n')
print('| app | 32768 | 131072 | 131K/32K |\n|---|---|---|---|')
ok = []
for a in 'hs ig rp ps pl ts bf pm tm'.split():
    if not any(k[1] == a for k in m) and not any(b['app'] == a for b in bad): continue
    x, y = m.get(('o1s0e1', a, 32768)), m.get(('o1s0e1', a, 131072))
    if x and y: ok.append(y / x)
    print(f'| {a} | {x or "-"} | {y or "-"} | {f"{y/x:.2f}" if x and y else "-"} |')
print(f'\n131K/32K: {gm(ok):.3f} over {len(ok)} apps')
print(f'\nnon-PASS rows: {len(bad)}'); [print(' ', ','.join(b.values())) for b in bad]
