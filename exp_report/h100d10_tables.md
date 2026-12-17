## Run status

- 256 actors: PASS 324
- 64 actors: 

## IV-A Overview (256 actors, large inputs)

| App | speedup of `o1s0e1` over baseline | median design | fastest design | `o1s0e1` / fastest | slowest design |
|---|---|---|---|---|---|
| hs | - | - | - | - | (0 designs finished, baseline missing) |
| ps | - | - | - | - | (0 designs finished, baseline missing) |
| tm | - | - | - | - | (0 designs finished, baseline missing) |
| ig | - | - | - | - | (0 designs finished, baseline missing) |
| pl | - | - | - | - | (0 designs finished, baseline missing) |
| pm | - | - | - | - | (0 designs finished, baseline missing) |
| rp | - | - | - | - | (0 designs finished, baseline missing) |
| ts | - | - | - | - | (0 designs finished, baseline missing) |
| bf | 36.3x | 20.3x | `o2s0e1` | 1.44 | `o0s0e0` |
| geomean | 36.3x | 20.3x | | 1.44 | |

All 3 (app, size) cells: baseline is the slowest in 3; `o1s0e1` is within 3.7% of the fastest in 0; its worst ratio is 1.44.

Best 5 designs, geomean time vs `o1s0e1`: `o2s0e1` 0.70, `o2s0e2` 0.71, `o3s0e1` 0.75, `o3s0e2` 0.77, `o2s2e2` 0.82

## IV-A/C One choice changed at a time (256 actors, large; time vs `o1s0e1`)

| Change | SimX (paper) | A100 | H100D10 | apps |
|---|---|---|---|---|
| per-actor / thread / global (`o1s0e1`) | 1.00 | 1.00 | 1.00 | 1 |
| SPSC queues | 43 | 13.50 | 18.00 | 1 |
| per-warp queues | 1.30 | 0.59 | 0.70 | 1 |
| per-CTA queues | 1.56 | 0.63 | 0.75 | 1 |
| warp senders | 3.64 | 1.60 | 1.76 | 1 |
| CTA senders | 2.00 | 1.05 | 1.21 | 1 |
| done markers | 1.20 | 1.08 | 1.88 | 1 |
| per-CTA counters | within 3% | 0.93 | 1.00 | 1 |

## IV-C Queue topology x sender (global counters, 256 actors, large; time vs `o1s0e1`)

| Sender | SPSC | per-actor | per-warp | per-CTA |
|---|---|---|---|---|
| thread | 18.00 | 1.00 | 0.70 | 0.75 |
| warp | 2.80 | 1.76 | 0.91 | 0.88 |
| CTA | 1.82 | 1.21 | 0.83 | 0.84 |

## IV-C Termination x topology (thread senders, large; time vs global counters of the same topology)

| Termination | SPSC | per-actor | per-warp | per-CTA |
|---|---|---|---|---|
| done markers | 2.02 | 1.88 | 3.73 | 4.44 |
| per-CTA counters | 0.99 | 1.00 | 1.02 | 1.03 |

## V-A Actors (large inputs): time vs `o1s0e1` at the same point

| Option | 64 | 256 |
|---|---|---|
| per-actor / thread / global (`o1s0e1`) | - | 1.00 |
| SPSC queues | - | 18.00 |
| per-warp queues | - | 0.70 |
| per-CTA queues | - | 0.75 |
| warp senders | - | 1.76 |
| CTA senders | - | 1.21 |
| done markers | - | 1.88 |
| per-CTA counters | - | 1.00 |

## V-A Input size (256 actors): time vs `o1s0e1` at the same point

| Option | small | mid | large |
|---|---|---|---|
| per-actor / thread / global (`o1s0e1`) | 1.00 | 1.00 | 1.00 |
| SPSC queues | 28.36 | 21.92 | 18.00 |
| per-warp queues | 0.81 | 0.76 | 0.70 |
| per-CTA queues | 0.89 | 0.83 | 0.75 |
| warp senders | 1.41 | 1.64 | 1.76 |
| CTA senders | 1.27 | 1.25 | 1.21 |
| done markers | 6.96 | 3.59 | 1.88 |
| per-CTA counters | 1.01 | 1.00 | 1.00 |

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
| SPSC queues (vs `o1s0e1`) | - | 18.00 | - | - | - | - |
| per-warp queues (vs `o1s0e1`) | - | 0.70 | - | - | - | - |
| per-CTA queues (vs `o1s0e1`) | - | 0.75 | - | - | - | - |
| warp senders (vs `o1s0e1`) | - | 1.76 | - | - | - | - |
| CTA senders (vs `o1s0e1`) | - | 1.21 | - | - | - | - |
| done markers (vs `o1s0e1`) | - | 1.88 | - | - | - | - |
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
