#!/usr/bin/env python3
# Does the 261211 report reproduce? Original data (a100_paper_*_256, a100_Rsweep_*, node frozone2) against reruns with the same
# binaries (a100_repro_<host>_*). Markdown on stdout.   usage: repro9.py <host> [<host> ...]
import csv, glob, math, os, statistics, sys, collections
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'results')
APPS = ['hs', 'ps', 'tm', 'ig', 'pl', 'pm', 'rp', 'ts', 'bf']
SZ = {a: [16, 256, 4096] if a in ('hs', 'ig', 'rp') else [4, 16, 256] if a == 'ts' else [4, 16, 64] for a in APPS}
LARGE = {a: SZ[a][2] for a in APPS}
ALL36 = [f'o{o}s{s}e{e}' for o in range(4) for s in range(3) for e in range(3)]
REP8 = ['o1s0e1', 'o1s0e2', 'o1s1e1', 'o1s2e1', 'o2s0e1', 'o2s0e2', 'o3s0e1', 'o3s0e2']
def gm(v):
    v = list(v); return math.exp(sum(map(math.log, v)) / len(v)) if v else float('nan')
def load(files):
    t = collections.defaultdict(list)
    for fn in files:
        for x in csv.DictReader(open(fn)):
            if x.get('status') == 'PASS': t[(x['app'], int(x['size']), x['design'])].append(int(x['ns']))
    return {k: statistics.median(v) for k, v in t.items()}
def g(p): return sorted(glob.glob(f'{R}/{p}'))
def rel(t, d, ref='o1s0e1'): return gm(t[(a, LARGE[a], d)] / t[(a, LARGE[a], ref)] for a in APPS if (a, LARGE[a], d) in t and (a, LARGE[a], ref) in t)

orig256 = load(g('a100_paper_*_256.csv'))
origR = {(r, n): load(g(f'a100_Rsweep_*_R{r}_{n}.csv')) for r in (1, 8) for n in (256, 4096, 32768)}
hosts = sys.argv[1:]
runs = {}
for h in hosts:
    runs[h] = (load(g(f'a100_repro_{h}_*_256.csv')),
               {(r, n): load(g(f'a100_repro_{h}_R{r}_{n}_*.csv')) for r in (1, 8) for n in (256, 4096, 32768)})

def cells(a, b):
    ks = [k for k in a if k in b]
    return ks, [b[k] / a[k] for k in ks]

print('## 1. Cell by cell (256 actors, all designs): rerun time / original time\n')
print('| Rerun | cells | median ratio | median abs. diff | > 10% | > 25% |\n|---|---|---|---|---|---|')
for h in hosts:
    ks, r = cells(orig256, runs[h][0])
    if not r: print(f'| {h} | 0 | - | - | - | - |'); continue
    ad = [abs(x - 1) for x in r]
    print(f'| {h} | {len(r)} | {statistics.median(r):.3f} | {100*statistics.median(ad):.1f}% | {100*sum(x>0.10 for x in ad)/len(ad):.1f}% | {100*sum(x>0.25 for x in ad)/len(ad):.1f}% |')
if len(hosts) == 2:
    ks, r = cells(runs[hosts[0]][0], runs[hosts[1]][0]); ad = [abs(x - 1) for x in r]
    if r: print(f'| {hosts[0]} vs {hosts[1]} | {len(r)} | {statistics.median(r):.3f} | {100*statistics.median(ad):.1f}% | {100*sum(x>0.10 for x in ad)/len(ad):.1f}% | {100*sum(x>0.25 for x in ad)/len(ad):.1f}% |')

print('\n## 2. The report\'s 256-actor statistics, recomputed (large inputs)\n')
sets = [('original', orig256)] + [(h, runs[h][0]) for h in hosts]
rows = [('baseline `o0s0e0` slowest', None), ('`o1s0e1` / fastest (geomean)', None), ('speedup of `o1s0e1` over baseline', None),
        ('SPSC queues', 'o0s0e1'), ('per-warp queues', 'o2s0e1'), ('per-CTA queues', 'o3s0e1'), ('warp senders', 'o1s1e1'),
        ('CTA senders', 'o1s2e1'), ('done markers', 'o1s0e0'), ('per-CTA counters', 'o1s0e2')]
