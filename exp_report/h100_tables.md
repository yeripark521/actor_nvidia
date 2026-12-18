## Run status

- 256 actors: PASS 2916
- 64 actors: PASS 1944

## IV-A Overview (256 actors, large inputs)

| App | speedup of `o1s0e1` over baseline | median design | fastest design | `o1s0e1` / fastest | slowest design |
|---|---|---|---|---|---|
| hs | 19.1x | 19.7x | `o2s0e2` | 1.73 | `o0s0e0` |
| ps | 19.2x | 19.1x | `o2s0e2` | 1.57 | `o0s0e0` |
| tm | 16.9x | 17.3x | `o3s0e2` | 1.79 | `o0s0e0` |
| ig | 9.6x | 12.6x | `o3s2e2` | 2.11 | `o0s0e0` |
| pl | 12.4x | 15.0x | `o2s0e1` | 2.04 | `o0s0e0` |
| pm | 12.9x | 15.4x | `o2s0e2` | 2.03 | `o0s0e0` |
| rp | 7.3x | 9.5x | `o2s0e1` | 1.77 | `o0s0e0` |
| ts | 15.4x | 15.4x | `o2s0e1` | 1.42 | `o0s0e0` |
| bf | 37.2x | 22.1x | `o2s0e1` | 1.41 | `o0s0e0` |
| geomean | 15.0x | 15.8x | | 1.74 | |

All 27 (app, size) cells: baseline is the slowest in 27; `o1s0e1` is within 3.7% of the fastest in 1; its worst ratio is 2.15.

Spearman rank correlation between apps (same size class): median 0.95, minimum 0.69.

Best 5 designs, geomean time vs `o1s0e1`: `o2s0e1` 0.59, `o2s0e2` 0.60, `o3s0e1` 0.60, `o3s0e2` 0.60, `o3s2e2` 0.63

## IV-A/C One choice changed at a time (256 actors, large; time vs `o1s0e1`)

| Change | SimX (paper) | A100 | H100 | apps |
|---|---|---|---|---|
| per-actor / thread / global (`o1s0e1`) | 1.00 | 1.00 | 1.00 | 9 |
| SPSC queues | 43 | 13.50 | 11.66 | 9 |
| per-warp queues | 1.30 | 0.59 | 0.59 | 9 |
| per-CTA queues | 1.56 | 0.63 | 0.60 | 9 |
| warp senders | 3.64 | 1.60 | 1.46 | 9 |
| CTA senders | 2.00 | 1.05 | 1.04 | 9 |
| done markers | 1.20 | 1.08 | 1.16 | 9 |
| per-CTA counters | within 3% | 0.93 | 1.00 | 9 |

## IV-C Queue topology x sender (global counters, 256 actors, large; time vs `o1s0e1`)

| Sender | SPSC | per-actor | per-warp | per-CTA |
|---|---|---|---|---|
| thread | 11.66 | 1.00 | 0.59 | 0.60 |
| warp | 2.14 | 1.46 | 0.71 | 0.65 |
| CTA | 1.48 | 1.04 | 0.65 | 0.64 |

## IV-C Termination x topology (thread senders, large; time vs global counters of the same topology)

| Termination | SPSC | per-actor | per-warp | per-CTA |
|---|---|---|---|---|
| done markers | 1.29 | 1.16 | 1.36 | 1.41 |
| per-CTA counters | 1.00 | 1.00 | 1.00 | 1.00 |

## V-A Actors (large inputs): time vs `o1s0e1` at the same point

| Option | 64 | 256 |
|---|---|---|
| per-actor / thread / global (`o1s0e1`) | 1.00 | 1.00 |
| SPSC queues | 5.63 | 11.66 |
| per-warp queues | 0.63 | 0.59 |
| per-CTA queues | 0.62 | 0.60 |
| warp senders | 1.39 | 1.46 |
| CTA senders | 0.99 | 1.04 |
| done markers | 1.05 | 1.16 |
| per-CTA counters | 1.00 | 1.00 |

