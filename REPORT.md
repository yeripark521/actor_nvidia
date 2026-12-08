# Fine-grained actor messaging: NVIDIA (A100, H200) vs Vortex SimX

Status: 2026-12-08. Covers 3 of the 6 apps (histogram, index gather, random permutation), 36 designs,
256 to 131,072 actors on an H200 and 256 actors on an A100. Every number below can be regenerated
with the scripts listed in section 9.

## 0. Summary

1. **The best design is different on NVIDIA.** SimX picks MPSC-actor with thread senders and
   counters (`o1s0e1` / `o1s0e2`) in all 9 matching cells. On both the A100 and the H200, MPSC-warp
   or MPSC-CTA with thread senders (`o2s0e*`, `o3s0e*`) wins every cell, at every actor count
   from 256 to 131,072. `o1s0e1` is 1.4x to 2.1x slower than the best design.
2. **The trends along the axes reproduce.**
   - Done markers are the worst termination method, and their penalty grows with actor count (N^2).
   - Global and per-CTA counters tie up to 16K actors.
   - SPSC is far worse than any MPSC design, and aggregating sends helps SPSC a lot.
   - Under MPSC queues, thread senders are best up to 32K actors.
3. **The key question: does send aggregation start to pay off with many actors? Yes, at full-GPU scale, under MPSC-actor queues.**
   - Up to 32,768 actors, warp and CTA senders lose to thread senders on the H200.
   - The penalty shrinks steadily: warp/thread 1.45 (256 actors), 1.39 (4K), 1.22 (32K), **0.95 (131K)**; CTA/thread **0.94 at 131K**.
   - At 131K actors, aggregation wins for index gather and random permutation (0.80 to 0.95). It does not win for histogram (1.09 to 1.12).
   - **The measured mechanism is not the one hypothesized.** Aggregation does not reduce L2 atomics: about 51M with every sender. The run becomes memory-latency bound instead: the queues exceed L2 and cycles per issued instruction rise 2.5x to 3x.
4. **New finding: the group topologies deadlock at scale.** MPSC-warp and MPSC-CTA with random
   permutation (request/reply in both directions) stop making progress from 1,024 actors with the
   default rings (32 slots per consumer).
   - With 1,024-slot rings they finish, up to 32K actors.
   - At 131K actors they hang again even with 1,024 slots.
   - The hang goes away with more ring capacity, so it looks like a resource cycle in the runtime design, not a port bug. The SimX sweep (256 actors or fewer) would not hit it. This needs checking with Mitul.

## 1. Setup

| | SimX (Mitul) | NVIDIA (this work) |
|---|---|---|
| Runtime | `fgc_actor.h`, vortex-actor `ispass` | CUDA port, same algorithms (`src/fgc_actor.cuh`) |
| Designs | 36 = 4 topologies x 3 senders x 3 terminations | same 36, compiled in per binary |
| Apps here | histogram (hs), index gather (ig), random permutation (rp) | same, same hashes and sizes |
| Sizes | hs/ig `-m16/256/4096 -l16`, rp `-l16/256/4096` | same |
| Runtime params | ring 32 slots/consumer, R 8, K 16, STAGE 256, OUT 8 | same (rp at >=1K actors: ring 1024, section 6) |
| Machines | 1x4x4 (16), 1x4x16 (64), 4x4x16 (256 actors) | CTAs x 2 warps x 32 lanes: 256, 1K, 4K, 16K, 32K, 131K actors on the H200; 256 on the A100 |
| Metric | cycles, deterministic | `%globaltimer` first CTA start to last CTA end; median of 2 to 3 reps |

- One actor = one thread, and every CTA is co-resident (checked with the occupancy API before each launch).
- CTAs are 64 threads everywhere, as in SimX `4x4x16`. The warp is 32 lanes instead of 16.
- Every reported run passed the host correctness check: 2,779 H200 runs and 534 A100 runs.
- The 55 H200 runs that did not finish are listed in section 6 (deadlock) and section 4 (N^2 designs at large N).
- Run-to-run spread on the H200: median 0.3% to 1.1% per file; 90th percentile at most 6.7%.
- Slowdown = time / time of the best design in the same (machine, app, size), as in the SimX analysis. Averages are geomeans.

## 2. 256 actors: SimX vs NVIDIA, all 36 designs

Geomean slowdown over the 9 (app, size) cells; SimX restricted to the same 3 apps (`4x4x16` rows of `runs.csv`).

