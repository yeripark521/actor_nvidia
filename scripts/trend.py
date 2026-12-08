# H200 trend across actor counts, T0 and SPSC excluded (MPSC x {thread,warp,CTA} x {global, per-CTA}).
# hs, ig: default ring (32 slots/consumer); rp: ring 1024 (group topologies deadlock with 32 at >=1024 actors).
# Prints, per actor count: ranking of the 18 designs (geomean slowdown over the 9 cells), and pair ratios.
import csv, glob, statistics, collections, sys
sys.path.insert(0, 'scripts')
from agg import gm
MPSC18 = [f'o{o}s{s}e{e}' for o in (1, 2, 3) for s in (0, 1, 2) for e in (1, 2)]
data = collections.defaultdict(lambda: collections.defaultdict(list))
def add(f, apps):
    for r in csv.DictReader(open(f)):
        if r['status'] == 'PASS' and r['app'] in apps and r['design'] in MPSC18:
            data[int(r['actors'])][(r['app'], r['size'], r['design'])].append(int(r['ns']))
for f in ['results/h200_256.csv', 'results/h200_4096.csv', 'results/h200_32768.csv']: add(f, ('hs', 'ig'))
for f in glob.glob('results/h200_rp_q1024_*.csv'): add(f, ('rp',))
for f in glob.glob('results/h200_scale_*.csv'): add(f, ('hs', 'ig', 'rp'))
PAIRS = [('warp/thread sender, MPSC-actor', 'o1s1e1', 'o1s0e1'), ('CTA/thread sender, MPSC-actor', 'o1s2e1', 'o1s0e1'),
         ('warp/thread sender, MPSC-warp', 'o2s1e1', 'o2s0e1'), ('CTA/thread sender, MPSC-CTA', 'o3s2e1', 'o3s0e1'),
         ('MPSC-actor/MPSC-warp (thread)', 'o1s0e1', 'o2s0e1'), ('MPSC-CTA/MPSC-warp (thread)', 'o3s0e1', 'o2s0e1'),
         ('per-CTA/global ctr (MPSC-actor)', 'o1s0e2', 'o1s0e1')]
ns = sorted(data)
print('| Ratio (geomean over cells) | ' + ' | '.join(f'{n}' for n in ns) + ' |')
print('|---|' + '---|' * len(ns))
for name, a, b in PAIRS:
    row = []
    for n in ns:
        d = {k: statistics.median(v) for k, v in data[n].items()}
        cells = [(app, s) for (app, s, x) in d if x == a and (app, s, b) in d]
        row.append(f'{gm(d[c + (a,)] / d[c + (b,)] for c in cells):.2f}' if cells else '-')
    print(f'| {name} | ' + ' | '.join(row) + ' |')
print()
for n in ns:
    d = {k: statistics.median(v) for k, v in data[n].items()}
    cells = sorted({(a, s) for (a, s, x) in d})
    cells = [c for c in cells if all(c + (x,) in d for x in MPSC18)]
    D = {x: gm(d[c + (x,)] / min(d[c + (y,)] for y in MPSC18) for c in cells) for x in MPSC18}
    r = sorted(D, key=D.get)
    print(f'- {n} actors ({len(cells)} cells): ' + ', '.join(f'{x} {D[x]:.2f}' for x in r))
