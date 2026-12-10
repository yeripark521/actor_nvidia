#!/usr/bin/env python3
# Summaries of the vote-drain runs (thr*.csv) and the R = 1 / R = 8 sweeps. Usage: an.py thr <csv...> | an.py R <prefix>
import csv,sys,statistics as st,math,collections
gm=lambda x:math.exp(st.mean(map(math.log,x)))
def load(f,key):
    t=collections.defaultdict(list)
    for r in csv.DictReader(open(f)):
        if r['status']=='PASS': t[key(r)].append(float(r['ns']))
    return t
if sys.argv[1]=='thr':
    for f in sys.argv[2:]:
        t=load(f,lambda r:(r['variant']+' '+r['design'],int(r['actors']),r['app'],r['size']))
        V=sorted({k[0] for k in t}); bad=collections.Counter(r['status'] for r in csv.DictReader(open(f)) if r['status']!='PASS')
        print(f,dict(bad))
        for n in sorted({k[1] for k in t}):
            cells=sorted({k[1:] for k in t if k[1]==n and all((v,*k[1:]) in t for v in V)})
            best={c:min(st.median(t[(v,*c)]) for v in V) for c in cells}
            print(f' actors {n} cells {len(cells)}: '+'  '.join(f'{v}={gm([st.median(t[(v,*c)])/best[c] for c in cells]):.2f}' for v in V))
else:
    P=sys.argv[2]
    for n in (256,4096,32768):
        for R in (1,8):
            f=f'results/{P}_R{R}_{n}.csv'
            hdr=open(f).readline().strip().split(',')
            t=load(f,lambda r:(r['design'],r['app'],r['size']))
            D=sorted({k[0] for k in t}); cells=sorted({k[1:] for k in t if all((d,*k[1:]) in t for d in D)})
            best={c:min(st.median(t[(d,*c)]) for d in D) for c in cells}
            s={d:gm([st.median(t[(d,*c)])/best[c] for c in cells]) for d in D}
            rk=sorted(s,key=s.get)
            ws=[gm([st.median(t[(f'o1s1{e}',*c)])/st.median(t[(f'o1s0{e}',*c)]) for c in cells]) for e in ('e1','e2')]
            print(f'{n} R={R} cells={len(cells)} designs={len(D)} best={rk[0]} {rk[1]}  o1s0e1={s["o1s0e1"]:.2f} o2s0e1={s["o2s0e1"]:.2f} o3s0e1={s["o3s0e1"]:.2f}  warp/thread(o1)={gm(ws):.2f}')
