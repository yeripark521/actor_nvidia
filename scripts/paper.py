#!/usr/bin/env python3
# A100 counterparts of the tables and figures in the paper draft, as markdown on stdout.
# Definitions: time = median of PASS reps (wall ns); a "slowdown" is the geomean over the nine apps of time / time of the
# best overall design o1s0e1 (as the paper's Fig. 4); speedup = baseline o0s0e0 time / design time. Large inputs unless said.
import csv, glob, math, os, statistics, collections
PREFIX = os.environ.get('GPUP', 'a100')  # result-file prefix: a100, h100, ...
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'results')
APPS = ['hs', 'ps', 'tm', 'ig', 'pl', 'pm', 'rp', 'ts', 'bf']
SIZES = {a: [16, 256, 4096] if a in ('hs', 'ig', 'rp') else [4, 16, 256] if a == 'ts' else [4, 16, 64] for a in APPS}
LARGE = {a: SIZES[a][2] for a in APPS}
ALL36 = [f'o{o}s{s}e{e}' for o in range(4) for s in range(3) for e in range(3)]
BEST, BASE = 'o1s0e1', 'o0s0e0'
Q = ['SPSC', 'per-actor', 'per-warp', 'per-CTA']

def gm(v):
    v = list(v)
    return math.exp(sum(map(math.log, v)) / len(v)) if v else float('nan')
def corr(x, y):  # Pearson r (statistics.correlation needs Python 3.10)
    mx, my = statistics.mean(x), statistics.mean(y)
    sxy = sum((a - mx) * (b - my) for a, b in zip(x, y))
    return sxy / math.sqrt(sum((a - mx) ** 2 for a in x) * sum((b - my) ** 2 for b in y))
def f(x, d=2): return '-' if x != x else f'{x:.{d}f}'
def load(pattern):
    t, st = collections.defaultdict(list), collections.Counter()
    for fn in glob.glob(f'{R}/{pattern}'):
        for x in csv.DictReader(open(fn)):
            if 'status' not in x: continue
            st[x['status']] += 1
            if x['status'] == 'PASS': t[(x['app'], int(x['size']), x['design'])].append(int(x['ns']))
    return {k: statistics.median(v) for k, v in t.items()}, st
def merge(patterns):
    t, st = {}, collections.Counter()
    for p in patterns:
        a, b = load(p); t.update(a); st += b
    return t, st
def apps_glob(fmt): return [fmt.format(a=a) for a in APPS]

T256, S256 = merge(apps_glob(f'{PREFIX}_paper_{{a}}_256.csv'))
T64, S64 = merge(apps_glob(f'{PREFIX}_paper_{{a}}_64.csv'))

def rel(t, d, ref=BEST, size=None):
    """geomean over apps of time(d) / time(ref) at the large (or given index) size; returns (value, apps used)"""
    v = []
    for a in APPS:
        s = LARGE[a] if size is None else SIZES[a][size]
        if (a, s, d) in t and (a, s, ref) in t: v.append(t[(a, s, d)] / t[(a, s, ref)])
    return gm(v), len(v)

print('## Run status\n')
for name, st in (('256 actors', S256), ('64 actors', S64)):
    print(f'- {name}: ' + ', '.join(f'{k} {v}' for k, v in sorted(st.items())))

print('\n## IV-A Overview (256 actors, large inputs)\n')
print('| App | speedup of `o1s0e1` over baseline | median design | fastest design | `o1s0e1` / fastest | slowest design |\n|---|---|---|---|---|---|')
col = collections.defaultdict(list)
for a in APPS:
    s = LARGE[a]
    v = {d: T256[(a, s, d)] for d in ALL36 if (a, s, d) in T256}
    if BASE not in v or BEST not in v:
        print(f'| {a} | - | - | - | - | ({len(v)} designs finished, baseline missing) |'); continue
    best, worst, med = min(v, key=v.get), max(v, key=v.get), statistics.median(v.values())
    for k, x in (('b', v[BASE] / v[BEST]), ('m', v[BASE] / med), ('r', v[BEST] / v[best])): col[k].append(x)
    print(f'| {a} | {v[BASE]/v[BEST]:.1f}x | {v[BASE]/med:.1f}x | `{best}` | {v[BEST]/v[best]:.2f} | `{worst}` |')
print(f'| geomean | {gm(col["b"]):.1f}x | {gm(col["m"]):.1f}x | | {gm(col["r"]):.2f} | |\n')
cells = slowest = within = 0; worst_r = 0.0
for a in APPS:
    for s in SIZES[a]:
        v = {d: T256[(a, s, d)] for d in ALL36 if (a, s, d) in T256}
        if BEST not in v: continue
        cells += 1; slowest += BASE in v and max(v, key=v.get) == BASE
        r = v[BEST] / min(v.values()); within += r <= 1.037; worst_r = max(worst_r, r)
