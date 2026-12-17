## Run status

- 256 actors: PASS 2916
- 64 actors: PASS 216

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
| SPSC queues | 8.03 | 11.43 |
| per-warp queues | 0.74 | 0.59 |
| per-CTA queues | 0.80 | 0.59 |
| warp senders | 1.60 | 1.50 |
| CTA senders | 1.18 | 1.04 |
| done markers | 1.26 | 1.16 |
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
| `o1s0e1` | 1.00 (1) | 1.12 (1) | - (0) | - (0) |
| `o2s0e1` | 1.00 (1) | 1.05 (1) | - (0) | - (0) |
| `o3s0e1` | 1.00 (1) | 1.05 (1) | - (0) | - (0) |

## V-C Machine shape (analog: CTA size at a fixed actor count; large inputs)

CTAs x threads. First four columns: 256 actors; last two: 64 actors.

| | 8 x 32 | 4 x 64 (main) | 2 x 128 | 1 x 256 | 2 x 32 | 1 x 64 (main) |
|---|---|---|---|---|---|---|
| `o1s0e1` run time vs main shape | 0.98 | 1.00 | 1.05 | 1.06 | 1.03 | 1.00 |
| SPSC queues (vs `o1s0e1`) | 17.88 | 11.43 | 18.02 | 19.51 | 7.75 | 8.03 |
| per-warp queues (vs `o1s0e1`) | 0.71 | 0.59 | 0.69 | 0.69 | 0.75 | 0.74 |
| per-CTA queues (vs `o1s0e1`) | 0.74 | 0.59 | 0.78 | 0.81 | 0.78 | 0.80 |
| warp senders (vs `o1s0e1`) | 1.80 | 1.50 | 1.68 | 1.70 | 1.70 | 1.60 |
| CTA senders (vs `o1s0e1`) | 1.15 | 1.04 | 1.22 | 1.26 | 1.14 | 1.18 |
| done markers (vs `o1s0e1`) | 1.89 | 1.16 | 1.87 | 1.88 | 1.25 | 1.26 |
| per-CTA counters (vs `o1s0e1`) | 1.01 | 1.00 | 1.00 | 0.99 | 1.00 | 1.00 |

## VI-A Receive batch R (large inputs, geomean time vs R = 8 of the same design)

| Actors | Design | R=1 | R=2 | R=4 | R=8 | R=16 |
|---|---|---|---|---|---|---|
| 256 | `o1s0e1` | - | - | - | - | - |
| 256 | `o2s0e1` | - | - | - | - | - |
| 256 | `o3s0e1` | - | - | - | - | - |
| 256 | `o0s2e1` | 0.80 | 0.94 | 1.00 | 1.00 | 1.00 |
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
| thread | 0.77 | - | - |
| warp | 1.03 | - | - |
| CTA | 0.81 | - | - |

## IV-B Time per runtime step, `o1s0e1` (256 actors, large; % of thread time)

| App | loop+term+done | main loop | claim | publish | receive | handler |
|---|---|---|---|---|---|---|
| bf | 41 | 14 | 3 | 10 | 30 | 2 |
| mean | 41 | 14 | 3 | 10 | 30 | 2 |

## IV-C Step split of each design (thread time, relative to the total of `o1s0e1` = 100, mean over apps)

| Design | loop+term+done | main loop | claim | publish | receive | handler | total |
|---|---|---|---|---|---|---|---|
| `o0s0e1` | 52 | 14 | 2 | 10 | 1944 | 1 | 2024 |
| `o1s0e1` | 41 | 14 | 3 | 10 | 30 | 2 | 100 |
| `o2s0e1` | 17 | 14 | 2 | 10 | 26 | 1 | 69 |
| `o3s0e1` | 20 | 14 | 3 | 9 | 28 | 1 | 75 |
| `o0s1e1` | 15 | 15 | 57 | 10 | 187 | 1 | 285 |
| `o1s1e1` | 38 | 15 | 75 | 10 | 32 | 2 | 171 |
| `o2s1e1` | 16 | 16 | 21 | 10 | 28 | 1 | 91 |
| `o3s1e1` | 19 | 16 | 13 | 10 | 28 | 1 | 86 |
| `o0s2e1` | 28 | 14 | 17 | 11 | 117 | 1 | 189 |
| `o1s2e1` | 48 | 16 | 19 | 11 | 30 | 1 | 125 |
| `o2s2e1` | 19 | 15 | 14 | 10 | 27 | 1 | 86 |
| `o3s2e1` | 19 | 16 | 14 | 9 | 30 | 1 | 88 |
| `o1s0e0` | 71 | 15 | 8 | 28 | 58 | 2 | 182 |
| `o1s0e2` | 42 | 14 | 3 | 10 | 30 | 2 | 101 |

Instrumented / plain wall time: geomean 1.06 (14 points).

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
