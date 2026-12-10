# Nsight Compute at 4096 and 131072 actors (profile_scale.sh): table per scale, and geomean ratios to o1s0e1. Usage: ncu_scale.py <dir>
import csv, sys, glob, os, collections
sys.path.insert(0, 'scripts')
from agg import gm
d0 = sys.argv[1]
K = dict(t='gpu__time_duration.sum', inst='smsp__inst_executed.sum', simt='smsp__thread_inst_executed_per_inst_executed.ratio', l2='lts__t_requests.sum',
         atom='lts__t_sectors_op_atom.sum', dram='dram__bytes.sum', l2hit='lts__t_sector_hit_rate.pct', cyc='smsp__cycles_active.avg', iss='smsp__inst_issued.sum')
num = lambda x: float(x.replace(',', ''))
D = {}
for f in glob.glob(f'{d0}/*.csv'):
    parts = os.path.basename(f)[:-4].split('_')
    if len(parts) != 3: continue
    d, app, C = parts
    rows = [r for r in csv.reader(l for l in open(f) if l.startswith('"'))]
    if len(rows) < 3: continue
    h, v = rows[0], rows[-1]
    try: D[(d, app, int(C) * 64)] = {k: num(v[h.index(m)]) for k, m in K.items()}
    except (ValueError, IndexError): pass
for n in sorted({k[2] for k in D}):
    print(f'\n### {n} actors ({sum(1 for k in D if k[2] == n)} profiles)')
    apps = ('hs', 'ig', 'rp', 'ps', 'pl', 'ts')
    print('| Design | ' + ' | '.join(f'{a} time (ms)' for a in ('hs', 'ig', 'ps')) + ' | hs L2 atomic req. | hs DRAM (MB) | hs L2 hit % |')
    for d in ('o1s0e1', 'o2s0e1', 'o3s0e1', 'o1s1e1', 'o1s2e1'):
        row = [f"{D[(d, a, n)]['t']/1e6:.1f}" if (d, a, n) in D else '-' for a in ('hs', 'ig', 'ps')]
        h = D.get((d, 'hs', n))
        print(f'| {d} | ' + ' | '.join(row) + (f" | {h['atom']/1e6:.1f}M | {h['dram']/1e6:.0f} | {h['l2hit']:.0f} |" if h else ' | - | - | - |'))
    print('geomean over apps, ratio to o1s0e1:')
    for d in ('o2s0e1', 'o3s0e1', 'o1s1e1', 'o1s2e1'):
        r = {m: gm(D[(d, a, n)][m] / D[('o1s0e1', a, n)][m] for a in apps if (d, a, n) in D and ('o1s0e1', a, n) in D and D[('o1s0e1', a, n)][m] > 0 and D[(d, a, n)][m] > 0)
             for m in ('inst', 'l2', 'atom', 'dram', 'simt', 't')}
        print(f"- {d}: " + ', '.join(f'{m} {v:.2f}' for m, v in r.items()))