print(f'All {cells} (app, size) cells: baseline is the slowest in {slowest}; `o1s0e1` is within 3.7% of the fastest in {within}; its worst ratio is {worst_r:.2f}.\n')

def ranks(v):
    o = sorted(v, key=v.get); return {d: i for i, d in enumerate(o)}
rho = []
for si in range(3):
    for i, a in enumerate(APPS):
        for b in APPS[i + 1:]:
            c = [d for d in ALL36 if (a, SIZES[a][si], d) in T256 and (b, SIZES[b][si], d) in T256]
            ra = ranks({d: T256[(a, SIZES[a][si], d)] for d in c}); rb = ranks({d: T256[(b, SIZES[b][si], d)] for d in c})
            n = len(c)
            if n > 2: rho.append(1 - 6 * sum((ra[d] - rb[d]) ** 2 for d in c) / (n * (n * n - 1)))
if rho: print(f'Spearman rank correlation between apps (same size class): median {statistics.median(rho):.2f}, minimum {min(rho):.2f}.\n')
print('Best 5 designs, geomean time vs `o1s0e1`: ' + ', '.join(f'`{d}` {rel(T256, d)[0]:.2f}' for d in sorted(ALL36, key=lambda d: rel(T256, d)[0])[:5]) + '\n')

def axis_table(t, size=None):
    rows = [('per-actor / thread / global (`o1s0e1`)', 'o1s0e1'), ('SPSC queues', 'o0s0e1'), ('per-warp queues', 'o2s0e1'), ('per-CTA queues', 'o3s0e1'),
            ('warp senders', 'o1s1e1'), ('CTA senders', 'o1s2e1'), ('done markers', 'o1s0e0'), ('per-CTA counters', 'o1s0e2')]
    return {n: rel(t, d, size=size) for n, d in rows}

print('## IV-A/C One choice changed at a time (256 actors, large; time vs `o1s0e1`)\n')
paper = {'SPSC queues': '43', 'per-warp queues': '1.30', 'per-CTA queues': '1.56', 'warp senders': '3.64', 'CTA senders': '2.00', 'done markers': '1.20',
         'per-CTA counters': 'within 3%', 'per-actor / thread / global (`o1s0e1`)': '1.00'}
if PREFIX == 'a100':
    print('| Change | SimX (paper) | A100 | apps |\n|---|---|---|---|')
    for n, (v, k) in axis_table(T256).items(): print(f'| {n} | {paper[n]} | {f(v)} | {k} |')
else:  # side by side with the A100 run
    A = axis_table(merge(apps_glob('a100_paper_{a}_256.csv'))[0])
    print(f'| Change | SimX (paper) | A100 | {PREFIX.upper()} | apps |\n|---|---|---|---|---|')
    for n, (v, k) in axis_table(T256).items(): print(f'| {n} | {paper[n]} | {f(A[n][0])} | {f(v)} | {k} |')
print('\n## IV-C Queue topology x sender (global counters, 256 actors, large; time vs `o1s0e1`)\n')
print('| Sender | ' + ' | '.join(Q) + ' |\n|---|---|---|---|---|')
for s, n in enumerate(('thread', 'warp', 'CTA')):
    print(f'| {n} | ' + ' | '.join(f(rel(T256, f"o{o}s{s}e1")[0]) for o in range(4)) + ' |')
print('\n## IV-C Termination x topology (thread senders, large; time vs global counters of the same topology)\n')
print('| Termination | ' + ' | '.join(Q) + ' |\n|---|---|---|---|---|')
for e, n in ((0, 'done markers'), (2, 'per-CTA counters')):
    print(f'| {n} | ' + ' | '.join(f(rel(T256, f"o{o}s0e{e}", f"o{o}s0e1")[0]) for o in range(4)) + ' |')

for title, src in (('V-A Actors (large inputs)', None), ('V-A Input size (256 actors)', 1)):
    print(f'\n## {title}: time vs `o1s0e1` at the same point\n')
    if src is None: cols = [('64', axis_table(T64)), ('256', axis_table(T256))]
    else: cols = [('small', axis_table(T256, 0)), ('mid', axis_table(T256, 1)), ('large', axis_table(T256, 2))]
    print('| Option | ' + ' | '.join(c for c, _ in cols) + ' |\n|---|' + '---|' * len(cols))
    for n in cols[0][1]: print(f'| {n} | ' + ' | '.join(f(t[n][0]) for _, t in cols) + ' |')

