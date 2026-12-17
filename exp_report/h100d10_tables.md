## Run status

- 256 actors: PASS 2916
- 64 actors: PASS 1296

## IV-A Overview (256 actors, large inputs)

| App | speedup of `o1s0e1` over baseline | median design | fastest design | `o1s0e1` / fastest | slowest design |
|---|---|---|---|---|---|
| hs | 18.6x | 18.8x | `o2s0e2` | 1.71 | `o0s0e0` |
| ps | 18.7x | 18.2x | `o2s0e2` | 1.58 | `o0s0e0` |
| tm | 16.5x | 16.9x | `o3s0e2` | 1.80 | `o0s0e0` |
| ig | 9.3x | 12.2x | `o2s0e1` | 2.10 | `o0s0e0` |
| pl | 12.3x | 14.5x | `o2s0e2` | 2.02 | `o0s0e0` |
| pm | 12.5x | 15.0x | `o2s0e2` | 2.02 | `o0s0e0` |
| rp | 7.1x | 9.0x | `o2s0e2` | 1.78 | `o0s0e0` |
| ts | 15.7x | 15.8x | `o2s0e1` | 1.42 | `o0s0e0` |
| bf | 36.3x | 20.3x | `o2s0e1` | 1.44 | `o0s0e0` |
| geomean | 14.8x | 15.2x | | 1.75 | |

All 27 (app, size) cells: baseline is the slowest in 27; `o1s0e1` is within 3.7% of the fastest in 0; its worst ratio is 2.10.

Spearman rank correlation between apps (same size class): median 0.95, minimum 0.69.

Best 5 designs, geomean time vs `o1s0e1`: `o2s0e1` 0.59, `o3s0e1` 0.59, `o2s0e2` 0.60, `o3s0e2` 0.60, `o3s2e2` 0.64

## IV-A/C One choice changed at a time (256 actors, large; time vs `o1s0e1`)

| Change | SimX (paper) | A100 | H100D10 | apps |
|---|---|---|---|---|
| per-actor / thread / global (`o1s0e1`) | 1.00 | 1.00 | 1.00 | 9 |
| SPSC queues | 43 | 13.50 | 11.43 | 9 |
| per-warp queues | 1.30 | 0.59 | 0.59 | 9 |
| per-CTA queues | 1.56 | 0.63 | 0.59 | 9 |
| warp senders | 3.64 | 1.60 | 1.50 | 9 |
| CTA senders | 2.00 | 1.05 | 1.04 | 9 |
| done markers | 1.20 | 1.08 | 1.16 | 9 |
| per-CTA counters | within 3% | 0.93 | 1.00 | 9 |

## IV-C Queue topology x sender (global counters, 256 actors, large; time vs `o1s0e1`)

| Sender | SPSC | per-actor | per-warp | per-CTA |
|---|---|---|---|---|
| thread | 11.43 | 1.00 | 0.59 | 0.59 |
| warp | 2.18 | 1.50 | 0.74 | 0.66 |
| CTA | 1.49 | 1.04 | 0.65 | 0.64 |

## IV-C Termination x topology (thread senders, large; time vs global counters of the same topology)

| Termination | SPSC | per-actor | per-warp | per-CTA |
|---|---|---|---|---|
| done markers | 1.29 | 1.16 | 1.36 | 1.41 |
| per-CTA counters | 1.00 | 1.00 | 1.00 | 1.00 |

## V-A Actors (large inputs): time vs `o1s0e1` at the same point

| Option | 64 | 256 |
|---|---|---|
| per-actor / thread / global (`o1s0e1`) | 1.00 | 1.00 |
| SPSC queues | 5.51 | 11.43 |
| per-warp queues | 0.62 | 0.59 |
| per-CTA queues | 0.59 | 0.59 |
| warp senders | 1.38 | 1.50 |
| CTA senders | 0.97 | 1.04 |
| done markers | 1.06 | 1.16 |
| per-CTA counters | 1.00 | 1.00 |

## V-A Input size (256 actors): time vs `o1s0e1` at the same point

| Option | small | mid | large |
|---|---|---|---|
| per-actor / thread / global (`o1s0e1`) | 1.00 | 1.00 | 1.00 |
| SPSC queues | 19.09 | 12.78 | 11.43 |
| per-warp queues | 0.65 | 0.61 | 0.59 |
| per-CTA queues | 0.66 | 0.61 | 0.59 |
| warp senders | 1.33 | 1.44 | 1.50 |
| CTA senders | 1.07 | 1.05 | 1.04 |
| done markers | 4.11 | 1.65 | 1.16 |
| per-CTA counters | 1.00 | 1.00 | 1.00 |

## V-A Weak scaling of `o1s0e1` (large input per actor; time relative to 64 actors, geomean)

| Design | 64 | 256 | 4096 | 32768 |
|---|---|---|---|---|
| `o1s0e1` | 1.00 (6) | 1.12 (6) | - (0) | - (0) |
| `o2s0e1` | 1.00 (6) | 1.07 (6) | - (0) | - (0) |
| `o3s0e1` | 1.00 (6) | 1.09 (6) | - (0) | - (0) |

## V-C Machine shape (analog: CTA size at a fixed actor count; large inputs)

CTAs x threads. First four columns: 256 actors; last two: 64 actors.

