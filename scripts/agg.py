# Shared helpers: plain csv + math, no pandas on this cluster.
import csv, math, collections
SIMX = '../mitul/experimental/Actor_on_Vortex_ISPASS/main_sweep/runs.csv'
def gm(xs):
    xs = list(xs)
    return math.exp(sum(math.log(x) for x in xs) / len(xs)) if xs else float('nan')
def load_simx():
    out = []
    for r in csv.DictReader(open(SIMX)):
        out.append(dict(machine=r['machine'], actors=int(r['actors']), app=r['app'], size=r['size'],
                        design=r['design'], t=float(r['cycles'])))
    return out
def slowdowns(rows):
    """rows: dicts with machine, app, size, design, t. Adds 'sd' = t / best in group."""
    best = collections.defaultdict(lambda: float('inf'))
    for r in rows: best[(r['machine'], r['app'], r['size'])] = min(best[(r['machine'], r['app'], r['size'])], r['t'])
    for r in rows: r['sd'] = r['t'] / best[(r['machine'], r['app'], r['size'])]
    return rows
AX = {'o': ['SPSC', 'MPSC-actor', 'MPSC-warp', 'MPSC-CTA'], 's': ['thread', 'warp', 'CTA'], 'e': ['done markers', 'global ctr', 'per-CTA ctr']}
def level(design, ax):
    return int(design[design.index(ax) + 1])
