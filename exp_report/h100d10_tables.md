## Run status

- 256 actors: PASS 1620
- 64 actors: 

## IV-A Overview (256 actors, large inputs)

| App | speedup of `o1s0e1` over baseline | median design | fastest design | `o1s0e1` / fastest | slowest design |
|---|---|---|---|---|---|
| hs | 18.6x | 18.8x | `o2s0e2` | 1.71 | `o0s0e0` |
| ps | - | - | - | - | (0 designs finished, baseline missing) |
| tm | 16.5x | 16.9x | `o3s0e2` | 1.80 | `o0s0e0` |
| ig | 9.3x | 12.2x | `o2s0e1` | 2.10 | `o0s0e0` |
| pl | - | - | - | - | (0 designs finished, baseline missing) |
| pm | 12.5x | 15.0x | `o2s0e2` | 2.02 | `o0s0e0` |
| rp | - | - | - | - | (0 designs finished, baseline missing) |
| ts | - | - | - | - | (0 designs finished, baseline missing) |
| bf | 36.3x | 20.3x | `o2s0e1` | 1.44 | `o0s0e0` |
| geomean | 16.7x | 16.4x | | 1.80 | |

All 15 (app, size) cells: baseline is the slowest in 15; `o1s0e1` is within 3.7% of the fastest in 0; its worst ratio is 2.10.

Spearman rank correlation between apps (same size class): median 0.94, minimum 0.69.

Best 5 designs, geomean time vs `o1s0e1`: `o3s0e1` 0.58, `o3s0e2` 0.58, `o2s0e1` 0.59, `o2s0e2` 0.60, `o3s2e2` 0.62

## IV-A/C One choice changed at a time (256 actors, large; time vs `o1s0e1`)

| Change | SimX (paper) | A100 | H100D10 | apps |
|---|---|---|---|---|
| per-actor / thread / global (`o1s0e1`) | 1.00 | 1.00 | 1.00 | 5 |
| SPSC queues | 43 | 13.50 | 12.47 | 5 |
| per-warp queues | 1.30 | 0.59 | 0.59 | 5 |
| per-CTA queues | 1.56 | 0.63 | 0.58 | 5 |
| warp senders | 3.64 | 1.60 | 1.54 | 5 |
| CTA senders | 2.00 | 1.05 | 1.05 | 5 |
| done markers | 1.20 | 1.08 | 1.22 | 5 |
| per-CTA counters | within 3% | 0.93 | 1.00 | 5 |

## IV-C Queue topology x sender (global counters, 256 actors, large; time vs `o1s0e1`)

| Sender | SPSC | per-actor | per-warp | per-CTA |
|---|---|---|---|---|
| thread | 12.47 | 1.00 | 0.59 | 0.58 |
| warp | 2.28 | 1.54 | 0.73 | 0.64 |
| CTA | 1.52 | 1.05 | 0.64 | 0.62 |

## IV-C Termination x topology (thread senders, large; time vs global counters of the same topology)

| Termination | SPSC | per-actor | per-warp | per-CTA |
|---|---|---|---|---|
| done markers | 1.34 | 1.22 | 1.50 | 1.58 |
| per-CTA counters | 1.00 | 1.00 | 1.00 | 1.00 |

## V-A Actors (large inputs): time vs `o1s0e1` at the same point

| Option | 64 | 256 |
|---|---|---|
| per-actor / thread / global (`o1s0e1`) | - | 1.00 |
| SPSC queues | - | 12.47 |
| per-warp queues | - | 0.59 |
| per-CTA queues | - | 0.58 |
| warp senders | - | 1.54 |
| CTA senders | - | 1.05 |
| done markers | - | 1.22 |
| per-CTA counters | - | 1.00 |

## V-A Input size (256 actors): time vs `o1s0e1` at the same point

| Option | small | mid | large |
|---|---|---|---|
| per-actor / thread / global (`o1s0e1`) | 1.00 | 1.00 | 1.00 |
| SPSC queues | 21.01 | 13.76 | 12.47 |
| per-warp queues | 0.65 | 0.60 | 0.59 |
| per-CTA queues | 0.64 | 0.59 | 0.58 |
| warp senders | 1.39 | 1.50 | 1.54 |
| CTA senders | 1.06 | 1.06 | 1.05 |
| done markers | 5.02 | 1.78 | 1.22 |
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
| SPSC queues (vs `o1s0e1`) | - | 12.47 | - | - | - | - |
| per-warp queues (vs `o1s0e1`) | - | 0.59 | - | - | - | - |
| per-CTA queues (vs `o1s0e1`) | - | 0.58 | - | - | - | - |
| warp senders (vs `o1s0e1`) | - | 1.54 | - | - | - | - |
| CTA senders (vs `o1s0e1`) | - | 1.05 | - | - | - | - |
| done markers (vs `o1s0e1`) | - | 1.22 | - | - | - | - |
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
