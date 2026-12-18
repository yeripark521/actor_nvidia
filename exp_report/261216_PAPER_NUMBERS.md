# Numbers in the "Real GPUs" section (2026-12-16)

Every number of `paper/sections/gpu.tex` (paper repo commit `361b615`, the version revised after co-author review), recomputed from
the raw results. **46 rows are compared with a printed value and all agree** at the printed precision. Some of those values are from
the longer draft (`147c02d`) and are no longer printed; the `location` column says which. Results of the pending GPU jobs (last
section) are not included yet.

> On `main`, `results/` holds only the files the paper uses. Other files cited in this report (discarded runs, repeats, GH200,
> H100 PCIe) are on the `a100-sweep` and `h100-sweep` branches.

## The paper as of 2026-12-18 (`nvidia_actor_paper`, uncommitted working tree)

Every A100 and H100 number now printed in `sections/gpu.tex`, `sections/receive.tex` and `tables/gpu_ratios.tex` (the table
`gpu.tex` now inputs) agrees with the data at the printed precision.

| Where | Printed | Data | Source |
|---|---|---|---|
| table, batch 8, 256 actors: SPSC / per-warp / per-CTA over per-actor | A100 13.5 / 0.59 / 0.63; H100 11.7 / 0.59 / 0.60 | 13.50 / 0.59 / 0.63; 11.66 / 0.59 / 0.60 | `a100_paper_*_256`, `h100_paper_*_256` |
| table, warp / CTA over thread sender | A100 1.60 / 1.05; H100 1.46 / 1.04 | same | as above |
| table, 128K / 32K, caption "over nine applications" | A100 4.9; H100 2.8 | 4.94 (9 apps, `ts` register-capped); 2.79 (9 apps) | `violet2` + `a100_rr48_*`; `h100_scale9.csv` |
| receive.tex, best batch, per-warp / per-actor | A100 1.41–1.46; H100 1.39–1.44 | 1.41 / 1.46 / 1.46; 1.40 / 1.39 / 1.44 | `a100phx_bestR_17271019.csv`; `h100_Rsweep_*` |
| receive.tex, best batch, per-CTA / per-actor | A100 1.45–1.57; H100 1.37–1.40 | 1.50 / 1.57 / 1.45; 1.40 / 1.39 / 1.37 | as above |
| receive.tex, per-actor batch 1 / batch 8 | A100 0.46–0.64; H100 0.43–0.53 | same | as above |
| receive.tex, shared queues batch 1 / batch 8 | 1.3–1.8 on both | A100 1.28–1.82, H100 1.32–1.81 | as above |
| receive.tex, drain vote / batch 1 | A100 0.98; H100 1.06 | 0.98; 1.056 | `thr*.csv`; `h100_thr_cu135.csv` |
| gpu.tex, baseline slowest | 27 of 27 cells, both GPUs | A100 27/27, H100 27/27 | `*_paper_*_256` |
| gpu.tex, thread senders fastest with the shared topologies | both GPUs | A100 3/3, H100 3/3 topologies | as above |
| gpu.tex, per-CTA vs global counters similar | both GPUs | A100 0.93 / 1.00 / 1.00, H100 1.00 / 1.00 / 1.00 | as above |
| gpu.tex, Spearman rank correlation of the 36 geomeans | 0.99 | 0.988 | as above |
| gpu.tex, best SimX design vs baseline on the H100 | about 15x | 15.0 (fastest on the H100: `o2s0e1`, 25.3) | as above |
| gpu.tex, shared-queue advantage narrows beyond 16,384 actors on the A100, H100 keeps more | qualitative | per-warp / per-actor, mid, batch 8, A100 (9 apps): 0.65 / 0.59 / 0.55 / 0.62 / 0.70 / 0.90 / 0.79 at 64 / 256 / 1K / 4K / 16K / 32K / 131K; H100 SXM (9 apps): 0.61 / 0.61 / 0.76 at 256 / 4K / 32K | `fig_scaling.csv`; `h100_Rsweep_*_R8_*` |
| gpu.tex, 131K explanation | L2 hit 90–94% → 71–76%, memory-dependency stalls ~4x, DRAM < 40% of peak | see "131K / 32K" below | `prof_grow_a100phx_17271030/` |

