#!/usr/bin/env python3
# Draft Fig. 6 on NVIDIA: active lanes per warp instruction in each runtime step (definition: scripts/lanes.py).
# Joins the per-instruction Nsight Compute counters (results/<dir>/raw/<design>_<app>.sass.csv) with the inline stacks of
# <design>.gi.sass by the instruction's offset in the kernel's .text section. Usage: lanes_report.py results/lanes [...]
import csv, os, re, sys, collections
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lanes import step_of, srcmap_for, FRAME, INSTR, GROUPS

APPS = 'hs ig rp ps pl ts bf pm tm'.split()
DESIGNS = 'o1s0e1 o2s0e1 o3s0e1 o1s1e1 o2s1e1 o3s1e1 o1s2e1 o2s2e1 o3s2e1 o0s0e1 o0s1e1 o0s2e1 o1s0e0 o1s0e2'.split()
STEPS = ['loop and termination', 'main loop', 'send (main loop)', 'send (handlers)', 'receive', 'handler', 'other']
OP = re.compile(r'/\*[0-9a-f]{4,}\*/\s+(?:\{\s*)?(?:@!?U?P[T0-9]+\s+)?([A-Z][A-Z0-9_]*)')

def parse(path):
    """kernel section -> {offset: (opcode, frames)}; an instruction without its own group header reuses the previous one"""
    out, cur, last, fn = collections.defaultdict(dict), [], [], None
    for text in open(path, errors='replace'):
        s = text.strip()
        if s.startswith('.text.') and s.endswith(':'):
            fn = s[len('.text.'):-1]; cur, last = [], []
        elif s.startswith('$') and s.endswith(':') and not s.startswith('$L'):
            cur, last = [], []                       # a subfunction starts: do not carry frames into it
        elif s.startswith('//##'):
            m = FRAME.search(s)
            if m: cur.append((m.group(1), int(m.group(2))))
        elif s.startswith('/*') and INSTR.match(s):
            if cur: last, cur = cur, []
            op = OP.match(s)
            out[fn][int(INSTR.match(s).group(1), 16)] = (op.group(1) if op else '?', last)
    return out

def measure(d, design, app, gi, sm):
    rows = list(csv.reader(open(f'{d}/raw/{design}_{app}.sass.csv')))
    head = next(r for r in rows if r and r[0] == 'Address')
    iI, iT, iP = (head.index(x) for x in ('Instructions Executed', 'Thread Instructions Executed',
                                          'Predicated-On Thread Instructions Executed'))
    body = [r for r in rows if r and r[0].startswith('0x')]
    sec = next(v for k, v in gi.items() if k.startswith(f'_Z{len(app) + 2}k_{app}PK'))
    base = int(body[0][0], 16)
    acc = collections.defaultdict(lambda: [0, 0, 0]); bad = 0
    for r in body:
        op, frames = sec.get(int(r[0], 16) - base, ('?', []))
        src = re.sub(r'^\s*(@!?U?P[T0-9]+\s+)?', '', r[1]).split()[0].split('.')[0]
        bad += src != op.split('.')[0]
        step = step_of(frames, sm) if frames else 'other'
        a = acc[GROUPS.get(step, step)]
        a[0] += int(r[iI]); a[1] += int(r[iT]); a[2] += int(r[iP])
    return acc, bad / len(body)

def table(title, data, value, cols):
    print(f'\n{title}\n\n| Design | ' + ' | '.join(cols) + ' |\n|---|' + '---|' * len(cols))
    for des in DESIGNS:
        print(f'| `{des}` | ' + ' | '.join(value(data[des], c) for c in cols) + ' |')

for d in sys.argv[1:]:
    sm = srcmap_for(f'{d}/src_tagged')
    data, per_app, worst, skipped = {}, {}, 0.0, []
    for des in DESIGNS:
        gi = parse(f'{d}/raw/{des}.gi.sass')
        for app in APPS:
            if ',PASS,' not in open(f'{d}/raw/{des}_{app}.run').read():   # timed out under replay: partial counts
                skipped.append(f'{des}/{app}'); continue
            acc, bad = measure(d, des, app, gi, sm); worst = max(worst, bad); per_app[des, app] = acc
            tot_all = [sum(v[i] for v in acc.values()) for i in range(3)]
            acc['all'] = tot_all
        data[des] = {a: per_app[des, a] for a in APPS if (des, a) in per_app}
    print(f'\nExcluded (timed out under the profiler): {", ".join(skipped) or "none"}')
    print(f'\n== {d}: worst share of instructions whose opcode does not match the SASS listing: {100*worst:.2f}%')
    def mean(j):
        def f(per, step):
            x = [per[a][step][j] / per[a][step][0] for a in per if step in per[a] and per[a][step][0]]
            return f'{sum(x)/len(x):.1f}' if x else '-'
        return f
    table('Active lanes (of 32) per warp instruction, mean over 9 apps', data, mean(1), STEPS + ['all'])
    table('Same, predicated-on lanes only', data, mean(2), STEPS + ['all'])
    def share(per, step):
        x = [per[a][step][0] / per[a]['all'][0] if step in per[a] else 0.0 for a in per]
        return f'{100*sum(x)/len(x):.1f}'
    table('Share of warp instructions per step (%), mean over 9 apps', data, share, STEPS)
    print('\n`o1s0e1` active lanes by app\n\n| App | ' + ' | '.join(STEPS + ['all']) + ' |\n|---|' + '---|' * 8)
    for a in APPS:
        v = per_app['o1s0e1', a]
        print(f'| {a} | ' + ' | '.join(f'{v[s][1]/v[s][0]:.1f}' if s in v and v[s][0] else '-' for s in STEPS + ['all']) + ' |')