| Axis | Level | SimX | H200 | A100* |
|---|---|---|---|---|
| Topology | SPSC | 16.3 | 8.62 | 31.5 |
| | MPSC-actor | **2.73** | 2.63 | 2.65 |
| | MPSC-warp | 3.83 | **1.89** | **1.99** |
| | MPSC-CTA | 4.57 | 1.92 | 2.26 |
| Sender | thread | 5.42 | 3.92 | 3.18 |
| | warp | 6.30 | 2.87 | 2.70 |
| | CTA | **4.33** | **2.42** | **2.31** |
| Termination | done markers | 12.6 | 6.88 | 5.41 |
| | global counters | **3.42** | **1.99** | **2.01** |
| | per-CTA counters | **3.42** | **1.99** | 2.02 |
| Best designs | | `o1s0e1` 1.00, `o1s0e2` 1.01, `o2s0e1` 1.43 | `o2s0e2` 1.02, `o2s0e1` 1.02, `o3s0e1` 1.02 | `o2s0e1` 1.00, `o2s0e2` 1.00, `o3s0e1` 1.04 |
| `o1s0e1` | | 1.00 | 1.74 | ~1.9 |
| Worst | | `o0s0e0` 152 | `o0s0e0` 65 | `o0s0e2` 35 |

\* The A100 ran 29 of the 36 designs (no `o0s1*`, `o0s2*`), so its SPSC and sender-axis averages are not comparable with the other two columns.

**Sender x topology (geomean over terminations; thread / warp / CTA sender):**

| Topology | SimX | H200 |
|---|---|---|
| SPSC | 80.3 / 11.2 / 4.80 | 35.2 / 5.04 / 3.61 |
| MPSC-actor | 1.36 / 5.02 / 2.99 | 2.23 / 3.36 / 2.42 |
| MPSC-warp | 2.37 / 5.24 / 4.52 | 1.66 / 2.04 / 2.00 |
| MPSC-CTA | 3.32 / 5.32 / 5.40 | 1.82 / 1.96 / 1.98 |

- **Same as SimX:**
  - Aggregation helps SPSC by an order of magnitude.
  - Under every MPSC topology, thread senders are best at 256 actors.
  - Done markers are worst; global and per-CTA counters tie.
- **Different from SimX:**
  - The topology ranking is reversed: SimX goes actor < warp < CTA, NVIDIA goes warp ≈ CTA < actor.
  - The cost of aggregation under MPSC is much smaller on NVIDIA. Warp sender under MPSC-actor costs 1.5x the thread sender on the H200 vs 3.7x in SimX.

## 3. Why MPSC-warp beats MPSC-actor on NVIDIA (Nsight Compute, H200, hs m256, 4,096 actors, 1M messages)

| Design | Time | Warp instr. | L2 requests | L2 atomic sectors | SIMT efficiency | Cycles / issued instr. |
|---|---|---|---|---|---|---|
| `o1s0e1` MPSC-actor | 2.11 ms | 16.8M | 29.8M | 1.56M | 0.52 | 30.9 |
| `o2s0e1` MPSC-warp | 1.33 ms | 16.4M | 16.7M | 0.88M | 0.68 | 19.9 |
| `o3s0e1` MPSC-CTA | 1.40 ms | 17.4M | 15.0M | 0.67M | 0.68 | 19.9 |
| `o1s1e1` MPSC-actor, warp sender | 4.13 ms | 41.4M | 30.0M | 1.59M | 0.72 | 25.0 |
| `o1s2e1` MPSC-actor, CTA sender | 2.91 ms | 25.7M | 28.4M | 1.57M | 0.58 | 27.6 |

(SIMT efficiency = thread instructions / (32 x warp instructions).)

**Measured:**
- MPSC-warp executes the same number of warp instructions as MPSC-actor, but with 44% fewer L2 requests, 44% fewer L2 atomic sectors and higher SIMT efficiency.
- Software warp aggregation under MPSC-actor (`o1s1e1`) executes 2.5x the instructions and does not reduce L2 atomics at all.

**Interpretation (hypothesis):**
- Under MPSC-warp, a warp polls 32 consecutive slots of one ring: one or two coalesced requests instead of 32 separate lines. A thread-sender warp whose lanes target the same warp queue also issues same-address atomics that the hardware combines.
- Under MPSC-actor with 4K queues, lanes almost never share a queue, so the software aggregation finds groups of one and is pure overhead.
- On Vortex (16-lane warps, small L2 at low latency, local-memory word pair for the warp claim) the polling cost is lower and the group bookkeeping costs more, so the ranking goes the other way.
- Not tested yet: a 16-actor group on NVIDIA, which would separate the warp-width effect from the GPU effect.

## 4. Scaling with actor count (H200)

