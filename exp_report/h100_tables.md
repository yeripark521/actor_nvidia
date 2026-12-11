## Run status

- 256 actors: PASS 2916
- 64 actors: PASS 864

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
| SPSC queues | 6.59 | 11.66 |
| per-warp queues | 0.66 | 0.59 |
| per-CTA queues | 0.63 | 0.60 |
| warp senders | 1.54 | 1.46 |
| CTA senders | 1.02 | 1.04 |
| done markers | 1.09 | 1.16 |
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
| `o1s0e1` | 1.00 (4) | 1.07 (4) | - (0) | - (0) |
| `o2s0e1` | 1.00 (4) | 1.03 (4) | - (0) | - (0) |
| `o3s0e1` | 1.00 (4) | 1.04 (4) | - (0) | - (0) |

## V-C Machine shape (analog: CTA size at a fixed actor count; large inputs)

CTAs x threads. First four columns: 256 actors; last two: 64 actors.

| | 8 x 32 | 4 x 64 (main) | 2 x 128 | 1 x 256 | 2 x 32 | 1 x 64 (main) |
|---|---|---|---|---|---|---|
| `o1s0e1` run time vs main shape | 0.97 | 1.00 | 1.05 | 1.08 | 0.99 | 1.00 |
| SPSC queues (vs `o1s0e1`) | 14.14 | 11.66 | 14.20 | 15.07 | 6.52 | 6.59 |
| per-warp queues (vs `o1s0e1`) | 0.65 | 0.59 | 0.62 | 0.62 | 0.67 | 0.66 |
| per-CTA queues (vs `o1s0e1`) | 0.60 | 0.60 | 0.63 | 0.67 | 0.61 | 0.63 |
| warp senders (vs `o1s0e1`) | 1.63 | 1.46 | 1.55 | 1.52 | 1.57 | 1.54 |
| CTA senders (vs `o1s0e1`) | 1.02 | 1.04 | 1.09 | 1.12 | 1.00 | 1.02 |
| done markers (vs `o1s0e1`) | 1.27 | 1.16 | 1.27 | 1.27 | 1.09 | 1.09 |
| per-CTA counters (vs `o1s0e1`) | 1.00 | 1.00 | 1.00 | 1.00 | 1.00 | 1.00 |

## VI-A Receive batch R (large inputs, geomean time vs R = 8 of the same design)

| Actors | Design | R=1 | R=2 | R=4 | R=8 | R=16 |
|---|---|---|---|---|---|---|
| 256 | `o1s0e1` | - | - | - | - | - |
| 256 | `o2s0e1` | - | - | - | - | - |
| 256 | `o3s0e1` | - | - | - | - | - |
| 256 | `o0s2e1` | 0.73 | 0.89 | 0.99 | 1.00 | 1.00 |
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
| thread | 0.51 | - | - |
| warp | 0.81 | - | - |
| CTA | 0.62 | - | - |

## IV-B Time per runtime step, `o1s0e1` (256 actors, large; % of thread time)

| App | loop+term+done | main loop | claim | publish | receive | handler |
|---|---|---|---|---|---|---|
| hs | 46 | 2 | 4 | 14 | 32 | 2 |
| tm | 48 | 12 | 2 | 9 | 27 | 1 |
| pm | 55 | 3 | 6 | 5 | 30 | 1 |
| bf | 42 | 15 | 3 | 10 | 30 | 2 |
| mean | 48 | 8 | 4 | 9 | 30 | 1 |

## IV-C Step split of each design (thread time, relative to the total of `o1s0e1` = 100, mean over apps)

| Design | loop+term+done | main loop | claim | publish | receive | handler | total |
|---|---|---|---|---|---|---|---|
| `o0s0e1` | 32 | 7 | 3 | 9 | 1528 | 1 | 1580 |
| `o1s0e1` | 48 | 8 | 4 | 9 | 30 | 1 | 100 |
| `o2s0e1` | 16 | 6 | 3 | 9 | 27 | 1 | 64 |
| `o3s0e1` | 14 | 6 | 3 | 9 | 27 | 1 | 61 |
| `o0s1e1` | 11 | 7 | 51 | 10 | 166 | 1 | 246 |
| `o1s1e1` | 35 | 7 | 70 | 9 | 28 | 1 | 151 |
| `o2s1e1` | 12 | 7 | 22 | 9 | 24 | 1 | 75 |
| `o3s1e1` | 14 | 7 | 13 | 9 | 25 | 1 | 69 |
| `o0s2e1` | 25 | 7 | 14 | 10 | 103 | 1 | 160 |
| `o1s2e1` | 45 | 7 | 16 | 10 | 29 | 1 | 108 |
| `o2s2e1` | 14 | 7 | 12 | 9 | 25 | 1 | 68 |
| `o3s2e1` | 14 | 7 | 13 | 9 | 25 | 1 | 68 |
| `o1s0e0` | 58 | 8 | 5 | 15 | 40 | 1 | 127 |
| `o1s0e2` | 49 | 7 | 4 | 9 | 30 | 1 | 101 |

Instrumented / plain wall time: geomean 1.08 (56 points).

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
