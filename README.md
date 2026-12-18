# Fine-grained actor messaging on NVIDIA GPUs: A100 and H100 experiments

CUDA port of the actor-messaging runtime and the nine irregular applications studied in the paper, with the raw results
of both GPUs and the scripts that regenerate every number of the "Real GPUs" section (V-D) and the NVIDIA paragraph of the
receive-batch section (VI-A).

This branch (`main`) merges the two experiment branches; the source code is the same on all three.

| Branch | Content |
|---|---|
| `main` | A100 and H100 together (this README) |
| `a100-sweep` | A100 runs and the analysis scripts |
| `h100-sweep` | H100 runs |

GPUs of the paper:
- **A100**: A100-PCIE-40GB, 108 SMs, 40 MB L2, MIG off.
- **H100**: H100 80GB HBM3 (SXM5), 132 SMs, 50 MB L2, MIG off.

## Contents

| Path | What it is |
|---|---|
| `src/` | The runtime (`fgc_actor.cuh`, `fgc_actor_args.h`) and the nine applications with host-side checks (`fgc_apps.cu`) |
| `scripts/` | Build, run and analysis scripts (bash and Python 3, standard library only) |
| `results/` | Raw results: one CSV line per run (prefix `a100*` or `grow*_a100phx_` for the A100, `h100*` for the H100), plus Nsight Compute exports |
| `exp_report/` | `261216_PAPER_NUMBERS.md` and `261216_paper_numbers*.csv`: every printed number checked against the data, with its source. `261211_REPORT.md`: the A100 study report (active-lane counts used by `paper_numbers.py`). Other reports are on the `a100-sweep` and `h100-sweep` branches |
| `lanes/` | Line-tagged build used to count active lanes per runtime step |

## Requirements

- An NVIDIA GPU with compute capability 8.0 (A100) or 9.0 (H100).
- CUDA 12.6 or newer. The paper runs used CUDA 13.4 and 13.5, and CUDA 12.6 for the repeated A100 receive-batch and 131K
  runs. Several scripts expect CUDA under `/usr/local/cuda-13.4` or `/usr/local/cuda-13.5`; change `CUDA=` at the top of
  a script otherwise.
- Nsight Compute with access to the GPU performance counters, for the profiles only.
- Python 3.8+ for the analysis scripts (no extra packages).

## Build

The design is fixed at compile time, as on Vortex, so there is one binary per design (36 in all):

```bash
ARCHS=80 JOBS=8 BIN=build/main scripts/build_all.sh      # A100
ARCHS=90 JOBS=8 BIN=bin_h100   scripts/build_all.sh      # H100
# NVCC=/path/to/nvcc if nvcc is not on PATH; EXTRA_FLAGS for extra compile flags
```

Design `oXsYeZ`: queue topology X (0 SPSC, 1 per-actor, 2 per-warp, 3 per-CTA), sender Y (0 thread, 1 warp, 2 CTA),
termination Z (0 done markers, 1 global counters, 2 per-CTA counters). The baseline is `o0s0e0`; the best design on SimX is
`o1s0e1`.

Optional compile flags: `-DFGC_STEPS` per-step time split (`clock64`), `-DFGC_THR=16` drain vote, `-maxrregcount=48`
register cap.

## Run one experiment

```bash
# app ctas threads/cta size[,size..] reps timeout_s [ring_slots R K]
build/main/fgc_o1s0e1 hs 4 64 16,256,4096 3 10            # 256 actors (4 CTAs x 64 threads), three input sizes, 3 reps
build/main/fgc_o1s0e1 ps 512 64 16 3 60 32 1 16           # 32K actors, receive batch R = 1
```

- Apps: `hs` histogram, `ps` PageRank push, `tm` transpose matrix, `ig` index gather, `pl` PageRank pull, `pm` permute
  matrix, `rp` random permutation, `ts` topological sort, `bf` BFS.
