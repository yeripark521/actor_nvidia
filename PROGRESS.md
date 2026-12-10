# Progress / handoff: NVIDIA port of the vortex-actor ISPASS sweep

Last update: 2026-12-08 (evening). Goal and background: see `CLAUDE.md`. **Results: see `261209_REPORT.md`.**

> Update: the H200 sweeps (256 to 131,072 actors, all 36 designs at 256), the A100 256-actor sweep, the rp ring-1024 reruns and Nsight Compute runs are done; analysis and findings are in `261209_REPORT.md`. Sections 1, 5 and 6 below are the earlier plan and are kept for history. Next steps: `261209_REPORT.md` sections 7 and 8, plus porting ps / pl / ts.

> **Update 2026-12-09:** all 6 apps (hs, ig, rp, ps, pl, ts) are ported and run on A100 (256 to 131K actors), GH200 (256 / 4K / 32K; new apps also 1K / 16K / 131K) and, earlier, H200 (3 apps). Nsight Compute / Systems are done (256 actors: 36 designs x 6 apps; 4K and 131K: 5 key designs). Analysis and findings: `261209_REPORT.md` (rewritten). Scripts: `run_full.sh`, `sweep6.sh`, `profile_all.sh`, `profile_scale.sh`, `job_h200*.sbatch`, `trend6.py`, `ncu_*.py`. Remaining: GH200 hs/ig/rp at 1K / 16K / 131K, A100 at 131K for the designs that do not fit, `clock64()` step split, push (no Git credentials on the cluster).

## 1. Status at a glance

| Item | Status |
|---|---|
| Runtime port (`fgc_actor.h` -> `src/fgc_actor.cuh`), all 36 designs | Done; compiles for sm_80 / sm_90 |
| Apps ported | histogram (hs), index gather (ig), random permutation (rp) |
| Apps not yet ported | PageRank push (ps), PageRank pull (pl), topological sort (ts): need `fgc_graph.h` (Bale Erdos-Renyi graphs) |
| Correctness on H200 | `o1s0e1` only: hs / ig / rp PASS at 256, 4096, 32768 actors |
| Other 35 designs | Compile checked for `o3s2e2` only; never run on a GPU yet |
| Full sweep, analysis script, report | Not started |

## 2. Source of truth

- Vortex code: `../mitul/vortex-actor`, branch `ispass`, `tests/regression/fgc_common/` (`fgc_actor.h`, `fgc_actor_args.h`, `fgc_host.h`) and `tests/regression/fgc_<app>/{kernel.cpp,main.cpp,common.h}`.
  Upstream: github.com/tandonmitul27/vortex-actor (branch `ispass`).
- SimX data: `../mitul/experimental/Actor_on_Vortex_ISPASS/main_sweep/` (`runs.csv` etc.; not in this repo).
- SimX defaults used by every sweep run: ring slots `-q 32`, recv batch `-r 8`, idle passes per termination check `-t 16`, `FGC_STAGE=256`, `FGC_OUT=8`.
- SimX input options (from `runs.csv`, column `input_options`):

| App | small / mid / large |
|---|---|
| hs | `-m16 -l16` / `-m256 -l16` / `-m4096 -l16` |
| ig | `-m16 -l16` / `-m256 -l16` / `-m4096 -l16` |
| rp | `-l16` / `-l256` / `-l4096` |
| ps, pl | `-l4/-l16/-l64 -z8 -i3` |
| ts | `-l4/-l16/-l256 -z4` (sizes differ per machine; check `runs.csv`) |

## 3. Files

- `src/fgc_actor_args.h`: copied unchanged from vortex-actor (shared host/device structs, design macros, `Slot`, `Staged`).
- `src/fgc_actor.cuh`: the CUDA runtime. Same structure and algorithms as `fgc_actor.h`; changes:
  - Vortex `lr.w` (read at the L2) -> `ld.relaxed.gpu` / `ld.acquire.gpu`; the slot sequence word is published and freed with `st.release.gpu`.
  - Warp votes -> `__all_sync` / `__any_sync` / `__ballot_sync` (32 lanes).
  - Warp claim (`FGC_SENDER=1`): leader's queue and base ticket broadcast with `__shfl_sync` instead of a word pair in local memory.
  - MPSC-warp group barrier: `__syncwarp()` (Vortex warps are lockstep; NVIDIA warps since Volta are not). MPSC-CTA keeps `__syncthreads()`.
  - T2 per-CTA counters: `__threadfence_block()` replaces the `after()` dependency trick.
  - Watchdog: each actor computes `deadline = globaltimer + timeout`; every 256 loop passes it checks the deadline and a global abort flag; on abort all actors leave and the run is reported `TIMEOUT` (no GPU hang).
  - App `kSendsFrom[]` arrays became `static constexpr sends_from(mb)` functions (device code cannot index host constexpr arrays).
- `src/fgc_apps.cu`: hs / ig / rp kernels (same app logic and hash functions as Vortex), host buffer layout identical to `fgc_host.h::alloc_runtime`, host correctness checks (hs: replay counts; ig: compare against `table_value`; rp: every dart lands exactly once), timing.

