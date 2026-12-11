#!/usr/bin/env python3
# Markdown tables for bf / pm / tm, printed to stdout. Same definitions as 261209_REPORT.md: time = median of the PASS reps,
# slowdown = time / best design in the same (app, size), averages are geomeans. A table row uses only the cells every
# design of its set finished; the number of cells is printed.
import csv, glob, math, os, statistics, collections
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'results')
APPS = ['bf', 'pm', 'tm']
SCALES = [256, 1024, 4096, 16384, 32768, 131072]
MPSC18 = [f'o{o}s{s}e{e}' for o in (1, 2, 3) for s in (0, 1, 2) for e in (1, 2)]
ALL36 = [f'o{o}s{s}e{e}' for o in range(4) for s in range(3) for e in range(3)]

def gm(v): return math.exp(sum(map(math.log, v)) / len(v)) if v else float('nan')
def fmt(x): return '-' if x != x else f'{x:.2f}'

def files(prefix, a, r1):
    if prefix == 'h100':  # H100 run (scripts/h100_paper.sh): 256 from the paper set, 4K/32K from the R sweep, scale files
        if r1: return glob.glob(f'{R}/h100_Rsweep_{a}_R1_*.csv')
        return [f'{R}/h100_paper_{a}_256.csv'] + glob.glob(f'{R}/h100_Rsweep_{a}_R8_*.csv') + glob.glob(f'{R}/h100_{a}_scale_*.csv')
    return [f for f in glob.glob(f'{R}/{prefix}_{a}_*.csv') if ('_R1_' in f) == r1 and '_smoke' not in f]

def load(prefix, r1):
    t, st = collections.defaultdict(list), collections.Counter()
    for a in APPS:
        for f in files(prefix, a, r1):
            if not os.path.exists(f): continue
            for x in csv.DictReader(open(f)):
                st[(x['app'], x['status'])] += 1
                if x['status'] == 'PASS':
                    t[(int(x['actors']), x['app'], int(x['size']), x['design'])].append(int(x['ns']))
    return {k: statistics.median(v) for k, v in t.items()}, st

def slow(t, n, designs, apps=APPS):
    """cells all designs finished -> {design: [slowdown per cell]}"""
    cells = sorted({(a, s) for (m, a, s, d) in t if m == n and a in apps})
    out, used = {d: [] for d in designs}, 0
    for a, s in cells:
        if not all((n, a, s, d) in t for d in designs): continue
        best = min(t[(n, a, s, d)] for d in designs)
        for d in designs: out[d].append(t[(n, a, s, d)] / best)
        used += 1
    return out, used

def ratio(t, n, num, den, apps=APPS):
    v = [t[k] / t[(n, k[1], k[2], den)] for k in t if k[0] == n and k[3] == num and k[1] in apps and (n, k[1], k[2], den) in t]
    return gm(v), len(v)

for prefix, gpu in [(p, p.upper()) for p in os.environ.get('GPUS', '').split()] or (('a100', 'A100'), ('h200b', 'GH200')):
    t, st = load(prefix, False)
    t1, st1 = load(prefix, True)
    if not t: continue
    print(f'### {gpu}\n')
    print('Run status (R = 8 / R = 1 files): ' + ', '.join(f'{a} {s} {c}' for (a, s), c in sorted((st + st1).items())) + '\n')
    s, n = slow(t, 256, ALL36)
    if n:
        print(f'**256 actors, all 36 designs ({n} cells), geomean slowdown**\n')
        print('| Axis | Level | all | bf | pm | tm |\n|---|---|---|---|---|---|')
        per = {a: slow(t, 256, ALL36, [a]) for a in APPS}
        for axis, i, names in (('Topology', 1, ['SPSC', 'MPSC-actor', 'MPSC-warp', 'MPSC-CTA']),
                               ('Sender', 3, ['thread', 'warp', 'CTA']), ('Termination', 5, ['done markers', 'global', 'per-CTA'])):
            for j, name in enumerate(names):
                row = [gm([x for d in ALL36 if d[i] == str(j) for x in src[d]]) for src in [s] + [per[a][0] for a in APPS]]
                print(f'| {axis} | {name} | ' + ' | '.join(map(fmt, row)) + ' |')
        rank = sorted(ALL36, key=lambda d: gm(s[d]))
        print('\nBest 3: ' + ', '.join(f'`{d}` {gm(s[d]):.2f}' for d in rank[:3]) +
              f'; `o1s0e1` {gm(s["o1s0e1"]):.2f}; worst `{rank[-1]}` {gm(s[rank[-1]]):.1f}.\n')
    for label, tt in (('R = 8', t), ('R = 1', t1)):
        print(f'**18 MPSC counter designs, {label}**\n')
        print('| Actors | cells | best 3 | `o1s0e1` | `o2s0e1` | warp / thread sender (MPSC-actor) | MPSC-actor / MPSC-warp (thread) |\n|---|---|---|---|---|---|---|')
        for m in SCALES:
            s, n = slow(tt, m, MPSC18)
            if not n: continue
            rank = sorted(MPSC18, key=lambda d: gm(s[d]))
            print(f'| {m} | {n} | ' + ', '.join(f'`{d}` {gm(s[d]):.2f}' for d in rank[:3]) +
                  f' | {gm(s["o1s0e1"]):.2f} | {gm(s["o2s0e1"]):.2f} | {fmt(ratio(tt, m, "o1s1e1", "o1s0e1")[0])} | {fmt(ratio(tt, m, "o1s0e1", "o2s0e1")[0])} |')
        print()
    print('**Per app: `o1s0e1` / `o2s0e1` time (below 1: MPSC-actor is faster)**\n')
    print('| App | R | ' + ' | '.join(map(str, SCALES)) + ' |\n|---|---|' + '---|' * len(SCALES))
    for a in APPS:
        for label, tt in (('8', t), ('1', t1)):
            print(f'| {a} | {label} | ' + ' | '.join(fmt(ratio(tt, m, 'o1s0e1', 'o2s0e1', [a])[0]) for m in SCALES) + ' |')
    print()