- Defaults match the SimX sweep: 32 ring slots, receive batch R = 8, K = 16 idle passes per termination check.
- Input sizes: small / mid / large = 16 / 256 / 4096 for hs, ig, rp; 4 / 16 / 64 for ps, pl, bf, pm, tm; 4 / 16 / 256 for ts.
- Output, one line per repetition: `design,app,machine,actors,size,rep,status,ns`; the run scripts prepend the GPU name.
  `status` is `PASS` (the result matches the host reference), `FAIL`, `TIMEOUT` (the watchdog stopped the kernel), or
  `NOT_CORESIDENT`.
- Actors spin-wait for messages, so all CTAs must be resident at once. The binary checks the occupancy first and reports
  `NOT_CORESIDENT` instead of launching. With the default build, topological sort uses 56 registers per thread and does not
  fit 2,048 CTAs (131K actors) on a 108-SM A100; build it with `-maxrregcount=48` for that point.

## Reproduce the paper

The run scripts write into `results/`. They were run on Slurm clusters: the `#SBATCH` lines (partition, account, QOS) are
those of our clusters and must be adapted. Scripts that call `scripts/commit_results.sh` also commit their output; remove
that line if you do not want commits.

### A100

| Paper item | Run script | Output in `results/` |
|---|---|---|
| Heatmap, table rows at 256 actors (batch 8), baseline-slowest and sender/counter trends | `scripts/job_paper256.sh` (binaries in `build/new3`) | `a100_paper_<app>_256.csv` |
| Runtime against warp instructions (log-log R²) | `scripts/profile_all.sh` (Nsight Compute, 36 designs) | `prof/`, `prof_new3/` |
| Shared-queue advantage by actor count ("At scale"), 64 actors to 131K | `scripts/run_a100.sh` (hs ig rp ps pl ts), `scripts/job_new3.sbatch` (bf pm tm, `APP=bf` etc.), `scripts/run_rpfix.sh` (rp) | `a100_{4096,32768}.csv`, `a100_scale_*.csv`, `a100_<app>_*.csv`, `a100_rpfix_*.csv` |
| 131K / 32K, nine applications (`ts` register-capped) | `scripts/run_a100_rr48.sh` | `a100_rr48_32768.csv`, `a100_rr48_scale_131072.csv` |
| 131K / 32K, repeated timing and hardware counters | `scripts/job_grow_phx.sbatch` (`MODE=times`, `MODE=ncu`), `scripts/job_grow9_phx.sbatch` | `grow_a100phx_*.csv`, `prof_grow_a100phx_*/`, `grow9_a100phx_*.csv` |
| Receive batch 1 vs 8, each topology at its better batch (VI-A) | `scripts/job_bestR_phx.sbatch` (8 repetitions per point in 4 shuffled rounds) | `a100phx_bestR_*.csv` |
| Drain vote (VI-A) | `scripts/thr.sh`, `scripts/job_thr_new3.sbatch` | `thr.csv`, `thr_new3.csv` |
| SimX experiments without a GPU counterpart in the main run: 64 actors, CTA shapes, extra receive batches, step split | `scripts/job_paper.sh` | `a100_paper_<app>_{64,shape,Rx*,steps,steps_time}.csv` |

### H100

Run inside a one-GPU allocation, for example `srun --jobid=<id> --overlap bash scripts/h100_paper.sh`. `h100_paper.sh`
builds `bin_h100` and `bin_h100_steps` if they are missing, and is resumable: each (stage, app) leaves a marker in
`results/.h100_done/` and is skipped on a rerun.

