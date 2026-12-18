# Fine-grained actor messaging on NVIDIA GPUs: H100 experiments

CUDA port of the actor-messaging runtime and the nine irregular applications studied in the paper, with the H100 raw
results and the scripts that produced them. The source code (`src/`) is the same as on the A100 branch `a100-sweep`,
which also holds the scripts that compute the paper's numbers for both GPUs. The branch `main` holds both.

The H100 of the paper is an **H100 80GB HBM3 (SXM5, 132 SMs, 50 MB L2)**. Some older files were measured on an H100 PCIe
(114 SMs) and are not used in the paper; see "Which files the paper uses" below.

## Contents

| Path | What it is |
|---|---|
| `src/` | The runtime (`fgc_actor.cuh`, `fgc_actor_args.h`) and the nine applications with host-side checks (`fgc_apps.cu`) |
| `scripts/` | Build, run and analysis scripts (bash and Python 3, standard library only) |
| `results/` | Raw results: one CSV line per run, plus Nsight exports (`h100_prof/`, `prof_h100_scale/`) |
| `exp_report/` | H100 reports and tables (`261211_H100_REPORT.md`, `261216_H100_THR_SCALE.md`, `h100_tables.md`, `h100_nsight.md`) |
| `lanes/` | Line-tagged build used to count active lanes per runtime step |

## Requirements

- An NVIDIA GPU with compute capability 9.0 (H100), MIG off.
- CUDA 13.4 (main runs) and 13.5 (drain vote). The scripts expect them in `/usr/local/cuda-13.4` and `/usr/local/cuda-13.5`;
  change `CUDA=` at the top of each script otherwise.
- Nsight Compute with access to the GPU performance counters, for the profiles only. Without it the `prof` stage runs
  Nsight Systems only.
- Python 3.8+ for the analysis scripts (no extra packages).

## Build

The design is fixed at compile time, so there is one binary per design (36 in all):

```bash
ARCHS=90 JOBS=8 BIN=bin_h100 scripts/build_all.sh       # NVCC=/path/to/nvcc if nvcc is not on PATH
```

`scripts/h100_paper.sh` builds `bin_h100` and `bin_h100_steps` (with `-DFGC_STEPS`) itself if they are missing.

Design `oXsYeZ`: queue topology X (0 SPSC, 1 per-actor, 2 per-warp, 3 per-CTA), sender Y (0 thread, 1 warp, 2 CTA),
termination Z (0 done markers, 1 global counters, 2 per-CTA counters). The baseline is `o0s0e0`; the best design on SimX is
`o1s0e1`.

## Run one experiment

```bash
# app ctas threads/cta size[,size..] reps timeout_s [ring_slots R K]
bin_h100/fgc_o1s0e1 hs 4 64 16,256,4096 3 10              # 256 actors (4 CTAs x 64 threads), three input sizes, 3 reps
```

- Apps: `hs` histogram, `ps` PageRank push, `tm` transpose matrix, `ig` index gather, `pl` PageRank pull, `pm` permute
  matrix, `rp` random permutation, `ts` topological sort, `bf` BFS.
- Defaults match the SimX sweep: 32 ring slots, receive batch R = 8, K = 16 idle passes per termination check.
- Input sizes: small / mid / large = 16 / 256 / 4096 for hs, ig, rp; 4 / 16 / 64 for ps, pl, bf, pm, tm; 4 / 16 / 256 for ts.
- Output, one line per repetition: `design,app,machine,actors,size,rep,status,ns`; the run scripts prepend the GPU name.
  `status` is `PASS` (the result matches the host reference), `FAIL`, `TIMEOUT` or `NOT_CORESIDENT` (all CTAs must be
  resident at once, because actors spin-wait for messages).

## Reproduce the paper

Run inside a one-GPU allocation, for example `srun --jobid=<id> --overlap bash scripts/h100_paper.sh`. The scripts commit
their outputs with `scripts/commit_results.sh`; remove those lines if you do not want commits.

| Paper item | Command | Output in `results/` |
|---|---|---|
| Heatmap and table rows at 256 actors (batch 8), baseline-slowest and sender/counter trends, rank correlation with the A100 | `STAGES=s256 scripts/h100_paper.sh` | `h100_paper_<app>_256.csv` |
| Receive batch 1 vs 8, each topology at its better batch, 256 / 4K / 32K actors (VI-A) | `STAGES=rsweep scripts/h100_paper.sh` | `h100_Rsweep_<app>_R{1,2,4,8,16}_<actors>.csv` |
| Drain vote (VI-A) | `CUDAV=13.5 scripts/h100_thr.sh` | `h100_thr_cu135.csv` |
| 131K / 32K, nine applications | `APPS="hs ig rp ps pl ts bf pm tm" OUT=results/h100_scale9.csv scripts/h100_scale6.sh` | `h100_scale9.csv` |
| Shared-queue advantage by actor count, bf / pm / tm at 1K, 16K, 131K | `STAGES=scale scripts/h100_paper.sh` | `h100_<bf,pm,tm>_scale_*.csv` |
| Nsight profiles at 256 actors | `STAGES=prof scripts/h100_paper.sh` | `h100_prof/` |
| SimX experiments without a GPU counterpart in the main run: 64 actors, CTA shapes, extra receive batches, step split | `STAGES=gap scripts/h100_paper.sh` | `h100_paper_<app>_{64,shape,Rx*,steps,steps_time}.csv` |

`h100_paper.sh` is resumable: each (stage, app) leaves a marker in `results/.h100_done/` and is skipped on a rerun. Several
copies can share a multi-GPU allocation with one GPU each (see the header of the script).

### Numbers

- `python3 scripts/paper.py` with `GPUP=h100 PROFDIR=h100_prof` writes the H100 tables (`exp_report/h100_tables.md`).
- The paper's H100 numbers are computed on the A100 branch: `python3 scripts/paper_h100.py` there reads this branch's
  results with `git show origin/h100-sweep:...` (on `main` it reads `results/` directly) and writes `exp_report/261216_paper_numbers_h100.csv`.
- Time is the median of the passing repetitions; a ratio is computed per application and then averaged with the geometric
  mean over the nine applications.

### Which files the paper uses

| Files | GPU | Used in the paper |
|---|---|---|
| `h100_paper_*`, `h100_Rsweep_*`, `h100_scale9.csv`, `h100_<bf,pm,tm>_scale_*`, `h100_thr_cu135.csv` | H100 80GB HBM3 (SXM) | yes |
| `h100d10_*` | H100 80GB HBM3, newer driver (615.71.10), partial rerun | no (per-cell times within 3% of the main runs; `exp_report/261216_H100_THR_SCALE.md`) |
| `h100_256.csv`, `h100_4096.csv`, `h100_32768.csv`, `h100_R{1,8}_*`, `h100_scale_{1024,16384,131072}.csv`, `h100_rp_q1024_256.csv` | H100 PCIe | no |
| `a100_*`, `h200*`, `gh200*` | other GPUs (copies from earlier work) | no; the A100 data of the paper are on `a100-sweep` |

The GPU of every run is in the first column of each CSV (`h100_thr_*.csv` has no GPU column; it was measured on the SXM).
