#!/usr/bin/env python3
# GH200 Nsight Compute results for bf, pm, tm (results/prof_new3_gh200/ncu, 256 actors, size 16, R = 8):
# log-log R^2 of free-running time vs warp instructions, and ratios to o1s0e1 for five designs. Markdown to stdout.
import csv, glob, math, os, statistics, collections
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'results')
APPS = ['bf', 'pm', 'tm']
ALL36 = [f'o{o}s{s}e{e}' for o in range(4) for s in range(3) for e in range(3)]
M = dict(inst='smsp__inst_executed.sum', l2='lts__t_requests.sum', atom='lts__t_sectors_op_atom.sum',
         simt='smsp__thread_inst_executed_per_inst_executed.ratio', dram='dram__bytes.sum')
def gm(v): return math.exp(sum(map(math.log, v)) / len(v))
def num(x): return float(x.replace(',', ''))
T = collections.defaultdict(list)
for a in APPS:
    for x in csv.DictReader(open(f'{R}/h200b_{a}_256.csv')):
        if x['status'] == 'PASS' and x['size'] == '16': T[(a, x['design'])].append(int(x['ns']))
T = {k: statistics.median(v) for k, v in T.items()}
P = {}
for a in APPS:
    for d in ALL36:
        fn = f'{R}/prof_new3_gh200/ncu/{d}_{a}.csv'
        rows = [r for r in csv.reader(l for l in open(fn) if l.startswith('"'))] if os.path.exists(fn) else []
        if len(rows) >= 3 and all(m in rows[0] for m in M.values()):
            P[(a, d)] = {k: num(rows[-1][rows[0].index(m)]) for k, m in M.items()}
print('| App | designs | log-log R^2 (free-running time vs instructions) |\n|---|---|---|')
for a in APPS:
    pts = [(math.log(P[(a, d)]['inst']), math.log(T[(a, d)])) for d in ALL36 if (a, d) in P and (a, d) in T]
    x, y = zip(*pts)
    print(f'| {a} | {len(pts)} | {statistics.correlation(x, y) ** 2:.2f} |')
print('\nRatio to `o1s0e1`, geomean over bf, pm, tm\n')
print('| Design | Warp instr. | L2 requests | L2 atomic sectors | SIMT eff. | DRAM bytes |\n|---|---|---|---|---|---|')
for d in ('o2s0e1', 'o3s0e1', 'o1s1e1', 'o1s2e1'):
    r = [gm([P[(a, d)][m] / P[(a, 'o1s0e1')][m] for a in APPS]) for m in ('inst', 'l2', 'atom', 'simt', 'dram')]
    print(f'| `{d}` | ' + ' | '.join(f'{v:.2f}' for v in r) + ' |')
