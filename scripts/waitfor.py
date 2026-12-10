# Wait-for analysis of a stuck-state dump (scripts/exp_hang.sh, group topologies, rp: mailboxes 0 and 1).
# A node is the receiving side of one queue (group q, mailbox mb). Why can it not move?
#   staged  : it holds a batch; members with staged messages are blocked on a full out-FIFO whose front waits for a full ring
#   hole    : its next slot was claimed by a ticket sitting BEHIND the front of someone's out-FIFO, so it is never written
#             while that front waits for another full ring
# A cycle in this graph means no queue on it can ever move again: a deadlock, not a slow run.
import sys, struct, collections, array
for path in sys.argv[1:]:
    a = array.array('I'); a.frombytes(open(path, 'rb').read())
    N, MB, W, lgg, cap0, cap1 = a[:6]; cap = (cap0, cap1); d = a[6:]
    R = lambda x, mb: d[(x * MB + mb) * W:(x * MB + mb + 1) * W]
    rec = [[R(x, mb) for mb in (0, 1)] for x in range(N)]
    G = 1 << lgg; Q = N >> lgg
    head = {(q, mb): rec[q * G][mb][8] for q in range(Q) for mb in (0, 1)}
    full = lambda q, mb, t: t >= head[q, mb] + cap[mb]
    holder = {}   # (q, mb, ticket) -> (actor, position in FIFO)
    for x in range(N):
        for mb in (0, 1):
            r = rec[x][mb]
            for i in range(r[1]): holder[r[12 + 2 * i], mb, r[13 + 2 * i]] = (x, i)
            if r[4]: holder[r[5], mb, r[6]] = (x, -1)
    edges = collections.defaultdict(set); why = collections.Counter(); state = collections.Counter(); info = {}
    for q in range(Q):
        for mb in (0, 1):
            mem = range(q * G, (q + 1) * G)
            if 'actor' in path.split('/')[-1]:   # per-actor queues: a blocked actor stops draining this mailbox
                if rec[q][mb][10]:
                    m2 = 1 - mb; r = rec[q][m2]
                    if r[0] == len(r[12:]) // 2 and r[1] and full(r[2], m2, r[3]):
                        edges[q, mb].add((r[2], m2)); why['blocked'] += 1
                        info[q, mb, r[2], m2] = f'blocked: actor {q} FIFO full, front ticket {r[3]} >= head {head[r[2], m2]} + {cap[m2]}'
            elif rec[q * G][mb][9] > 0:   # a batch is staged
                stuck = [x for x in mem if rec[x][mb][7]]
                if stuck and all(rec[x][mb][10] for x in stuck):
                    for x in stuck:
                        m2 = 1 - mb          # rp: the handler of mailbox mb sends to the other mailbox
                        r = rec[x][m2]
                        if r[0] == len(r[12:]) // 2 and r[1] and full(r[2], m2, r[3]):
                            edges[q, mb].add((r[2], m2)); info[q, mb, r[2], m2] = f'staged: actor {x} blocked, FIFO full, front ticket {r[3]} >= head {head[r[2], m2]} + {cap[m2]}'.replace('  ', ' ')
                    why['staged'] += bool(edges[q, mb])
            else:
                h = holder.get((q, mb, head[q, mb]))
                if h is None: state['idle (nothing claimed or already written)'] += 1
                else:
                    x, i = h
                    if i > 0:
                        f = rec[x][mb]
                        if full(f[2], mb, f[3]):
                            edges[q, mb].add((f[2], mb)); why['hole'] += 1
                            info[q, mb, f[2], mb] = f'hole: slot {head[q, mb]} belongs to FIFO entry #{i} of actor {x}, whose front ticket {f[3]} >= head {head[f[2], mb]} + {cap[mb]}'
    # find a cycle (iterative DFS)
    color = {}; cycle = None
    for s in list(edges):
        if cycle: break
        if color.get(s): continue
        stack = [(s, iter(edges.get(s, ())))]; color[s] = 1; trail = [s]
        while stack and not cycle:
            n, it = stack[-1]
            m = next(it, None)
            if m is None: color[n] = 2; stack.pop(); trail.pop()
            elif color.get(m) == 1: cycle = trail[trail.index(m):]
            elif not color.get(m): color[m] = 1; trail.append(m); stack.append((m, iter(edges.get(m, ()))))
    print(f'{path.split("/")[-1]}: G={G} queues={Q}x2 taken={sum(head.values())} | stalled queues: {dict(why)} | '
          f'blocked actor-mailboxes={sum(rec[x][mb][10] != 0 for x in range(N) for mb in (0, 1))} | '
          + (f'CYCLE of {len(cycle)} queues, e.g. ' + ' -> '.join(f'(q{q},mb{m})' for q, m in cycle[:6]) if cycle else 'no cycle found'))
    if cycle:
        for k, n in enumerate(cycle):
            m = cycle[(k + 1) % len(cycle)]
            print(f'      (q{n[0]},mb{n[1]}) waits for (q{m[0]},mb{m[1]}) -- {info[n + m]}')
