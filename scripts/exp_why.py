# Interventions on the A100 (results/exp_group.csv): time relative to the unchanged per-actor design o1s0e1 ('base'), geomean over apps.
import csv, statistics, collections, sys
sys.path.insert(0, 'scripts')
from agg import gm
d = collections.defaultdict(list)
for r in csv.DictReader(open('results/exp_group.csv')):
    if r['status'] == 'PASS': d[(int(r['actors']), r['variant'], r['app'])].append(int(r['ns']))
M = {k: statistics.median(v) for k, v in d.items()}
V = ['base', 'ilv', 'g1', 'g2', 'g4', 'g8', 'g16', 'g32', 'warp_plain', 'cta']; A = ['hs', 'ig', 'rp', 'ps', 'pl', 'ts']
for n in sorted({k[0] for k in M}):
    print(f'\n== {n} actors | variant: all apps | ' + ' '.join(A))
    for v in V:
        ap = [a for a in A if (n, v, a) in M and (n, 'base', a) in M]
        if ap: print(f'{v:11s} {gm(M[n, v, a]/M[n, "base", a] for a in ap):.2f} | ' + ' '.join(f'{M[n, v, a]/M[n, "base", a]:.2f}' for a in ap), f'({len(ap)})')