18 MPSC designs with counters (T0 and SPSC are N^2; see below). hs and ig use the default ring; rp uses 1,024-slot rings at every actor count (section 6). Pair ratios are geomeans over the 9 cells (8 at 131K: rp l4096 excluded for the group topologies).

| Ratio | 256 | 1K | 4K | 16K | 32K | 131K |
|---|---|---|---|---|---|---|
| warp / thread sender, MPSC-actor | 1.45 | 1.43 | 1.39 | 1.30 | 1.22 | **0.95** |
| CTA / thread sender, MPSC-actor | 1.05 | 1.08 | 1.08 | 1.05 | 1.03 | **0.94** |
| warp / thread sender, MPSC-warp | 1.26 | 1.76 | 1.97 | 1.81 | 1.46 | 1.09 |
| CTA / thread sender, MPSC-CTA | 1.09 | 1.10 | 1.10 | 1.10 | 1.07 | 1.02 |
| MPSC-actor / MPSC-warp (thread) | 1.72 | 1.72 | 1.70 | 1.63 | 1.43 | 1.40 |
| MPSC-CTA / MPSC-warp (thread) | 1.01 | 1.01 | 1.01 | 1.01 | 1.03 | 1.03 |
| per-CTA / global counters, MPSC-actor | 1.00 | 1.00 | 1.00 | 0.99 | 0.97 | **0.93** |

SimX for comparison (16 / 64 / 256 actors): warp/thread under MPSC-actor 2.14 / 3.71 / 3.65; CTA/thread 2.15 / 2.02 / 2.20; MPSC-actor/MPSC-warp 0.65 / 0.69 / 0.70. In SimX the aggregation penalty grows with actors; on the H200 it shrinks.

**Best designs per scale** (geomean slowdown among the 18):

| Actors | Top 4 | `o1s0e1` |
|---|---|---|
| 256 | `o2s0e2` 1.02, `o2s0e1` 1.02, `o3s0e1` 1.02, `o3s0e2` 1.03 | 1.75 |
| 4K | `o2s0e2` 1.01, `o2s0e1` 1.01, `o3s0e1` 1.02, `o3s0e2` 1.02 | 1.72 |
| 32K | `o2s0e2` 1.00, `o2s0e1` 1.04, `o3s0e2` 1.04, `o3s0e1` 1.07 | 1.48 |
| 131K | `o2s0e2` 1.00, `o3s0e2` 1.03, `o2s2e2` 1.04, `o3s2e2` 1.05 | 1.50 |

At 131K, CTA senders enter the top 4 for the first time (`o2s2e2`, `o3s2e2`), and per-CTA counters (e2) beat global counters for every topology.

**The flip at 131K, per app (ratio to `o1s0e1`, sizes 16 / 256 / 4096):**

| | hs | ig | rp |
|---|---|---|---|
| `o1s1e1` warp sender | 0.98 / 1.11 / 1.12 | 0.95 / 0.92 / 0.91 | 0.90 / 0.84 / 0.83 |
| `o1s2e1` CTA sender | 0.96 / 1.09 / 1.10 | 0.93 / 0.92 / 0.93 | 0.92 / 0.85 / 0.80 |
| `o1s0e2` per-CTA counters | 0.73 / 0.98 / 1.00 | 0.87 / 0.98 / 1.00 | 0.89 / 0.99 / 1.00 |

**What changes at 131K (Nsight Compute, hs m256 = 33.5M messages; 256-actor run in brackets):**

| Design | Time | Warp instr. | L2 atomic requests | DRAM bytes | Cycles / issued instr. |
|---|---|---|---|---|---|
| `o1s0e1` thread | 6.84 ms | 671M | 51.0M | 2.55 GB [0.5 MB] | 80.4 [28.3] |
| `o1s1e1` warp | 7.47 ms | 1,377M | 51.1M | 2.72 GB | 43.4 [21.5] |
| `o1s2e1` CTA | 7.32 ms | 931M | 51.0M | 2.84 GB | 61.6 [25.7] |
| `o2s0e1` MPSC-warp | 5.79 ms | 671M | 45.8M | 1.89 GB | 68.3 [17.6] |

**Measured:**
- Aggregation does not reduce L2 atomics at 131K either.
- The run moves to DRAM: each mailbox's rings are 131K x 32 slots x 16 B = 64 MB, above the H200's L2.
- Cycles per issued instruction triple. The aggregating senders issue 1.4x to 2x the instructions in about the same time.