## 4. Build and run

```bash
module load cuda/12.6.1
# one binary per design, as on Vortex (36 binaries; ~1 min with xargs -P 36)
for o in 0 1 2 3; do for s in 0 1 2; do for e in 0 1 2; do echo $o $s $e; done; done; done | \
  xargs -P 36 -n 3 sh -c 'nvcc -O3 -std=c++17 \
    -gencode arch=compute_80,code=sm_80 -gencode arch=compute_90,code=sm_90 \
    -DFGC_TOPO=$0 -DFGC_SENDER=$1 -DFGC_TERM=$2 -o bin/fgc_o$0s$1e$2 src/fgc_apps.cu'

# usage: bin/fgc_oXsYeZ <hs|ig|rp> <ctas> <threads/cta> <size[,size..]> <reps> <timeout_s> [ring_slots R K]
bin/fgc_o1s0e1 hs 64 64 16,256,4096 3 10
```

Output, one CSV line per repetition:
`design,app,machine,actors,size,rep,status,ns` with status `PASS`, `FAIL`, `TIMEOUT` or `NOT_CORESIDENT`.
- `machine` is written `ctas x warps x 32`, like SimX's `cores x warps x threads`.
- `ns`: max CTA end minus min CTA start, from `%globaltimer`, read by thread 0 of each CTA after a `__syncthreads()` (mirrors SimX's "first core start to last core end").
- Before every repetition all runtime and app buffers are reset (rp's target to 0xFF). The binary refuses to run (`NOT_CORESIDENT`) if occupancy x SMs < CTAs, since actors spin-wait and every CTA must be resident.

On PACE: allocate with
`salloc -A gts-ahayashi6 -q embers -N1 -G1 -C 'H200|H100|A100' --mem-per-gpu=64G -t 2:00:00`
(embers jobs can be preempted; keep runs short and write results incrementally).

## 5. Measured so far (H200, design `o1s0e1`, 64-thread CTAs, 2 reps each, all PASS)

| App | 256 actors (4x2x32), size 16 | 4096 actors (64x2x32), size 256 | 32768 actors (512x2x32), size 4096 |
|---|---|---|---|
| hs | 0.14 ms | 1.82 ms | 36.5 ms |
| ig | 0.59 ms | 8.3 ms | 155.6 ms |
| rp | 0.98 ms | 12.4 ms | 242.2 ms |

Run-to-run spread was under 1% in every case. hs at 32768 x 4096 is 134M messages in 36.5 ms (about 3.7 G messages/s). These are only sanity numbers; there is no comparison with SimX yet.

## 6. Planned sweep (next steps)

1. Build all 36 binaries (section 4) on the new machine. If it is not Hopper/Ampere, add its `-gencode`.
2. Smoke test each design on hs at 256 actors (`4 64 16 1 5`) and fix any FAIL / TIMEOUT before sweeping. The ported paths least likely to be right are: warp sender (shuffle-based claim), MPSC-warp group receive under `__syncwarp`, CTA claim hash table, and T0 with group topologies.
3. Sweep, CTA size fixed at 64 threads (2 warps) so that only the actor count changes:
   - Machines: 4x2x32 (256 actors, same count as SimX 4x4x16), 64x2x32 (4096), 512x2x32 (32768).
   - All 36 designs at 256 and 4096. At 32768 skip `o0s0*` (SPSC thread sender needs N^2 = 1G queues); keep T0 with a 5 s timeout (N^2 = 1G markers).
   - Sizes as in section 2; 3 reps; report the median.
4. Analysis script (to write, `scripts/`): slowdown = time / best design in the same (machine, app, size); geomean per axis (topology, sender, termination) and per actor count; same numbers from SimX `runs.csv` for the matching apps, side by side.
5. Report (`261209_REPORT.md`): ranking vs SimX (is `o1s0e1` / `o1s0e2` still best? is `o0s0e0` still worst?), axis averages, the sender x topology interaction, and above all whether warp/CTA send aggregation starts to pay off at 4096 / 32768 actors (the key question in `CLAUDE.md`).
6. Then: port ps / pl / ts (needs `fgc_graph.h`), run on A100 too, Nsight Compute on a small subset (warp stalls, L2 atomics), `clock64()` step split (claim / publish / recv / handler / term) to mirror `steps.csv`.

## 7. Notes and caveats

- One actor = one thread, as on Vortex; the warp is 32 lanes on NVIDIA vs 16 (or 4) in the SimX machines, so warp-sender groups and MPSC-warp queues are twice as wide.
- The time is wall-clock ns, not cycles; slowdown ratios are unit-free, so they compare directly with SimX's cycle ratios.
- The SimX 16- and 64-actor machines have no exact NVIDIA counterpart with 32-lane warps and 64-thread CTAs; 256 actors is the common point.
- `bin/` and `results/` raw outputs are git-ignored except result CSVs.