TR = {(r, n): merge(apps_glob(f'{PREFIX}_Rsweep_{{a}}_R{r}_{n}.csv'))[0] for r in (1, 2, 4, 8, 16) for n in (256, 4096, 32768)}
print('\n## V-A Weak scaling of `o1s0e1` (large input per actor; time relative to 64 actors, geomean)\n')
pts = [('64', T64), ('256', T256), ('4096', TR[(8, 4096)]), ('32768', TR[(8, 32768)])]
print('| ' + ' | '.join(['Design'] + [p for p, _ in pts]) + ' |\n|---|' + '---|' * len(pts))
for d in ('o1s0e1', 'o2s0e1', 'o3s0e1'):
    row = []
    for _, t in pts:
        v = [t[(a, LARGE[a], d)] / T64[(a, LARGE[a], d)] for a in APPS if (a, LARGE[a], d) in t and (a, LARGE[a], d) in T64]
        row.append(f'{f(gm(v))} ({len(v)})')
    print(f'| `{d}` | ' + ' | '.join(row) + ' |')

print('\n## V-C Machine shape (analog: CTA size at a fixed actor count; large inputs)\n')
SH = {}
for name, m in (('8 x 32', '8x1x32'), ('2 x 128', '2x4x32'), ('1 x 256', '1x8x32'), ('2 x 32 (64 actors)', '2x1x32')):
    t = collections.defaultdict(list)
    for a in APPS:
        fn = f'{R}/{PREFIX}_paper_{a}_shape.csv'
        if os.path.exists(fn):
            for x in csv.DictReader(open(fn)):
                if x['status'] == 'PASS' and x['machine'] == m: t[(x['app'], int(x['size']), x['design'])].append(int(x['ns']))
    SH[name] = {k: statistics.median(v) for k, v in t.items()}
cols = [('8 x 32', SH['8 x 32']), ('4 x 64 (main)', T256), ('2 x 128', SH['2 x 128']), ('1 x 256', SH['1 x 256']), ('2 x 32', SH['2 x 32 (64 actors)']), ('1 x 64 (main)', T64)]
print('CTAs x threads. First four columns: 256 actors; last two: 64 actors.\n')
print('| | ' + ' | '.join(c for c, _ in cols) + ' |\n|---|' + '---|' * len(cols))
row = []
for i, (_, t) in enumerate(cols):
    ref = T256 if i < 4 else T64
    row.append(f(gm(t[(a, LARGE[a], BEST)] / ref[(a, LARGE[a], BEST)] for a in APPS if (a, LARGE[a], BEST) in t)))
print('| `o1s0e1` run time vs main shape | ' + ' | '.join(row) + ' |')
tabs = [axis_table(t) for _, t in cols]
for n in tabs[0]:
    if not n.startswith('per-actor /'): print(f'| {n} (vs `o1s0e1`) | ' + ' | '.join(f(x[n][0]) for x in tabs) + ' |')

print('\n## VI-A Receive batch R (large inputs, geomean time vs R = 8 of the same design)\n')
TX = {r: merge(apps_glob(f'{PREFIX}_paper_{{a}}_Rx{r}.csv'))[0] for r in (1, 2, 4, 8, 16)}
print('| Actors | Design | R=1 | R=2 | R=4 | R=8 | R=16 |\n|---|---|---|---|---|---|---|')
for n in (256, 4096, 32768):
    for d in ('o1s0e1', 'o2s0e1', 'o3s0e1', 'o0s2e1'):
        src = TX if d == 'o0s2e1' else {r: TR[(r, n)] for r in (1, 2, 4, 8, 16)}
        if d == 'o0s2e1' and n != 256: continue
        row = [gm(src[r][(a, LARGE[a], d)] / src[8][(a, LARGE[a], d)] for a in APPS if (a, LARGE[a], d) in src[r] and (a, LARGE[a], d) in src[8]) for r in (1, 2, 4, 8, 16)]
        print(f'| {n} | `{d}` | ' + ' | '.join(map(f, row)) + ' |')
print('\n**Each topology at its own best R** (thread senders, global counters; time vs `o1s0e1` at its best R; geomean over apps)\n')
print('| Actors | per-actor | per-warp | per-CTA |\n|---|---|---|---|')
for n in (256, 4096, 32768):
    def best(a, d): return min(TR[(r, n)][(a, LARGE[a], d)] for r in (1, 2, 4, 8, 16) if (a, LARGE[a], d) in TR[(r, n)])
    have = [a for a in APPS if all((a, LARGE[a], 'o1s0e1') in TR[(r, n)] for r in (1, 2, 4, 8, 16))]
    print(f'| {n} | ' + ' | '.join(f(gm(best(a, f"o{o}s0e1") / best(a, "o1s0e1") for a in have)) for o in (1, 2, 3)) + ' |')
