# rp after the REPLY-ring fix (results/a100_rpfix_*.csv), and the 6-app trend ratios with the old rp rows replaced.
import csv, statistics, collections, sys
sys.path.insert(0, 'scripts')
from agg import gm
def load(f, apps=None):
    d = collections.defaultdict(list)
    for r in csv.DictReader(open(f)):
        if r['status'] == 'PASS' and (apps is None or r['app'] in apps): d[(r['app'], r['size'], r['design'])].append(int(r['ns']))
    return {k: statistics.median(v) for k, v in d.items()}
MPSC = [f'o{o}s{s}e{e}' for o in (1, 2, 3) for s in (0, 1, 2) for e in (1, 2)]
old = {256: 'a100_256', 1024: 'a100_scale_1024', 4096: 'a100_4096', 16384: 'a100_scale_16384', 32768: 'a100_32768', 131072: 'a100_scale_131072'}
PAIRS = [('warp/thread MPSC-actor', 'o1s1e1', 'o1s0e1'), ('CTA/thread MPSC-actor', 'o1s2e1', 'o1s0e1'), ('MPSC-actor/MPSC-warp', 'o1s0e1', 'o2s0e1')]
D = {}; R = {}
for n, f in old.items():
    R[n] = load(f'results/a100_rpfix_{n}.csv')
    d = load(f'results/{f}.csv'); d = {k: v for k, v in d.items() if k[0] != 'rp'}; d.update(R[n]); D[n] = d
for title, S in (('rp only (fixed)', R), ('6 apps, rp replaced', D)):
    print(f'\n== {title}\nratio | ' + ' | '.join(map(str, old)))
    for name, a, b in PAIRS:
        row = []
        for n in old:
            c = [k[:2] for k in S[n] if k[2] == a and k[:2] + (b,) in S[n]]
            row.append(f'{gm(S[n][x+(a,)]/S[n][x+(b,)] for x in c):.2f} ({len(c)})' if c else '-')
        print(name, '|', ' | '.join(row))
    print('best (geomean slowdown over cells with all 18 designs) and o1s0e1:')
    for n in old:
        cells = [c for c in {k[:2] for k in S[n]} if all(c + (x,) in S[n] for x in MPSC)]
        if not cells: print(n, 'no full cell'); continue
        sl = {x: gm(S[n][c+(x,)]/min(S[n][c+(y,)] for y in MPSC) for c in cells) for x in MPSC}
        print(n, f'({len(cells)} cells)', ', '.join(f'{x} {sl[x]:.2f}' for x in sorted(sl, key=sl.get)[:3]), f'| o1s0e1 {sl["o1s0e1"]:.2f}')