The largest step on the A100 is 16K → 32K (0.70 → 0.90; 0.79–0.98 over seven runs), so "beyond 16,384" holds, though the
ratio already rises from 4K (0.62). At 32K the H100 keeps more (0.76 against 0.90). At 1K, 16K and 131K the nine-application H100
files (`h100_scale_{1024,16384,131072}.csv`) are from the **H100 PCIe**, not the SXM; the SXM has only bf, pm, tm there
(`h100_<app>_scale_*`). On those three apps at 131K the two GPUs are equal (SXM 0.77, A100 0.76), so "keeps more" is shown at
32K, not at 131K. The H100 PCIe (9 apps) gives 0.61 / 0.67 / 0.74 at 1K / 16K / 131K.

The log-log R^2 (0.92–0.98) is from the A100 Nsight data; it was not recomputed for the H100. The 131K / 32K value printed is
the nine-application `violet2` value (4.94); the repeats (4.1–4.2) cover eight applications and are not printed. A nine-application
run in one job (`scripts/job_grow9_phx.sbatch`, `ts` from a `-maxrregcount=48` build) landed on an **A100 80GB** PCIe node
(job 17295696): 3.60, see "131K / 32K" below. It is not the paper's A100 (40GB) and is not printed. The same job pinned to
A100-40GB nodes (`-C A100-40GB`, job 17298519) is pending.

## All three GPUs side by side (2026-12-17)

Same definitions for every column. Geometric means over the nine applications. The paper prints SimX, A100 and H100; the GH200
column is kept here for reference.

| Ratio | SimX | A100 | H100 | GH200 |
|---|---|---|---|---|
| *256 actors, large inputs, batch 8* | | | | |
| SPSC / per-actor | 43 | 13.5 | 11.7 | 11.6 |
| per-warp / per-actor | 1.3 | 0.59 | 0.59 | 0.60 |
| per-CTA / per-actor | 1.6 | 0.63 | 0.60 | 0.60 |
| warp / thread sender | 3.6 | 1.60 | 1.46 | 1.37 |
| CTA / thread sender | 2.0 | 1.05 | 1.04 | 1.04 |
| *each topology at the better of batch 1 and 8, large inputs, 256 to 32K actors* | | | | |
| per-warp / per-actor | 1.69 | 1.41–1.46 | 1.39–1.44 | 1.39–1.48 |
| per-CTA / per-actor | 2.1 | 1.45–1.57 | 1.37–1.40 | 1.38–1.44 |
| *mid inputs* | | | | |
| drain vote / batch 1 (4K, 32K actors) | – | 0.98 | 1.06 | 1.06 |
| batch 8 / batch 1, per-actor (4K, 32K actors) | – | 1.70 | 1.97 | 2.02 |
| time at 131K / time at 32K actors | – | 4.9 (repeats 4.1–4.2) | 2.8 | 2.4 |

- SimX best-batch values are taken from `sections/receive.tex`, at 256 actors.
- **A100 best-batch range (changed 2026-12-17):** now from a run with 8 repetitions per point (Phoenix A100). The first batch
  sweep, which gave 1.07–1.62 and 1.14–1.59, is discarded; see "Update: A100 best-batch rows from a repeated run" below.
- **A100 131K / 32K:** 4.9 is one run; three other runs give 4.1–4.2. See "131K / 32K" below.
- **A100 131K / 32K:** `ts` comes from the register-capped build (see below).
- **GH200:** warp / thread sender is 1.37 after the random-permutation rerun (1.39 before). The drain vote combines job 254733
  (bf, pm, tm) with the earlier six applications.
- H100 drain vote is built with CUDA 13.5.

## Update: the GH200 column is replaced by the H100 (2026-12-16)

`paper/sections/gpu.tex` now reports an H100 (80 GB SXM, 132 SMs, 50 MB L2) instead of the GH200 (edit not yet committed).
Source: branch `h100-sweep` (formerly `h100-paper`); recompute with `python3 scripts/paper_h100.py`, which writes
`261216_paper_numbers_h100.csv`. **The GH200 values in the rest of this report and in `261216_paper_numbers.csv` are no longer
printed in the paper.**

