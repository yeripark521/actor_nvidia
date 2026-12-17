#!/usr/bin/env python3
# Recompute every number of the paper's "Real GPUs" section from results/ and check it against what the text says.
# Writes exp_report/261216_paper_numbers.csv (text and table) and _fig_scaling.csv / _fig_heatmap.csv (the two figures).
# Rerun after the pending jobs; rows that depend on them pick up the new files by themselves.
import collections, contextlib, csv, glob, io, os, runpy, statistics, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
os.chdir(ROOT); sys.path.insert(0, 'scripts')
OUT = 'exp_report/261216_paper_numbers'

def run(script, *args):
    """run a script, return (its globals, what it printed)"""
    buf, argv = io.StringIO(), sys.argv
    sys.argv = [script, *args]
    with contextlib.redirect_stdout(buf): g = runpy.run_path(script)
    sys.argv = argv
    return g, buf.getvalue()

F, _ = run('scripts/paper_fig_gpu.py')     # also rewrites the two figures
H, _ = run('scripts/paper_gh200.py')
B, _ = run('scripts/paper_bestR.py')
_, report = run('scripts/paper.py')

gm, rel, APPS, MID, LARGE = F['gm'], F['rel'], F['APPS'], F['MID'], F['LARGE']
T, S, G = F['T'], F['S'], F['G']           # A100 at 256 actors, SimX, A100 by actor count
BEST, BASE = 'o1s0e1', 'o0s0e0'
ALL36 = [f'o{o}s{s}e{e}' for o in range(4) for s in range(3) for e in range(3)]
ROWS = []

def row(id_, where, what, gpu, values, paper, actors='', inputs='', batch='8', apps='', source='', digits=2, note=''):
    """values: computed numbers; paper: the numbers as printed (strings). A row matches if every printed number is
    the computed one at the printed precision (within one unit in the last printed place)."""
    ok = ''
    if paper:
        ok = 'yes' if len(values) == len(paper) else 'NO'
        for v, p in zip(values, paper):
            d = len(p.split('.')[1]) if '.' in p else 0
            if abs(float(p) - v) > 10 ** -d * 0.75: ok = 'NO'
    ROWS.append(dict(id=id_, location=where, quantity=what, gpu=gpu, actors=actors, inputs=inputs, batch=batch, apps=apps,
                     computed=' ; '.join(f'{v:.{digits}f}' for v in values), in_paper=' ; '.join(paper), match=ok,
                     source=source, note=note))

# ---- what carries over ---------------------------------------------------------
def baseline_slowest(t):
    cells = slow = 0
    for a in APPS:
        for s in sorted({k[1] for k in t if k[0] == a}):
            v = {d: t[(a, s, d)] for d in ALL36 if (a, s, d) in t}
            if BASE in v: cells += 1; slow += max(v, key=v.get) == BASE
    return [slow, cells]
A256, GH256 = 'results/a100_paper_<app>_256.csv', 'results/h200b_256.csv, h200c_256.csv, h200b_<bf|pm|tm>_256.csv'
row('C1', 'What carries over', 'cells (app, input) where the baseline is slowest ; all cells', 'A100', baseline_slowest(T), ['27', '27'], 256, 'all', apps=9, source=A256, digits=0)
thread = [all(rel(T, f'o{o}s0e1', LARGE)[0] <= rel(T, f'o{o}s{s}e1', LARGE)[0] for s in (1, 2)) for o in (1, 2, 3)]
row('C2', 'What carries over', 'shared queues (of 3) where thread senders are best', 'A100', [sum(thread)], ['3'], 256, 'large', apps=9, source=A256, digits=0)
row('C3', 'What carries over', 'per-CTA / global counters for per-actor, per-warp, per-CTA queues', 'A100',
    [rel(T, f'o{o}s0e2', LARGE, ref=f'o{o}s0e1')[0] for o in (1, 2, 3)], [], 256, 'large', apps=9, source=A256, note='text: "perform alike"')
