#!/usr/bin/env python3
# Nsight Compute / Nsight Systems summary, A100 vs H100, as markdown on stdout.
# Inputs: results/prof/ncu (A100, 6 apps), results/h100_prof/{ncu,nsys} (H100, 9 apps); 256 actors, mid input, 1 run each.
# Ratios are geomeans over the apps a GPU has, of design / o1s0e1 in the same app.
import csv, glob, math, os, re, statistics, collections
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'results')
APPS = ['hs', 'ps', 'tm', 'ig', 'pl', 'pm', 'rp', 'ts', 'bf']
K = dict(time='gpu__time_duration.sum', inst='smsp__inst_executed.sum', simt='smsp__thread_inst_executed_per_inst_executed.ratio',
         l2='lts__t_requests.sum', atom='lts__t_sectors_op_atom.sum', l2hit='lts__t_sector_hit_rate.pct', dram='dram__bytes.sum')
STALL = 'smsp__average_warps_issue_stalled_%s_per_issue_active.ratio'
STALLS = ['long_scoreboard', 'short_scoreboard', 'barrier', 'membar', 'lg_throttle', 'wait', 'mio_throttle', 'drain', 'no_instruction',
          'branch_resolving', 'math_pipe_throttle', 'dispatch_stall', 'sleeping', 'imc_miss', 'misc', 'not_selected', 'selected']
SRC = {'A100': f'{R}/prof/ncu', 'H100': f'{R}/h100_prof/ncu'}
DES = [('o1s0e1', 'per-actor / thread / global'), ('o0s0e1', 'SPSC'), ('o2s0e1', 'per-warp queues'), ('o3s0e1', 'per-CTA queues'),
       ('o1s1e1', 'warp senders'), ('o1s2e1', 'CTA senders'), ('o1s0e0', 'done markers'), ('o0s0e0', 'baseline')]

def num(x): return float(x.replace(',', ''))
def gm(v):
    v = [x for x in v if x > 0]
    return math.exp(sum(map(math.log, v)) / len(v)) if v else float('nan')
def f(x, d=2): return '-' if x != x else f'{x:.{d}f}'
def load(dirn):
    D = {}
    for fn in glob.glob(f'{dirn}/*.csv'):
        d, a = os.path.basename(fn)[:-4].split('_')
        rows = [r for r in csv.reader(l for l in open(fn) if l.startswith('"'))]
        if len(rows) < 3: continue
        h, v = rows[0], rows[-1]
        x = {k: num(v[h.index(m)]) for k, m in K.items() if m in h}
        x['stall'] = {s: num(v[h.index(STALL % s)]) for s in STALLS if STALL % s in h}
        D[(d, a)] = x
    return D
G = {g: load(p) for g, p in SRC.items()}
apps = {g: sorted({a for _, a in D}, key=APPS.index) for g, D in G.items()}
COMMON = [a for a in APPS if all(a in apps[g] for g in G)]
print(f"Profiles: " + ', '.join(f'{g} {len(D)} ({len(apps[g])} apps)' for g, D in G.items()) + f". Side-by-side rows use the apps both GPUs have: {', '.join(COMMON)}.\n")

def ratio(D, d, m, al):
    return gm(D[(d, a)][m] / D[('o1s0e1', a)][m] for a in al if (d, a) in D and ('o1s0e1', a) in D and D[('o1s0e1', a)].get(m))
print('### Design / `o1s0e1` (geomean over apps; A100 / H100)\n')
cols = [('time', 'kernel time'), ('inst', 'warp instr.'), ('simt', 'active lanes / instr.'), ('l2', 'L2 requests'), ('atom', 'L2 atomic sectors'), ('dram', 'DRAM bytes')]
print('| Design | ' + ' | '.join(c for _, c in cols) + ' |\n|---|' + '---|' * len(cols))
for d, n in DES:
    print(f'| `{d}` {n} | ' + ' | '.join(f"{f(ratio(G['A100'], d, m, COMMON))} / {f(ratio(G['H100'], d, m, COMMON))}" for m, _ in cols) + ' |')