| Ratio | SimX | A100 | H100 |
|---|---|---|---|
| SPSC / per-actor | 43 | 13.5 | 11.7 |
| per-warp / per-actor | 1.3 | 0.59 | 0.59 |
| per-CTA / per-actor | 1.6 | 0.63 | 0.60 |
| warp / thread sender | 3.6 | 1.60 | 1.46 |
| CTA / thread sender | 2.0 | 1.05 | 1.04 |
| per-warp / per-actor, better of batch 1 and 8 | 1.69 | 1.41–1.46 | 1.39–1.44 |
| per-CTA / per-actor, better of batch 1 and 8 | 2.1 | 1.45–1.57 | 1.37–1.40 |
| drain vote / batch 1 | – | 0.98 (9 apps) | 1.06 (9 apps) |
| time at 131K / 32K actors | – | 4.9 (9 apps; repeats 4.1–4.2) | 2.8 (9 apps) |

- A100 nine-application growth (2026-12-17): the eight default-build ratios (4.89) plus `ts` from the register-capped build
  (`-maxrregcount=48`, `results/a100_rr48_32768.csv` and `a100_rr48_scale_131072.csv`, ratio 5.34): 4.94. The paper footnotes this.
- H100 drain vote is built with CUDA 13.5 (other H100 data: 13.4). R1 and R8 agree between the two toolkits (ratio 0.999).
- H100 131K/32K without `ts` (the A100's eight applications) is also 2.8.
- The A100 growth is 4.9x on `violet2`; repeat timing on `frozone1`, `frozone2` and a Phoenix A100 gave 4.1–4.2x. Analysis
  with hardware counters (Phoenix): see "131K / 32K: why the A100 grows more than the H100" below.
- A partial rerun on a newer driver (`h100d10_*`) is not used.
- The pending GH200 jobs are kept but no longer feed the paper.

## Update: A100 best-batch rows from a repeated run (2026-12-17)

The rows that came from the first A100 batch sweep (`results/a100_Rsweep_*`, job of 2026-12-11 10:33) now come from a run with
8 repetitions per point: `results/a100phx_bestR_17271019.csv` (PACE Phoenix, A100-PCIE-40GB like `frozone2`, MIG off, CUDA 12.6,
`scripts/job_bestR_phx.sbatch`). Batches 1 and 8, 4 rounds x 2 repetitions, a new process per point and round, order shuffled
in every round, median of the 8. All 1,296 runs passed; SM clock 1410 MHz and 31–35 C before every run. The first sweep is no
longer used.

| Row | Quantity (large inputs, 256 / 4K / 32K actors) | First sweep (discarded) | Phoenix, 8 reps (used) | Rerun `frozone2`, 2 reps | Rerun `frozone4` (MIG), 2 reps | H100 |
|---|---|---|---|---|---|---|
| G7a | per-warp / per-actor, better of batch 1 and 8 | 1.07 / 1.37 / 1.62 | **1.41 / 1.46 / 1.46** | 1.38 / 1.31 / 1.38 | 1.39 / 1.39 / 1.41 | 1.40 / 1.39 / 1.44 |
| G8a | per-CTA / per-actor, better of batch 1 and 8 | 1.14 / 1.46 / 1.59 | **1.50 / 1.57 / 1.45** | 1.47 / 1.48 / 1.48 | 1.48 / 1.48 / 1.39 | 1.40 / 1.39 / 1.37 |
| W4 | per-actor, batch 1 / batch 8 (min ; max) | 0.43 ; 0.58 | **0.46 ; 0.64** | 0.45 ; 0.62 | 0.46 ; 0.66 | |
| W5 | shared queues, batch 1 / batch 8 (min ; max) | 1.27 ; 1.84 | **1.28 ; 1.82** | 1.33 ; 1.78 | 1.26 ; 1.79 | |

Applied in the paper on 2026-12-18: best batch 1.41–1.46 and 1.45–1.57 (`receive.tex`); per-actor batch 1 / batch 8, which the
text gives for the A100 and H100 together, 0.43–0.58 → 0.43–0.64 (H100 0.43–0.53). Shared queues 1.3–1.8 still holds.

**Why the first sweep is discarded**

- Its 256-actor values are low only for the applications whose runs overlapped other A100 jobs on the same node. The sweep ran
  one application at a time, 256 actors first. bf, pm, tm, hs and ig (10:33–11:05, by commit times) overlapped the paper-gap,
  Nsight and 256-actor jobs. ps, pl and ts ran after 11:12 with nothing else, and they agree with the reruns (1.21 / 1.20,
  1.67 / 1.68, 1.39 / 1.39).
- The overlap slowed one case only: per-actor queues at batch 1. Batch 1 / batch 8 for `o1s0e1` at 256 actors was hs 0.94,
  bf 1.17, pm 0.54, ig 0.41 in the first sweep, against 0.53, 0.65, 0.30, 0.27 in both reruns (H100: hs 0.50, ig 0.27). Shared
  queues agree across all runs. Why the overlap hit this case is not known: possibly the two jobs used the same GPU.
- The A100 varies between processes even on a quiet node. In the Phoenix run, single rounds give per-warp / per-actor
  1.27–1.51 and per-CTA / per-actor 1.35–1.73 (geomean over 9 apps), and the per-actor batch-1 time of one cell differs by up to
  1.6x between rounds (hs and pm). A point measured in one process with 2 repetitions, as in the first sweep and the
  `frozone` reruns, can land anywhere in that spread; this explains the first sweep's 1.62 at 32K (ps 1.84 and ts 1.90 there,
  with no overlapping job). The 8-repetition medians stay at 1.41–1.46 and 1.45–1.57, close to the H100.