sec = report.split('## IV-A Run time against warp instructions')[1].split('\n')
start = next(i for i, l in enumerate(sec) if 'log-log R^2' in l)
r2 = []
for l in sec[start + 2:]:
    if not l.startswith('|'): break
    r2.append(float(l.split('|')[3]))
row('C4', 'What carries over', 'log-log R^2 of run time against warp instructions: min ; max over apps', 'A100', [min(r2), max(r2)], ['0.92', '0.98'], 256, 'mid', apps=len(r2), source='scripts/paper.py, section IV-A (Nsight Compute, 36 designs per app)')
for id_, d, what, pa, ps in (('C5', 'o0s0e1', 'SPSC / per-actor', '13.5', '43'), ('C6', 'o1s1e1', 'warp / thread sender', '1.6', '3.6'),
                             ('C7', 'o1s2e1', 'CTA / thread sender', '1.05', '2.0')):
    row(id_, 'What carries over', what, 'A100', [rel(T, d, LARGE)[0]], [pa], 256, 'large', apps=9, source=A256, note='text: "cost almost nothing"' if id_ == 'C7' else '')
    row(id_ + 's', 'What carries over', what, 'SimX', [rel(S[256], d, LARGE)[0]], [ps], 256, 'large', apps=9, source='mitul/experimental/new/all_runs.zip (runs.csv)')

# ---- what changes ----------------------------------------------------------------
geo = F['geo'](T)
row('W1', 'What changes', 'speedup over the baseline: per-warp/thread/global ; per-actor/thread/global', 'A100', [geo[(2, 0, 1)], geo[(1, 0, 1)]], ['30', '18'], 256, 'large', apps=9, source=A256, digits=1)
row('W2', 'What changes', 'per-warp ; per-CTA over per-actor', 'A100', [rel(T, 'o2s0e1', LARGE)[0], rel(T, 'o3s0e1', LARGE)[0]], ['0.59', '0.63'], 256, 'large', apps=9, source=A256)
row('W3', 'What changes', 'per-warp ; per-CTA over per-actor', 'SimX', [rel(S[256], 'o2s0e1', LARGE)[0], rel(S[256], 'o3s0e1', LARGE)[0]], ['1.3', '1.6'], 256, 'large', apps=9, source='all_runs.zip')
t = B['t']; SWEEP = 'results/a100_Rsweep_<app>_R<batch>_<actors>.csv (scripts/paper_bestR.py)'
def batch_ratio(o, n): return gm(t[(a, 1, n, LARGE[a], f'o{o}s0e1')] / t[(a, 8, n, LARGE[a], f'o{o}s0e1')] for a in APPS)
one = {o: [batch_ratio(o, n) for n in (256, 4096, 32768)] for o in (1, 2, 3)}
row('W4', 'What changes', 'per-actor, batch 1 / batch 8: min ; max over 256, 4K, 32K', 'A100', [min(one[1]), max(one[1])], ['0.43', '0.58'], '256-32K', 'large', '1 vs 8', 9, SWEEP)
shared = one[2] + one[3]
row('W5', 'What changes', 'shared queues, batch 1 / batch 8: min ; max', 'A100', [min(shared), max(shared)], ['1.3', '1.8'], '256-32K', 'large', '1 vs 8', 9, SWEEP)
def best(o, n, batches):
    b = lambda a, q: min(t[(a, r, n, LARGE[a], f'o{q}s0e1')] for r in batches if (a, r, n, LARGE[a], f'o{q}s0e1') in t)
    return gm(b(a, o) / b(a, 1) for a in APPS)
for id_, o, name, paper in (('W6', 2, 'per-warp', ['1.18', '1.30', '1.48']), ('W7', 3, 'per-CTA', ['1.25', '1.44', '1.53'])):
    row(id_, 'What changes', f'{name} / per-actor, each at its best batch (256 ; 4K ; 32K)', 'A100', [best(o, n, (1, 2, 4, 8, 16)) for n in (256, 4096, 32768)], paper, '256;4K;32K', 'large', '1-16', 9, SWEEP)

