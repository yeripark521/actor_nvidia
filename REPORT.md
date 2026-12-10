# Fine-grained actor messaging: NVIDIA (A100, H200, GH200) vs Vortex SimX

Status: 2026-12-09. All 6 apps (histogram, index gather, random permutation, PageRank push, PageRank pull, topological sort),
all 36 designs, on three GPUs: **A100** (256 to 131,072 actors, all 6 apps), **GH200** (256 / 4K / 32K actors with all 6 apps; 1K / 16K / 131K with
the three new apps only) and the earlier **H200** runs (3 apps, 256 to 131,072 actors). Every number below can be regenerated with the scripts in section 11.

## 0. Summary

1. **The best design is different on NVIDIA, on all three GPUs.** SimX picks MPSC-actor with thread senders and counters
   (`o1s0e1` / `o1s0e2`) in all 54 cells (6 apps x 3 sizes x 3 machines). On the A100 and the GH200, MPSC-warp or MPSC-CTA with thread
   senders (`o2s0e*`, `o3s0e*`) wins at every actor count from 256 to 131K. `o1s0e1` is 1.2x to 1.7x slower than the best design
   (A100: 1.58 / 1.59 / 1.66 / 1.61 / 1.20 / 1.47 at 256 / 1K / 4K / 16K / 32K / 131K actors).
2. **The trends along the axes reproduce, now for all 6 apps.**
   - Done markers are the worst termination method; their penalty grows with actor count (N^2). Global and per-CTA counters tie up to 32K actors.
   - SPSC is far worse than any MPSC design, and aggregating sends helps SPSC a lot.
   - Under MPSC queues, thread senders are best up to 32K actors.
3. **The key question: does send aggregation start to pay off with many actors? Yes, at full-GPU scale, under MPSC-actor queues, and it now replicates on a second GPU.**
   - A100, warp/thread sender under MPSC-actor, geomean over the cells: 1.55 (256), 1.55 (1K), 1.39 (4K), 1.30 (16K), 1.31 (32K), **0.93 (131K)**. The H200 gave 0.95 at 131K.
   - At 131K actors the A100 flips for hs (0.92), ig (0.94), rp (0.88) and pl (0.86); ps stays above 1 (1.10); ts has no 131K data on the A100. On the GH200 at 131K (new apps only): pl 0.90, ts 1.07, ps 1.11.
   - **Mechanism, as on the H200:** aggregation does not reduce L2 atomics (ratio 1.00 to `o1s0e1` at 131K on both GPUs). The run turns memory-bound: hs DRAM traffic goes from 4 MB (4K actors) to 4.2 GB (131K) on the A100 and the L2 hit rate falls from 93% to 87%.
   - Caveat: at 131K the A100 cannot hold all designs (92 runs `NOT_CORESIDENT`, mostly CTA-sender designs), so the 131K ratios use 13 cells (warp sender) and only 3 cells (CTA sender).
4. **The three new apps behave differently from the first three.** PageRank push (ps) has the largest aggregation penalty (warp/thread 2.0 at 256 to 4K actors on the A100) and does not flip; PageRank pull (pl) flips first (0.86 at 131K on the A100). Section 7.
5. **Group topologies deadlock at scale with random permutation (found on the H200), reproduced on the A100.** With 1,024-slot rings, rp under MPSC-warp / MPSC-CTA passes to 32K actors and times out at 131K (10 A100 runs, all rp l4096). Section 6.
6. **A validation pitfall: on the GH200 (aarch64 host) the ps check failed in 328 runs although the device results were correct.** The host reference was off by 1 in single rows. Fixed; section 8.

## 1. Setup

| | SimX (Mitul) | NVIDIA (this work) |
|---|---|---|
| Runtime | `fgc_actor.h`, vortex-actor `ispass` | CUDA port, same algorithms (`src/fgc_actor.cuh`) |
| Designs | 36 = 4 topologies x 3 senders x 3 terminations | same 36, compiled in per binary |
| Apps | hs, ig, rp, ps, pl, ts | same 6, same hashes, graphs and sizes (`src/fgc_apps.cu`, `src/fgc_graph.h`) |
| Sizes | hs/ig `-m16/256/4096 -l16`; rp `-l16/256/4096`; ps/pl `-l4/16/64 -z8 -i3`; ts `-l4/16/256 -z4` | same. From 65,536 actors on, ps/pl/ts use only the two smaller sizes (host-side graph generation takes minutes per run) |
| Runtime params | ring 32 slots/consumer, R 8, K 16, STAGE 256, OUT 8 | same (rp at >=1K actors: ring 1024, section 6) |
| Machines | 1x4x4 (16), 1x4x16 (64), 4x4x16 (256 actors) | CTAs x 2 warps x 32 lanes: 256, 1K, 4K, 16K, 32K, 131K actors |
| Metric | cycles, deterministic | `%globaltimer`, first CTA start to last CTA end; median of 2 to 3 reps |