## 131K / 32K: why the A100 grows more than the H100 (2026-12-17)

**The 4.9x is the high end of the A100 runs.** Best overall design (`o1s0e1`), mid inputs, 32-slot rings, time at 131K / time at
32K actors, geometric mean over the applications that run at 131K (`ts` does not fit at 131K without the register cap):

| Run | 131K / 32K | 64K / 32K | 96K / 32K | apps (131K; 64K and 96K include `ts`) |
|---|---|---|---|---|
| `violet2` (the printed 4.9) | 4.9 | | | 8 |
| `frozone1` (`results/grow_a100f1.csv`) | 4.1 | 1.78 | 3.14 | 8 |
| `frozone2` (`results/grow_a100.csv`) | 4.1 | 1.86 | 3.13 | 8 |
| Phoenix, 2 shuffled rounds (`results/grow_a100phx_17271031.csv`) | 4.2 (rounds 4.1, 4.4) | 1.84 | 3.05 | 8 |
| Phoenix **A100 80GB** PCIe, 6 shuffled rounds (`results/grow9_a100phx_17295696.csv`) | 3.60 (8 apps 3.62; rounds 3.59–3.60) | 1.80 | 2.73 | 9 (`ts` at 48 registers) |

The A100 80GB has the same 108 SMs and 40 MB L2 as the 40GB but faster memory (HBM2e, 1.94 TB/s against 1.56 TB/s); it grows
3.6x instead of 4.1–4.9x. In that run `ts` takes the same time at 32K from the 56-register and the 48-register builds (ratio
1.000), so the register cap does not bias the `ts` ratio (3.43). Per application 131K / 32K: 3.46–3.83.

So on the A100 the time grows about in proportion to the work from 32K on (2x, 3x, 4x the work: 1.8x, 3.1x, 4.1–4.2x): the
GPU is already busy at 32K. The H100 grows 2.8x.

**What changes at 131K (Nsight Compute, Phoenix A100, 512 vs 2048 CTAs, `results/prof_grow_a100phx_17271030/`):** for every
application, the L2 hit rate falls from 90–94% to 71–76% (hs 88%), DRAM bytes rise 19–72x, L2 throughput rises to 65–84% of
peak, and memory-wait stalls (long scoreboard, per issued instruction) rise about 4x (12–16 → 47–65); `membar` stalls rise
about 3x. Active warps go from 15% to 59% of the maximum. DRAM throughput stays at 14–36% of peak, so DRAM bandwidth is not
saturated. The state of 131K actors no longer fits in the 40 MB L2, and the run becomes bound by memory latency.

**The same counters on the A100 and the H100 PCIe** (`results/prof_a100_scale`, `prof_h100_scale`: 4K vs 131K actors, one
kernel each under the profiler, clocks locked):

| App | A100 time 131K / 4K | H100 PCIe time 131K / 4K | L2 hit at 131K, A100 / H100 | long-scoreboard stalls at 131K, A100 / H100 |
|---|---|---|---|---|
| hs | 4.7 | 3.2 | 87% / 94% | 50 / 34 |
| ig | 4.6 | 4.4 | 76% / 77% | 58 / 48 |
| pl | 4.8 | 5.5 | 71% / 69% | 64 / 67 |
| ps | 5.2 | 4.3 | 73% / 74% | 57 / 59 |
| rp | 4.5 | 4.5 | 75% / 77% | 56 / 47 |

