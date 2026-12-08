# NVIDIA reproduction of the Vortex actor-messaging sweep: interim report

Status: 2026-12-08, interim. One GPU (A100-PCIE-40GB), one machine size (256 actors), 3 of 6 apps.
Data: `results/a100_sweep.csv`. Script: `python3 scripts/compare.py results/a100_sweep.csv`.

## 1. What was run

- **Runtime:** CUDA port of `fgc_actor.h` (vortex-actor, branch `ispass`). Same queue, claim, publish, receive and termination algorithms, same defaults (ring 32 slots per consumer, R = 8, K = 16, FGC_STAGE 256, FGC_OUT 8). Porting details are in `PROGRESS.md` section 3.
- **Apps:** histogram (hs), index gather (ig), random permutation (rp), with SimX's input sizes: m16 / m256 / m4096 (hs, ig, with 16 entries per actor) and l16 / l256 / l4096 (rp). PageRank push/pull and topological sort are not ported yet.
- **Machine:** 4 CTAs x 2 warps x 32 lanes = **256 actors**, one actor per thread. That is the same actor count and CTA size (64 threads) as SimX `4x4x16`; the warp is 32 lanes instead of 16.
- **Designs:** 29 of 36. All non-SPSC designs plus `o0s0e0/e1/e2`. SPSC with warp or CTA senders (`o0s1*`, `o0s2*`) and `o0s0e0` for rp had not run when the GPU allocation ended.
- **Measurement:** time from the first CTA's start to the last CTA's end (`%globaltimer`), 2 repetitions, median. Every run passed its host correctness check (534/534). Run-to-run spread: median 0.8%, max 39% (a few short runs).
- **Metric:** as in the SimX analysis, slowdown = time / best design in the same (machine, app, size). Geomeans below are over the same 29 designs x 9 (app, size) cells on both sides; the SimX side is the `4x4x16` rows of `runs.csv`.

## 2. Main result: the best design differs

| | SimX 4x4x16 (256 actors) | A100 4x2x32 (256 actors) |
|---|---|---|
| Best overall (geomean slowdown) | `o1s0e1` 1.00, `o1s0e2` 1.01 | `o2s0e1` 1.00, `o2s0e2` 1.00 |
| Next | `o2s0e1` 1.43, `o2s0e2` 1.43, `o3s0e2` 1.71 | `o3s0e1` 1.04, `o3s0e2` 1.04, `o3s2e2` 1.19 |
| Best in each (app, size) cell | `o1s0e2` x5, `o1s0e1` x4 | `o2s0e2` x5, `o2s0e1` x3, `o3s0e1` x1 |
| `o1s0e1` (SimX best) | 1.00 | about 1.7 to 2.1 in every cell |
| Worst measured | `o0s0e1` 58.4, `o0s0e2` 58.3 | `o0s0e2` 35.0, `o0s0e1` 28.3 |

**Measured:** on the A100, an MPSC-warp queue with thread senders (`o2s0e*`) is the fastest design in 8 of 9 cells, and MPSC-CTA with thread senders is within 4% of it. MPSC-actor, which SimX ranks first everywhere, is 1.66x to 2.12x slower than the best design in every cell.

## 3. Axis averages (geomean slowdown, 256 actors)

| Axis | Level | SimX | A100 |
|---|---|---|---|
| Topology | SPSC | 58.3 | 31.5 |
| | MPSC-actor | **2.73** | 2.65 |
| | MPSC-warp | 3.83 | **1.99** |
| | MPSC-CTA | 4.57 | 2.26 |
| Sender | thread | **4.00** | 3.18 |
| | warp | 5.19 | 2.70 |
| | CTA | 4.18 | **2.31** |
| Termination | done markers | 9.33 | 5.41 |
| | global counters | **3.13** | **2.01** |
| | per-CTA counters | **3.13** | 2.02 |

(These SimX numbers differ from the ones in `CLAUDE.md` because they cover only 29 designs, 3 apps and the 256-actor machine.)

The sender-axis averages are distorted by SPSC, which ran with thread senders only (31.5 / 58.3). Within each topology the ranking is the one below.

## 4. Sender x topology interaction (geomean over termination; thread / warp / CTA sender)

| Topology | SimX | A100 |
|---|---|---|
| MPSC-actor | 1.36 / 5.02 / 2.99 | 2.26 / 3.44 / 2.40 |
| MPSC-warp | 2.37 / 5.24 / 4.52 | 1.68 / 2.30 / 2.04 |
| MPSC-CTA | 3.32 / 5.32 / 5.40 | 1.84 / 2.50 / 2.51 |