# ---- why the default batch hurts ------------------------------------------------
# lane counts: exp_report/261211_REPORT.md, "IV-B Active lanes per step" (made by scripts/lanes_report.py)
rep = open('exp_report/261211_REPORT.md').read().split('### IV-B Active lanes per step')[1].split('\n###')[0]
vals = [float(l.split('**')[1]) for l in rep.split('\n') if l.startswith('|') and '**' in l]
assert len(vals) == 6
row('L1', 'Why the default batch', 'active lanes (of 32) in receive: per-actor ; per-warp ; per-CTA', 'A100', vals[0::2], ['9', '18', '20'], 256, 'large', apps=9, source='261211_REPORT.md IV-B', digits=1)
row('L2', 'Why the default batch', 'active lanes (of 32) in receive: per-actor ; per-warp ; per-CTA', 'GH200', vals[1::2], [], 256, 'large', apps=9, source='261211_REPORT.md IV-B', digits=1)
V = 'results/thr.csv + thr_new3.csv (scripts/paper_vote.py)'
def vote(files):
    out = {}
    for f in files:
        d = collections.defaultdict(list)
        if not os.path.exists(f'results/{f}'): continue
        for x in csv.DictReader(open(f'results/{f}')):
            if x['status'] == 'PASS': d[(x['variant'], x['app'], int(x['actors']), x['design'])].append(int(x['ns']))
        out.update({k: statistics.median(v) for k, v in d.items()})
    return out
def over(v, x, y, ns=(4096, 32768)):
    """per app: geomean over actor counts of variant x / variant y, per-actor queues"""
    r = collections.defaultdict(list)
    for (var, a, n, d) in v:
        if var == x and d == BEST and n in ns and (y, a, n, d) in v: r[a].append(v[(var, a, n, d)] / v[(y, a, n, d)])
    return {a: gm(q) for a, q in r.items()}, gm(z for q in r.values() for z in q)
va = vote(('thr.csv', 'thr_new3.csv'))
row('V1', 'Drain vote', 'per-actor over batch one: without vote ; with 16-lane vote', 'A100', [over(va, 'R8', 'R1')[1], over(va, 'T16', 'R1')[1]], ['1.70', '0.98'], '4K,32K', 'mid', apps=9, source=V)
row('V2', 'Drain vote', 'over batch one at thresholds 8 ; 16 ; 32 lanes', 'A100', [over(va, f'T{k}', 'R1')[1] for k in (8, 16, 32)], ['1.08', '0.98', '0.97'], '4K,32K', 'mid', apps=9, source=V)
gain = over(va, 'R8', 'T16')[0]
row('V3', 'Drain vote', 'gain over batch 8 for ig, pl, pm, rp: min ; max', 'A100', [min(gain[a] for a in ('ig', 'pl', 'pm', 'rp')), max(gain[a] for a in ('ig', 'pl', 'pm', 'rp'))], ['2.4', '2.6'], '4K,32K', 'mid', apps=4, source=V, note=' '.join(f'{a}={g:.2f}' for a, g in sorted(gain.items())))
row('V4', 'Drain vote', 'gain over batch 8 for bf, ts: min ; max', 'A100', sorted([gain['bf'], gain['ts']]), ['1.1', '1.2'], '4K,32K', 'mid', apps=2, source=V)
row('V5', 'Drain vote', 'BFS with vote / per-warp queues', 'A100', [va[('T16', 'bf', 256, BEST)] / va[('R8', 'bf', 256, 'o2s0e1')]], ['1.23'], 256, 'mid', apps=1, source=V)
row('V6', 'Drain vote', 'vote / batch 8 at 131K: bf ; tm (near 1 = no help)', 'A100', [va[('T16', a, 131072, BEST)] / va[('R8', a, 131072, BEST)] for a in ('bf', 'tm')], [], 131072, 'mid', apps=2, source=V, note='text: "does not help"')
gh = vote(('h200b_thr.csv', 'h200b_thr_new3.csv'))
n_gh = len({k[1] for k in gh})
row('V7', 'Table (GH200)', 'per-actor over batch one: without vote ; with vote', 'GH200', [over(gh, 'R8', 'R1')[1], over(gh, 'T16', 'R1')[1]], ['2.04', '1.03'] if n_gh == 6 else [], '4K,32K', 'mid', apps=n_gh, source='results/h200b_thr.csv (+ h200b_thr_new3.csv)', note='' if n_gh == 9 else 'bf, pm, tm pending: job 254733')