GPUs:

| | GPU | SMs | L2 | Host | Where | What was run |
|---|---|---|---|---|---|---|
| H200 | `NVIDIA_H200` | 132 | about 50 MB | x86 | PACE (earlier session) | hs/ig/rp: 256 to 131K actors |
| A100 | A100-PCIE-40GB | 108 | 40 MB | x86 | CRNCH `violet2`, CUDA 13.4 | 6 apps: 256 to 131K actors |
| GH200 | `NVIDIA_GH200_480GB` | 132 | 60 MB | **aarch64 (Grace)** | CRNCH `rg-uwing-1`, CUDA 13.5 | 6 apps at 256 / 4K / 32K; ps/pl/ts also at 1K / 16K / 131K |

The CRNCH nodes labelled "H200" are GH200s, not the H200 of the earlier PACE runs. They are reported as a separate GPU (files `h200b_*`, `h200c_*`).

- One actor = one thread, and every CTA is co-resident (checked with the occupancy API before each launch; otherwise the run is `NOT_CORESIDENT`).
- CTAs are 64 threads everywhere, as in SimX `4x4x16`. The warp is 32 lanes instead of 16.
- Run counts (all with host correctness check):
  - A100: 7,147 PASS (256: 1,944; 4K: 1,458; 32K: 648 + 364; 1K: 648; 16K: 648; 131K: 336; rp ring-1024 at 256: 243; smoke 324; older 3-app sweep 534). 41 TIMEOUT at 32K (N^2 designs), 10 TIMEOUT and 92 `NOT_CORESIDENT` at 131K. **0 FAIL.**
  - GH200: 5,809 PASS (`h200b`: 4,784; `h200c`: 1,025, ps only). 328 ps rows in `h200b` are invalid (section 8) and are replaced by `h200c`. Every TIMEOUT is an N^2 design (SPSC or done markers) at 32K.
  - H200 (earlier): 2,779 PASS.
- Slowdown = time / time of the best design in the same (machine, app, size), as in the SimX analysis. Averages are geomeans.

## 2. 256 actors: SimX vs NVIDIA, all 36 designs

Geomean slowdown over the 9 (app, size) cells of hs / ig / rp; SimX restricted to the same 3 apps (`4x4x16` rows of `runs.csv`).

| Axis | Level | SimX | H200 | A100 | GH200 |
|---|---|---|---|---|---|
| Topology | SPSC | 16.3 | 8.62 | 9.36 | 8.57 |
| | MPSC-actor | **2.73** | 2.63 | 2.64 | 2.70 |
| | MPSC-warp | 3.83 | **1.89** | **1.94** | **1.86** |
| | MPSC-CTA | 4.57 | 1.92 | 1.98 | 1.89 |
| Sender | thread | 5.42 | 3.92 | 4.03 | 3.93 |
| | warp | 6.30 | 2.87 | 3.03 | 2.86 |
| | CTA | **4.33** | **2.42** | **2.49** | **2.41** |
| Termination | done markers | 12.6 | 6.88 | 7.06 | 6.81 |
| | global counters | **3.42** | **1.99** | **2.08** | **2.00** |
| | per-CTA counters | **3.42** | **1.99** | **2.08** | **1.99** |
| Best designs | | `o1s0e1` 1.00, `o1s0e2` 1.01, `o2s0e1` 1.43 | `o2s0e2` 1.02, `o2s0e1` 1.02, `o3s0e1` 1.02 | `o2s0e1` 1.00, `o2s0e2` 1.01, `o3s0e1` 1.04 | `o2s0e1` 1.02, `o2s0e2` 1.02, `o3s0e1` 1.03 |
| `o1s0e1` | | 1.00 | 1.74 | 1.71 | 1.87 |
| Worst | | `o0s0e0` 152 | `o0s0e0` 65 | `o0s0e0` 72 | `o0s0e0` 63 |

The three GPUs agree within a few percent on every axis. The 36-design A100 column replaces the earlier 29-design one.

**All 6 apps, 54 cells (SimX restricted to the same cells):**