- For ig, pl, ps and rp both GPUs lose the L2 in the same way and grow alike. Only hs differs: its 131K state nearly fits in the
  H100's 50 MB L2 (94% hits) but not in the A100's 40 MB (87%).
- So the L2 explains part of the gap (hs) but not the rest.

**The H100 in the 2.8x is not the H100 PCIe.** `h100_scale9.csv` (the 2.8x, all nine apps 2.6–3.1x) was measured on the
**H100 80GB HBM3 (SXM: 132 SMs, 3.35 TB/s)**. The H100 PCIe (114 SMs, 2.0 TB/s), on the five apps it ran at 32K and 131K
(`h100_scale_*`, `h100_32768.csv`), grows 3.3x; the A100 on the same five apps 4.6x. The growth follows the memory system:
A100 40GB PCIe (1.56 TB/s, 40 MB L2) 4.1–4.9x, A100 80GB PCIe (1.94 TB/s, 40 MB L2) 3.6x, H100 PCIe (2.0 TB/s, 50 MB) 3.3x,
H100 SXM (3.35 TB/s, 50 MB) 2.8x. The two A100s differ only in memory, which supports memory latency as the cause.

**What can be written** (in `gpu.tex` since 2026-12-18, in place of "future work"): at 131K actors the actors' state no longer fits in the L2 on either GPU (hit rate about 95% → 75%),
and the runtime becomes bound by memory latency (memory-wait stalls per instruction about 4x). The A100 has the smallest L2
and the slowest memory of the three GPUs and grows most. **What is not established:** how the stall time divides between L2
capacity, DRAM latency and SM count. DRAM bandwidth is not saturated on the A100 (14–36% of peak), so the order by bandwidth
above is a correlation, not a measured cause. No SXM profiles were taken.

**Which H100 is which:** every file `scripts/paper_h100.py` reads for the paper (`h100_paper_*`, `h100_Rsweep_*`,
`h100_scale9.csv`; 236 files) is from the H100 80GB HBM3 (SXM), as the paper says. The 13 older files `h100_256.csv`,
`h100_4096.csv`, `h100_32768.csv`, `h100_R{1,8}_*`, `h100_scale_*` and `h100_rp_q1024_256.csv` are from an H100 PCIe and are not
used in the paper; only the H100 PCIe comparisons above use them. (`h100_thr_*.csv` has no GPU column.)

## Files

| File | Content |
|---|---|
| `261216_paper_numbers.csv` | one row per claim: value recomputed, value in the text, match, data source |
| `261216_paper_numbers_fig_heatmap.csv` | the heatmap figure (in the paper): speedup over `o0s0e0`, 36 designs, 9 apps + geomeans for A100 and SimX |
| `261216_paper_numbers_fig_scaling.csv` | the scaling figure (**no longer in the paper**, kept as supporting data) |

Columns of the main CSV: `id`, `location` (where the current text uses it, or "not in the current text"), `quantity`, `gpu`,
`actors`, `inputs`, `batch`, `apps` (number of applications in the mean), `computed`, `in_paper`, `match` (`yes` / `NO` / empty =
nothing to compare), `source`, `note`. Several values in one cell are separated by ` ; ` in the order given by `quantity`.

Regenerate with `python3 scripts/paper_numbers.py` (it also rewrites the two TikZ figures).

## Definitions

- **Design** `oXsYeZ`: queue topology X (0 SPSC, 1 per-actor, 2 per-warp, 3 per-CTA), sender Y (0 thread, 1 warp, 2 CTA),
  termination Z (0 done markers, 1 global counters, 2 per-CTA counters). Baseline = `o0s0e0`; best overall in SimX = `o1s0e1`.
- **Applications (9):** hs histogram, ps PageRank push, tm transpose matrix, ig index gather, pl PageRank pull, pm permute
  matrix, rp random permutation, ts topological sort, bf BFS.
