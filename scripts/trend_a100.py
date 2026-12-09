# A100 trend across actor counts (256 / 4K / 32K), same definitions as trend.py (MPSC x {thread,warp,CTA} x {global, per-CTA}; T0 and
# SPSC excluded). All six apps; rp uses ring 1024 at 4K and 32K. Usage: python3 scripts/trend_a100.py [apps, default all six]
import csv, statistics, collections, sys
sys.path.insert(0, 'scripts')
from agg import gm
APPS = tuple(sys.argv[1:]) or ('hs', 'ig', 'rp', 'ps', 'pl', 'ts')
MPSC18 = [f'o{o}s{s}e{e}' for o in (1, 2, 3) for s in (0, 1, 2) for e in (1, 2)]
data = collections.defaultdict(lambda: collections.defaultdict(list))
for f in ['results/a100_256.csv', 'results/a100_4096.csv', 'results/a100_32768.csv']:
    for r in csv.DictReader(open(f)):
        if r['status'] == 'PASS' and r['app'] in APPS and r['design'] in MPSC18:
            data[int(r['actors'])][(r['app'], r['size'], r['design'])].append(int(r['ns']))
PAIRS = [('warp/thread sender, MPSC-actor', 'o1s1e1', 'o1s0e1'), ('CTA/thread sender, MPSC-actor', 'o1s2e1', 'o1s0e1'),
         ('warp/thread sender, MPSC-warp', 'o2s1e1', 'o2s0e1'), ('CTA/thread sender, MPSC-CTA', 'o3s2e1', 'o3s0e1'),
         ('MPSC-actor/MPSC-warp (thread)', 'o1s0e1', 'o2s0e1'), ('MPSC-CTA/MPSC-warp (thread)', 'o3s0e1', 'o2s0e1'),
         ('per-CTA/global ctr (MPSC-actor)', 'o1s0e2', 'o1s0e1')]
ns = sorted(data)
print(f'apps: {APPS}')
print('| Ratio (geomean over cells) | ' + ' | '.join(str(n) for n in ns) + ' |')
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
    print(f'- {n} actors ({len(cells)} cells): ' + ', '.join(f'{x} {D[x]:.2f}' for x in r[:4]) + f' | o1s0e1 {D["o1s0e1"]:.2f}')
# per app: warp/thread sender under MPSC-actor, and best design
print('\nper app (MPSC-actor warp/thread sender ratio; best of the 18):')
for app in APPS:
    row = []
    for n in ns:
        d = {k: statistics.median(v) for k, v in data[n].items() if k[0] == app}
        cs = [s for (a, s, x) in d if x == 'o1s1e1']
        r = gm(d[(app, s, 'o1s1e1')] / d[(app, s, 'o1s0e1')] for s in cs)
        cells = [s for s in {k[1] for k in d} if all((app, s, x) in d for x in MPSC18)]
        D = {x: gm(d[(app, s, x)] / min(d[(app, s, y)] for y in MPSC18) for s in cells) for x in MPSC18}
        row.append(f'{n}: {r:.2f} (best {min(D, key=D.get)}, o1s0e1 {D["o1s0e1"]:.2f})')
    print(f'- {app}: ' + '; '.join(row))
