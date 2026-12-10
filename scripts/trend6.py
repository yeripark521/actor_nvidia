# Six-app trend across 256 .. 131072 actors for one GPU, same definitions as trend.py (18 MPSC designs with counters; T0 and SPSC excluded).
# Usage: python3 scripts/trend6.py a100|gh200 [apps...]. GH200: h200b_* plus h200c_* (ps rerun after the host-reference fix; PASS rows only).
import csv, statistics, collections, sys, glob
sys.path.insert(0, 'scripts')
from agg import gm
gpu = sys.argv[1]; APPS = tuple(sys.argv[2:]) or ('hs', 'ig', 'rp', 'ps', 'pl', 'ts')
pre = ['a100'] if gpu == 'a100' else ['h200b', 'h200c']
files = [f for p in pre for f in [f'results/{p}_256.csv', f'results/{p}_scale_1024.csv', f'results/{p}_4096.csv', f'results/{p}_scale_16384.csv',
                                   f'results/{p}_32768.csv', f'results/{p}_scale_131072.csv']]
MPSC18 = [f'o{o}s{s}e{e}' for o in (1, 2, 3) for s in (0, 1, 2) for e in (1, 2)]
data = collections.defaultdict(lambda: collections.defaultdict(list)); cov = collections.Counter(); tot = collections.Counter()
for f in files:
    try: rows = list(csv.DictReader(open(f)))
    except FileNotFoundError: continue
    for r in rows:
        if r['app'] in APPS and r['design'] in MPSC18 and r['rep'] == '0':
            tot[int(r['actors'])] += 1; cov[(int(r['actors']), r['status'])] += 1
        if r['status'] == 'PASS' and r['app'] in APPS and r['design'] in MPSC18:
            data[int(r['actors'])][(r['app'], r['size'], r['design'])].append(int(r['ns']))
ns = sorted(data)
print(f'{gpu}: apps {APPS}')
print('| Ratio (geomean over cells) | ' + ' | '.join(str(n) for n in ns) + ' |'); print('|---|' + '---|' * len(ns))
PAIRS = [('warp/thread sender, MPSC-actor', 'o1s1e1', 'o1s0e1'), ('CTA/thread sender, MPSC-actor', 'o1s2e1', 'o1s0e1'),
         ('warp/thread sender, MPSC-warp', 'o2s1e1', 'o2s0e1'), ('CTA/thread sender, MPSC-CTA', 'o3s2e1', 'o3s0e1'),
         ('MPSC-actor/MPSC-warp (thread)', 'o1s0e1', 'o2s0e1'), ('MPSC-CTA/MPSC-warp (thread)', 'o3s0e1', 'o2s0e1'),
         ('per-CTA/global ctr (MPSC-actor)', 'o1s0e2', 'o1s0e1')]
D = {n: {k: statistics.median(v) for k, v in data[n].items()} for n in ns}
for name, a, b in PAIRS:
    row = []
    for n in ns:
        cells = [(app, s) for (app, s, x) in D[n] if x == a and (app, s, b) in D[n]]
        row.append(f'{gm(D[n][c + (a,)] / D[n][c + (b,)] for c in cells):.2f} ({len(cells)})' if cells else '-')
    print(f'| {name} | ' + ' | '.join(row) + ' |')
print('(number of cells in parentheses)\n')
for n in ns:
    d = D[n]; cells = sorted({(a, s) for (a, s, x) in d}); cells = [c for c in cells if all(c + (x,) in d for x in MPSC18)]
    if not cells: print(f'- {n}: no cell has all 18 designs'); continue
    S = {x: gm(d[c + (x,)] / min(d[c + (y,)] for y in MPSC18) for c in cells) for x in MPSC18}
    print(f'- {n} actors ({len(cells)} full cells): ' + ', '.join(f'{x} {S[x]:.2f}' for x in sorted(S, key=S.get)[:4]) + f' | o1s0e1 {S["o1s0e1"]:.2f}')
print('\nper app, warp/thread sender under MPSC-actor (o1s1e1 / o1s0e1):')
for app in APPS:
    out = []
    for n in ns:
        cs = [s for (a, s, x) in D[n] if a == app and x == 'o1s1e1' and (app, s, 'o1s0e1') in D[n]]
        if cs: out.append(f'{n}: {gm(D[n][(app, s, "o1s1e1")] / D[n][(app, s, "o1s0e1")] for s in cs):.2f}')
    print(f'- {app}: ' + ', '.join(out))
print('\nstatus of rep-0 runs per scale (18 MPSC designs): ' + '; '.join(f'{n}: ' + ' '.join(f'{st}={c}' for (m, st), c in sorted(cov.items()) if m == n) for n in sorted(tot)))
