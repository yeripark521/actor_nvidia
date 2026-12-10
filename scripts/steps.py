# Share of thread time per runtime step (clock64, results/<prefix>_steps.csv), median of reps, then mean of shares over apps.
import csv, statistics, collections, sys
p = sys.argv[1] if len(sys.argv) > 1 else 'a100'
S = ['loop', 'main', 'claim', 'publish', 'recv', 'handler', 'term', 'done']
d = collections.defaultdict(list)
for r in csv.DictReader(open(f'results/{p}_steps.csv')):
    d[(int(r['actors']), r['design'], r['app'])].append([int(r[s]) for s in S])
M = {k: [statistics.median(c) for c in zip(*v)] for k, v in d.items()}
print('actors design | share % ' + ' '.join(S) + ' | total vs o1s0e1')
for n in sorted({k[0] for k in M}):
    for des in ('o1s0e1', 'o2s0e1', 'o3s0e1', 'o1s1e1', 'o1s2e1'):
        k = [x for x in M if x[0] == n and x[1] == des]
        sh = [100 * statistics.mean(M[x][i] / sum(M[x]) for x in k) for i in range(len(S))]
        tot = statistics.geometric_mean(sum(M[x]) / sum(M[(n, 'o1s0e1', x[2])]) for x in k)
        print(n, des, '|', ' '.join(f'{v:5.1f}' for v in sh), f'| {tot:.2f} ({len(k)} apps)')
# instrumentation cost: wall time against the uninstrumented sweep
T = collections.defaultdict(list)
for r in csv.DictReader(open(f'results/{p}_steps_time.csv')):
    if r['status'] == 'PASS': T[(r['design'], r['app'], r['actors'], r['size'])].append(int(r['ns']))
U = collections.defaultdict(list)
for f in (f'{p}_256.csv', f'{p}_4096.csv', f'{p}_32768.csv'):
    for r in csv.DictReader(open('results/' + f)):
        if r['status'] == 'PASS': U[(r['design'], r['app'], r['actors'], r['size'])].append(int(r['ns']))
for n in ('256', '4096', '32768'):
    v = [statistics.median(T[k]) / statistics.median(U[k]) for k in T if k[2] == n and k in U]
    if v: print(f'instrumented/plain time at {n}: {statistics.geometric_mean(v):.2f} ({len(v)})')
