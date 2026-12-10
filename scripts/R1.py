# All 18 MPSC counter designs at R = 1 (results/a100_R1_*.csv) against the R = 8 runs (rp rows from the fixed reruns), and SimX.
import csv, statistics, collections, sys
sys.path.insert(0, 'scripts')
from agg import gm
def load(f):
    d = collections.defaultdict(list)
    for r in csv.DictReader(open(f)):
        if r['status'] == 'PASS': d[(r['app'], r['size'], r['design'])].append(int(r['ns']))
    return {k: statistics.median(v) for k, v in d.items()}
MPSC = [f'o{o}s{s}e{e}' for o in (1, 2, 3) for s in (0, 1, 2) for e in (1, 2)]
old = {256: 'a100_256', 4096: 'a100_4096', 32768: 'a100_32768', 131072: 'a100_scale_131072'}
R1 = {n: load(f'results/a100_R1_{n}.csv') for n in old}
R8 = {}
for n, f in old.items():
    d = {k: v for k, v in load(f'results/{f}.csv').items() if k[0] != 'rp'}; d.update(load(f'results/a100_rpfix_{n}.csv')); R8[n] = d
def table(title, S):
    print(f'\n== {title}')
    for n in old:
        d = S[n]; cells = sorted({k[:2] for k in d}); full = [c for c in cells if all(c + (x,) in d for x in MPSC)]
        if full:
            sl = {x: gm(d[c+(x,)]/min(d[c+(y,)] for y in MPSC) for c in full) for x in MPSC}
            best = collections.Counter(min(MPSC, key=lambda x: d[c+(x,)]) for c in full)
            print(f'{n} ({len(full)}/{len(cells)} cells): ' + ', '.join(f'{x} {sl[x]:.2f}' for x in sorted(sl, key=sl.get)[:4]) + f' | o1s0e1 {sl["o1s0e1"]:.2f} o2s0e1 {sl["o2s0e1"]:.2f} | best per cell {dict(best.most_common(4))}')
        for name, a, b in [('warp/thread (MPSC-actor)', 'o1s1e1', 'o1s0e1'), ('CTA/thread (MPSC-actor)', 'o1s2e1', 'o1s0e1'), ('MPSC-warp/actor', 'o2s0e1', 'o1s0e1'), ('MPSC-CTA/actor', 'o3s0e1', 'o1s0e1')]:
            c = [x for x in cells if x+(a,) in d and x+(b,) in d]
            if c: print(f'     {name}: {gm(d[x+(a,)]/d[x+(b,)] for x in c):.2f} ({len(c)})')
table('A100, R = 1', R1)
table('A100, R = 8 (study setting; rp with fixed REPLY ring)', R8)
print('\n== best of R=1/R=8 per design and cell, MPSC designs')
table('A100, tuned R', {n: {k: min(v for v in (R1[n].get(k), R8[n].get(k)) if v is not None) for k in set(R1[n]) | set(R8[n]) if k[2] in MPSC} for n in old})
# SimX
S = collections.defaultdict(dict)
for line in open('/nethome/ypark449/USERSCRATCH/01_git/simx_work/results/R_base_4c.csv').read().split('\n')[1:]:
    if not line: continue
    p = line.split(','); app, t, R, args, rc, cyc, ok = p
    if ok == 'yes': S[(app, args)][(int(t), int(R))] = int(cyc)
print(f'\n== SimX 4x4x16, {len(S)} cells (cycles relative to o1s0e1 R=8)')
for t in (1, 2, 3):
    for R in (1, 8):
        v = [c[t, R]/c[1, 8] for c in S.values() if (t, R) in c and (1, 8) in c]
        print(f'o{t}s0e1 R={R}: {gm(v):.2f} ({len(v)})')
print('best per cell:', dict(collections.Counter(min(c, key=c.get) for c in S.values())))