- **Same as SimX:** within every MPSC topology, thread senders are fastest; warp senders are the slowest under MPSC-actor; aggregating sends does not pay off at 256 actors.
- **Different:** the penalty for aggregation is much smaller on the A100 (warp sender under MPSC-actor: 1.5x the thread sender's slowdown vs 3.7x in SimX). Under MPSC-actor, CTA senders are almost as fast as thread senders on the A100 (2.40 vs 2.26).

## 5. Termination

- **Same as SimX:** done markers (T0) are the worst termination method. Global and per-CTA counters tie on average.
- **As in SimX, the T0 penalty shrinks as inputs grow,** since the N^2 markers are a fixed cost. `o1s0e0` vs best, small / mid / large: hs 13.5 / 2.7 / 1.6 (SimX 9.6 / 1.8 / 1.06); ig 10.5 / 2.7 / 2.0 (SimX 9.2 / 1.85 / 1.10).
- **One difference:** for histogram under MPSC-actor, per-CTA counters beat global counters on the A100 (`o1s0e2` 1.39-1.55 vs `o1s0e1` 1.90-2.12). In SimX they are within 5%. This happens only for hs (ig and rp tie). Histogram is the only one of the three apps with a single mailbox and no replies.

## 6. Per-cell detail (slowdown vs best in the cell, A100 / SimX)

| Cell | o1s0e1 | o1s0e2 | o2s0e1 | o3s0e1 | o1s1e1 | o1s2e1 | o2s1e1 | o3s2e1 | o1s0e0 | o0s0e1 |
|---|---|---|---|---|---|---|---|---|---|---|
| hs m16 | 1.90/1.00 | 1.39/1.05 | 1.00/1.49 | 1.08/1.86 | 2.94/3.25 | 1.76/1.82 | 1.39/3.05 | 2.34/2.60 | 13.5/9.56 | 55.8/87.7 |
| hs m256 | 2.11/1.00 | 1.55/1.02 | 1.01/1.26 | 1.09/1.59 | 3.69/4.57 | 2.00/1.88 | 1.57/3.70 | 2.40/2.32 | 2.73/1.80 | 35.6/54.8 |
| hs m4096 | 2.12/1.00 | 1.55/1.03 | 1.00/1.26 | 1.09/1.61 | 3.76/4.78 | 2.00/1.92 | 1.64/3.86 | 2.43/2.34 | 1.63/1.06 | 33.8/52.4 |
| ig m16 | 1.76/1.00 | 1.74/1.00 | 1.01/1.72 | 1.00/1.98 | 2.18/3.27 | 1.70/2.42 | 1.21/3.57 | 1.45/3.17 | 10.5/9.20 | 47.4/93.2 |
| ig m256 | 1.97/1.00 | 1.96/0.99 | 1.00/1.43 | 1.02/1.65 | 2.54/4.12 | 1.98/2.53 | 1.27/3.85 | 1.42/2.94 | 2.72/1.85 | 23.1/46.1 |
| ig m4096 | 1.99/1.00 | 1.97/0.98 | 1.00/1.41 | 1.03/1.67 | 2.58/4.20 | 1.98/2.56 | 1.31/3.88 | 1.33/2.99 | 2.03/1.10 | 20.6/41.4 |
| rp l16 | 1.79/1.00 | 1.79/0.99 | 1.00/1.39 | 1.01/1.60 | 2.02/2.55 | 1.75/2.26 | 1.21/2.82 | 2.21/2.74 | 8.18/6.26 | 37.1/96.5 |
| rp l256 | 1.75/1.00 | 1.75/1.00 | 1.00/1.42 | 1.01/1.67 | 2.11/3.35 | 1.65/2.28 | 1.26/3.44 | 1.71/2.99 | 2.25/1.56 | 15.5/45.1 |
| rp l4096 | 1.66/1.00 | 1.65/1.00 | 1.00/1.45 | 1.03/1.71 | 1.99/3.38 | 1.56/2.26 | 1.32/3.50 | 1.31/3.09 | 1.68/1.05 | 13.2/38.9 |

Large-input best times on the A100: hs m4096 21.9 ms, ig m4096 82.6 ms, rp l4096 153 ms (1M, 2M and about 2M+ messages respectively).

## 7. Interpretation (hypotheses, not yet tested)

1. **Why MPSC-warp wins on NVIDIA (hypothesis).** Under MPSC-warp, a warp polls its queue with one slot per lane: 32 consecutive slots, one or two coalesced 128-byte requests. Under MPSC-actor, each of the 32 lanes polls its own queue: 32 separate cache lines per poll, and every empty poll is an L2 round trip (about 200+ cycles on the A100, because the loads skip the L1). Vortex's 16-lane warps and 1 MB L2 with low latency make the per-lane poll cheaper, so the extra group bookkeeping of MPSC-warp does not pay off there.
   **Test:** Nsight Compute L2 sectors per request and `lts__t_requests` for `o1s0e1` vs `o2s0e1`; a `clock64()` split of recv vs handler time.
2. **Why aggregation costs less on NVIDIA.** The warp claim uses `__shfl_sync` / `__ballot_sync` (register-to-register) instead of the leader's word pair in local memory on Vortex, so a claim round is cheaper. The warp-sender loop still serializes one round per distinct target queue, which is why it still loses at 256 actors.
3. **The key question from CLAUDE.md is still open.** Does aggregation start to pay off with more actors, when tail-atomic contention grows? The 4096- and 32768-actor sweeps (`scripts/sweep_4096.sh`, `scripts/sweep.sh`) did not run: the A100 allocation became unreachable (srun: job namespace missing; ssh: no active job). The 256-actor data already show that the aggregation penalty is smaller on the A100.

## 8. Caveats

- One GPU type (A100 PCIe 40 GB) and one machine size. Only 2 repetitions. The H200 has only sanity numbers for `o1s0e1` (`PROGRESS.md` section 5).
- 3 of 6 apps. The ported apps cover all three motifs: updates (hs), fetches (ig), continuations (rp).
- The warp is 32 lanes here vs 16 in SimX, so MPSC-warp groups and warp-sender groups are twice as wide. Part of the MPSC-warp advantage may come from this, not from the GPU.
- Time is wall-clock, not cycles. The slowdowns are ratios, so they compare directly.
- The relaxed-probe and acquire-fence change in `fgc_actor.cuh` (uncommitted when this sweep ran) is the version these numbers come from.

## 9. Next

1. 4096 and 32768 actors (A100 and H200): answers the key question.
2. The missing SPSC designs at 256 actors.
3. Nsight Compute on `o1s0e1` vs `o2s0e1` (hypothesis 1).
4. Port ps, pl, ts.
5. A 16-lane-group control: run MPSC-warp with 16-actor groups on NVIDIA to separate warp width from GPU effects.