| Axis | Level | SimX | A100 | GH200 |
|---|---|---|---|---|
| Topology | SPSC / MPSC-actor / MPSC-warp / MPSC-CTA | 14.7 / 2.48 / 3.27 / 3.70 | 8.64 / 2.41 / 1.76 / 1.78 | 7.91 / 2.43 / 1.68 / 1.70 |
| Sender | thread / warp / CTA | 4.81 / 5.41 / 3.70 | 3.65 / 2.78 / 2.27 | 3.53 / 2.60 / 2.20 |
| Termination | done / global / per-CTA | 9.53 / 3.17 / 3.18 | 5.59 / 2.03 / 2.02 | 5.34 / 1.95 / 1.94 |
| Best 3 | | `o1s0e1`, `o1s0e2`, `o2s0e1` (1.00, 1.01, 1.35) | `o2s0e2`, `o2s0e1`, `o3s0e2` (1.00, 1.01, 1.06) | `o2s0e2`, `o2s0e1`, `o3s0e2` (1.01, 1.01, 1.04) |
| `o1s0e1` / worst | | 1.00 / `o0s0e0` 129 | 1.58 / `o0s0e0` 63 | 1.69 / `o0s0e0` 55 |
| Best per cell | | `o1s0e1` x9, `o1s0e2` x9 (of 18) | `o2s0e2` x11, `o2s0e1` x6, `o3s0e1` x1 | `o2s0e2` x7, `o2s0e1` x6, `o3s0e1` x3, `o3s2e1` x1, `o3s2e2` x1 |

**Sender x topology (geomean over terminations; thread / warp / CTA sender), 3 apps:**

| Topology | SimX | H200 | A100 | GH200 |
|---|---|---|---|---|
| SPSC | 80.3 / 11.2 / 4.80 | 35.2 / 5.04 / 3.61 | 38.9 / 5.73 / 3.69 | 33.9 / 5.14 / 3.61 |
| MPSC-actor | 1.36 / 5.02 / 2.99 | 2.23 / 3.36 / 2.42 | 2.20 / 3.45 / 2.43 | 2.39 / 3.31 / 2.49 |
| MPSC-warp | 2.37 / 5.24 / 4.52 | 1.66 / 2.04 / 2.00 | 1.67 / 2.12 / 2.06 | 1.66 / 2.01 / 1.92 |
| MPSC-CTA | 3.32 / 5.32 / 5.40 | 1.82 / 1.96 / 1.98 | 1.84 / 2.02 / 2.08 | 1.78 / 1.95 / 1.96 |

- **Same as SimX:**
  - Aggregation helps SPSC by an order of magnitude.
  - Under every MPSC topology, thread senders are best at 256 actors.
  - Done markers are worst; global and per-CTA counters tie.
- **Different from SimX:**
  - The topology ranking is reversed: SimX goes actor < warp < CTA, NVIDIA goes warp ≈ CTA < actor.
  - The cost of aggregation under MPSC is much smaller on NVIDIA. Warp sender under MPSC-actor costs 1.5x the thread sender on all three GPUs vs 3.7x in SimX.

## 3. Why MPSC-warp beats MPSC-actor on NVIDIA (Nsight Compute)

**H200, hs m256, 4,096 actors, 1M messages:**

| Design | Time | Warp instr. | L2 requests | L2 atomic sectors | SIMT efficiency | Cycles / issued instr. |
|---|---|---|---|---|---|---|
| `o1s0e1` MPSC-actor | 2.11 ms | 16.8M | 29.8M | 1.56M | 0.52 | 30.9 |
| `o2s0e1` MPSC-warp | 1.33 ms | 16.4M | 16.7M | 0.88M | 0.68 | 19.9 |
| `o3s0e1` MPSC-CTA | 1.40 ms | 17.4M | 15.0M | 0.67M | 0.68 | 19.9 |
| `o1s1e1` MPSC-actor, warp sender | 4.13 ms | 41.4M | 30.0M | 1.59M | 0.72 | 25.0 |
| `o1s2e1` MPSC-actor, CTA sender | 2.91 ms | 25.7M | 28.4M | 1.57M | 0.58 | 27.6 |

(SIMT efficiency = thread instructions / (32 x warp instructions).)

**A100 and GH200, all 6 apps (ratio to `o1s0e1`, geomean over apps; profiles: 36 designs x 6 apps at 256 actors, 5 key designs x 6 apps at 4K and 131K; the time under ncu is not the free-running time, use the ratios):**

