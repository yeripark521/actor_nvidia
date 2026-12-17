## Run status

- 256 actors: PASS 648
- 64 actors: 

## IV-A Overview (256 actors, large inputs)

| App | speedup of `o1s0e1` over baseline | median design | fastest design | `o1s0e1` / fastest | slowest design |
|---|---|---|---|---|---|
| hs | - | - | - | - | (0 designs finished, baseline missing) |
| ps | - | - | - | - | (0 designs finished, baseline missing) |
| tm | - | - | - | - | (0 designs finished, baseline missing) |
| ig | - | - | - | - | (0 designs finished, baseline missing) |
| pl | - | - | - | - | (0 designs finished, baseline missing) |
| pm | 12.5x | 15.0x | `o2s0e2` | 2.02 | `o0s0e0` |
| rp | - | - | - | - | (0 designs finished, baseline missing) |
| ts | - | - | - | - | (0 designs finished, baseline missing) |
| bf | 36.3x | 20.3x | `o2s0e1` | 1.44 | `o0s0e0` |
| geomean | 21.3x | 17.4x | | 1.70 | |

All 6 (app, size) cells: baseline is the slowest in 6; `o1s0e1` is within 3.7% of the fastest in 0; its worst ratio is 2.03.

Spearman rank correlation between apps (same size class): median 0.91, minimum 0.80.

Best 5 designs, geomean time vs `o1s0e1`: `o2s0e1` 0.59, `o2s0e2` 0.59, `o3s0e1` 0.62, `o3s0e2` 0.62, `o3s2e2` 0.65

## IV-A/C One choice changed at a time (256 actors, large; time vs `o1s0e1`)

| Change | SimX (paper) | A100 | H100D10 | apps |
|---|---|---|---|---|
| per-actor / thread / global (`o1s0e1`) | 1.00 | 1.00 | 1.00 | 2 |
| SPSC queues | 43 | 13.50 | 12.44 | 2 |
| per-warp queues | 1.30 | 0.59 | 0.59 | 2 |
| per-CTA queues | 1.56 | 0.63 | 0.62 | 2 |
| warp senders | 3.64 | 1.60 | 1.47 | 2 |
| CTA senders | 2.00 | 1.05 | 1.07 | 2 |
| done markers | 1.20 | 1.08 | 1.45 | 2 |
| per-CTA counters | within 3% | 0.93 | 1.00 | 2 |

## IV-C Queue topology x sender (global counters, 256 actors, large; time vs `o1s0e1`)

| Sender | SPSC | per-actor | per-warp | per-CTA |
|---|---|---|---|---|
| thread | 12.44 | 1.00 | 0.59 | 0.62 |
| warp | 2.16 | 1.47 | 0.72 | 0.67 |
| CTA | 1.51 | 1.07 | 0.67 | 0.65 |

## IV-C Termination x topology (thread senders, large; time vs global counters of the same topology)

| Termination | SPSC | per-actor | per-warp | per-CTA |
|---|---|---|---|---|
| done markers | 1.71 | 1.45 | 2.20 | 2.46 |
| per-CTA counters | 1.00 | 1.00 | 1.01 | 1.01 |

## V-A Actors (large inputs): time vs `o1s0e1` at the same point

| Option | 64 | 256 |
|---|---|---|
| per-actor / thread / global (`o1s0e1`) | - | 1.00 |
| SPSC queues | - | 12.44 |
| per-warp queues | - | 0.59 |
| per-CTA queues | - | 0.62 |
| warp senders | - | 1.47 |
| CTA senders | - | 1.07 |
| done markers | - | 1.45 |
| per-CTA counters | - | 1.00 |

## V-A Input size (256 actors): time vs `o1s0e1` at the same point

| Option | small | mid | large |
|---|---|---|---|
| per-actor / thread / global (`o1s0e1`) | 1.00 | 1.00 | 1.00 |
| SPSC queues | 18.84 | 14.53 | 12.44 |
| per-warp queues | 0.65 | 0.61 | 0.59 |
| per-CTA queues | 0.69 | 0.65 | 0.62 |
| warp senders | 1.27 | 1.39 | 1.47 |
| CTA senders | 1.11 | 1.09 | 1.07 |
| done markers | 4.12 | 2.25 | 1.45 |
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
| SPSC queues (vs `o1s0e1`) | - | 12.44 | - | - | - | - |
| per-warp queues (vs `o1s0e1`) | - | 0.59 | - | - | - | - |
| per-CTA queues (vs `o1s0e1`) | - | 0.62 | - | - | - | - |
| warp senders (vs `o1s0e1`) | - | 1.47 | - | - | - | - |
| CTA senders (vs `o1s0e1`) | - | 1.07 | - | - | - | - |
| done markers (vs `o1s0e1`) | - | 1.45 | - | - | - | - |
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
