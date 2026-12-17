#!/usr/bin/env python3
# The GH200 counterparts of the numbers in the paper's "Real GPUs" section (same definitions as paper_fig_gpu.py).
# ps comes from h200c (rerun after the aarch64 host-reference fix); only PASS rows are used.
import os
src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'paper_fig_gpu.py')).read().split('S, T = simx()')[0]
exec(src)
ALL36 = [f'o{o}s{s}e{e}' for o in range(4) for s in range(3) for e in range(3)]
def h(kind):   # kind: '256', '4096', '32768', or 'R1_256' ...
    six = {k: v for k, v in load([f'{R}/h200b_{kind}.csv']).items() if k[0] in ('hs', 'ig', 'rp', 'pl', 'ts')}
    if os.path.exists(f'{R}/h200c_{kind}.csv'): six.update({k: v for k, v in load([f'{R}/h200c_{kind}.csv']).items() if k[0] == 'ps'})
    else: six.update({k: v for k, v in load([f'{R}/h200b_{kind}.csv']).items() if k[0] == 'ps'})
    if os.path.exists(f'{R}/h200d_{kind}.csv'): six.update({k: v for k, v in load([f'{R}/h200d_{kind}.csv']).items() if k[0] == 'rp'})   # rerun with the REPLY-ring fix
    for a in ('bf', 'pm', 'tm'): six.update(load([f'{R}/h200b_{a}_{kind.replace("R8_", "")}.csv']))   # their default run is R=8
    return six
T = h('256')
cells = slow = 0
for a in APPS:
    for s in sorted({k[1] for k in T if k[0] == a}):
        v = {d: T[(a, s, d)] for d in ALL36 if (a, s, d) in T}
        if BASE in v: cells += 1; slow += max(v, key=v.get) == BASE
print(f'baseline slowest in {slow}/{cells} (app, size) cells')
print('256 large, time vs best overall:', {d: (round(rel(T, d, LARGE)[0], 2), rel(T, d, LARGE)[1]) for d in ('o0s0e1', 'o2s0e1', 'o3s0e1', 'o1s1e1', 'o1s2e1', 'o1s0e0', 'o1s0e2')})
for o in (1, 2, 3):
    print(f'o{o} thread best sender:', all(rel(T, f'o{o}s0e1', LARGE)[0] <= rel(T, f'o{o}s{s}e1', LARGE)[0] for s in (1, 2)))
for n in (256, 4096, 32768):
    t1, t8 = h(f'R1_{n}'), h(f'R8_{n}')
    for size, lab in ((MID, 'mid'), (LARGE, 'large')):
        best = {o: {} for o in (1, 2, 3)}
        rat = {}
        for o in (1, 2, 3):
            d = f'o{o}s0e1'
            x = [t1[(a, size[a], d)] / t8[(a, size[a], d)] for a in APPS if (a, size[a], d) in t1 and (a, size[a], d) in t8]
            rat[d] = (round(gm(x), 2), len(x))
            for a in APPS:
                v = [t[(a, size[a], d)] for t in (t1, t8) if (a, size[a], d) in t]
                if v: best[o][a] = min(v)
        ab = [a for a in APPS if all(a in best[o] for o in best)]
        print(f'{n} {lab}: R1/R8 {rat}  best batch vs per-actor: per-warp %.2f per-CTA %.2f (%d apps)' % (
            gm(best[2][a] / best[1][a] for a in ab), gm(best[3][a] / best[1][a] for a in ab), len(ab)),
            ' | R8: per-warp %.2f per-CTA %.2f' % tuple(rel(t8, d, size)[0] for d in ('o2s0e1', 'o3s0e1')))

# ---- beyond the simulated sizes, mid inputs -----------------------------------
def scale(n):
    if n in (256, 4096, 32768): return h(str(n))   # rp rows here predate the REPLY-ring fix; the ratios move by <= 0.01
    return h(f'scale_{n}')
G = {n: scale(n) for n in (256, 1024, 4096, 16384, 32768, 131072)}
for d in ('o2s0e1', 'o3s0e1', 'o1s1e1', 'o1s2e1', 'o1s0e0', 'o1s0e2'):
    print(d, '  '.join('%d=%.2f(%d)' % (n, *rel(G[n], d, MID)) for n in G))
for a, b in ((32768, 256), (131072, 32768)):
    v = [G[a][(x, MID[x], BEST)] / G[b][(x, MID[x], BEST)] for x in APPS]
    print(f'best overall, time at {a} over {b}: %.2f (%d apps)' % (gm(v), len(v)))

# ---- warp-vote drain (six applications only) ----------------------------------
t = collections.defaultdict(list)
for x in csv.DictReader(open(f'{R}/h200b_thr.csv')):
    if x['status'] == 'PASS' and x['design'] == BEST: t[(x['variant'], x['app'], int(x['actors']))].append(int(x['ns']))
for v in ('R8', 'T16'):
    r = [statistics.median(t[k]) / statistics.median(t[('R1',) + k[1:]]) for k in t if k[0] == v and k[2] in (4096, 32768)]
    print(f'{v} over batch one at 4K/32K: %.2f (%d cells)' % (gm(r), len(r)))
