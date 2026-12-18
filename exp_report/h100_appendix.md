### H100

Run status (R = 8 / R = 1 files): bf PASS 1260, pm PASS 1260, tm PASS 1260

**256 actors, all 36 designs (9 cells), geomean slowdown**

| Axis | Level | all | bf | pm | tm |
|---|---|---|---|---|---|
| Topology | SPSC | 8.49 | 10.08 | 7.35 | 8.27 |
| Topology | MPSC-actor | 2.52 | 2.54 | 2.54 | 2.48 |
| Topology | MPSC-warp | 1.86 | 2.40 | 1.50 | 1.78 |
| Topology | MPSC-CTA | 1.84 | 2.70 | 1.48 | 1.55 |
| Sender | thread | 3.92 | 4.71 | 3.42 | 3.73 |
| Sender | warp | 2.77 | 3.36 | 2.33 | 2.70 |
| Sender | CTA | 2.31 | 2.92 | 2.04 | 2.06 |
| Termination | done markers | 6.47 | 12.39 | 4.52 | 4.83 |
| Termination | global | 1.97 | 1.93 | 1.91 | 2.07 |
| Termination | per-CTA | 1.96 | 1.93 | 1.90 | 2.06 |

Best 3: `o3s0e2` 1.04, `o3s0e1` 1.04, `o2s0e1` 1.11; `o1s0e1` 1.68; worst `o0s0e0` 65.6.

**18 MPSC counter designs, R = 8**

| Actors | cells | best 3 | `o1s0e1` | `o2s0e1` | warp / thread sender (MPSC-actor) | MPSC-actor / MPSC-warp (thread) |
|---|---|---|---|---|---|---|
| 256 | 9 | `o3s0e2` 1.04, `o3s0e1` 1.04, `o2s0e1` 1.11 | 1.68 | 1.11 | 1.38 | 1.51 |
| 1024 | 9 | `o3s0e2` 1.04, `o3s0e1` 1.04, `o2s0e1` 1.11 | 1.67 | 1.11 | 1.41 | 1.50 |
| 4096 | 9 | `o3s0e2` 1.04, `o3s0e1` 1.05, `o2s0e2` 1.10 | 1.65 | 1.11 | 1.37 | 1.49 |
| 16384 | 9 | `o3s0e2` 1.03, `o3s0e1` 1.04, `o2s0e2` 1.11 | 1.56 | 1.13 | 1.29 | 1.37 |
| 32768 | 9 | `o3s0e2` 1.02, `o3s0e1` 1.05, `o3s2e2` 1.11 | 1.46 | 1.15 | 1.21 | 1.26 |
| 131072 | 6 | `o3s0e2` 1.02, `o2s0e2` 1.05, `o3s2e2` 1.07 | 1.55 | 1.13 | 1.02 | 1.37 |

**18 MPSC counter designs, R = 1**

| Actors | cells | best 3 | `o1s0e1` | `o2s0e1` | warp / thread sender (MPSC-actor) | MPSC-actor / MPSC-warp (thread) |
|---|---|---|---|---|---|---|
| 256 | 9 | `o1s0e2` 1.01, `o1s0e1` 1.01, `o1s2e2` 1.29 | 1.01 | 1.66 | 2.13 | 0.61 |
| 4096 | 9 | `o1s0e2` 1.01, `o1s0e1` 1.02, `o1s2e2` 1.31 | 1.02 | 1.60 | 2.05 | 0.63 |
| 32768 | 9 | `o1s0e2` 1.00, `o1s0e1` 1.05, `o1s2e2` 1.16 | 1.05 | 1.55 | 1.55 | 0.68 |

**Per app: `o1s0e1` / `o2s0e1` time (below 1: MPSC-actor is faster)**

| App | R | 256 | 1024 | 4096 | 16384 | 32768 | 131072 |
|---|---|---|---|---|---|---|---|
| bf | 8 | 1.33 | 1.32 | 1.30 | 1.22 | 1.17 | 1.38 |
| bf | 1 | 0.77 | - | 0.78 | - | 0.81 | - |
| pm | 8 | 2.00 | 1.96 | 1.96 | 1.71 | 1.54 | 1.53 |
| pm | 1 | 0.54 | - | 0.58 | - | 0.61 | - |
| tm | 8 | 1.30 | 1.31 | 1.30 | 1.23 | 1.12 | 1.22 |
| tm | 1 | 0.55 | - | 0.56 | - | 0.63 | - |

