#!/usr/bin/env python3
# Active lanes per warp instruction in each runtime step, with the Vortex (fgc_map.py / steps.csv) definition:
#   lanes(step) = sum of active threads over the warp instructions executed / sum of warp instructions executed
# An instruction belongs to the step of the innermost frame of its inline stack that lies in a "// @step" region
# (a region runs from its tag to the next tag of the same file; "@step end" = no step); a frame in no step takes
# its caller's step; no frame in a step = "other".
#   scripts/lanes.py static <design.gi.sass> [src_dir]            static instruction count per step (checks the tags)
#   scripts/lanes.py measure <design.gi.sass> <ncu sass csv> ...   measured lanes per step (counters from Nsight Compute)
import csv, os, re, sys, collections

FRAME = re.compile(r'//## File "([^"]+)", line (\d+)(?: inlined at "([^"]+)", line (\d+))?')
INSTR = re.compile(r'/\*([0-9a-f]{4,})\*/')
TAG = re.compile(r'//\s*@step\s+(\S+)')

def tags(path, cache={}):
    if path not in cache:
        t = []
        try:
            for n, line in enumerate(open(path), 1):
                m = TAG.search(line)
                if m: t.append((n, m.group(1)))
        except OSError: pass
        cache[path] = t
    return cache[path]

def step_of(frames, srcmap):
    for path, line in frames:
        t = tags(srcmap(path))
        name = None
        for n, s in t:
            if n > line: break
            name = None if s == 'end' else s
        if t and name is not None: return name
    return 'other'

def parse_gi(path):
    """offset -> frames (innermost first)"""
    out, cur = {}, []
    for text in open(path, errors='replace'):
        m = FRAME.search(text)
        if m and text.lstrip().startswith('//##'):
            if cur and cur[-1][2]: pass
            cur.append((m.group(1), int(m.group(2)), m.group(3)))
            continue
        m = INSTR.search(text)
        if m and text.lstrip().startswith('/*'):
            out[int(m.group(1), 16)] = [(p, l) for p, l, _ in cur]
            cur = []
            # nvdisasm repeats the group for following instructions only when it changes; keep the last for sharing
            continue
    return out

def parse_gi_shared(path):
    """(function, offset) -> frames; an instruction without its own group header reuses the previous group"""
    out, cur, last, fn = {}, [], [], None
    for text in open(path, errors='replace'):
        s = text.lstrip()
        if s.startswith('.text.'):
            fn = s.split(':')[0][len('.text.'):]; cur, last = [], []
        elif s.startswith('//##'):
            m = FRAME.search(text)
            if m: cur.append((m.group(1), int(m.group(2))))
        elif s.startswith('/*') and INSTR.match(s):
            if cur: last = cur; cur = []
            out[(fn, int(INSTR.match(s).group(1), 16))] = last
    return out

def srcmap_for(src_dir):
    def f(path):
        b = os.path.basename(path)
        p = os.path.join(src_dir, b)
        return p if os.path.exists(p) else path
    return f

GROUPS = {'main': 'main loop', 'claim': 'send (main loop)', 'publish': 'send (main loop)', 'claim_h': 'send (handlers)',
          'publish_h': 'send (handlers)', 'recv': 'receive', 'process': 'handler', 'handler': 'handler', 'loop': 'loop and termination',
          'term': 'loop and termination', 'done': 'loop and termination', 'other': 'other'}

if __name__ == '__main__':
    mode = sys.argv[1]
    if mode == 'static':
        gi = parse_gi_shared(sys.argv[2])
        sm = srcmap_for(sys.argv[3] if len(sys.argv) > 3 else 'lanes/src')
        kern = sys.argv[4] if len(sys.argv) > 4 else None
        sel = {k: v for k, v in gi.items() if kern is None or ('_Z%d%s' % (len(kern), kern)) in k[0]}
        print(sorted({k[0][:30] for k in gi}) if kern is None else '')
        c = collections.Counter(step_of(fr, sm) for fr in sel.values())
        tot = sum(c.values())
        print(f'{tot} static SASS instructions')
        for k, v in c.most_common(): print(f'  {k:10s} {v:6d} {100*v/tot:5.1f}%')
        if kern and len(sys.argv) > 5:   # where the "other" instructions come from
            o = collections.Counter((os.path.basename(fr[0][0]), fr[0][1]) for fr in sel.values() if step_of(fr, sm) == 'other' and fr)
            for (f, l), n in o.most_common(12): print('   other', f, l, n)