# ---- beyond the simulated sizes ----------------------------------------------------
tab = {(s, d, n): (v, c) for s, d, n, v, c in F['table']}
def a100(d, ns): return [tab[('A100', d, n)][0] for n in ns]
SC = 'results/a100_* by actor count (scripts/paper_fig_gpu.py)'
x = a100('o2s0e1', (64, 256, 1024, 4096, 16384)) + a100('o3s0e1', (64, 256, 1024, 4096, 16384))
row('S1', 'Beyond', 'shared / per-actor up to 16K: min ; max', 'A100', [min(x), max(x)], ['0.55', '0.75'], '64-16K', 'mid', apps=9, source=SC)
rs = F['runs32k']('o2s0e1')
row('S2', 'Beyond', 'per-warp / per-actor at 32K: median ; min ; max of runs', 'A100', [statistics.median(rs), min(rs), max(rs)], ['0.90', '0.79', '0.98'], 32768, 'mid', apps=9, source='a100_32768 + a100_repro_frozone2_R8_32768_* + var_a100.csv', note=f'{len(rs)} runs: ' + ' '.join(f'{v:.2f}' for v in rs))
rs3 = F['runs32k']('o3s0e1')
row('S3', 'Figure (scaling)', 'per-CTA / per-actor at 32K: median ; min ; max of runs', 'A100', [statistics.median(rs3), min(rs3), max(rs3)], [], 32768, 'mid', apps=9, source='as S2', note=f'{len(rs3)} runs')
def var_ratios(path, n, d):
    r = collections.defaultdict(lambda: collections.defaultdict(list))
    for q in csv.DictReader(open(path)):
        if q['status'] == 'PASS' and int(q['actors']) == n: r[q['round']][(q['app'], int(q['size']), q['design'])].append(int(q['ns']))
    return [rel({k: statistics.median(v) for k, v in r[i].items()}, d, MID) for i in sorted(r)]
w = var_ratios('results/var_a100.csv', 131072, 'o2s0e1')
row('S4', 'Beyond', 'per-warp / per-actor at 131K: min ; max of the runs', 'A100', [min([v for v, _ in w] + a100('o2s0e1', (131072,))), max(v for v, _ in w)], ['0.79', '0.88'], 131072, 'mid', apps='6-7', source='a100_scale_131072 + var_a100.csv', note='apps that finish differ between runs')
for path in sorted(glob.glob('results/var_*.csv')):
    for n in (4096, 16384, 32768, 131072):
        for d in ('o2s0e1', 'o3s0e1'):
            q = var_ratios(path, n, d)
            row(f'R-{os.path.basename(path)[4:-4]}-{n}-{d[:2]}', 'Repeat runs (not in the text)', f'{d} / o1s0e1: median ; min ; max over {len(q)} rounds', 'GH200' if 'h200' in path else 'A100',
                [statistics.median(v for v, _ in q), min(v for v, _ in q), max(v for v, _ in q)], [], n, 'mid', apps=max(c for _, c in q), source=path)