print('\n**R = 1 on per-actor queues with every sender and termination** (256 actors, large; time vs R = 8 of the same design)\n')
print('| Sender | done markers | global | per-CTA |\n|---|---|---|---|')
for s, n in enumerate(('thread', 'warp', 'CTA')):
    row = []
    for e in range(3):
        d = f'o1s{s}e{e}'
        src = TX if e == 0 else {1: TR[(1, 256)], 8: TR[(8, 256)]}
        row.append(f(gm(src[1][(a, LARGE[a], d)] / src[8][(a, LARGE[a], d)] for a in APPS if (a, LARGE[a], d) in src[1] and (a, LARGE[a], d) in src[8])))
    print(f'| {n} | ' + ' | '.join(row) + ' |')

# ---- per-step split
STEPS = ['loop', 'main', 'claim', 'publish', 'recv', 'handler', 'term', 'done']
raw = collections.defaultdict(list)
for a in APPS:
    fn = f'{R}/{PREFIX}_paper_{a}_steps.csv'
    if os.path.exists(fn):
        for x in csv.DictReader(open(fn)):
            raw[(x['app'], x['design'])].append([int(x[s]) for s in STEPS])
M = {k: [statistics.median(c) for c in zip(*v)] for k, v in raw.items()}
def share(d, a): return [x / sum(M[(a, d)]) for x in M[(a, d)]]
print('\n## IV-B Time per runtime step, `o1s0e1` (256 actors, large; % of thread time)\n')
names = ['loop+term+done', 'main loop', 'claim', 'publish', 'receive', 'handler']
def six(v): return [v[0] + v[6] + v[7], v[1], v[2], v[3], v[4], v[5]]
print('| App | ' + ' | '.join(names) + ' |\n|---|' + '---|' * 6)
acc = []
for a in APPS:
    if (a, BEST) not in M: continue
    v = six(share(BEST, a)); acc.append(v)
    print(f'| {a} | ' + ' | '.join(f'{100*x:.0f}' for x in v) + ' |')
print('| mean | ' + ' | '.join(f'{100*statistics.mean(c):.0f}' for c in zip(*acc)) + ' |')
print('\n## IV-C Step split of each design (thread time, relative to the total of `o1s0e1` = 100, mean over apps)\n')
print('| Design | ' + ' | '.join(names) + ' | total |\n|---|' + '---|' * 7)
for d in [f'o{o}s{s}e1' for s in range(3) for o in range(4)] + ['o1s0e0', 'o1s0e2']:
    vals = [six([x / sum(M[(a, BEST)]) for x in M[(a, d)]]) for a in APPS if (a, d) in M and (a, BEST) in M]
    if not vals: continue
    m = [100 * statistics.mean(c) for c in zip(*vals)]
    print(f'| `{d}` | ' + ' | '.join(f'{x:.0f}' for x in m) + f' | {sum(m):.0f} |')
# instrumentation cost
ti, _ = merge(apps_glob(f'{PREFIX}_paper_{{a}}_steps_time.csv'))
v = [ti[k] / T256[k] for k in ti if k in T256]
if v: print(f'\nInstrumented / plain wall time: geomean {gm(v):.2f} ({len(v)} points).')

# ---- Nsight Compute: does run time follow the warp instruction count?
print('\n## IV-A Run time against warp instructions (Nsight Compute, 256 actors, mid input; 36 designs per app)\n')
print('| App | designs | log-log R^2 (time under no profiler vs instructions) |\n|---|---|---|')
for a in APPS:
    pts = []
    s = SIZES[a][1]
    base = os.environ.get('PROFDIR') or ('prof_new3' if a in ('bf', 'pm', 'tm') else 'prof')
    for d in ALL36:
        fn = f'{R}/{base}/ncu/{d}_{a}.csv'
        if not os.path.exists(fn) or (a, s, d) not in T256: continue
        rows = [r for r in csv.reader(l for l in open(fn) if l.startswith('"'))]
        if len(rows) < 3 or 'smsp__inst_executed.sum' not in rows[0]: continue
        pts.append((math.log(float(rows[-1][rows[0].index('smsp__inst_executed.sum')].replace(',', ''))), math.log(T256[(a, s, d)])))
    if len(pts) > 2:
        x, y = zip(*pts)
        print(f'| {a} | {len(pts)} | {corr(x, y) ** 2:.2f} |')
    else:
        print(f'| {a} | {len(pts)} | - |')
