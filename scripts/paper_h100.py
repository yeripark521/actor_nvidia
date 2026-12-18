#!/usr/bin/env python3
# The H100 column of the "Real GPUs" table (same definitions as paper_fig_gpu.py). Reads the raw CSVs from results/ when they
# are there (branch main), otherwise from the h100-sweep branch with `git show` (env H100_REF, default origin/h100-sweep);
# writes exp_report/261216_paper_numbers_h100.csv.
import csv, io, os, statistics, subprocess, collections
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
exec(open('scripts/paper_fig_gpu.py').read().split('S, T = simx()')[0])
REF = os.environ.get('H100_REF', 'origin/h100-sweep')
def rows(name):
    if os.path.exists(f'results/{name}'): return csv.DictReader(open(f'results/{name}'))
    return csv.DictReader(io.StringIO(subprocess.check_output(['git', 'show', f'{REF}:results/{name}'], text=True)))
def med(names, key=lambda x: (x['app'], int(x['size']), x['design'])):
    t = collections.defaultdict(list)
    for n in names:
        for x in rows(n):
            if x['status'] == 'PASS': t[key(x)].append(int(x['ns']))
    return {k: statistics.median(v) for k, v in t.items()}
out = []
def add(q, actors, inputs, value, apps, src): out.append((q, actors, inputs, value, apps, src))
T = med([f'h100_paper_{a}_256.csv' for a in APPS])
for q, d in (('SPSC / per-actor', 'o0s0e1'), ('per-warp / per-actor', 'o2s0e1'), ('per-CTA / per-actor', 'o3s0e1'),
             ('warp / thread sender', 'o1s1e1'), ('CTA / thread sender', 'o1s2e1')):
    v, n = rel(T, d, LARGE); add(q, 256, 'large', f'{v:.2f}', n, 'h100_paper_<app>_256.csv')
for actors in (256, 4096, 32768):
    t = {r: med([f'h100_Rsweep_{a}_R{r}_{actors}.csv' for a in APPS]) for r in (1, 8)}
    best = {o: {a: min(t[r][(a, LARGE[a], f'o{o}s0e1')] for r in t) for a in APPS} for o in (1, 2, 3)}
    for o, q in ((2, 'per-warp'), (3, 'per-CTA')):
        add(f'{q} / per-actor, better of batch 1 and 8', actors, 'large', f'{gm(best[o][a] / best[1][a] for a in APPS):.2f}', 9, f'h100_Rsweep_<app>_R{{1,8}}_{actors}.csv')
    add('per-warp / per-actor, batch 8', actors, 'mid', f'{rel(t[8], "o2s0e1", MID)[0]:.2f}', 9, f'h100_Rsweep_<app>_R8_{actors}.csv')
t = med(['h100_thr_cu135.csv'], lambda x: (x['variant'], x['app'], int(x['actors'])))
for v, q in (('T16', 'drain vote / batch 1'), ('R8', 'batch 8 / batch 1, per-actor')):
    add(q, '4096+32768', 'mid', f'{gm(t[(v, a, n)] / t[("R1", a, n)] for a in APPS for n in (4096, 32768)):.3f}', 9, 'h100_thr_cu135.csv')
s = med(['h100_scale9.csv'], lambda x: (x['app'], int(x['actors'])))
for apps, q in ((APPS, 'time at 131K / 32K actors'), ([a for a in APPS if a != 'ts'], 'time at 131K / 32K actors, without ts')):
    add(q, '32768->131072', 'mid', f'{gm(s[(a, 131072)] / s[(a, 32768)] for a in apps):.3f}', len(apps), 'h100_scale9.csv')
w = csv.writer(open('exp_report/261216_paper_numbers_h100.csv', 'w'), lineterminator='\n')
w.writerow(('quantity', 'actors', 'inputs', 'value', 'apps', 'source (results/ or origin/h100-sweep)')); w.writerows(out)
for r in out: print(*r[:5], sep=' | ')
