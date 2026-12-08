# Penalty ratios vs actor count. Usage: python3 scripts/scale.py results/h200_256.csv results/h200_4096.csv ...
# For each pair (A, B): geomean over (app, size) cells of median(A) / median(B), using only cells
# where both ran (PASS) on every machine given. SimX ratios for 16/64/256 actors are printed alongside.
import csv, sys, statistics, collections
sys.path.insert(0, 'scripts')
from agg import gm, load_simx
PAIRS = [('SPSC vs MPSC-actor (thread, global)', 'o0s0e1', 'o1s0e1'),
         ('SPSC warp-sender vs MPSC-actor', 'o0s1e1', 'o1s0e1'),
         ('SPSC CTA-sender vs MPSC-actor', 'o0s2e1', 'o1s0e1'),
         ('done markers vs global (MPSC-actor)', 'o1s0e0', 'o1s0e1'),
         ('per-CTA vs global (MPSC-actor)', 'o1s0e2', 'o1s0e1'),
         ('warp sender vs thread (MPSC-actor)', 'o1s1e1', 'o1s0e1'),
         ('CTA sender vs thread (MPSC-actor)', 'o1s2e1', 'o1s0e1'),
         ('warp sender vs thread (MPSC-warp)', 'o2s1e1', 'o2s0e1'),
         ('CTA sender vs thread (MPSC-CTA)', 'o3s2e1', 'o3s0e1'),
         ('MPSC-actor vs MPSC-warp (thread, global)', 'o1s0e1', 'o2s0e1'),
         ('MPSC-CTA vs MPSC-warp (thread, global)', 'o3s0e1', 'o2s0e1')]
APPN = {'hs': 'histogram', 'ig': 'index gather', 'rp': 'random permutation'}
def sz(app, s): return ('l' if app == 'rp' else 'm') + s
by = collections.defaultdict(lambda: collections.defaultdict(list))
for f in sys.argv[1:]:
    for r in csv.DictReader(open(f)):
        if r['status'] == 'PASS':
            by[(r['gpu'], int(r['actors']))][(APPN[r['app']], sz(r['app'], r['size']), r['design'])].append(int(r['ns']))
sim = collections.defaultdict(dict)
for r in load_simx():
    if r['app'] in APPN.values(): sim[r['actors']][(r['app'], r['size'], r['design'])] = r['t']
cols = [('SimX', n, sim[n]) for n in (16, 64, 256)] + \
       [(g.replace('NVIDIA_', ''), n, {k: statistics.median(v) for k, v in d.items()}) for (g, n), d in sorted(by.items())]
print('| Ratio | ' + ' | '.join(f'{g} {n}' for g, n, _ in cols) + ' |')
print('|---|' + '---|' * len(cols))
for name, a, b in PAIRS:
    out = []
    for g, n, d in cols:
        cells = [(app, s) for (app, s, des) in d if des == a and (app, s, b) in d]
        out.append(f'{gm(d[(c[0], c[1], a)] / d[(c[0], c[1], b)] for c in cells):.2f} ({len(cells)})' if cells else '-')
    print(f'| {name} | ' + ' | '.join(out) + ' |')
