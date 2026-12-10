# Effect of the receive batch R (results/exp_R.csv): time relative to o1s0e1 at R=8 (the study's setting), geomean over apps; best R.
import csv, statistics, collections, sys
sys.path.insert(0, 'scripts')
from agg import gm
d = collections.defaultdict(list)
for r in csv.DictReader(open('results/exp_R.csv')):
    if r['status'] == 'PASS': d[(int(r['actors']), r['design'], int(r['R']), r['app'])].append(int(r['ns']))
M = {k: statistics.median(v) for k, v in d.items()}
A = ['hs', 'ig', 'rp', 'ps', 'pl', 'ts']; D = ['o1s0e1', 'o2s0e1', 'o3s0e1']; Rs = [1, 2, 4, 8, 16]
for n in sorted({k[0] for k in M}):
    print(f'\n== {n} actors, time / (o1s0e1, R=8), geomean over apps\ndesign | ' + ' '.join(f'R={R}' for R in Rs) + ' | best R per app')
    for x in D:
        row = []
        for R in Rs:
            ap = [a for a in A if (n, x, R, a) in M and (n, 'o1s0e1', 8, a) in M]
            row.append(f'{gm(M[n,x,R,a]/M[n,"o1s0e1",8,a] for a in ap):.2f}({len(ap)})' if ap else '-')
        print(x, '|', ' '.join(row), '|', ' '.join(f'{a}:{min((R for R in Rs if (n,x,R,a) in M), key=lambda R: M[n,x,R,a])}' for a in A if any((n,x,R,a) in M for R in Rs)))
    ap = [a for a in A if all(any((n, x, R, a) in M for R in Rs) for x in D)]
    best = {x: {a: min(M[n,x,R,a] for R in Rs if (n,x,R,a) in M) for a in ap} for x in D}
    print('each design at its own best R, vs o1s0e1:', ' '.join(f'{x} {gm(best[x][a]/best["o1s0e1"][a] for a in ap):.2f}' for x in D),
          '| per app o1s0e1/o2s0e1:', ' '.join(f'{a} {best["o1s0e1"][a]/best["o2s0e1"][a]:.2f}' for a in ap))
