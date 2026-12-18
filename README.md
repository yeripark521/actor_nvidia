# Fine-grained actor messaging on NVIDIA GPUs: A100 experiments

CUDA port of the actor-messaging runtime and the nine irregular applications studied in the paper. This branch holds the
code, the A100 raw results, and the scripts that regenerate every A100 number of the "Real GPUs" section (V-D) and the
NVIDIA paragraph of the receive-batch section (VI-A). The H100 runs are on the branch `h100-sweep`; the branch `main` holds both.

## Contents

| Path | What it is |
|---|---|
| `src/` | The runtime (`fgc_actor.cuh`, `fgc_actor_args.h`) and the nine applications with host-side checks (`fgc_apps.cu`) |
| `scripts/` | Build, run and analysis scripts (bash and Python 3, standard library only) |
| `results/` | Raw results: one CSV line per run, plus Nsight Compute exports |
| `exp_report/` | Reports written during the study; `261216_PAPER_NUMBERS.md` and `261216_paper_numbers.csv` check every printed number against the data |
| `lanes/` | Line-tagged build used to count active lanes per runtime step |

## Requirements

- An NVIDIA GPU with compute capability 8.0 or newer. The paper's A100 is an A100-PCIE-40GB (108 SMs, 40 MB L2), MIG off.
- CUDA 12.6 or newer. The paper runs used CUDA 13.4 and 13.5 on the main A100 node and CUDA 12.6 for the repeated
  receive-batch and 131K runs.
- Nsight Compute, with access to the GPU performance counters, for the profiles only.
- Python 3.8+ for the analysis scripts (no extra packages).

## Build

The design is fixed at compile time, as on Vortex, so there is one binary per design (36 in all):

```bash
ARCHS=80 JOBS=8 BIN=build/main scripts/build_all.sh      # ARCHS=90 for an H100; NVCC=/path/to/nvcc if nvcc is not on PATH
```

Design `oXsYeZ`: queue topology X (0 SPSC, 1 per-actor, 2 per-warp, 3 per-CTA), sender Y (0 thread, 1 warp, 2 CTA),
termination Z (0 done markers, 1 global counters, 2 per-CTA counters). The baseline is `o0s0e0`; the best design on SimX is
`o1s0e1`.

Optional compile flags (pass through `EXTRA_FLAGS`): `-DFGC_STEPS` per-step time split (`clock64`), `-DFGC_THR=16` drain
vote, `-maxrregcount=48` register cap.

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
- Output, one line per repetition: `design,app,machine,actors,size,rep,status,ns`. `status` is `PASS` (the result matches
  the host reference), `FAIL`, `TIMEOUT` (the watchdog stopped the kernel), or `NOT_CORESIDENT`.
- Actors spin-wait for messages, so all CTAs must be resident at once. The binary checks the occupancy first and reports
  `NOT_CORESIDENT` instead of launching. With the default build, topological sort uses 56 registers per thread and does not
  fit 2,048 CTAs (131K actors) on a 108-SM A100; build it with `-maxrregcount=48` for that point.
- The run scripts prepend the GPU name, so result files start with `gpu,`.

## Reproduce the paper

Each run script writes into `results/`. The scripts were run on Slurm clusters: the `#SBATCH` lines (partition, account,
QOS) are those of our clusters and must be adapted. Scripts that end with `commit_results.sh` also commit their output;
remove that line if you do not want a commit.

### Data: what produces each result

| Paper item | Run script | Output in `results/` |
|---|---|---|
| Heatmap (Fig. in V-D), table rows at 256 actors (batch 8), baseline-slowest and sender/counter trends | `scripts/job_paper256.sh` (binaries in `build/new3`) | `a100_paper_<app>_256.csv` |
| Runtime against warp instructions (log-log R²) | `scripts/profile_all.sh` (Nsight Compute, 36 designs) | `prof/`, `prof_new3/` |
| Shared-queue advantage by actor count ("At scale"), 64 actors to 131K | `scripts/run_a100.sh` (hs ig rp ps pl ts), `scripts/job_new3.sbatch` (bf pm tm, `APP=bf` etc.), `scripts/run_rpfix.sh` (rp) | `a100_{4096,32768}.csv`, `a100_scale_*.csv`, `a100_<app>_*.csv`, `a100_rpfix_*.csv` |
| 131K / 32K, nine applications (`ts` register-capped) | `scripts/run_a100_rr48.sh` | `a100_rr48_32768.csv`, `a100_rr48_scale_131072.csv` |
| 131K / 32K, repeated timing and hardware counters | `scripts/job_grow_phx.sbatch` (`MODE=times`, `MODE=ncu`), `scripts/job_grow9_phx.sbatch` | `grow_a100phx_*.csv`, `prof_grow_a100phx_*/`, `grow9_a100phx_*.csv` |
| Receive batch 1 vs 8, each topology at its better batch (VI-A) | `scripts/job_bestR_phx.sbatch` (8 repetitions per point in 4 shuffled rounds) | `a100phx_bestR_*.csv` |
| Drain vote (VI-A) | `scripts/thr.sh`, `scripts/job_thr_new3.sbatch` | `thr.csv`, `thr_new3.csv` |
| SimX experiments without a GPU counterpart in the main run: 64 actors, CTA shapes, extra receive batches, step split | `scripts/job_paper.sh` | `a100_paper_<app>_{64,shape,Rx*,steps,steps_time}.csv` |

A full rerun takes several GPU-hours. The 256-actor sweep of all 36 designs is the longest part (done markers and SPSC
queues grow with the square of the actor count).

### Numbers: from results to the paper

```bash
python3 scripts/paper_numbers.py      # every number of V-D, checked against the text -> exp_report/261216_paper_numbers.csv
python3 scripts/paper_bestR.py        # A100 best-batch ratios and batch 1 / batch 8 (VI-A)
python3 scripts/paper_vote.py         # drain vote
python3 scripts/paper_h100.py         # H100 column; reads origin/h100-sweep with git show, nothing to check out
python3 scripts/paper_fig_h100.py     # H100 heatmap (Fig. in V-D), also from origin/h100-sweep -> paper/figures/gpu_heatmap.tex
python3 scripts/paper.py              # tables of the longer draft, including the log-log R² from the Nsight data
```

- `paper_numbers.py` and `paper_fig_gpu.py` also need the SimX results of the paper (`all_runs.zip`, not in this repository;
  path set by `SIMX` in `scripts/paper_fig_gpu.py`). They regenerate the TikZ heatmap into `paper/figures/`.
- Time is the median of the passing repetitions; a ratio is computed per application and then averaged with the geometric
  mean over the nine applications.
- `exp_report/261216_PAPER_NUMBERS.md` lists each printed value with its data source and explains the choices made
  (which runs were discarded and why, the register cap for topological sort at 131K, which H100 each file comes from).

## Notes

- The A100 varies between processes even on an idle node (up to 1.6x for one point). The receive-batch comparison therefore
  uses 8 repetitions in 4 rounds with a new process per point and a shuffled order. An earlier sweep with 2 repetitions,
  which overlapped other jobs on the same node, is kept in `results/a100_Rsweep_*` but is not used.
- Wall-clock times are compared with SimX cycles only as ratios.
- Nsight Compute locks the clocks to the base frequency; profiled times are not comparable with the timed runs.
