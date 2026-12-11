Profiles: A100 216 (6 apps), H100 324 (9 apps). Side-by-side rows use the apps both GPUs have: hs, ps, ig, pl, rp, ts.

### Design / `o1s0e1` (geomean over apps; A100 / H100)

| Design | kernel time | warp instr. | active lanes / instr. | L2 requests | L2 atomic sectors | DRAM bytes |
|---|---|---|---|---|---|---|
| `o1s0e1` per-actor / thread / global | 1.00 / 1.00 | 1.00 / 1.00 | 1.00 / 1.00 | 1.00 / 1.00 | 1.00 / 1.00 | 1.00 / 1.00 |
| `o0s0e1` SPSC | 15.06 / 12.21 | 14.93 / 14.76 | 2.80 / 2.73 | 21.30 / 7.62 | 0.01 / 0.02 | 6.44 / 7.73 |
| `o2s0e1` per-warp queues | 0.63 / 0.59 | 0.88 / 0.90 | 1.50 / 1.47 | 0.47 / 0.41 | 0.39 / 0.39 | 1.01 / 1.00 |
| `o3s0e1` per-CTA queues | 0.66 / 0.60 | 0.86 / 0.87 | 1.56 / 1.53 | 0.40 / 0.33 | 0.57 / 0.56 | 0.99 / 1.02 |
| `o1s1e1` warp senders | 1.57 / 1.33 | 1.85 / 1.65 | 2.04 / 1.91 | 1.02 / 0.87 | 1.30 / 1.25 | 0.99 / 1.04 |
| `o1s2e1` CTA senders | 1.11 / 1.04 | 1.25 / 1.25 | 1.57 / 1.52 | 0.92 / 0.79 | 1.16 / 1.09 | 0.94 / 0.93 |
| `o1s0e0` done markers | 1.49 / 1.50 | 1.46 / 1.43 | 1.36 / 1.35 | 1.65 / 1.54 | 1.71 / 1.62 | 1.13 / 1.05 |
| `o0s0e0` baseline | 31.74 / 25.75 | 31.36 / 31.54 | 2.82 / 2.77 | 41.72 / 14.35 | - / - | 6.61 / 10.54 |

### `o1s0e1` absolute (mean over apps)

| GPU | apps | active lanes per warp instr. (of 32) | L2 hit % | top 3 stall reasons (warps stalled per issue) |
|---|---|---|---|---|
| A100 | 6 | 10.8 | 93.9 | long_scoreboard 8.7, membar 6.1, wait 2.9 |
| H100 | 6 | 10.9 | 99.8 | membar 11.5, long_scoreboard 10.2, wait 3.1 |

### Stall reasons by design (H100, warps stalled per issued instruction, mean over all H100 apps)

| Design | long_scoreboard | lg_throttle | membar | barrier | branch_resolving | no_instruction | wait | short_scoreboard | total |
|---|---|---|---|---|---|---|---|---|---|
| `o1s0e1` | 10.4 | 0.0 | 11.2 | 0.0 | 1.6 | 0.2 | 3.1 | 0.2 | 26.9 |
| `o0s0e1` | 14.8 | 0.0 | 2.6 | 0.0 | 1.4 | 0.2 | 3.0 | 0.0 | 22.2 |
| `o2s0e1` | 7.4 | 0.0 | 5.1 | 0.0 | 1.8 | 0.2 | 2.9 | 0.1 | 17.7 |
| `o3s0e1` | 7.7 | 0.0 | 4.9 | 1.6 | 1.5 | 0.2 | 2.9 | 0.2 | 19.0 |
| `o1s1e1` | 10.6 | 0.0 | 5.4 | 0.0 | 1.5 | 0.2 | 2.9 | 1.3 | 21.9 |
| `o1s2e1` | 8.1 | 0.0 | 7.6 | 2.0 | 1.7 | 0.2 | 3.0 | 0.2 | 22.8 |
| `o1s0e0` | 10.3 | 0.0 | 12.5 | 0.3 | 1.6 | 0.2 | 3.2 | 0.2 | 28.5 |
| `o0s0e0` | 14.7 | 0.0 | 2.2 | 0.3 | 1.5 | 0.2 | 3.0 | 0.0 | 21.8 |

### Run time against warp instructions (36 designs; log-log R^2 of plain-run time vs Nsight Compute warp instructions)

| App | A100 | H100 |
|---|---|---|
| hs | 0.92 | 0.93 |
| ps | 0.96 | 0.94 |
| tm | - | 0.96 |
| ig | 0.95 | 0.94 |
| pl | 0.97 | 0.97 |
| pm | - | 0.95 |
| rp | 0.97 | 0.96 |
| ts | 0.98 | 0.97 |
| bf | - | 0.96 |

### Nsight Systems (H100): kernel time under nsys vs the plain run (median of 3)

324 profiles; nsys kernel time / plain-run time: median 1.00, 10th-90th percentile 0.96 to 1.05.