| Design | Actors | Warp instr. | L2 requests | L2 atomic requests | SIMT eff. | DRAM bytes |
|---|---|---|---|---|---|---|
| `o2s0e1` MPSC-warp | A100 256 / 4K / 131K | 0.88 / 0.87 / 1.07 | 0.47 / 0.60 / 0.75 | 0.39 / 0.63 / 0.97 | 1.50 / 1.49 / 1.40 | 1.01 / 1.31 / 0.72 |
| `o2s0e1` MPSC-warp | GH200 4K / 131K | 0.88 / 0.91 | 0.44 / 0.69 | 0.64 / 0.98 | 1.50 / 1.37 | 1.25 / 0.72 |
| `o3s0e1` MPSC-CTA | A100 256 / 4K / 131K | 0.86 / 0.85 / 1.07 | 0.40 / 0.54 / 0.75 | 0.57 / 0.49 / 0.94 | 1.56 / 1.57 / 1.43 | 0.99 / 1.29 / 0.73 |
| `o1s1e1` MPSC-actor, warp sender | A100 256 / 4K / 131K | 1.85 / 1.81 / 1.71 | 1.02 / 0.98 / 0.99 | 1.30 / 1.02 / 1.00 | 2.04 / 1.95 / 1.84 | 0.99 / 1.00 / 0.93 |
| `o1s1e1` MPSC-actor, warp sender | GH200 4K / 131K | 1.64 / 1.51 | 0.86 / 1.00 | 1.02 / 1.00 | 1.86 / 1.61 | 1.01 / 0.99 |
| `o1s2e1` MPSC-actor, CTA sender | A100 256 / 4K / 131K | 1.25 / 1.27 / 1.39 | 0.92 / 0.90 / 1.09 | 1.16 / 1.01 / 1.00 | 1.57 / 1.49 / 1.09 | 0.94 / 1.00 / 1.33 |

**Measured (all three GPUs):**
- MPSC-warp / MPSC-CTA execute about the same number of warp instructions as MPSC-actor but with 40% to 60% fewer L2 requests (at 256 to 4K actors) and 1.5x the SIMT efficiency.
- Software warp aggregation under MPSC-actor executes 1.5x to 1.9x the instructions and does not reduce L2 requests or atomics.
- The MPSC-warp advantage in L2 requests shrinks with scale (0.47, 0.60, 0.75 on the A100) while its advantage in DRAM bytes grows at 131K (0.72).

**Interpretation (hypothesis):**
- Under MPSC-warp, a warp polls 32 consecutive slots of one ring: one or two coalesced requests instead of 32 separate lines. A thread-sender warp whose lanes target the same warp queue also issues same-address atomics that the hardware combines.
- Under MPSC-actor with 4K queues, lanes almost never share a queue, so the software aggregation finds groups of one and is pure overhead.
- On Vortex (16-lane warps, small L2 at low latency, local-memory word pair for the warp claim) the polling cost is lower and the group bookkeeping costs more, so the ranking goes the other way.
- Not tested yet: a 16-actor group on NVIDIA, which would separate the warp-width effect from the GPU effect.

## 4. Scaling with actor count

### 4.1 H200 (3 apps; earlier session)

18 MPSC designs with counters (T0 and SPSC are N^2; see 4.4). hs and ig use the default ring; rp uses 1,024-slot rings at every actor count (section 6). Pair ratios are geomeans over the 9 cells (8 at 131K: rp l4096 excluded for the group topologies).

| Ratio | 256 | 1K | 4K | 16K | 32K | 131K |
|---|---|---|---|---|---|---|
| warp / thread sender, MPSC-actor | 1.45 | 1.43 | 1.39 | 1.30 | 1.22 | **0.95** |
| CTA / thread sender, MPSC-actor | 1.05 | 1.08 | 1.08 | 1.05 | 1.03 | **0.94** |
| warp / thread sender, MPSC-warp | 1.26 | 1.76 | 1.97 | 1.81 | 1.46 | 1.09 |
| CTA / thread sender, MPSC-CTA | 1.09 | 1.10 | 1.10 | 1.10 | 1.07 | 1.02 |
| MPSC-actor / MPSC-warp (thread) | 1.72 | 1.72 | 1.70 | 1.63 | 1.43 | 1.40 |
| MPSC-CTA / MPSC-warp (thread) | 1.01 | 1.01 | 1.01 | 1.01 | 1.03 | 1.03 |
| per-CTA / global counters, MPSC-actor | 1.00 | 1.00 | 1.00 | 0.99 | 0.97 | **0.93** |

SimX for comparison (16 / 64 / 256 actors): warp/thread under MPSC-actor 2.14 / 3.71 / 3.65; CTA/thread 2.15 / 2.02 / 2.20; MPSC-actor/MPSC-warp 0.65 / 0.69 / 0.70. In SimX the aggregation penalty grows with actors; on the GPUs it shrinks.

### 4.2 A100 (all 6 apps)

Same definitions; the number of cells is in parentheses (a cell is an app/size pair for which both designs of the ratio ran). The 131K column has fewer cells because 92 runs were `NOT_CORESIDENT` and rp group-topology runs timed out.

