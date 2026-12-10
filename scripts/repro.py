# Reproducibility of the warp/thread and MPSC-warp ratios across builds, rounds and nodes (A100, 32K and 131K actors).
import csv, statistics, collections, glob, re, sys
sys.path.insert(0, 'scripts')
from agg import gm
def load(f):
    d = collections.defaultdict(list)
    for r in csv.DictReader(open(f)):
        if r['status'] == 'PASS': d[(r['app'], r['size'], r['design'])].append(int(r['ns']))
    return {k: statistics.median(v) for k, v in d.items()}
runs = collections.OrderedDict()   # (node, build, round, actors) -> cells
runs[('violet2 (original)', 'c134', 1, 131072)] = load('results/a100_scale_131072.csv')
runs[('violet2 (original)', 'c134', 1, 32768)] = load('results/a100_32768.csv')
for f in sorted(glob.glob('results/a100_ab_*.csv')):
    m = re.match(r'results/a100_ab_(\w+?)_r(\d)_(\d+)\.csv', f)
    runs[('frozone2', 'c135' if m[1] == 'plain' else 'c135rr48', int(m[2]), int(m[3]))] = load(f)
for f in sorted(glob.glob('results/repro_*.csv')):
    m = re.match(r'results/repro_(\w+?)_(c\w+?)_r(\d)_(\d+)\.csv', f)
    if m: runs[(m[1], m[2], int(m[3]), int(m[4]))] = load(f)
# cells used for the ratios: those present in the original run, so every row is over the same population
for n in (131072, 32768):
    ref = runs[('violet2 (original)', 'c134', 1, n)]
    cells = sorted({k[:2] for k in ref if k[2] == 'o1s1e1' and k[:2] + ('o1s0e1',) in ref})
    print(f'\n== {n} actors, {len(cells)} cells of the original run; warp/thread (o1s1e1/o1s0e1)')
    print('node build round | all | hs ig rp ps pl ts | o1s0e1/o2s0e1 | cells')
    for k, d in runs.items():
        if k[3] != n: continue
        c = [x for x in cells if x + ('o1s0e1',) in d and x + ('o1s1e1',) in d]
        if not c: continue
        per = ' '.join(f'{gm(d[x+("o1s1e1",)]/d[x+("o1s0e1",)] for x in c if x[0]==a):.2f}' if any(x[0]==a for x in c) else '  - ' for a in ('hs','ig','rp','ps','pl','ts'))
        w = [x for x in c if x + ('o2s0e1',) in d]
        print(k[0], k[1], k[2], '|', f'{gm(d[x+("o1s1e1",)]/d[x+("o1s0e1",)] for x in c):.2f}', '|', per, '|', f'{gm(d[x+("o1s0e1",)]/d[x+("o2s0e1",)] for x in w):.2f}' if w else '-', '|', len(c))
# round-to-round repeatability: same node and build, round 2 / round 1 per (cell, design)
print('\nround2/round1 per cell: median |diff|, 90th percentile, share above 10%')
for (node, b, r, n), d in runs.items():
    if r != 2 or (node, b, 1, n) not in runs: continue
    e = sorted(abs(d[k] / runs[(node, b, 1, n)][k] - 1) for k in d if k in runs[(node, b, 1, n)])
    print(node, b, n, f'{100*e[len(e)//2]:.1f}% {100*e[9*len(e)//10]:.1f}% {100*sum(x>0.1 for x in e)/len(e):.0f}% (n={len(e)})')
