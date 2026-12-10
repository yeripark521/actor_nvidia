# A100 with -maxrregcount=48: 131K trend with every design resident, and the cost of the cap at 32K (capped / uncapped).
import csv, statistics, collections, sys
sys.path.insert(0, 'scripts')
from agg import gm
def load(f):
    d = collections.defaultdict(list); st = collections.Counter()
    for r in csv.DictReader(open(f)):
        if r['rep'] == '0' or r['status'] != 'PASS': st[r['status']] += 1
        if r['status'] == 'PASS': d[(r['app'], r['size'], r['design'])].append(int(r['ns']))
    return {k: statistics.median(v) for k, v in d.items()}, st
MPSC = [f'o{o}s{s}e{e}' for o in (1, 2, 3) for s in (0, 1, 2) for e in (1, 2)]
A = ('hs', 'ig', 'rp', 'ps', 'pl', 'ts')
cap, st = load('results/a100_rr48_scale_131072.csv'); print('131K capped status:', dict(st))
for name, a, b in [('warp/thread MPSC-actor', 'o1s1e1', 'o1s0e1'), ('CTA/thread MPSC-actor', 'o1s2e1', 'o1s0e1'), ('warp/thread MPSC-warp', 'o2s1e1', 'o2s0e1'),
                   ('CTA/thread MPSC-CTA', 'o3s2e1', 'o3s0e1'), ('MPSC-actor/MPSC-warp', 'o1s0e1', 'o2s0e1'), ('MPSC-CTA/MPSC-warp', 'o3s0e1', 'o2s0e1'), ('per-CTA/global', 'o1s0e2', 'o1s0e1')]:
    c = [(x, s) for (x, s, d) in cap if d == a and (x, s, b) in cap]
    per = ' '.join(f'{p} {gm(cap[k+(a,)]/cap[k+(b,)] for k in c if k[0]==p):.2f}' for p in A if any(k[0] == p for k in c))
    print(f'{name}: {gm(cap[k+(a,)]/cap[k+(b,)] for k in c):.2f} ({len(c)})  | {per}')
cells = sorted({k[:2] for k in cap}); full = [c for c in cells if all(c + (x,) in cap for x in MPSC)]
S = {x: gm(cap[c+(x,)]/min(cap[c+(y,)] for y in MPSC) for c in full) for x in MPSC}
print(f'full cells {len(full)}/{len(cells)}:', ', '.join(f'{x} {S[x]:.2f}' for x in sorted(S, key=S.get)[:5]), '| o1s0e1', f'{S["o1s0e1"]:.2f}')
for n, capf, basef in [(32768, 'results/a100_rr48_32768.csv', 'results/a100_32768.csv'), (131072, 'results/a100_rr48_scale_131072.csv', 'results/a100_scale_131072.csv')]:
    c, _ = load(capf); u, _ = load(basef)
    if n == 32768: u.update(load('results/a100_32768_gaps.csv')[0])
    k = [x for x in c if x in u and x[2] in MPSC]
    r = sorted(c[x]/u[x] for x in k)
    print(f'cap cost {n}: geomean {gm(r):.3f} over {len(k)}, p10 {r[len(r)//10]:.2f} p90 {r[9*len(r)//10]:.2f}')
    for d in ('o1s0e1', 'o1s1e1', 'o1s2e1', 'o2s0e1', 'o3s0e1'):
        v = [c[x]/u[x] for x in k if x[2] == d]
        if v: print(f'   {d} {gm(v):.3f} ({len(v)})')