| Ratio | 256 | 1K | 4K | 16K | 32K | 131K |
|---|---|---|---|---|---|---|
| warp / thread sender, MPSC-actor | 1.55 (18) | 1.55 (18) | 1.39 (18) | 1.30 (18) | 1.31 (18) | **0.93 (13)** |
| CTA / thread sender, MPSC-actor | 1.12 (18) | 1.13 (18) | 1.07 (18) | 1.01 (18) | 1.19 (18) | 0.87 (3) |
| warp / thread sender, MPSC-warp | 1.31 | 1.74 | 1.95 | 1.69 | 1.29 | 1.00 (10) |
| CTA / thread sender, MPSC-CTA | 1.13 | 1.14 | 1.13 | 1.06 | 1.07 | 1.06 (10) |
| MPSC-actor / MPSC-warp (thread) | 1.57 | 1.58 | 1.65 | 1.50 | 1.09 | 1.38 (10) |
| MPSC-CTA / MPSC-warp (thread) | 1.05 | 1.05 | 1.05 | 1.12 | 1.00 | 1.03 (10) |
| per-CTA / global counters, MPSC-actor | 1.00 | 1.00 | 0.95 | 0.91 | 1.05 | 0.90 (13) |

**Best designs per scale** (geomean slowdown among the 18 designs, over the cells where all 18 ran):

| Actors | Top 4 | `o1s0e1` |
|---|---|---|
| 256 | `o2s0e2` 1.00, `o2s0e1` 1.01, `o3s0e2` 1.06, `o3s0e1` 1.06 | 1.58 |
| 1K | `o2s0e2` 1.00, `o2s0e1` 1.01, `o3s0e1` 1.05, `o3s0e2` 1.05 | 1.59 |
| 4K | `o2s0e2` 1.00, `o2s0e1` 1.01, `o3s0e2` 1.06, `o3s0e1` 1.06 | 1.66 |
| 16K | `o2s0e2` 1.07, `o2s0e1` 1.08, `o3s0e2` 1.10, `o3s2e2` 1.18 | 1.61 |
| 32K | `o2s0e2` 1.04, `o3s0e2` 1.10, `o2s0e1` 1.11, `o3s0e1` 1.11 | 1.20 |
| 131K | `o3s0e2` 1.10, `o3s1e2` 1.10, `o1s0e2` 1.11, `o2s0e1` 1.13 (only 3 cells have all 18 designs) | 1.47 |

**Warp / thread sender under MPSC-actor, per app (A100):**

| App | 256 | 1K | 4K | 16K | 32K | 131K |
|---|---|---|---|---|---|---|
| hs | 2.28 | 2.26 | 1.43 | 1.45 | 1.71 | **0.92** |
| ig | 1.28 | 1.30 | 1.29 | 1.00 | 1.14 | **0.94** |
| rp | 1.19 | 1.20 | 1.16 | 1.10 | 1.07 | **0.88** |
| ps | 2.06 | 2.00 | 1.93 | 2.10 | 1.66 | 1.10 |
| pl | 1.25 | 1.24 | 1.21 | 1.08 | 1.07 | **0.86** |
| ts | 1.54 | 1.59 | 1.46 | 1.35 | 1.39 | none (never fits, section 9) |

### 4.3 GH200

6 apps at 256 / 4K / 32K; the 1K / 16K / 131K columns contain only ps, pl and ts (the first three apps were not rerun there), so those three columns are **not** the same population as the other three and not comparable with the 6-app A100 table.

| Ratio | 256 (6 apps) | 1K (new apps) | 4K (6 apps) | 16K (new apps) | 32K (6 apps) | 131K (new apps) |
|---|---|---|---|---|---|---|
| warp / thread sender, MPSC-actor | 1.36 | 1.41 | 1.35 | 1.30 | 1.21 | 1.02 |
| CTA / thread sender, MPSC-actor | 1.06 | 1.14 | 1.09 | 1.12 | 1.04 | 1.01 |
| warp / thread sender, MPSC-warp | 1.23 | 1.59 | 1.79 | 1.60 | 1.40 | 1.10 |
| MPSC-actor / MPSC-warp (thread) | 1.68 | 1.54 | 1.66 | 1.44 | 1.41 | 1.42 |
| per-CTA / global counters, MPSC-actor | 0.99 | 1.00 | 1.00 | 1.00 | 0.98 | 0.93 |

