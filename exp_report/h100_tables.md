## Run status

- 256 actors: PASS 2268
- 64 actors: 

## IV-A Overview (256 actors, large inputs)

| App | speedup of `o1s0e1` over baseline | median design | fastest design | `o1s0e1` / fastest | slowest design |
|---|---|---|---|---|---|
| hs | 19.1x | 19.7x | `o2s0e2` | 1.73 | `o0s0e0` |
| ps | 19.2x | 19.1x | `o2s0e2` | 1.57 | `o0s0e0` |
| tm | 16.9x | 17.3x | `o3s0e2` | 1.79 | `o0s0e0` |
| ig | 9.6x | 12.6x | `o3s2e2` | 2.11 | `o0s0e0` |
| pl | - | - | - | - | (0 designs finished, baseline missing) |
| pm | 12.9x | 15.4x | `o2s0e2` | 2.03 | `o0s0e0` |
| rp | 7.3x | 9.5x | `o2s0e1` | 1.77 | `o0s0e0` |
| ts | - | - | - | - | (0 designs finished, baseline missing) |
| bf | 37.2x | 22.1x | `o2s0e1` | 1.41 | `o0s0e0` |
| geomean | 15.4x | 16.0x | | 1.76 | |

All 21 (app, size) cells: baseline is the slowest in 21; `o1s0e1` is within 3.7% of the fastest in 0; its worst ratio is 2.15.

Spearman rank correlation between apps (same size class): median 0.94, minimum 0.69.

Best 5 designs, geomean time vs `o1s0e1`: `o3s0e1` 0.59, `o3s0e2` 0.59, `o2s0e1` 0.60, `o2s0e2` 0.60, `o3s2e2` 0.63

## IV-A/C One choice changed at a time (256 actors, large; time vs `o1s0e1`)

| Change | SimX (paper) | A100 | apps |
|---|---|---|---|
| per-actor / thread / global (`o1s0e1`) | 1.00 | 1.00 | 7 |
| SPSC queues | 43 | 11.93 | 7 |
| per-warp queues | 1.30 | 0.60 | 7 |
| per-CTA queues | 1.56 | 0.59 | 7 |
| warp senders | 3.64 | 1.47 | 7 |
| CTA senders | 2.00 | 1.04 | 7 |
| done markers | 1.20 | 1.18 | 7 |
| per-CTA counters | within 3% | 1.00 | 7 |

## IV-C Queue topology x sender (global counters, 256 actors, large; time vs `o1s0e1`)

| Sender | SPSC | per-actor | per-warp | per-CTA |
|---|---|---|---|---|
| thread | 11.93 | 1.00 | 0.60 | 0.59 |
| warp | 2.16 | 1.47 | 0.71 | 0.65 |
| CTA | 1.48 | 1.04 | 0.65 | 0.63 |

## IV-C Termination x topology (thread senders, large; time vs global counters of the same topology)

| Termination | SPSC | per-actor | per-warp | per-CTA |
|---|---|---|---|---|
| done markers | 1.29 | 1.18 | 1.40 | 1.45 |
| per-CTA counters | 1.00 | 1.00 | 1.00 | 1.00 |

## V-A Actors (large inputs): time vs `o1s0e1` at the same point

| Option | 64 | 256 |
|---|---|---|
| per-actor / thread / global (`o1s0e1`) | - | 1.00 |
| SPSC queues | - | 11.93 |
| per-warp queues | - | 0.60 |
| per-CTA queues | - | 0.59 |
| warp senders | - | 1.47 |
| CTA senders | - | 1.04 |
| done markers | - | 1.18 |
| per-CTA counters | - | 1.00 |

## V-A Input size (256 actors): time vs `o1s0e1` at the same point

| Option | small | mid | large |
|---|---|---|---|
| per-actor / thread / global (`o1s0e1`) | 1.00 | 1.00 | 1.00 |
| SPSC queues | 20.14 | 13.14 | 11.93 |
| per-warp queues | 0.63 | 0.60 | 0.60 |
| per-CTA queues | 0.62 | 0.59 | 0.59 |
| warp senders | 1.36 | 1.46 | 1.47 |
| CTA senders | 1.05 | 1.04 | 1.04 |
| done markers | 4.59 | 1.66 | 1.18 |
| per-CTA counters | 1.00 | 1.00 | 1.00 |

## V-A Weak scaling of `o1s0e1` (large input per actor; time relative to 64 actors, geomean)

| Design | 64 | 256 | 4096 | 32768 |
|---|---|---|---|---|
| `o1s0e1` | - (0) | - (0) | - (0) | - (0) |
| `o2s0e1` | - (0) | - (0) | - (0) | - (0) |
| `o3s0e1` | - (0) | - (0) | - (0) | - (0) |

## V-C Machine shape (analog: CTA size at a fixed actor count; large inputs)

CTAs x threads. First four columns: 256 actors; last two: 64 actors.

| | 8 x 32 | 4 x 64 (main) | 2 x 128 | 1 x 256 | 2 x 32 | 1 x 64 (main) |
|---|---|---|---|---|---|---|
| `o1s0e1` run time vs main shape | - | 1.00 | - | - | - | - |
| SPSC queues (vs `o1s0e1`) | - | 11.93 | - | - | - | - |
| per-warp queues (vs `o1s0e1`) | - | 0.60 | - | - | - | - |
| per-CTA queues (vs `o1s0e1`) | - | 0.59 | - | - | - | - |
| warp senders (vs `o1s0e1`) | - | 1.47 | - | - | - | - |
| CTA senders (vs `o1s0e1`) | - | 1.04 | - | - | - | - |
| done markers (vs `o1s0e1`) | - | 1.18 | - | - | - | - |
| per-CTA counters (vs `o1s0e1`) | - | 1.00 | - | - | - | - |

## VI-A Receive batch R (large inputs, geomean time vs R = 8 of the same design)

| Actors | Design | R=1 | R=2 | R=4 | R=8 | R=16 |
|---|---|---|---|---|---|---|
| 256 | `o1s0e1` | - | - | - | - | - |
| 256 | `o2s0e1` | - | - | - | - | - |
| 256 | `o3s0e1` | - | - | - | - | - |
| 256 | `o0s2e1` | - | - | - | - | - |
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
| thread | - | - | - |
| warp | - | - | - |
| CTA | - | - | - |

## IV-B Time per runtime step, `o1s0e1` (256 actors, large; % of thread time)

| App | loop+term+done | main loop | claim | publish | receive | handler |
|---|---|---|---|---|---|---|
| mean |  |

## IV-C Step split of each design (thread time, relative to the total of `o1s0e1` = 100, mean over apps)

| Design | loop+term+done | main loop | claim | publish | receive | handler | total |
|---|---|---|---|---|---|---|---|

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
