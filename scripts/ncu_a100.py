# Summarize results/prof/ncu/*.csv (raw page, one kernel each): table for a few designs and per-app ratios to o1s0e1.
import csv, sys, glob, collections, os
sys.path.insert(0, 'scripts')
from agg import gm
K = dict(t='gpu__time_duration.sum', inst='smsp__inst_executed.sum', issued='smsp__inst_issued.sum',
         simt='smsp__thread_inst_executed_per_inst_executed.ratio', l2='lts__t_requests.sum',
         atom='lts__t_sectors_op_atom.sum', dram='dram__bytes.sum', cyc='smsp__cycles_active.avg')
STALL = 'smsp__average_warps_issue_stalled_%s_per_issue_active.ratio'
STALLS = ['long_scoreboard', 'short_scoreboard', 'barrier', 'membar', 'lg_throttle', 'wait', 'mio_throttle', 'drain', 'no_instruction', 'sleeping']
def num(x): return float(x.replace(',', ''))
def load(d, app):
    f = f'results/prof/ncu/{d}_{app}.csv'
    rows = [r for r in csv.reader(l for l in open(f) if l.startswith('"'))]
    if len(rows) < 3: return None
    h, v = rows[0], rows[-1]
    out = {k: num(v[h.index(m)]) for k, m in K.items() if m in h}
    out['stalls'] = {s: num(v[h.index(STALL % s)]) for s in STALLS if STALL % s in h}
    return out
D = {}
for f in glob.glob('results/prof/ncu/*.csv'):
    d, app = os.path.basename(f)[:-4].split('_')
    x = load(d, app)
    if x: D[(d, app)] = x
print(len(D), 'profiles')
for app in ('hs', 'ig', 'rp', 'ps', 'pl', 'ts'):
    print(f'\n{app}:')
    print('| Design | Time (us) | Warp instr. | L2 requests | L2 atomic sectors | SIMT eff. | DRAM bytes | top stall |')
    for d in ('o1s0e1', 'o2s0e1', 'o3s0e1', 'o1s1e1', 'o1s2e1'):
        x = D.get((d, app))
        if not x: continue
        top = max(x['stalls'], key=x['stalls'].get)
        print(f"| {d} | {x['t']/1e3:.0f} | {x['inst']/1e6:.2f}M | {x['l2']/1e6:.2f}M | {x['atom']/1e6:.2f}M | {x['simt']/32:.2f} | {x['dram']/1e3:.0f}K | {top} {x['stalls'][top]:.1f} |")
print('\nGeomean over the 6 apps, ratio to o1s0e1 (MPSC-actor, thread sender):')
for d in ('o2s0e1', 'o3s0e1', 'o1s1e1', 'o1s2e1'):
    r = {m: gm(D[(d, a)][m] / D[('o1s0e1', a)][m] for a in ('hs', 'ig', 'rp', 'ps', 'pl', 'ts') if (d, a) in D and D[(d, a)].get(m) and D[('o1s0e1', a)].get(m))
         for m in ('inst', 'l2', 'atom', 'simt', 'dram')}
    print(f'- {d}: ' + ', '.join(f'{m} {v:.2f}' for m, v in r.items()))
