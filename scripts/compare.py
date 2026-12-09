# Compare NVIDIA slowdowns with SimX. Usage (from nvidia_ver/): python3 scripts/compare.py results/*.csv
# Slowdown = median time / best design's median time in the same (gpu, machine, app, size).
# Env APPS=hs,ig,rp restricts the apps (default: all six). Only groups where every compared design ran (PASS) are used, and SimX is restricted
# to the same designs, apps and sizes, so the two sides average the same cells.
import csv, sys, statistics, collections, os
sys.path.insert(0, 'scripts')
from agg import gm, load_simx, slowdowns, AX, level
APP = {'hs': 'histogram', 'ig': 'index gather', 'rp': 'random permutation', 'ps': 'PageRank push', 'pl': 'PageRank pull', 'ts': 'topological sort'}
SZ = {('hs', 16): 'm16', ('hs', 256): 'm256', ('hs', 4096): 'm4096',
      ('ig', 16): 'm16', ('ig', 256): 'm256', ('ig', 4096): 'm4096',
      ('rp', 16): 'l16', ('rp', 256): 'l256', ('rp', 4096): 'l4096',
      ('ps', 4): 'l4', ('ps', 16): 'l16', ('ps', 64): 'l64', ('pl', 4): 'l4', ('pl', 16): 'l16', ('pl', 64): 'l64',
      ('ts', 4): 'l4', ('ts', 16): 'l16', ('ts', 256): 'l256'}
times = collections.defaultdict(list)
for f in sys.argv[1:]:
    for r in csv.DictReader(l for l in open(f) if not l.startswith('SWEEP')):
        if r['status'] == 'PASS' and r['app'] in os.environ.get('APPS', 'hs,ig,rp,ps,pl,ts').split(','):
            times[(r['gpu'], r['machine'], r['actors'], APP[r['app']], SZ[(r['app'], int(r['size']))], r['design'])].append(int(r['ns']))
nv = [dict(machine=k[0] + '/' + k[1], actors=int(k[2]), app=k[3], size=k[4], design=k[5], t=statistics.median(v))
      for k, v in times.items()]
# keep complete groups only
groups = collections.defaultdict(set)
for r in nv: groups[(r['machine'], r['app'], r['size'])].add(r['design'])
designs = set.intersection(*groups.values()) if groups else set()
nv = slowdowns([r for r in nv if r['design'] in designs])
cells = {(r['app'], r['size']) for r in nv}
simx = slowdowns([r for r in load_simx() if r['machine'] == '4x4x16' and r['design'] in designs])
simx = [r for r in simx if (r['app'], r['size']) in cells]
def table(rows, label):
    print(f'\n## {label}: {len(rows)} runs, {len(designs)} designs')
    by_m = collections.defaultdict(list)
    for r in rows: by_m[r['machine']].append(r)
    for m, rs in sorted(by_m.items()):
        print(f'\n### {m}')
        for ax in 'ose':
            vals = collections.defaultdict(list)
            for r in rs: vals[level(r['design'], ax)].append(r['sd'])
            print(f'- {ax}: ' + ', '.join(f'{AX[ax][k]} {gm(v):.2f}' for k, v in sorted(vals.items())))
        d = collections.defaultdict(list)
        for r in rs: d[r['design']].append(r['sd'])
        rank = sorted(d, key=lambda x: gm(d[x]))
        print('- best 5: ' + ', '.join(f'{x} {gm(d[x]):.2f}' for x in rank[:5]))
        print('- worst 3: ' + ', '.join(f'{x} {gm(d[x]):.2f}' for x in rank[-3:]))
        wins = collections.Counter(min((r for r in rs if (r['app'], r['size']) == c), key=lambda r: r['t'])['design']
                                   for c in {(r['app'], r['size']) for r in rs})
        print('- best per (app,size): ' + ', '.join(f'{k} x{v}' for k, v in wins.most_common()))
        # sender x topology interaction (geomean over termination)
        print('- sender per topology: ' + '; '.join(
            AX['o'][o] + ' ' + '/'.join(f'{gm([r["sd"] for r in rs if level(r["design"],"o")==o and level(r["design"],"s")==s]):.2f}'
                                         for s in range(3)) for o in sorted({level(r['design'], 'o') for r in rs})))
table(simx, 'SimX 4x4x16 (256 actors)')
table(nv, 'NVIDIA')
