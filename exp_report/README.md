# Actor messaging on NVIDIA GPUs vs Vortex SimX: combined experiment report

Status: 2026-12-11. This folder combines the two detailed reports into one overview. Details, tables and caveats stay in the originals:

- [`../261209_REPORT.md`](../261209_REPORT.md): 6 apps, A100 / H200 / GH200, Nsight Compute, cause analysis (R, drain loop), ported-runtime notes.
- [`../261211_REPORT.md`](../261211_REPORT.md): all 9 apps on the A100, each experiment matched to a section of the SimX draft (`ISPASS_27__Analyzing_Actors_on_Vortex.pdf`), reproduction check.

Workload: 36 designs `oXsYeZ` (queue topology X x sender Y x termination Z), 9 apps (hs, ig, rp, ps, pl, ts, bf, pm, tm), 256 to 131,072 actors, ring 32 slots, receive batch R = 8 unless stated. Slowdown = time / fastest design in the same (app, size). Only ratios are compared with SimX (wall-clock ns vs cycles).

## 1. Hardware and coverage

| Platform | Apps | Actors | Status |
|---|---|---|---|
| A100 (CRNCH, frozone2) | all 9 | 256 to 131K (131K partly `NOT_CORESIDENT`) | done |
| GH200 (CRNCH) | 6 | 256 to 131K | done; bf, pm, tm queued (job 253709) |
| H200 (PACE) | 3 (hs, ig, rp) | 256 to 131K | done (earlier session) |
| Nsight Compute | 6 apps (A100, GH200, H200) | 256 / 4K / 131K | bf, pm, tm queued on a counter-enabled node |

## 2. Findings

1. **Axis trends reproduce, the winning design does not (at R = 8).** Baseline `o0s0e0` is slowest in 27 of 27 (app, size) cells; thread senders are best; done markers and SPSC are worst; global and per-CTA counters are close. But `o1s0e1` (SimX's best) is within 3.7% of the fastest in only 1 of 27 cells; per-warp queues take 0.59x its time, per-CTA 0.63x. Same on A100, GH200 and H200.
2. **The receive batch R explains it.** At R = 1 per-actor queues are best again (time 0.43 to 0.58 of R = 8; shared queues 1.27 to 1.84x slower). With each topology at its own best R, per-actor wins (per-warp 1.18 / 1.30 / 1.48x, per-CTA 1.25 / 1.44 / 1.53x at 256 / 4K / 32K actors).
3. **Cause: drain-loop divergence.** In the per-actor receive loop, lanes without a message wait for the busiest lane of the warp. A warp vote with threshold T = 16 brings `o1s0e1` back to best up to 32K actors at R = 8 (A100 and GH200).
4. **Nsight Compute (6 apps).** Per-warp / per-CTA queues issue about the same warp instructions as per-actor but 40 to 60% fewer L2 requests and 1.5x the SIMT efficiency at 256 to 4K actors; the L2 advantage shrinks with scale. Software warp aggregation under per-actor queues costs 1.5 to 1.9x instructions and does not cut L2 requests. Run time vs warp instructions: log-log R^2 0.92 to 0.98.
5. **Smaller gaps than SimX:** SPSC 13.5x (SimX 43x), warp senders 1.60x (3.64x), CTA senders 1.05x (2.00x); best design 17.5x faster than baseline (SimX 34x to 94x). Send aggregation does not clearly pay off even at 131K actors.
6. **Time per step (A100, `clock64()`):** loop + termination + done markers 49% of lane time, receive 28%. This is lane time including waiting, not SimX's warp-instruction attribution; instrumentation costs 1.14x.
7. **Machine differences:** at 32K actors GH200 / H200 are about 1.6x faster than the A100 (MPSC-warp gains most, 1.78x); at 256 actors (4 CTAs) the GPU size is not visible. A100 cannot hold 2,048 resident CTAs for 92 design/app runs (register limit).
8. **New apps (bf, pm, tm), A100:** 0 FAIL, 324 smoke PASS. At 256 actors R = 8: best `o2s0e2`, `o2s0e1`, `o3s0e2`; `o1s0e1` 1.51x. At R = 1 `o1s0e1` slowdown is 1.18 / 1.01 / 1.03 (256 / 4K / 32K); bf at 256 is the exception (1.35x slower than `o2s0e1`).
9. **Porting issues found:** the rp hang was our REPLY-ring size bug (fixed, all pass); the ps host check failed on the aarch64 host although device results were right (fixed).

## 3. Reproducibility (2026-12-11)

256 actors x 36 designs x 9 apps x 3 reps repeated on the other A100 of frozone2 and on frozone4 (MIG): 11,016 rows, all PASS. Median cell difference 0.4% (frozone2) and 1.0% (frozone4); more than 25% off in 0.0% and 0.3% of cells. Baseline slowest 27/27 and the best three designs (`o2s0e1`, `o2s0e2`, `o3s0e2`) are identical; axis ratios agree within about 0.01 on frozone2 and are 5 to 10% higher on the MIG node. Near-tied winners at 4K / 32K actors flip between `o2s0e1`, `o2s0e2`, `o3s0e*`; `o1s0e1` R1/R8 ratio at 256 actors varies 0.46 to 0.58. Do not name a single best design at 4K / 32K without qualification.

## 4. SimX experiments in the draft vs what exists on NVIDIA

| Draft | Experiment | NVIDIA |
|---|---|---|
| IV-A | 36 designs x apps, 256 actors | done (9 apps) |
| IV-A | time vs warp instructions | 6 apps; bf, pm, tm pending (Nsight) |
| IV-B, Fig. 5 | time per step | done (lane time) |
| IV-B, Fig. 6 | active lanes per step | not done; static step map built (`../lanes/`, `results/lanes/static`), measurement needs Nsight counters |
| IV-C | queue x sender x termination | done |
| V-A | actors, input size, weak scaling | done (64 to 131K); 16 actors impossible (runtime needs 32-lane warps) |
| V-B | input skew | not done (no SimX code or data) |
| V-C | machine shape | CTA-size analog only |
| VI-A | receive batch R | done (R = 1, 2, 4, 8, 16; 18 MPSC designs x 9 apps x 256 / 4K / 32K) |
| other | warp-vote threshold, GH200, H200 | 6 apps (3 for H200) |

## 5. Pending

- Nsight Compute on bf, pm, tm, then per-step active lanes (Fig. 6 equivalent, Vortex v3.0 step definition). Jobs wait for a counter-enabled node (violet2, frozone1).
- GH200 for bf, pm, tm (job 253709).
- From Mitul: 3-app SimX CSVs, skew experiment and lanes-per-actor/role-split code, answer on whether the 3-app runs used unchanged code from `ab6de5998`.

## 6. Where things are

| What | Path |
|---|---|
| Runtime and apps (CUDA) | `../src/fgc_actor.cuh`, `../src/fgc_apps.cu` |
| Sweep and job scripts | `../scripts/` (`sweep6.sh`, `job_*.sbatch`, `job_paper*.sh`, `job_Rsweep.sbatch`, `job_repro.sbatch`) |
| Table scripts | `../scripts/paper.py`, `new3.py`, `repro9.py`, `trend6.py`, `lanes.py` |
| Raw CSVs | `../results/` (`a100_<app>_*`, `a100_Rsweep_*`, `a100_paper_*`, `a100_repro_*`, `h200b_*`, GH200 and H200 files) |
| Step-tagged copy for lane counting | `../lanes/` |
| Reproduce | section "Reproduce" of each detailed report |