x = a100('o1s1e1', (64, 256, 1024, 4096, 16384, 32768))
row('S5', 'Beyond', 'warp / thread sender up to 32K: min ; max', 'A100', [min(x), max(x)], ['1.4', '1.5'], '64-32K', 'mid', apps=9, source=SC)
x = a100('o1s2e1', (64, 256, 1024, 4096, 16384, 32768))
row('S6', 'Beyond', 'CTA / thread sender up to 32K: max', 'A100', [max(x)], ['1.3'], '64-32K', 'mid', apps=9, source=SC)
x = a100('o1s0e2', (64, 256, 1024, 4096, 16384, 32768))
row('S7', 'Beyond', 'per-CTA / global counters up to 32K: max', 'A100', [max(x)], ['1.2'], '64-32K', 'mid', apps=9, source=SC)
row('S8', 'Beyond', 'done markers / global counters at 64 ; 1K ; 4K ; 16K ; 32K', 'A100', a100('o1s0e0', (64, 1024, 4096, 16384, 32768)), ['1.2', '3.6', '12', '42', '94'], '64-32K', 'mid', apps=9, source='a100_paper_*_64.csv (64); a100_done.csv (1K and up, job 254737)', digits=1)
def weak(data, a, b):
    v = [data[a][(p, MID[p], BEST)] / data[b][(p, MID[p], BEST)] for p in APPS if (p, MID[p], BEST) in data[a] and (p, MID[p], BEST) in data[b]]
    return gm(v), len(v)
row('S9', 'Beyond', 'best overall: time at 32K / time at 64 actors', 'A100', [weak(G, 32768, 64)[0]], ['1.9'], '64-32K', 'mid', apps=weak(G, 32768, 64)[1], source=SC, digits=1)
v, c = weak(G, 131072, 32768)
row('S10', 'Beyond + Table', 'best overall: time at 131K / time at 32K', 'A100', [v], ['4.9'], '32K-131K', 'mid', apps=c, source=SC, digits=1)

# ---- GH200 -------------------------------------------------------------------------
h, TH, GS = H['h'], H['T'], H['G']
row('G1', 'A second GPU', 'cells where the baseline is slowest ; all cells', 'GH200', baseline_slowest(TH), ['27', '27'], 256, 'all', apps=9, source=GH256, digits=0)
for id_, d, what, p in (('G2', 'o0s0e1', 'SPSC / per-actor', '11.6'), ('G3', 'o2s0e1', 'per-warp / per-actor', '0.60'), ('G4', 'o3s0e1', 'per-CTA / per-actor', '0.60'),
                        ('G5', 'o1s1e1', 'warp / thread sender', '1.39'), ('G6', 'o1s2e1', 'CTA / thread sender', '1.04')):
    row(id_, 'Table (GH200)', what, 'GH200', [rel(TH, d, LARGE)[0]], [p], 256, 'large', apps=9, source=GH256, note='' if os.path.exists('results/h200d_256.csv') else 'rp rows predate the queue-size fix: job 254738')
def two(load8, load1, o):
    out = []
    for n in (256, 4096, 32768):
        t1, t8 = load1(n), load8(n)
        b = lambda a, q: min(x[(a, LARGE[a], f'o{q}s0e1')] for x in (t1, t8) if (a, LARGE[a], f'o{q}s0e1') in x)
        out.append(gm(b(a, o) / b(a, 1) for a in APPS))
    return [min(out), max(out)]
for id_, o, name, pa, pg in (('G7', 2, 'per-warp', ['1.07', '1.62'], ['1.39', '1.48']), ('G8', 3, 'per-CTA', ['1.14', '1.59'], ['1.38', '1.44'])):
    row(id_ + 'a', 'Table', f'{name} / per-actor, best of batch 1 and 8: min ; max', 'A100', [min(best(o, n, (1, 8)) for n in (256, 4096, 32768)), max(best(o, n, (1, 8)) for n in (256, 4096, 32768))], pa, '256-32K', 'large', '1 or 8', 9, SWEEP)
    row(id_ + 'g', 'Table', f'{name} / per-actor, best of batch 1 and 8: min ; max', 'GH200', two(lambda n: h(f'R8_{n}'), lambda n: h(f'R1_{n}'), o), pg, '256-32K', 'large', '1 or 8', 9, 'results/h200b_R1_*, h200b_R8_* and h200b_<bf|pm|tm>_*')