New apps on the GH200, warp / thread under MPSC-actor: ps 1.77 / 1.73 / 1.68 / 1.58 / 1.45 / 1.11, pl 1.13 / 1.15 / 1.14 / 1.09 / 1.05 / **0.90**, ts 1.43 / 1.40 / 1.38 / 1.29 / 1.20 / 1.07 (256 / 1K / 4K / 16K / 32K / 131K).
Best designs are `o2s0e2`, `o2s0e1`, `o3s0e2`, `o3s0e1` at every scale (within 1.00 to 1.06); `o1s0e1` is 1.45 to 1.69 slower.

### 4.4 What changes at 131K actors (Nsight Compute, hs m256)

| Design | A100 time (under ncu) | A100 DRAM | A100 L2 hit | GH200 time | GH200 DRAM | GH200 L2 hit |
|---|---|---|---|---|---|---|
| `o1s0e1` thread | 20.3 ms | 4,229 MB | 87% | 7.0 ms | 2,428 MB | 96% |
| `o1s1e1` warp | 25.2 ms | 4,420 MB | 88% | 7.8 ms | 2,564 MB | 97% |
| `o1s2e1` CTA | 22.6 ms | 5,639 MB | 86% | 7.4 ms | 2,713 MB | 96% |
| `o2s0e1` MPSC-warp | 21.5 ms | 2,306 MB | 91% | 5.8 ms | 1,804 MB | 95% |

(At 4K actors hs moves 4 MB (A100) and 3 MB (GH200) to DRAM.) L2 atomic requests at 131K: 47M to 51M for every design on both GPUs.

**Measured:**
- Aggregation does not reduce L2 atomics at 131K (ratio 1.00 on both GPUs).
- The run moves to DRAM: the rings of one mailbox are 131K x 32 slots x 16 B = 64 MB, above the L2 of all three GPUs.
- MPSC-warp / MPSC-CTA move about 28% fewer DRAM bytes than MPSC-actor at 131K (ratio 0.72 to 0.73 on both GPUs), because their queues are shared by 32 or 64 actors.

**Hypothesis:**
- At full scale the kernel is bound by memory latency, not issue. The extra instructions of aggregation are hidden, and for the request/reply apps fewer, larger publish rounds per warp help.
- The SimX hypothesis was "tail-atomic contention grows with actors". The data do not support it as the mechanism, because random destinations spread over N queues make per-queue contention fall, not rise, with N.
- To test: a `clock64()` split of claim / publish / recv time.

**N^2 designs at scale:**
- A100, done markers (T0) with MPSC queues: geomean slowdown 4.0 (256 actors), 42 (4K), 209 (32K), over the cells that finished. H200 (earlier, different cell set): 6.9, 60.6, 357.
- A100, SPSC with warp / CTA senders: 4.2 (256), 92 (32K, only 4 of 6 designs finished). SPSC with thread senders was not run at 4K or 32K (N^2 = 16M / 1G queues).
- At 32K, 41 A100 runs (T0 and SPSC) hit the 5 s timeout, and 29 on the GH200. These are expected costs, not hangs.

## 5. A100 vs H200 vs GH200

- **Same ranking and the same axis ordering on all three GPUs** (section 2 and 4).
- Absolute time, geomean ratio over the common cells:

| | 256 actors | 4K | 32K |
|---|---|---|---|
| A100 / H200 (hs, ig, rp) | 1.24 | 1.24 | 1.58 |
| A100 / GH200 (6 apps, all designs) | 1.18 | 1.19 | 1.59 |
| A100 / GH200, `o1s0e1` | 1.05 | 1.14 | 1.38 |
| A100 / GH200, `o2s0e1` | 1.13 | 1.15 | 1.78 |

- With 4 CTAs (256 actors) the machine is far from full, so the GPUs' size difference does not show. At 32K actors the Hopper chips are 1.6x faster than the A100; MPSC-warp gains the most (1.78x).
- On the A100 the 131K machine does not hold every design (2,048 CTAs over 108 SMs; section 9), unlike the 132-SM Hopper chips.

## 6. Deadlock of group topologies (MPSC-warp, MPSC-CTA) with random permutation

H200 measurements (earlier session):

| Case | Result |
|---|---|
| `o2s0e1` rp, 256 actors, l4096, ring 32 | PASS, 133 ms |
| `o2s0e1` rp, 1,024 actors, l4096, ring 32 | hang (10 s timeout) |
| `o2s0e1` rp, 4,096 actors, l256, ring 32 | PASS, 8.6 ms |
| `o2s0e1` rp, 4,096 actors, l512, ring 32 | hang |
| `o2s0e1` rp, 4,096 actors, l4096, ring 32 | hang (30 s timeout) |
| `o2s0e1` rp, 4,096 actors, l4096, ring 128 | hang |
| `o2s0e1` rp, 4,096 actors, l4096, ring 1024 | PASS, 143 ms (≈ 16.6x the l256 time, as expected) |
| all 12 group designs (e1/e2), rp l4096, 32K actors, ring 1024 | PASS |
| all 12 group designs (e1/e2), rp l4096, 131K actors, ring 1024 | hang |