## V-A Input size (256 actors): time vs `o1s0e1` at the same point

| Option | small | mid | large |
|---|---|---|---|
| per-actor / thread / global (`o1s0e1`) | 1.00 | 1.00 | 1.00 |
| SPSC queues | 19.18 | 13.04 | 11.66 |
| per-warp queues | 0.65 | 0.61 | 0.59 |
| per-CTA queues | 0.65 | 0.61 | 0.60 |
| warp senders | 1.32 | 1.42 | 1.46 |
| CTA senders | 1.07 | 1.05 | 1.04 |
| done markers | 4.04 | 1.66 | 1.16 |
| per-CTA counters | 1.00 | 1.00 | 1.00 |

## V-A Weak scaling of `o1s0e1` (large input per actor; time relative to 64 actors, geomean)

| Design | 64 | 256 | 4096 | 32768 |
|---|---|---|---|---|
| `o1s0e1` | 1.00 (9) | 1.08 (9) | 1.20 (9) | 1.65 (9) |
| `o2s0e1` | 1.00 (9) | 1.03 (9) | 1.17 (9) | 2.03 (9) |
| `o3s0e1` | 1.00 (9) | 1.05 (9) | 1.19 (9) | 1.96 (9) |

## V-C Machine shape (analog: CTA size at a fixed actor count; large inputs)

CTAs x threads. First four columns: 256 actors; last two: 64 actors.

| | 8 x 32 | 4 x 64 (main) | 2 x 128 | 1 x 256 | 2 x 32 | 1 x 64 (main) |
|---|---|---|---|---|---|---|
| `o1s0e1` run time vs main shape | 0.97 | 1.00 | 1.05 | 1.09 | 0.99 | 1.00 |
| SPSC queues (vs `o1s0e1`) | 11.70 | 11.66 | 11.79 | 12.41 | 5.59 | 5.63 |
| per-warp queues (vs `o1s0e1`) | 0.61 | 0.59 | 0.59 | 0.60 | 0.64 | 0.63 |
| per-CTA queues (vs `o1s0e1`) | 0.58 | 0.60 | 0.62 | 0.67 | 0.60 | 0.62 |
| warp senders (vs `o1s0e1`) | 1.50 | 1.46 | 1.43 | 1.40 | 1.41 | 1.39 |
| CTA senders (vs `o1s0e1`) | 0.99 | 1.04 | 1.05 | 1.07 | 0.97 | 0.99 |
| done markers (vs `o1s0e1`) | 1.16 | 1.16 | 1.16 | 1.16 | 1.05 | 1.05 |
| per-CTA counters (vs `o1s0e1`) | 1.00 | 1.00 | 1.00 | 1.00 | 1.00 | 1.00 |

## VI-A Receive batch R (large inputs, geomean time vs R = 8 of the same design)

| Actors | Design | R=1 | R=2 | R=4 | R=8 | R=16 |
|---|---|---|---|---|---|---|
| 256 | `o1s0e1` | 0.43 | 0.59 | 0.94 | 1.00 | 1.00 |
| 256 | `o2s0e1` | 1.62 | 1.20 | 1.02 | 1.00 | 1.00 |
| 256 | `o3s0e1` | 1.75 | 1.24 | 1.04 | 1.00 | 1.00 |
| 256 | `o0s2e1` | 0.70 | 0.86 | 0.98 | 1.00 | 1.00 |
| 4096 | `o1s0e1` | 0.44 | 0.60 | 0.93 | 1.00 | 1.00 |
| 4096 | `o2s0e1` | 1.58 | 1.22 | 1.03 | 1.00 | 1.00 |
| 4096 | `o3s0e1` | 1.81 | 1.32 | 1.05 | 1.00 | 1.00 |
| 32768 | `o1s0e1` | 0.53 | 0.66 | 0.94 | 1.00 | 1.00 |
| 32768 | `o2s0e1` | 1.32 | 1.09 | 1.01 | 1.00 | 1.00 |
| 32768 | `o3s0e1` | 1.53 | 1.20 | 1.04 | 1.00 | 1.00 |