def gs(d, ns): return [rel(GS[n], d, MID)[0] for n in ns]
x = gs('o2s0e1', (256, 1024, 4096, 16384)) + gs('o3s0e1', (256, 1024, 4096, 16384))
row('G9', 'A second GPU', 'shared / per-actor up to 16K: min ; max', 'GH200', [min(x), max(x)], ['0.61', '0.65'], '256-16K', 'mid', apps=9, source='results/h200b_scale_*, h200c_scale_*')
x = gs('o2s0e1', (131072,)) + gs('o3s0e1', (131072,))
row('G10', 'A second GPU', 'shared / per-actor at 131K: min ; max', 'GH200', [min(x), max(x)], ['0.76', '0.77'], 131072, 'mid', apps=9, source='as G9')
row('G11', 'A second GPU', 'warp / thread sender at 256 ; 131K', 'GH200', gs('o1s1e1', (256, 131072)), ['1.4', '1.0'], '256;131K', 'mid', apps=9, source='as G9', digits=1)
row('G12', 'Table', 'best overall: time at 131K / time at 32K', 'GH200', [weak(GS, 131072, 32768)[0]], ['2.4'], '32K-131K', 'mid', apps=weak(GS, 131072, 32768)[1], source='as G9', digits=1)

# ---- quoted from other parts of the paper --------------------------------------------
ROWS.append(dict(id='X1', location='', quantity='per-warp ; per-CTA over per-actor, each at its best batch', gpu='SimX', actors=256, inputs='large', batch='1 or 8', apps='',
                 computed='', in_paper='1.69 ; 2.1', match='', source='paper/sections/receive.tex (co-authors)',
                 note='not recomputed here: batch-one SimX runs are not in all_runs.zip; consistent with the default ratios 1.28 ; 1.56 divided by the batch-one gain 0.76 (receive.tex)'))

# where each row appears in the current text of sections/gpu.tex (after the co-author revision, commit 361b615)
WHERE = {'Most trends carry over': 'C1 C2 C3 C4', 'Table: batch 8': 'C5 C5s C6 C6s C7 C7s W2 W3 G2 G3 G4 G5 G6',
         'Text: best topology depends on the batch': 'W4 W5', 'Table and text: best batch': 'G7a G7g G8a G8g', 'Table: best batch': 'X1',
         'Idle lanes (text)': 'L1', 'Idle lanes and table: drain vote': 'V1 V7', 'At scale (qualitative statement)': 'S1 S2 S8 G9 G10',
         'At scale and table': 'S10 G12', 'Most trends carry over (GH200 not stated)': 'G1'}
WHERE = {i: k for k, v in WHERE.items() for i in v.split()}
for r in ROWS:
    r['location'] = WHERE.get(r['id'], 'not in the current text')

# ---- write ----------------------------------------------------------------------------
with open(f'{OUT}.csv', 'w', newline='') as f:
    wr = csv.DictWriter(f, list(ROWS[0])); wr.writeheader(); wr.writerows(ROWS)
with open(f'{OUT}_fig_scaling.csv', 'w', newline='') as f:
    wr = csv.writer(f); wr.writerow(['source', 'design', 'actors', 'time_over_best_overall', 'apps'])
    wr.writerows([s, d, n, f'{v:.3f}', c] for s, d, n, v, c in F['table'] if c)
with open(f'{OUT}_fig_heatmap.csv', 'w', newline='') as f:
    wr = csv.writer(f); wr.writerow(['design'] + [n for n, _ in F['cols']])
    wr.writerows([['o%ds%de%d' % d] + [f'{c[d]:.2f}' if c[d] else '' for _, c in F['cols']] for d in F['ALL']])
print(len(ROWS), 'rows; checked', sum(r['match'] != '' for r in ROWS), '; mismatches:')
for r in ROWS:
    if r['match'] == 'NO': print('  ', r['id'], r['quantity'], r['gpu'], 'computed', r['computed'], 'paper', r['in_paper'])
