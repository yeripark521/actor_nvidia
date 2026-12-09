# Report: NVIDIA port of the vortex-actor ISPASS sweep (status as of 2026-12-09)

Scope: what has been built and measured so far. The full sweep has **not** been run; everything in the
"Results" section is a single-repetition smoke test at one machine size and must be read as a sanity check,
not as a finding.

## 1. What exists

- CUDA port of the Vortex actor runtime (`src/fgc_actor.cuh`), all 36 designs `oXsYeZ`
  (4 queue topologies x 3 sender reservations x 3 termination schemes), one binary per design.
- Three apps ported: histogram (hs), index gather (ig), random permutation (rp), with host-side correctness checks.
  PageRank push/pull and topological sort are not ported yet (need `fgc_graph.h`).
- Watchdog: every actor checks a deadline and a global abort flag, so a livelocked design reports `TIMEOUT` instead of hanging the GPU.
- Scripts: `scripts/build_all.sh` (36 binaries), `scripts/smoke.sh` (all designs x 3 apps), `scripts/wait_and_smoke.sh`
  (waits for a Slurm job, checks CUDA init, runs the smoke test), `scripts/cudatest.cu` (CUDA init check).

## 2. Environments

| System | GPU | Outcome |
|---|---|---|
| H200 (PACE; earlier session) | H200 | `o1s0e1` only: hs / ig / rp PASS at 256, 4096, 32768 actors |
| CRNCH `quorra2` | A30 (sm_80, 56 SMs) | **Unusable.** `nvidia_uvm` kernel module not loaded, no `/dev/nvidia-uvm`; every CUDA call (even `cudaGetDeviceCount`) fails with "unknown error" while `nvidia-smi` works. Needs root (not tried: reboot / `modprobe nvidia-uvm`); `nvidia-modprobe -u` as a normal user failed. |
| CRNCH `frozone1` | A100-PCIE-40GB (sm_80, 108 SMs, 40 MB L2) | Works. All results below. |

Toolchain on CRNCH: `/usr/local/cuda-13.5/bin/nvcc` (no `module` needed), built with `ARCHS=80`.
Slurm pattern used: `sbatch -p rg-nextgen-hpc --gres=gpu:a100:1 -c 8 --mem=32G -t 4:00:00 --wrap "sleep 14400"`, then `srun --jobid=<id> --overlap ...`.

## 3. Results: correctness (measured)

A100, 36 designs x {hs, ig, rp}, 256 actors (4 CTAs x 2 warps x 32), size 16, 1 repetition:
**108 / 108 PASS** (no FAIL, TIMEOUT or NOT_CORESIDENT). Raw: `results/smoke_a100.csv`.
This is the first GPU run of 35 of the 36 designs, including the paths most likely to be wrong in the port
(shuffle-based warp claim, MPSC-warp group receive under `__syncwarp`, CTA claim, T0 with group topologies).
Correctness at larger actor counts is still only established for `o1s0e1` (on H200).

## 4. Results: timing (measured, 1 repetition; indicative only)

Slowdown = time / best design in the same (app, size); geometric mean over the 3 apps. Only 256 actors, size 16.
SimX numbers are from `CLAUDE.md` (6 apps, 3 machines, 3 sizes), so the two columns are **not** the same population.

| Axis | A100 smoke | SimX |
|---|---|---|
| Topology SPSC / MPSC-actor / MPSC-warp / MPSC-CTA | 19.6 / 3.46 / 3.62 / 3.88 | 6.8 / 2.07 / 2.57 / 2.76 |
| Sender thread / warp / CTA | 7.91 / 5.11 / 4.25 | 2.98 / 3.59 / 2.95 |
| Termination done markers / global / per-CTA | 35.5 / 2.20 / 2.20 | 4.68 / 2.59 / 2.61 |

Observations:
- Worst design is `o0s0e0` (SPSC + thread + done markers) in all three apps (420x to 704x of the best), as in SimX (~25x there). The gap is much larger on the GPU, consistent with the N^2 queues / markers being very expensive with 256 actors.
- Best designs are MPSC-warp / MPSC-CTA with thread sender (`o2s0e1`, `o2s0e2`, `o3s0e2`), all within 1.0 to 1.1x of each other. `o1s0e1`, best in all 54 SimX cases, is 1.23x (hs), 1.57x (ig), 1.73x (rp) of the best here. With one repetition, the 1.0-1.1x spread among the top designs is within what I would expect from noise, so I do not claim a ranking change.
- Sender x topology interaction (termination = global counters, geomean over apps): under SPSC, aggregation helps a lot (thread 63x, warp 4.6x, CTA 3.0x); under MPSC-actor, warp (2.30x) and CTA (1.66x) are worse than thread (1.49x). This is the same direction as SimX. Under MPSC-warp / MPSC-CTA the sender choice matters little for thread vs warp/CTA at this scale (1.0 to 1.3x).

## 5. What this does and does not tell us about the key question

The key question (does warp/CTA send aggregation pay off at thousands of actors on NVIDIA?) is **not answered**.
256 actors is the SimX-comparable point; the interesting regime is 4096 and above, which has not been run on the A100.
Note that A100 has 108 SMs, so with 64-thread CTAs (32768 actors = 512 CTAs) co-residency will likely fail
on the A100; the binary reports `NOT_CORESIDENT` in that case. Needs checking (H200 has 132 SMs and passed 512 CTAs for `o1s0e1`).

## 6. Limitations

- 1 repetition per point; no spread. Earlier H200 runs showed <1% run-to-run spread for `o1s0e1`, but that is not shown for the other designs.
- Only 3 of 6 apps, 1 size (16) and 1 machine size (256 actors) in the all-design run.
- Wall-clock ns from `%globaltimer`, not cycles; slowdown ratios are unit-free so they compare to SimX cycle ratios, but queue behaviour at 32-lane warps (vs 16 in SimX) differs.
- Warp-sender groups and MPSC-warp queues are 32 wide here vs 16 (or 4) in SimX.

## 7. Next steps

1. Sweep on A100: 256 and 4096 actors, all 36 designs, sizes as in `PROGRESS.md` section 2, 3 repetitions, report the median.
2. Same on H200 (adds 32768 actors for the designs that fit).
3. Analysis script (`scripts/`): per-axis geomeans per actor count, side by side with SimX `runs.csv`.
4. Port ps / pl / ts.
5. Nsight Compute on a subset (check whether counters are permitted on CRNCH/PACE), `clock64()` step split.
6. Ask CRNCH support about `nvidia_uvm` on `quorra2` if the A30 is wanted.