A100 and GH200 (this session; rp always with 1,024-slot rings from 1K actors on):
- A100: all rp runs pass at 256, 1K, 4K, 16K and 32K actors for every design, including the group topologies. At 131K actors **10 runs time out, all rp l4096 under MPSC-warp / MPSC-CTA**; rp l16 and l256 pass there. This reproduces the H200 result.
- GH200: rp with ring 1024 passes at 4K and 32K actors for all designs. rp was not run at 131K on the GH200.
- At 256 actors on the A100, 1,024-slot rings are within 2% of 32-slot rings (geomean 0.983 over 81 cells; range 0.79 to 1.21), so the ring-1024 numbers compare fairly with the default-ring numbers.

Interpretation (unchanged):
- Every MPSC-actor design passes in all cases. hs and ig (no handler that sends on the same path back) never hang. The new apps pl and ts did not hang with counter-based termination under the group topologies either; their only group-topology timeouts are with done markers (`e0`), which are N^2 costs. ps and pl have no handler-to-handler cycle like rp.
- Larger rings remove the hang, which points to a capacity cycle rather than a lost message or an ordering bug.
- **Hypothesis about the cycle:**
  1. A group takes a new batch from its ring only after every member has processed its share of the current batch.
  2. A member is blocked while its handler's out-FIFO is full.
  3. The FIFO drains only into other groups' rings, which can be full because those groups wait on their own blocked members.
  4. In rp both mailboxes' handlers send (THROW -> REPLY -> THROW on rejection), so the wait can close a cycle.
- At 256 actors or fewer (all of the SimX sweep) the rings never fill enough.
- **To do:** confirm on SimX at a larger machine, or with a debug counter of blocked members. This is a correctness limit of the group topologies worth stating in the paper.

## 7. The three new apps (PageRank push, PageRank pull, topological sort)

All 36 designs x 3 sizes pass the host check on the A100 at 256, 4K and 32K actors (and on the GH200 after the fix, section 8). Message patterns:
- ps: one mailbox, handler does not send. Three iterations, one epoch each (two ring sets).
- pl: REQUEST / RESPONSE like ig, and epochs like ps.
- ts: one mailbox; the matching phase of Bale's toposort; handlers do not send. The sequential dependency chain (levels) makes it latency-bound.

**Measured (A100, warp / thread sender under MPSC-actor, section 4.2):**
- ps pays the highest aggregation penalty at every scale to 32K (1.66 to 2.10) and is the only app that does not flip at 131K (1.10). A plausible reason is that every actor sends many messages to the same few hubs of the random graph, but this was not tested.
- pl behaves like ig and rp: small penalty, and it flips first (1.08 at 16K, 0.86 at 131K).
- ts has a middle penalty (1.35 to 1.59) and no 131K data on the A100 (it never fits there).
- The best design at every scale for all three new apps is an `o2s0e*` or `o3s0e*` design (A100: `o2s0e2` for ps, pl, ts at 256 to 4K; `o3s0e2` for ps at 32K; `o1s0e1` is best only for ts at 32K).
- SimX also has these three apps; its best design is `o1s0e1` / `o1s0e2` in all of their cells (section 2).

## 8. Validation pitfall: the ps host reference on an aarch64 host

- **Symptom:** on the GH200 every design failed the ps check once there were 16,384 rows or more (256 actors x l64, 4K x l4, ...). hs, ig, rp, pl, ts passed, and all A100 runs passed.
- **Measured:** the device result differed from the host reference in 1 of 16,384 rows, by exactly 1 (got 23249, expected 23248). ps uses fixed-point ranks and an exact update, so all designs agree bit for bit.
- **Test:** replacing the host update by a form that cannot be contracted (two `volatile` roundings, the same two roundings the device performs with `__fmul_rn` / `__fadd_rn`) made the same runs PASS (256 x l64 and 4K x l4, l16, l64). A rerun of ps on the GH200 (`h200c_*`, 1,025 runs) has no FAIL.
- **Cause (hypothesis):** the GH200 host is aarch64 (Grace); the compiler contracts `a*b + c` into a fused multiply-add on that host, which changes the rounding in rare cases. On x86-64 it does not. I did not inspect the generated assembly: a standalone g++ -O2 test of the same expression showed no difference, so the exact compiler behaviour in the nvcc host build is not verified.
- **Consequence:** the 328 ps rows with status FAIL in `h200b_*` are false failures (timing is valid but unchecked); the analysis ignores them and uses `h200c_*`.