**Hypothesis:**
- At full scale the kernel is bound by memory latency, not issue. The extra instructions of aggregation are hidden, and for the request/reply apps fewer, larger publish rounds per warp help.
- The SimX hypothesis was "tail-atomic contention grows with actors". The data do not support it as the mechanism, because random destinations spread over N queues make per-queue contention fall, not rise, with N.
- To test: ncu on ig/rp at 131K (where the flip happens; hs above does not flip at m256), and a `clock64()` split of claim / publish / recv time.

**N^2 designs at scale (measured):**
- Done markers (T0): geomean slowdown 6.9 (256 actors), 60.6 (4K), 357 (32K).
- SPSC with CTA senders: 52.8 at 32K.
- SPSC with thread senders was not run at 32K (N^2 = 1G queues).
- At 32K, 4 SPSC-with-warp/CTA-sender designs and T0 at small inputs hit the 5 s timeout. These are expected costs, not hangs.

## 5. A100 vs H200 at 256 actors

Same ranking. The A100 and H200 agree on the best designs (`o2s0e*`, `o3s0e*`) and on every axis ordering. At 256 actors the H200 is about 1.2x faster in absolute time (e.g. `o2s0e1` hs m4096: 22.0 ms A100, 18.0 ms H200). With 4 CTAs the machine is far from full, so the GPUs' size difference does not show. The A100 at larger scale was not measured (the allocation became unreachable).

## 6. Deadlock of group topologies (MPSC-warp, MPSC-CTA) with random permutation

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

- Every MPSC-actor design passes in all these cases. hs and ig (no handler that sends on the same path back) never hang.
- Larger rings remove the hang, which points to a capacity cycle rather than a lost message or an ordering bug.
- **Hypothesis about the cycle:**
  1. A group takes a new batch from its ring only after every member has processed its share of the current batch.
  2. A member is blocked while its handler's out-FIFO is full.
  3. The FIFO drains only into other groups' rings, which can be full because those groups wait on their own blocked members.
  4. In rp both mailboxes' handlers send (THROW -> REPLY -> THROW on rejection), so the wait can close a cycle.
- At 256 actors or fewer (all of the SimX sweep) the rings never fill enough.
- Times at 256 actors with ring 1024 are within 11% of ring 32 (same ranking), so the rp numbers in section 4 compare fairly.
- **To do:** confirm on SimX at a larger machine, or with a debug counter of blocked members. This is a correctness limit of the group topologies worth stating in the paper.

## 7. Caveats

- 3 of 6 apps. PageRank push/pull and topological sort are not ported yet (they need `fgc_graph.h`).
- The warp is 32 lanes on NVIDIA vs 16 in SimX's `x16` machines, so the warp groups are twice as wide.
- Times are wall-clock ns, not cycles. The slowdowns are ratios, so they compare directly.
- 2 to 3 reps per point. Spread is small (section 1), but a few short runs vary up to 40%.
- The port changes Vortex's memory accesses where the hardware requires it: relaxed probes plus an acquire fence, release publishes, and shuffles for the warp claim. Some of the gap may come from these port choices, not from the GPU itself.
- rp at 1K actors and above uses 1,024-slot rings for all designs; hs and ig use SimX's 32.

## 8. Open questions for Mitul

1. The group-topology deadlock (section 6): is this known? Does the runtime promise progress for request/reply chains with bounded rings?
2. Does SimX show the polling-cost effect if its warps are 32 lanes (a `16c32t`-like machine)? That would separate the warp-width effect from the memory-system effect.
3. Should the paper's "best design" claim be qualified by platform, given that NVIDIA prefers MPSC-warp/CTA?

## 9. Reproduce

```bash
module load cuda/12.6.1
# build: see PROGRESS.md section 4 (36 binaries bin/fgc_oXsYeZ)
scripts/sweep_gpu.sh results/h200_256.csv 4 3 10 '.'          # 256 actors, all designs
scripts/sweep_gpu.sh results/h200_4096.csv 64 3 5 '^o[123]'     # 4K
scripts/sweep_gpu.sh results/h200_32768.csv 512 2 5 '^(o[123]|o0s[12])'
scripts/sweep_rpq.sh results/h200_rp_q1024_4096.csv 64 3 5 '^o[123]'   # rp with 1024-slot rings
scripts/run_h200_scale.sh                                       # 1K, 16K, 131K
python3 scripts/compare.py results/h200_256.csv                 # section 2
python3 scripts/trend.py                                        # section 4
python3 scripts/summary.py results/h200_32768.csv               # per-machine ranking with missing cells
python3 scripts/scale.py results/a100_sweep.csv results/h200_256.csv  # SimX 16/64/256 side by side
```

Raw data: `results/a100_sweep.csv`, `results/h200_*.csv` (one line per repetition: gpu, design, app, machine, actors, size, rep, status, ns).