- **Time:** A100 / GH200 wall-clock nanoseconds, SimX cycles. Median of the passing repetitions.
- **Ratio:** numerator time / denominator time per application, then the geometric mean over applications.
- **Inputs:** mid / large = 256 / 4096 for hs, ig, rp; 16 / 64 for ps, pl, bf, pm, tm; 16 / 256 for ts.

## Main results (current text)

| Ratio | SimX | A100 | GH200 |
|---|---|---|---|
| *256 actors, large, batch 8* | | | |
| SPSC / per-actor | 43 | 13.5 | 11.6 |
| per-warp / per-actor | 1.3 | 0.59 | 0.60 |
| per-CTA / per-actor | 1.6 | 0.63 | 0.60 |
| warp / thread sender | 3.6 | 1.60 | 1.39 |
| CTA / thread sender | 2.0 | 1.05 | 1.04 |
| *each topology at the better of batch 1 and 8, large* | | | |
| per-warp / per-actor | 1.69 | 1.41–1.46 | 1.39–1.48 |
| per-CTA / per-actor | 2.1 | 1.45–1.57 | 1.38–1.44 |
| *mid inputs* | | | |
| drain vote / batch 1 (4K, 32K actors) | – | 0.98 (9 apps) | 1.03 (6 apps) |
| time at 131K / time at 32K actors | – | 4.9 (8 apps; repeats 4.1–4.2) | 2.4 (9 apps) |

Other printed values: baseline slowest in 27 of 27 (application, input) cells; log-log R² of time against warp instructions
0.92–0.98; per-actor batch 1 / batch 8 = 0.46–0.64 (was 0.43–0.58 from the discarded sweep) and shared queues 1.3–1.8 (1.28–1.82); active lanes in receive 9 (per-actor) against
18–20 (shared).

## Things to know when reading or citing these

1. **SimX best-batch values (1.69, 2.1) are not recomputed here.** They come from `sections/receive.tex`; the batch-one SimX runs
   are not in `all_runs.zip`. They are consistent with the default ratios (1.28, 1.56) divided by the batch-one gain (0.76).
2. **Best-batch ratios are for large inputs.** With mid inputs at 256 actors, per-warp and per-actor queues tie on the A100
   (1.30 on the rerun). Batches 2, 4 and 16 were measured only in the discarded first sweep, so there is no A100 value for the
   best of batches 1–16 any more (rows W6, W7 removed).
3. **The drain-vote threshold (16 lanes) was chosen on six applications** (hs, ps, ig, pl, rp, ts). The current text does not say
   so. On the nine applications, thresholds 8 / 16 / 32 give 1.08 / 0.98 / 0.97.
4. **The drain-vote rule** lets a warp take the first message of a pass unconditionally; the threshold applies after that. The
   current text omits "after the first message".
5. **GH200 random permutation at the default batch** (256, 4K, 32K actors) was run before the REPLY-queue size fix. Replacing those
   rows with fixed runs where available moved the checked ratios by at most 0.01. Full rerun: job 254738.
6. **32K actors on the A100 varies between runs:** per-warp / per-actor is 0.79–0.98 over seven runs (median 0.90).
7. **Growth from 32K to 131K actors** (4.9x on the A100 over nine applications, as printed; 4.1–4.2x in three repeats over eight; 2.4x on the GH200). Hardware
   counters on a Phoenix A100 show the actors' state no longer fits in the L2 at 131K and the runs become bound by memory latency;
   see "131K / 32K: why the A100 grows more than the H100". Smaller queues that fit in the L2 cache did not remove it. The two means cover different application sets (8 and 9).
8. The A100 data come from more than one node (`violet2`, `frozone2`) and two CUDA versions (13.4, 13.5).

## Pending jobs

| Job | Content | Output | What it changes |
|---|---|---|---|
| 254733 | GH200 drain vote on bf, pm, tm | `results/h200b_thr_new3.csv` | "1.03 (6)" becomes a nine-application value |
| 254738 | GH200 random permutation rerun | `results/h200d_*.csv` | GH200 rows of the table (expected change: small) |
| 254736 | repeat runs on `violet2` (A100) | `results/var_a100_violet2.csv` | check of the 32K variation on the original node |
| 254735 | repeat runs on GH200 | `results/var_h200.csv` | run-to-run variation on the GH200 |

When they finish, rerun `scripts/paper_numbers.py`: the 254733 and 254738 results are picked up automatically, and every row
whose printed value no longer agrees is listed as a mismatch.