print('\n### `o1s0e1` absolute (mean over apps)\n')
print('| GPU | apps | active lanes per warp instr. (of 32) | L2 hit % | top 3 stall reasons (warps stalled per issue) |\n|---|---|---|---|---|')
for g, D in G.items():
    al = [a for a in COMMON if ('o1s0e1', a) in D]
    if not al: continue
    st = {s: statistics.mean(D[('o1s0e1', a)]['stall'].get(s, 0) for a in al) for s in STALLS if s not in ('selected',)}
    top = sorted(st, key=st.get, reverse=True)[:3]
    print(f"| {g} | {len(al)} | {statistics.mean(D[('o1s0e1', a)]['simt'] for a in al):.1f} | {statistics.mean(D[('o1s0e1', a)].get('l2hit', float('nan')) for a in al):.1f} | "
          + ', '.join(f'{s} {st[s]:.1f}' for s in top) + ' |')

print('\n### Stall reasons by design (H100, warps stalled per issued instruction, mean over all H100 apps)\n')
D = G['H100']; al = apps['H100']
top = ['long_scoreboard', 'lg_throttle', 'membar', 'barrier', 'branch_resolving', 'no_instruction', 'wait', 'short_scoreboard']
print('| Design | ' + ' | '.join(top) + ' | total |\n|---|' + '---|' * (len(top) + 1))
for d, n in DES:
    v = [D[(d, a)]['stall'] for a in al if (d, a) in D]
    if not v: continue
    m = {s: statistics.mean(x.get(s, 0) for x in v) for s in STALLS if s != 'selected'}
    print(f'| `{d}` | ' + ' | '.join(f'{m[s]:.1f}' for s in top) + f' | {sum(m.values()):.1f} |')

# run time against warp instructions (log-log R^2), per app and GPU, needs the plain-run medians
def plain(prefix):
    t = collections.defaultdict(list)
    for fn in glob.glob(f'{R}/{prefix}_paper_*_256.csv'):
        for x in csv.DictReader(open(fn)):
            if x.get('status') == 'PASS': t[(x['app'], int(x['size']), x['design'])].append(int(x['ns']))
    return {k: statistics.median(v) for k, v in t.items()}
MID = {a: 256 if a in ('hs', 'ig', 'rp') else 16 for a in APPS}
def r2(x, y):
    mx, my = statistics.mean(x), statistics.mean(y)
    return sum((a - mx) * (b - my) for a, b in zip(x, y)) ** 2 / (sum((a - mx) ** 2 for a in x) * sum((b - my) ** 2 for b in y))
print('\n### Run time against warp instructions (36 designs; log-log R^2 of plain-run time vs Nsight Compute warp instructions)\n')
P = {'A100': plain('a100'), 'H100': plain('h100')}
print('| App | A100 | H100 |\n|---|---|---|')
for a in APPS:
    row = []
    for g in ('A100', 'H100'):
        pts = [(math.log(G[g][(d, a)]['inst']), math.log(P[g][(a, MID[a], d)])) for d in {d for d, b in G[g] if b == a} if (a, MID[a], d) in P[g]]
        row.append(f'{r2(*zip(*pts)):.2f}' if len(pts) > 2 else '-')
    print(f'| {a} | ' + ' | '.join(row) + ' |')

# Nsight Systems: kernel time against the plain run's own timer
print('\n### Nsight Systems (H100): kernel time under nsys vs the plain run (median of 3)\n')
v, n = [], 0
for fn in glob.glob(f'{R}/h100_prof/nsys/*.txt'):
    d, a = os.path.basename(fn)[:-4].split('_')
    txt = open(fn).read()
    m = re.search(r"cuda_gpu_kern_sum.*?\n\s*-+.*?\n\s*[\d.]+\s+([\d,]+)\s+(\d+)", txt, re.S)
    if not m or (a, MID[a], d) not in P['H100']: continue
    n += 1; v.append(num(m.group(1)) / int(m.group(2)) / P['H100'][(a, MID[a], d)])
if v: print(f'{n} profiles; nsys kernel time / plain-run time: median {statistics.median(v):.2f}, 10th-90th percentile {sorted(v)[len(v)//10]:.2f} to {sorted(v)[9*len(v)//10]:.2f}.')