print('| Quantity (time vs `o1s0e1` unless stated) | ' + ' | '.join(n for n, _ in sets) + ' |\n|---|' + '---|' * len(sets))
def stat(t, name, d):
    if name.startswith('baseline'):
        c = [a for a in APPS for s in SZ[a] if all((a, s, x) in t for x in ALL36)]
        n = sum(max(ALL36, key=lambda x: t[(a, s, x)]) == 'o0s0e0' for a in APPS for s in SZ[a] if all((a, s, x) in t for x in ALL36))
        return f'{n} of {len([1 for a in APPS for s in SZ[a] if all((a, s, x) in t for x in ALL36)])}'
    if name.startswith('`o1s0e1` /'):
        return f'{gm(t[(a, LARGE[a], "o1s0e1")] / min(t[(a, LARGE[a], x)] for x in ALL36 if (a, LARGE[a], x) in t) for a in APPS if (a, LARGE[a], "o1s0e1") in t):.2f}'
    if name.startswith('speedup'):
        return f'{gm(t[(a, LARGE[a], "o0s0e0")] / t[(a, LARGE[a], "o1s0e1")] for a in APPS if (a, LARGE[a], "o0s0e0") in t):.1f}x'
    return f'{rel(t, d):.2f}'
for n, d in rows: print(f'| {n} | ' + ' | '.join(stat(t, n, d) for _, t in sets) + ' |')
best = lambda t: ', '.join(f'`{x}`' for x in sorted(ALL36, key=lambda x: rel(t, x) if all((a, LARGE[a], x) in t for a in APPS) else 9e9)[:3])
print(f'| best 3 designs | ' + ' | '.join(best(t) for _, t in sets) + ' |')

print('\n## 3. Receive batch R: per-actor against per-warp queues (8 designs, large inputs)\n')
print('| Actors | R | quantity | original | ' + ' | '.join(hosts) + ' |\n|---|---|---|---|' + '---|' * len(hosts))
def best8(t):
    ok = [d for d in REP8 if all((a, LARGE[a], d) in t for a in APPS)]
    if not ok: return None, None, None
    sl = {d: gm(t[(a, LARGE[a], d)] / min(t[(a, LARGE[a], x)] for x in ok) for a in APPS) for d in ok}
    b = min(sl, key=sl.get)
    return b, sl.get('o1s0e1'), sl.get('o2s0e1')
for n in (256, 4096, 32768):
    for r in (1, 8):
        srcs = [origR[(r, n)]] + [runs[h][1][(r, n)] for h in hosts]
        res = [best8(t) for t in srcs]
        print(f'| {n} | {r} | fastest of the 8 | ' + ' | '.join(f'`{x[0]}`' if x[0] else '-' for x in res) + ' |')
        print(f'| {n} | {r} | `o1s0e1` slowdown | ' + ' | '.join(f'{x[1]:.2f}' if x[1] else '-' for x in res) + ' |')
        print(f'| {n} | {r} | `o2s0e1` slowdown | ' + ' | '.join(f'{x[2]:.2f}' if x[2] else '-' for x in res) + ' |')
    for d in ('o1s0e1', 'o2s0e1', 'o3s0e1'):
        vals = []
        for t1, t8 in [(origR[(1, n)], origR[(8, n)])] + [(runs[h][1][(1, n)], runs[h][1][(8, n)]) for h in hosts]:
            v = [t1[(a, LARGE[a], d)] / t8[(a, LARGE[a], d)] for a in APPS if (a, LARGE[a], d) in t1 and (a, LARGE[a], d) in t8]
            vals.append(f'{gm(v):.2f} ({len(v)})' if v else '-')
        print(f'| {n} | 1 / 8 | `{d}` time ratio | ' + ' | '.join(vals) + ' |')