**Each topology at its own best R** (thread senders, global counters; time vs `o1s0e1` at its best R; geomean over apps)

| Actors | per-actor | per-warp | per-CTA |
|---|---|---|---|
| 256 | 1.00 | 1.39 | 1.40 |
| 4096 | 1.00 | 1.38 | 1.39 |
| 32768 | 1.00 | 1.43 | 1.37 |

**R = 1 on per-actor queues with every sender and termination** (256 actors, large; time vs R = 8 of the same design)

| Sender | done markers | global | per-CTA |
|---|---|---|---|
| thread | 0.47 | 0.43 | 0.43 |
| warp | 0.76 | 0.71 | 0.71 |
| CTA | 0.57 | 0.52 | 0.52 |

## IV-B Time per runtime step, `o1s0e1` (256 actors, large; % of thread time)

| App | loop+term+done | main loop | claim | publish | receive | handler |
|---|---|---|---|---|---|---|
| hs | 46 | 2 | 4 | 14 | 32 | 2 |
| ps | 40 | 14 | 3 | 12 | 29 | 2 |
| tm | 48 | 12 | 2 | 9 | 27 | 1 |
| ig | 56 | 2 | 6 | 6 | 30 | 1 |
| pl | 55 | 3 | 7 | 5 | 30 | 1 |
| pm | 55 | 3 | 6 | 5 | 30 | 1 |
| rp | 58 | 3 | 7 | 5 | 26 | 1 |
| ts | 42 | 13 | 3 | 10 | 27 | 6 |
| bf | 42 | 15 | 3 | 10 | 30 | 2 |
| mean | 49 | 7 | 5 | 8 | 29 | 2 |

## IV-C Step split of each design (thread time, relative to the total of `o1s0e1` = 100, mean over apps)

| Design | loop+term+done | main loop | claim | publish | receive | handler | total |
|---|---|---|---|---|---|---|---|
| `o0s0e1` | 25 | 7 | 3 | 8 | 1285 | 1 | 1330 |
| `o1s0e1` | 49 | 7 | 5 | 8 | 29 | 2 | 100 |
| `o2s0e1` | 13 | 6 | 3 | 8 | 29 | 2 | 61 |
| `o3s0e1` | 13 | 6 | 4 | 8 | 29 | 2 | 62 |
| `o0s1e1` | 12 | 7 | 46 | 8 | 149 | 2 | 224 |
| `o1s1e1` | 34 | 7 | 62 | 8 | 27 | 2 | 141 |
| `o2s1e1` | 11 | 7 | 21 | 8 | 24 | 2 | 72 |
| `o3s1e1` | 12 | 7 | 13 | 8 | 25 | 2 | 66 |
| `o0s2e1` | 28 | 7 | 14 | 9 | 95 | 2 | 154 |
| `o1s2e1` | 43 | 7 | 16 | 9 | 28 | 2 | 105 |
| `o2s2e1` | 13 | 6 | 13 | 8 | 24 | 2 | 67 |
| `o3s2e1` | 12 | 6 | 13 | 8 | 25 | 2 | 66 |
| `o1s0e0` | 56 | 7 | 5 | 12 | 35 | 2 | 116 |
| `o1s0e2` | 50 | 7 | 5 | 8 | 29 | 2 | 101 |

Instrumented / plain wall time: geomean 1.08 (126 points).

## IV-A Run time against warp instructions (Nsight Compute, 256 actors, mid input; 36 designs per app)

| App | designs | log-log R^2 (time under no profiler vs instructions) |
|---|---|---|
| hs | 36 | 0.93 |
| ps | 36 | 0.94 |
| tm | 36 | 0.96 |
| ig | 36 | 0.94 |
| pl | 36 | 0.97 |
| pm | 36 | 0.95 |
| rp | 36 | 0.96 |
| ts | 36 | 0.97 |
| bf | 36 | 0.96 |
