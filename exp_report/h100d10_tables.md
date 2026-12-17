## Run status

- 256 actors: PASS 972
- 64 actors: 

## IV-A Overview (256 actors, large inputs)

| App | speedup of `o1s0e1` over baseline | median design | fastest design | `o1s0e1` / fastest | slowest design |
|---|---|---|---|---|---|
| hs | - | - | - | - | (0 designs finished, baseline missing) |
| ps | - | - | - | - | (0 designs finished, baseline missing) |
| tm | 16.5x | 16.9x | `o3s0e2` | 1.80 | `o0s0e0` |
| ig | - | - | - | - | (0 designs finished, baseline missing) |
| pl | - | - | - | - | (0 designs finished, baseline missing) |
| pm | 12.5x | 15.0x | `o2s0e2` | 2.02 | `o0s0e0` |
| rp | - | - | - | - | (0 designs finished, baseline missing) |
| ts | - | - | - | - | (0 designs finished, baseline missing) |
| bf | 36.3x | 20.3x | `o2s0e1` | 1.44 | `o0s0e0` |
| geomean | 19.6x | 17.2x | | 1.73 | |

All 9 (app, size) cells: baseline is the slowest in 9; `o1s0e1` is within 3.7% of the fastest in 0; its worst ratio is 2.03.

Spearman rank correlation between apps (same size class): median 0.92, minimum 0.79.

Best 5 designs, geomean time vs `o1s0e1`: `o3s0e1` 0.60, `o3s0e2` 0.60, `o3s2e2` 0.64, `o2s0e1` 0.64, `o3s2e1` 0.64

## IV-A/C One choice changed at a time (256 actors, large; time vs `o1s0e1`)

| Change | SimX (paper) | A100 | H100D10 | apps |
|---|---|---|---|---|
| per-actor / thread / global (`o1s0e1`) | 1.00 | 1.00 | 1.00 | 3 |
| SPSC queues | 43 | 13.50 | 12.67 | 3 |
| per-warp queues | 1.30 | 0.59 | 0.64 | 3 |
| per-CTA queues | 1.56 | 0.63 | 0.60 | 3 |
| warp senders | 3.64 | 1.60 | 1.52 | 3 |
| CTA senders | 2.00 | 1.05 | 1.03 | 3 |
| done markers | 1.20 | 1.08 | 1.36 | 3 |
| per-CTA counters | within 3% | 0.93 | 1.00 | 3 |

## IV-C Queue topology x sender (global counters, 256 actors, large; time vs `o1s0e1`)

| Sender | SPSC | per-actor | per-warp | per-CTA |
|---|---|---|---|---|
| thread | 12.67 | 1.00 | 0.64 | 0.60 |
| warp | 2.26 | 1.52 | 0.75 | 0.66 |
| CTA | 1.49 | 1.03 | 0.65 | 0.64 |

## IV-C Termination x topology (thread senders, large; time vs global counters of the same topology)

| Termination | SPSC | per-actor | per-warp | per-CTA |
|---|---|---|---|---|
| done markers | 1.54 | 1.36 | 1.87 | 2.01 |
| per-CTA counters | 1.00 | 1.00 | 1.00 | 1.01 |

## V-A Actors (large inputs): time vs `o1s0e1` at the same point

| Option | 64 | 256 |
|---|---|---|
| per-actor / thread / global (`o1s0e1`) | - | 1.00 |
| SPSC queues | - | 12.67 |
| per-warp queues | - | 0.64 |
| per-CTA queues | - | 0.60 |
| warp senders | - | 1.52 |
| CTA senders | - | 1.03 |
| done markers | - | 1.36 |
| per-CTA counters | - | 1.00 |

## V-A Input size (256 actors): time vs `o1s0e1` at the same point

| Option | small | mid | large |
|---|---|---|---|
| per-actor / thread / global (`o1s0e1`) | 1.00 | 1.00 | 1.00 |
| SPSC queues | 18.27 | 14.31 | 12.67 |
| per-warp queues | 0.69 | 0.66 | 0.64 |
| per-CTA queues | 0.66 | 0.62 | 0.60 |
| warp senders | 1.36 | 1.45 | 1.52 |
| CTA senders | 1.08 | 1.05 | 1.03 |
| done markers | 3.79 | 1.97 | 1.36 |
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
| SPSC queues (vs `o1s0e1`) | - | 12.67 | - | - | - | - |
| per-warp queues (vs `o1s0e1`) | - | 0.64 | - | - | - | - |
| per-CTA queues (vs `o1s0e1`) | - | 0.60 | - | - | - | - |
| warp senders (vs `o1s0e1`) | - | 1.52 | - | - | - | - |
| CTA senders (vs `o1s0e1`) | - | 1.03 | - | - | - | - |
| done markers (vs `o1s0e1`) | - | 1.36 | - | - | - | - |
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