| | 8 x 32 | 4 x 64 (main) | 2 x 128 | 1 x 256 | 2 x 32 | 1 x 64 (main) |
|---|---|---|---|---|---|---|
| `o1s0e1` run time vs main shape | 0.97 | 1.00 | 1.04 | 1.04 | 1.03 | 1.00 |
| SPSC queues (vs `o1s0e1`) | 11.19 | 11.43 | 11.30 | 12.35 | 5.32 | 5.51 |
| per-warp queues (vs `o1s0e1`) | 0.60 | 0.59 | 0.58 | 0.59 | 0.62 | 0.62 |
| per-CTA queues (vs `o1s0e1`) | 0.56 | 0.59 | 0.60 | 0.65 | 0.57 | 0.59 |
| warp senders (vs `o1s0e1`) | 1.50 | 1.50 | 1.44 | 1.33 | 1.45 | 1.38 |
| CTA senders (vs `o1s0e1`) | 0.97 | 1.04 | 1.03 | 1.04 | 0.95 | 0.97 |
| done markers (vs `o1s0e1`) | 1.18 | 1.16 | 1.18 | 1.18 | 1.06 | 1.06 |
| per-CTA counters (vs `o1s0e1`) | 1.00 | 1.00 | 1.00 | 1.00 | 1.00 | 1.00 |

## VI-A Receive batch R (large inputs, geomean time vs R = 8 of the same design)

| Actors | Design | R=1 | R=2 | R=4 | R=8 | R=16 |
|---|---|---|---|---|---|---|
| 256 | `o1s0e1` | - | - | - | - | - |
| 256 | `o2s0e1` | - | - | - | - | - |
| 256 | `o3s0e1` | - | - | - | - | - |
| 256 | `o0s2e1` | 0.71 | 0.85 | 0.98 | 1.00 | 1.00 |
| 4096 | `o1s0e1` | - | - | - | - | - |
| 4096 | `o2s0e1` | - | - | - | - | - |
| 4096 | `o3s0e1` | - | - | - | - | - |
| 32768 | `o1s0e1` | - | - | - | - | - |
| 32768 | `o2s0e1` | - | - | - | - | - |
| 32768 | `o3s0e1` | - | - | - | - | - |

**Each topology at its own best R** (thread senders, global counters; time vs `o1s0e1` at its best R; geomean over apps)

| Actors | per-actor | per-warp | per-CTA |
|---|---|---|---|
| 256 | - | - | - |
| 4096 | - | - | - |
| 32768 | - | - | - |

**R = 1 on per-actor queues with every sender and termination** (256 actors, large; time vs R = 8 of the same design)

| Sender | done markers | global | per-CTA |
|---|---|---|---|
| thread | 0.46 | - | - |
| warp | 0.78 | - | - |
| CTA | 0.56 | - | - |

## IV-B Time per runtime step, `o1s0e1` (256 actors, large; % of thread time)

| App | loop+term+done | main loop | claim | publish | receive | handler |
|---|---|---|---|---|---|---|
| hs | 46 | 2 | 4 | 14 | 33 | 2 |
| tm | 48 | 12 | 2 | 9 | 28 | 1 |
| ig | 56 | 2 | 6 | 6 | 30 | 1 |
| pm | 55 | 3 | 6 | 5 | 30 | 1 |
| rp | 58 | 3 | 7 | 5 | 26 | 1 |
| bf | 41 | 14 | 3 | 10 | 30 | 2 |
| mean | 50 | 6 | 5 | 8 | 30 | 1 |

## IV-C Step split of each design (thread time, relative to the total of `o1s0e1` = 100, mean over apps)

| Design | loop+term+done | main loop | claim | publish | receive | handler | total |
|---|---|---|---|---|---|---|---|
| `o0s0e1` | 27 | 5 | 3 | 8 | 1231 | 1 | 1275 |
| `o1s0e1` | 50 | 6 | 5 | 8 | 30 | 1 | 100 |
| `o2s0e1` | 13 | 5 | 3 | 8 | 30 | 1 | 60 |
| `o3s0e1` | 12 | 5 | 4 | 8 | 30 | 1 | 59 |
| `o0s1e1` | 13 | 6 | 50 | 8 | 141 | 1 | 219 |
| `o1s1e1` | 37 | 6 | 59 | 8 | 31 | 1 | 143 |
| `o2s1e1` | 10 | 5 | 22 | 8 | 26 | 1 | 72 |
| `o3s1e1` | 11 | 5 | 14 | 8 | 26 | 1 | 65 |
| `o0s2e1` | 28 | 6 | 15 | 9 | 91 | 1 | 150 |
| `o1s2e1` | 43 | 6 | 16 | 9 | 28 | 1 | 102 |
| `o2s2e1` | 12 | 5 | 14 | 8 | 25 | 1 | 65 |
| `o3s2e1` | 11 | 5 | 14 | 8 | 25 | 1 | 64 |
| `o1s0e0` | 58 | 6 | 6 | 12 | 36 | 1 | 119 |
| `o1s0e2` | 52 | 5 | 5 | 8 | 29 | 1 | 100 |

Instrumented / plain wall time: geomean 1.09 (84 points).

## IV-A Run time against warp instructions (Nsight Compute, 256 actors, mid input; 36 designs per app)

| App | designs | log-log R^2 (time under no profiler vs instructions) |
|---|---|---|
| hs | 0 | - |
| ps | 0 | - |
| tm | 0 | - |
| ig | 0 | - |
| pl | 0 | - |
| pm | 0 | - |
| rp | 0 | - |
| ts | 0 | - |
| bf | 0 | - |
