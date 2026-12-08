# Per-machine design ranking with incomplete data.
# Usage: python3 scripts/summary.py <csv> [<csv> ...]  (all files = one machine; later files override
# earlier ones for the same (app, size, design), e.g. the rp ring-1024 rerun).
# Cells (app, size) where more than half the designs did not PASS are dropped; then designs
# missing from any remaining cell are dropped. Slowdown = median / best in cell.
import csv, sys, statistics, collections
sys.path.insert(0, 'scripts')
from agg import gm, AX, level
t = {}; st = collections.defaultdict(dict)
for f in sys.argv[1:]:
    rows = collections.defaultdict(list); stat = {}
    for r in csv.DictReader(open(f)):
        k = (r['app'], int(r['size']), r['design'])
        stat[k] = r['status'] if stat.get(k, 'PASS') == 'PASS' else stat[k]
        if r['status'] == 'PASS': rows[k].append(int(r['ns']))
    for k, s in stat.items():
        st[k[:2]][k[2]] = s
        if s == 'PASS': t[k] = statistics.median(rows[k])
        else: t.pop(k, None)
cells = [c for c in st if sum(s == 'PASS' for s in st[c].values()) * 2 > len(st[c])]
dropped = sorted(set(st) - set(cells))
designs = set.intersection(*[{d for d, s in st[c].items() if s == 'PASS'} for c in cells])
print(f'cells {len(cells)}, dropped {dropped}; designs {len(designs)}; excluded '
      + ' '.join(sorted({d for c in st for d in st[c]} - designs)))
sd = {}
for c in cells:
    b = min(t[c + (d,)] for d in designs)
    for d in designs: sd[c + (d,)] = t[c + (d,)] / b
for ax in 'ose':
    g = collections.defaultdict(list)
    for k, v in sd.items(): g[level(k[2], ax)].append(v)
    print(f'- {ax}: ' + ', '.join(f'{AX[ax][i]} {gm(v):.2f}' for i, v in sorted(g.items())))
D = collections.defaultdict(list)
for k, v in sd.items(): D[k[2]].append(v)
r = sorted(D, key=lambda d: gm(D[d]))
print('- ranking: ' + ', '.join(f'{d} {gm(D[d]):.2f}' for d in r))
print('- best per cell: ' + ', '.join(f'{c[0]}{c[1]}:{min(designs, key=lambda d: sd[c + (d,)])}' for c in sorted(cells)))
print('- sender (thread/warp/CTA) per topology: ' + '; '.join(
    AX['o'][o] + ' ' + '/'.join(f"{gm([v for k, v in sd.items() if level(k[2],'o')==o and level(k[2],'s')==s]):.2f}"
                                 if any(level(k[2],'o')==o and level(k[2],'s')==s for k in sd) else '-' for s in range(3))
    for o in sorted({level(d, 'o') for d in designs})))