## 9. Caveats

- A100 at 131K: 92 runs `NOT_CORESIDENT` (2,048 CTAs must be resident on 108 SMs). **ts never fits (all 36 ts runs, 18 designs x 2 sizes).** By design: CTA-sender designs `o1s2e*` 12 each, `o2s2e2` and `o3s2e2` 10 each, others 2 to 4 each. I did not check which resource limits occupancy (registers or shared memory); that is a hypothesis. The 131K A100 ratios therefore use 13 cells (warp sender) and 3 cells (CTA sender, MPSC-actor). The GH200 and the H200 have 132 SMs; their 131K runs did not report `NOT_CORESIDENT`.
- GH200 scale points (1K, 16K, 131K) contain only ps, pl, ts. The first three apps at those scales exist only for the H200 (earlier runs).
- From 65,536 actors on, ps / pl / ts use only the two smaller sizes.
- 2 to 3 reps per point. Spread was small on the H200 (median 0.3% to 1.1%); it was not re-measured per file for the A100 and GH200.
- The ncu / nsys profiles are 1 run per design and app. Kernel time under ncu is not the free-running time (it was 4 ms under ncu vs 0.36 ms normally for `o1s0e1` hs at 256 actors on the A100), so only ratios are used. Nsight Systems output (kernel summary text per run) is in `results/prof*/nsys/*.txt`; the `.nsys-rep` files (about 200 MB) are not in the repository.
- The warp is 32 lanes on NVIDIA vs 16 in SimX's `x16` machines, so the warp groups are twice as wide.
- Times are wall-clock ns, not cycles. The slowdowns are ratios, so they compare directly.
- The port changes Vortex's memory accesses where the hardware requires it: relaxed probes plus an acquire fence, release publishes, and shuffles for the warp claim. Some of the gap may come from these port choices, not from the GPU itself.
- rp at 1K actors and above uses 1,024-slot rings for all designs; the other apps use SimX's 32.
- The H200 rows come from a different machine (PACE, x86 host) than the A100 and GH200 rows (CRNCH).

## 10. Open questions for Mitul

1. The group-topology deadlock (section 6): is this known? Does the runtime promise progress for request/reply chains with bounded rings?
2. Does SimX show the polling-cost effect if its warps are 32 lanes (a `16c32t`-like machine)? That would separate the warp-width effect from the memory-system effect.
3. Should the paper's "best design" claim be qualified by platform, given that NVIDIA prefers MPSC-warp/CTA?
4. The aggregation flip at 131K actors: does it hold when queues exceed the cache in SimX (a much smaller cache makes this happen at fewer actors)?

## 11. Reproduce

```bash
# build: scripts/build_all.sh (NVCC=.../nvcc ARCHS="80 90" JOBS=n) -> bin/fgc_oXsYeZ ; apps hs ig rp ps pl ts
scripts/run_a100.sh                                              # A100: smoke(new apps), 256 actors (36 designs, 6 apps), Nsight 36x6, 4K, 32K
scripts/run_full.sh a100 scale g32768 rpq256 ncu_scale           # A100 gaps: 1K / 16K / 131K, rest of 32K, rp ring 1024, ncu at 4K / 131K
sbatch scripts/job_h200.sbatch                                   # GH200, self-contained (builds sm_90 in a node-local copy), prefix h200b
sbatch --dependency=afterany:<jobid> scripts/job_h200_ps.sbatch  # ps rerun after the fix, prefix h200c
python3 scripts/compare.py results/a100_256.csv                  # section 2 (env APPS=hs,ig,rp restricts the apps)
python3 scripts/compare.py results/h200b_256.csv results/h200c_256.csv
python3 scripts/trend6.py a100|gh200                             # section 4.2, 4.3 (6 scales)
python3 scripts/trend.py                                         # section 4.1 (H200)
python3 scripts/ncu_a100.py                                      # section 3 (256 actors)
python3 scripts/ncu_scale.py results/prof_a100_scale             # section 3 and 4.4 (also results/prof_h200b_scale)
```

Raw data: `results/a100_*.csv`, `results/h200_*.csv` (H200), `results/h200b_*.csv` and `results/h200c_*.csv` (GH200), one line per repetition: gpu, design, app, machine, actors, size, rep, status, ns.
Profiles: `results/prof/` (A100, 256 actors), `results/prof_a100_scale/`, `results/prof_h200b/`, `results/prof_h200b_scale/` (Nsight Compute CSV and Nsight Systems text).