| Paper item | Command | Output in `results/` |
|---|---|---|
| Heatmap and table rows at 256 actors (batch 8), baseline-slowest and sender/counter trends, rank correlation with the A100 | `STAGES=s256 scripts/h100_paper.sh` | `h100_paper_<app>_256.csv` |
| Receive batch 1 vs 8, each topology at its better batch, 256 / 4K / 32K actors (VI-A); shared-queue advantage at 32K | `STAGES=rsweep scripts/h100_paper.sh` | `h100_Rsweep_<app>_R{1,2,4,8,16}_<actors>.csv` |
| Drain vote (VI-A) | `CUDAV=13.5 scripts/h100_thr.sh` | `h100_thr_cu135.csv` |
| 131K / 32K, nine applications | `APPS="hs ig rp ps pl ts bf pm tm" OUT=results/h100_scale9.csv scripts/h100_scale6.sh` | `h100_scale9.csv` |
| bf / pm / tm at 1K, 16K, 131K actors | `STAGES=scale scripts/h100_paper.sh` | `h100_<bf,pm,tm>_scale_*.csv` |
| Nsight profiles at 256 actors | `STAGES=prof scripts/h100_paper.sh` | `h100_prof/` |
| SimX experiments without a GPU counterpart in the main run | `STAGES=gap scripts/h100_paper.sh` | `h100_paper_<app>_{64,shape,Rx*,steps,steps_time}.csv` |

A full rerun takes several GPU-hours per GPU. The 256-actor sweep of all 36 designs is the longest part (done markers and
SPSC queues grow with the square of the actor count).

### Numbers: from results to the paper

```bash
python3 scripts/paper_numbers.py      # every A100 number of V-D, checked against the text -> exp_report/261216_paper_numbers.csv
python3 scripts/paper_h100.py         # the H100 column -> exp_report/261216_paper_numbers_h100.csv
python3 scripts/paper_bestR.py        # A100 best-batch ratios and batch 1 / batch 8 (VI-A)
python3 scripts/paper_vote.py         # A100 drain vote
python3 scripts/paper.py              # tables of the longer draft, including the log-log R² (GPUP=h100 PROFDIR=h100_prof for the H100)
```

- `paper_numbers.py` and `paper_fig_gpu.py` also need the SimX results of the paper (`all_runs.zip`, not in this repository;
  path set by `SIMX` in `scripts/paper_fig_gpu.py`). They regenerate the TikZ heatmap into `paper/figures/`.
- Time is the median of the passing repetitions; a ratio is computed per application and then averaged with the geometric
  mean over the nine applications.
- `exp_report/261216_PAPER_NUMBERS.md` lists each printed value with its data source and explains the choices made
  (discarded runs, the register cap for topological sort at 131K, which H100 each file comes from).

### Which files the paper uses

The GPU of every run is in the first column of each CSV.

| Files | GPU | Used in the paper |
|---|---|---|
| A100 files listed in the A100 table above | A100-PCIE-40GB | yes |
| `a100_Rsweep_*` | A100-PCIE-40GB, first receive-batch sweep (2 repetitions, overlapped other jobs) | no; replaced by `a100phx_bestR_*` |
| `grow9_a100phx_17295696.csv` | A100 80GB PCIe | no; supporting data for the 131K analysis |
| `h100_paper_*`, `h100_Rsweep_*`, `h100_scale9.csv`, `h100_<bf,pm,tm>_scale_*`, `h100_thr_cu135.csv` | H100 80GB HBM3 (SXM) | yes (`h100_thr_*` has no GPU column; measured on the SXM) |
| `h100d10_*` | H100 80GB HBM3, newer driver (615.71.10), partial rerun | no (per-cell times within 3% of the main runs) |
| `h100_256.csv`, `h100_4096.csv`, `h100_32768.csv`, `h100_R{1,8}_*`, `h100_scale_{1024,16384,131072}.csv`, `h100_rp_q1024_256.csv` | H100 PCIe | no |
| `h200_*` | H200 | no; earlier work |
| `h200b*`, `h200c*`, `h200d*`, `prof_h200b*`, `prof_new3_gh200/` | GH200 | no; earlier work |

## Notes

- The A100 varies between processes even on an idle node (up to 1.6x for one point). The receive-batch comparison therefore
  uses 8 repetitions in 4 rounds with a new process per point and a shuffled order.
- Wall-clock times are compared with SimX cycles only as ratios.
- Nsight Compute locks the clocks to the base frequency; profiled times are not comparable with the timed runs.
