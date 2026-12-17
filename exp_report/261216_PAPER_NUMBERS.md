# Numbers in the "Real GPUs" section (2026-12-16)

Every number of `paper/sections/gpu.tex` (paper repo commit `361b615`, the version revised after co-author review), recomputed from
the raw results. **46 rows are compared with a printed value and all agree** at the printed precision. Some of those values are from
the longer draft (`147c02d`) and are no longer printed; the `location` column says which. Results of the pending GPU jobs (last
section) are not included yet.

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
| per-warp / per-actor | 1.69 | 1.07–1.62 | 1.39–1.44 | 1.39–1.48 |
| per-CTA / per-actor | 2.1 | 1.14–1.59 | 1.37–1.40 | 1.38–1.44 |
| *mid inputs* | | | | |
| drain vote / batch 1 (4K, 32K actors) | – | 0.98 | 1.06 | 1.06 |
| batch 8 / batch 1, per-actor (4K, 32K actors) | – | 1.70 | 1.97 | 2.02 |
| time at 131K / time at 32K actors | – | 4.9 | 2.8 | 2.4 |

- SimX best-batch values are taken from `sections/receive.tex`, at 256 actors.
- **A100 best-batch range:** a repeat of the batch sweep on the same node gave 1.31–1.38 (per-warp) and 1.47–1.48 (per-CTA);
  both runs pooled give 1.20–1.48 and 1.28–1.52. The wide range in the table comes from the first run alone.
- **A100 131K / 32K:** `ts` comes from the register-capped build (see below).
- **GH200:** warp / thread sender is 1.37 after the random-permutation rerun (1.39 before). The drain vote combines job 254733
  (bf, pm, tm) with the earlier six applications.
- H100 drain vote is built with CUDA 13.5.

## Update: the GH200 column is replaced by the H100 (2026-12-16)

`paper/sections/gpu.tex` now reports an H100 (80 GB SXM, 132 SMs, 50 MB L2) instead of the GH200 (edit not yet committed).
Source: branch `origin/h100-paper`; recompute with `python3 scripts/paper_h100.py`, which writes
`261216_paper_numbers_h100.csv`. **The GH200 values in the rest of this report and in `261216_paper_numbers.csv` are no longer
printed in the paper.**

| Ratio | SimX | A100 | H100 |
|---|---|---|---|
| SPSC / per-actor | 43 | 13.5 | 11.7 |
| per-warp / per-actor | 1.3 | 0.59 | 0.59 |
| per-CTA / per-actor | 1.6 | 0.63 | 0.60 |
| warp / thread sender | 3.6 | 1.60 | 1.46 |
| CTA / thread sender | 2.0 | 1.05 | 1.04 |
| per-warp / per-actor, better of batch 1 and 8 | 1.69 | 1.07–1.62 | 1.39–1.44 |
| per-CTA / per-actor, better of batch 1 and 8 | 2.1 | 1.14–1.59 | 1.37–1.40 |
| drain vote / batch 1 | – | 0.98 (9 apps) | 1.06 (9 apps) |
| time at 131K / 32K actors | – | 4.9 (9 apps) | 2.8 (9 apps) |

- A100 nine-application growth (2026-12-17): the eight default-build ratios (4.89) plus `ts` from the register-capped build
  (`-maxrregcount=48`, `results/a100_rr48_32768.csv` and `a100_rr48_scale_131072.csv`, ratio 5.34): 4.94. The paper footnotes this.
- H100 drain vote is built with CUDA 13.5 (other H100 data: 13.4). R1 and R8 agree between the two toolkits (ratio 0.999).
- H100 131K/32K without `ts` (the A100's eight applications) is also 2.8.
- The A100 growth is 4.9x on `violet2`; repeat timing on `frozone1` and `frozone2` gave 4.1x (8- and 32-slot queues: 4.7–5.0x and
  4.1x). The cause is not established: those nodes allow no hardware counters.
- A partial rerun on a newer driver (`h100d10_*`) is not used.
- The pending GH200 jobs are kept but no longer feed the paper.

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
| per-warp / per-actor | 1.69 | 1.07–1.62 | 1.39–1.48 |
| per-CTA / per-actor | 2.1 | 1.14–1.59 | 1.38–1.44 |
| *mid inputs* | | | |
| drain vote / batch 1 (4K, 32K actors) | – | 0.98 (9 apps) | 1.03 (6 apps) |
| time at 131K / time at 32K actors | – | 4.9 (8 apps) | 2.4 (9 apps) |

Other printed values: baseline slowest in 27 of 27 (application, input) cells; log-log R² of time against warp instructions
0.92–0.98; per-actor batch 1 / batch 8 = 0.43–0.58 and shared queues 1.3–1.8; active lanes in receive 9 (per-actor) against
18–20 (shared).

## Things to know when reading or citing these

1. **SimX best-batch values (1.69, 2.1) are not recomputed here.** They come from `sections/receive.tex`; the batch-one SimX runs
   are not in `all_runs.zip`. They are consistent with the default ratios (1.28, 1.56) divided by the batch-one gain (0.76).
2. **Best-batch ratios are for large inputs.** With mid inputs at 256 actors, per-warp and per-actor queues tie on the A100
   (1.01). With batches 1–16 instead of 1 and 8, the A100 ratios are 1.18 / 1.30 / 1.48 (per-warp) and 1.25 / 1.44 / 1.53
   (per-CTA) at 256 / 4K / 32K actors.
3. **The drain-vote threshold (16 lanes) was chosen on six applications** (hs, ps, ig, pl, rp, ts). The current text does not say
   so. On the nine applications, thresholds 8 / 16 / 32 give 1.08 / 0.98 / 0.97.
4. **The drain-vote rule** lets a warp take the first message of a pass unconditionally; the threshold applies after that. The
   current text omits "after the first message".
5. **GH200 random permutation at the default batch** (256, 4K, 32K actors) was run before the REPLY-queue size fix. Replacing those
   rows with fixed runs where available moved the checked ratios by at most 0.01. Full rerun: job 254738.
6. **32K actors on the A100 varies between runs:** per-warp / per-actor is 0.79–0.98 over seven runs (median 0.90).
7. **Growth from 32K to 131K actors** (4.9x on the A100, 2.4x on the GH200) is not explained. Smaller queues that fit in the L2
   cache did not remove it. The two means cover different application sets (8 and 9).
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
