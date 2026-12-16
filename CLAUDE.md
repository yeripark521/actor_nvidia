# CLAUDE.md

## Role and language
- User: Yeri Park (Georgia Tech, 8803 Vortex). Reply in **Korean**; code comments, paper text, messages to the team in **English**.
- Explain jargon briefly with concrete examples. Separate measured facts from hypotheses. Do not send or post anything without asking.

## My task
**Reproduce on NVIDIA GPUs (A100, H200) the experiments Mitul ran on Vortex + SimX**, for an ISPASS 2027 paper on software fine-grained messaging on GPUs.
- GPU access via GT PACE is **unconfirmed**; also unknown whether Nsight Compute counters are allowed on the cluster. Ask early.
- Deadlines (AoE): **abstract 2026-12-11**, **paper 2026-12-18**. Paper: 9 pages IEEE two-column, double-blind, no dual submission (a related DAC paper, VAMOS, is under way; keep overlap small).

## What to reproduce (Mitul's SimX sweep)
Data: `Actor_on_Vortex_ISPASS/main_sweep/` (`runs.csv`, `steps.csv`, `columns.csv`, ...). Code: github.com/tandonmitul27/vortex-actor, branch `ispass`, runtime `tests/regression/fgc_common/fgc_actor.h` (not yet read).
- 1,944 runs = 6 apps x 36 designs x 3 sizes x 3 machines (16/64/256 actors, one actor per thread). All verified; deterministic.
- **Apps**: histogram, PageRank push, index gather, PageRank pull, random permutation, topological sort.
- **36 designs = 4 x 3 x 3**, code `oXsYeZ`:
  - o (queue): 0 SPSC, 1 MPSC-actor, 2 MPSC-warp, 3 MPSC-CTA
  - s (sender slot reservation): 0 thread, 1 warp, 2 CTA
  - e (termination): 0 done markers (N^2 msgs), 1 global counters, 2 per-CTA counters
- Metric for comparison: slowdown = cycles / best design in the same (machine, app, size), geomean.

## SimX results to compare against
- Best in all 54 cases: `o1s0e1` (MPSC-actor, thread, global counters); `o1s0e2` tied. Worst: `o0s0e0` (~25x).
- Axis averages: topology SPSC 6.8 / MPSC-actor 2.07 / warp 2.57 / CTA 2.76; sender thread 2.98 / warp 3.59 / CTA 2.95; termination done 4.68 / global 2.59 / per-CTA 2.61.
- Interaction: aggregating sends (warp/CTA) hurts under MPSC-actor (thread 1.0, warp 2.8, CTA 2.0 with global counters) but helps under SPSC.
- Penalties grow with actors (16/64/256): SPSC vs MPSC-actor 2.1/2.8/5.9x; done markers vs global 1.17/1.68/3.0x.
- Hypothesis (untested): at <=256 actors tail-atomic contention is low, so warp/CTA aggregation costs more than it saves. **On NVIDIA with far more actors this may flip: that is the key question to answer.**

## CUDA porting notes
- Queues: global-memory ring buffers, `atomicAdd` on tail. Warp sender: `__match_any_sync`/`__ballot_sync`/`__shfl_sync` (32 lanes, not 16). CTA sender: `__shared__` staging + `__syncthreads`. Counters: global atomics, per-CTA via shared memory with last-actor update.
- Actors spin-wait, so all CTAs must be co-resident: **persistent kernel / cooperative launch**, grid sized to occupancy.
- Correctness: fences or `cuda::atomic` acquire/release between slot write and "full" flag; verify results against host as in SimX.
- SPSC and done markers are N^2 in actors: cap actors (hundreds to low thousands).
- L2 is ~40 MB (A100) and ~50 MB (H200) vs 1 MB in SimX **(verify)**: scale input sizes up to find the "state exceeds L2" crossover.

## Measurement on NVIDIA
- Time: CUDA events or `clock64()`; repeat runs (noisy, unlike SimX); report median and spread.
- Nsight Compute: warp stall states, SIMT efficiency (active threads per instruction), L1/L2/DRAM traffic. Profiling replays kernels: profile a subset only.
- Per-buffer traffic split (queue / head-tail / termination / app data) is not available directly: use per-region kernels, NVTX ranges, or NVBit. Per-region cycle split (claim, publish, recv, handler, term) via `clock64()` markers, mirroring `steps.csv`.

## Plan (tiers)
1. Port 2-4 contrasting designs (`o1s0e1`, `o0s0e0`, one warp-sender, one CTA-sender) for **histogram**; check correctness and whether the ranking matches SimX.
2. About 8 representative designs (2 levels per axis) x 6 apps x 3 sizes x 2 GPUs. Check with SimX data first that this subset preserves the conclusions.
3. All 36 only if time allows.
- Output tables should mirror `runs.csv` columns (`run_id = machine/app/design/size`) so results join with SimX data.

## Open questions for Mitul
CTA scope on Vortex; mapping of the 8 size codes (`l4..l4096`, `m16..m4096`) to small/mid/large; whether any design combos are invalid (e.g., SPSC + CTA sender); the 785x outlier run; Vortex-specific intrinsics in `fgc_actor.h`.
## Layout
- Build outputs go to `build/<name>/` (`build/main` is the default of `scripts/build_all.sh`). No new top-level `bin*` folders.
- Slurm and job logs go to `logs/` (`#SBATCH -o logs/...`). Nothing is written loose in the home folder.
