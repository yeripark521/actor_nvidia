// NVIDIA port of the vortex-actor ISPASS apps: histogram (fgc_hs), index
// gather (fgc_ig), random permutation (fgc_rp), PageRank push/pull (fgc_ps, fgc_pl),
// topological sort (fgc_ts), BFS (fgc_bf), permute matrix (fgc_pm) and transpose
// matrix (fgc_tm); the last three follow vortex-actor ab6de5998. One binary per design
// (FGC_TOPO, FGC_SENDER, FGC_TERM compiled in, as on Vortex).
//
// Usage: fgc_apps <app hs|ig|rp|ps|pl|ts|bf|pm|tm> <ctas> <threads/cta> <size> <reps> <timeout_s> [ring_slots R K]
//   hs, ig: size = M (messages per actor), L = 16 entries per actor (-l16)
//   rp:     size = darts per actor (-l)
//   ps, pl, ts, bf, pm, tm: size = rows per actor (-l); nonzeros per row -z and iterations -i via env FGC_NZ (8; ts 4), FGC_ITERS (3)
// One CSV line per repetition on stdout:
//   design,app,machine,actors,size,rep,status,ns
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>
#include <algorithm>
#include <cmath>
#include <numeric>
#include <random>
#include <cuda_runtime.h>
#include "fgc_actor.cuh"
#include "fgc_graph.h"

#define CK(x) do { cudaError_t e_ = (x); if (e_ != cudaSuccess) { \
  fprintf(stderr, "CUDA %s:%d %s: %s\n", __FILE__, __LINE__, #x, cudaGetErrorString(e_)); std::exit(2); } } while (0)

using fgc::Slot;
using fgc::Staged;

// ---- app helpers (identical to the Vortex common.h files) -----------------
__host__ __device__ inline uint32_t hash_mix(uint32_t a, uint32_t i) {
  uint32_t x = a * 0x9E3779B9u + i * 0x85EBCA77u;
  x ^= x >> 13; x *= 0xC2B2AE3Du; x ^= x >> 16;
  return x;
}
__host__ __device__ inline uint32_t hash_key(uint32_t a, uint32_t i, uint32_t range) {
  return (uint32_t)(((uint64_t)hash_mix(a, i) * range) >> 32);
}
__host__ __device__ inline uint32_t table_value(uint32_t g) { return g * 0x2545F491u + 0x6A09E667u; }
__host__ __device__ inline uint32_t rp_slot(uint32_t a, uint32_t k, uint32_t range) {
  return hash_key(a, k, range);  // same mix as fgc_rp/common.h
}
#define RP_EMPTY    0xFFFFFFFFu
#define RP_REJECTED 0x80000000u

struct ig_pkt_t { uint32_t idx, val; };
struct rp_pkt_t { uint32_t idx, val; };

struct Launch {
  fgc_rt_args_t rt;
  uint64_t time_addr;  // uint64_t[ctas][2]
  fgc::Watch watch;
};

// ---- histogram --------------------------------------------------------------
using RtHs = fgc::Actor<uint32_t, 1>;
struct Histogram {
  __host__ __device__ static constexpr uint32_t sends_from(uint32_t) { return 0; }
  uint32_t lg, range, num_msgs, next;
  uint32_t* mine;
  __device__ void main_step(RtHs& rt) {
    // @step main
    while (next < num_msgs) {
      uint32_t g = hash_key(rt.id(), next, range);
      if (!rt.send(0, g & ((1u << lg) - 1), g >> lg)) return;
      ++next;
    }
    rt.done(0);
  
    // @step end
  }
  __device__ void process(RtHs&, uint32_t, uint32_t idx, uint32_t) {
    // @step handler
 mine[idx] += 1; 
    // @step end
  }
};

// ---- index gather -----------------------------------------------------------
enum { MB_REQUEST = 0, MB_RESPONSE = 1 };
using RtIg = fgc::Actor<ig_pkt_t, 2>;
struct IndexGather {
  __host__ __device__ static constexpr uint32_t sends_from(uint32_t mb) { return mb == MB_REQUEST ? (1u << MB_RESPONSE) : 0; }
  uint32_t lg, range, num_msgs, next;
  const uint32_t* mine;
  uint32_t* tgt;
  __device__ void main_step(RtIg& rt) {
    // @step main
    while (next < num_msgs) {
      uint32_t g = hash_key(rt.id(), next, range);
      if (!rt.send(MB_REQUEST, ig_pkt_t{next, g & ((1u << lg) - 1)}, g >> lg)) return;
      ++next;
    }
    rt.done(MB_REQUEST);
  
    // @step end
  }
  __device__ void process(RtIg& rt, uint32_t mb, ig_pkt_t pkt, uint32_t from) {
    // @step handler
    if (mb == MB_REQUEST) {
      pkt.val = mine[pkt.val];
      rt.handler_send(MB_RESPONSE, pkt, from);
    } else {
      tgt[pkt.idx] = pkt.val;
    }
  
    // @step end
  }
};

// ---- random permutation -----------------------------------------------------
enum { MB_THROW = 0, MB_REPLY = 1 };
using RtRp = fgc::Actor<rp_pkt_t, 2>;
struct RandPerm {
  __host__ __device__ static constexpr uint32_t sends_from(uint32_t mb) { return mb == MB_THROW ? (1u << MB_REPLY) : (1u << MB_THROW); }
  uint32_t N, R, me, range;
  uint32_t* target;
  uint32_t next, draws, hits;
  __device__ void main_step(RtRp& rt) {
    // @step main
    while (next < R) {
      uint32_t r = rp_slot(me, draws, range);
      if (!rt.send(MB_THROW, rp_pkt_t{r / N, next * N + me}, r % N)) return;
      ++draws;
      ++next;
    }
  
    // @step end
  }
  __device__ void process(RtRp& rt, uint32_t mb, rp_pkt_t pkt, uint32_t from) {
    // @step handler
    if (mb == MB_THROW) {
      if (target[pkt.idx] == RP_EMPTY) target[pkt.idx] = pkt.val;
      else pkt.val |= RP_REJECTED;
      rt.handler_send(MB_REPLY, pkt, from);
    } else if (pkt.val & RP_REJECTED) {
      uint32_t r = rp_slot(me, draws++, range);
      rt.handler_send(MB_THROW, rp_pkt_t{r / N, pkt.val & ~RP_REJECTED}, r % N);
    } else if (++hits == R) {
      rt.done(MB_THROW);
    }
  
    // @step end
  }
};

// ---- PageRank push (fgc_ps) ---------------------------------------------------
// Fixed-point ranks (rank * n * 2^16 in 32 bits): sums are exact in any order, so the
// result matches the host bit for bit. The device uses explicit rounded float ops so
// that nvcc cannot fuse the multiply-add (the host reference does not fuse either).
#define PS_ONE     65536.0f
#define PS_DAMPING 0.85f
#define PL_DAMPING 0.85f
constexpr float PS_BASE = (1.0f - PS_DAMPING) * PS_ONE;
__host__ __device__ inline uint32_t ps_update(uint32_t acc) {
#ifdef __CUDA_ARCH__
  return (uint32_t)__fadd_rn(__fadd_rn(PS_BASE, __fmul_rn(PS_DAMPING, __uint2float_rn(acc))), 0.5f);
#else
  volatile float t = PS_DAMPING * (float)acc;  // volatile: no FMA contraction (aarch64 hosts), same two roundings as the device
  volatile float u = PS_BASE + t;
  return (uint32_t)(u + 0.5f);
#endif
}
struct ps_pkt_t { uint32_t dst, contrib; };
using RtPs = fgc::Actor<ps_pkt_t, 1>;
struct PageRankPush {
  __host__ __device__ static constexpr uint32_t sends_from(uint32_t) { return 0; }
  uint32_t N, R;
  const uint32_t* offsets;  // my rows' offsets start here
  const uint32_t* cols;
  const uint32_t* rank;     // my rows
  uint32_t* acc;            // my rows
  uint32_t y, k;
  __device__ void main_step(RtPs& rt) {
    // @step main
    while (y < R) {
      uint32_t deg = offsets[y + 1] - offsets[y];
      uint32_t contrib = deg ? rank[y] / deg : 0;  // an empty row sends nothing
      while (k < offsets[y + 1]) {
        uint32_t c = cols[k];
        if (!rt.send(0, ps_pkt_t{c / N, contrib}, c % N)) return;
        ++k;
      }
      ++y;
    }
    rt.done(0);
  
    // @step end
  }
  __device__ void process(RtPs&, uint32_t, ps_pkt_t pkt, uint32_t) {
    // @step handler
 acc[pkt.dst] += pkt.contrib; 
    // @step end
  }
};

// ---- PageRank pull (fgc_pl) ---------------------------------------------------
struct pl_pkt_t { uint32_t src, dst; float rank; uint32_t deg; };
using RtPl = fgc::Actor<pl_pkt_t, 2>;
struct PageRankPull {
  __host__ __device__ static constexpr uint32_t sends_from(uint32_t mb) { return mb == MB_REQUEST ? (1u << MB_RESPONSE) : 0; }
  uint32_t N, R;
  const uint32_t* offsets;
  const uint32_t* cols;
  const float* rank;
  float* acc;
  uint32_t y, k;
  __device__ void main_step(RtPl& rt) {
    // @step main
    while (y < R) {
      while (k < offsets[y + 1]) {
        uint32_t c = cols[k];
        if (!rt.send(MB_REQUEST, pl_pkt_t{c / N, y, 0.0f, 0}, c % N)) return;
        ++k;
      }
      ++y;
    }
    rt.done(MB_REQUEST);
  
    // @step end
  }
  __device__ void process(RtPl& rt, uint32_t mb, pl_pkt_t pkt, uint32_t from) {
    // @step handler
    if (mb == MB_REQUEST) {
      pkt.rank = rank[pkt.src];
      pkt.deg  = offsets[pkt.src + 1] - offsets[pkt.src];
      rt.handler_send(MB_RESPONSE, pkt, from);
    } else {
      acc[pkt.dst] += pkt.rank / (float)pkt.deg;
    }
  
    // @step end
  }
};

// ---- topological sort (fgc_ts), actor configuration only ------------------------
#define TS_MATCHED 0x80000000u
struct ts_pkt_t { uint32_t row, col, level; };
using RtTs = fgc::Actor<ts_pkt_t, 1>;
struct TopoSort {
  __host__ __device__ static constexpr uint32_t sends_from(uint32_t) { return 0; }
  uint32_t N, R, me;
  const uint32_t* toff;     // my columns' offsets start here
  const uint32_t* trows;
  uint32_t *rowcnt, *rowsum, *level, *match;  // my rows
  uint32_t *rowq, *colq, *colql;
  uint32_t rownext, rowlast, colnext, collast, colstart, colend, curr_col, col_level, handled;
  __device__ void main_step(RtTs& rt) {
    // @step main
    while (rownext < rowlast) {
      uint32_t row = rowq[rownext];
      uint32_t c   = rowsum[row];
      if (!rt.send(0, ts_pkt_t{TS_MATCHED, c, level[row]}, c % N)) return;
      match[row] = c;
      ++handled;
      ++rownext;
    }
    for (;;) {
      if (colstart == colend) {
        if (colnext == collast) break;
        curr_col  = colq[colnext];
        col_level = colql[colnext];
        ++colnext;
        colstart = toff[curr_col];
        colend   = toff[curr_col + 1];
      }
      uint32_t r = trows[colstart];
      if (!rt.send(0, ts_pkt_t{r / N, curr_col * N + me, col_level}, r % N)) return;
      if (++colstart == colend) ++handled;
    }
    if (handled == 2 * R) rt.done(0);
  
    // @step end
  }
  __device__ void process(RtTs&, uint32_t, ts_pkt_t pkt, uint32_t) {
    // @step handler
    if (pkt.row & TS_MATCHED) {
      colq[collast]  = pkt.col / N;
      colql[collast] = pkt.level;
      ++collast;
    } else {
      uint32_t row = pkt.row;
      rowsum[row] -= pkt.col;
      rowcnt[row] -= 1;
      if (pkt.level >= level[row]) level[row] = pkt.level + 1;
      if (rowcnt[row] == 1) rowq[rowlast++] = row;
    }
  
    // @step end
  }
};

// ---- breadth-first search (fgc_bf), actor configuration only ---------------------
#define BF_UNVISITED 0xFFFFFFFFu
struct bf_pkt_t { uint32_t vloc, vfrom; };
using RtBf = fgc::Actor<bf_pkt_t, 1>;
struct Bfs {
  __host__ __device__ static constexpr uint32_t sends_from(uint32_t) { return 0; }
  uint32_t N;
  const uint32_t* offsets;  // my vertices' offsets start here
  const uint32_t* cols;
  uint32_t* pred;           // my vertices
  uint32_t* visited;        // my bitmap
  const uint32_t* q1;       // this level's frontier
  uint32_t qc;
  uint32_t* q2;             // the next frontier
  uint32_t q2c, i, k;
  __device__ void main_step(RtBf& rt) {
    // @step main
    while (i < qc) {
      uint32_t u = q1[i];
      if (k == UINT32_MAX) k = offsets[u];
      while (k < offsets[u + 1]) {
        uint32_t c = cols[k];
        if (!rt.send(0, bf_pkt_t{c / N, u}, c % N)) return;
        ++k;
      }
      ++i;
      k = UINT32_MAX;
    }
    rt.done(0);
  
    // @step end
  }
  __device__ void process(RtBf&, uint32_t, bf_pkt_t pkt, uint32_t from) {
    // @step handler
    uint32_t v = pkt.vloc, bit = 1u << (v & 31);
    if ((visited[v >> 5] & bit) == 0) {
      visited[v >> 5] |= bit;
      q2[q2c++] = v;
      pred[v] = pkt.vfrom * N + from;
    }
  
    // @step end
  }
};

// ---- permute matrix, column relabeling (fgc_pm) ----------------------------------
struct pm_pkt_t { uint32_t idx, val; };
using RtPm = fgc::Actor<pm_pkt_t, 2>;
struct PermuteColumns {
  __host__ __device__ static constexpr uint32_t sends_from(uint32_t mb) { return mb == MB_REQUEST ? (1u << MB_RESPONSE) : 0; }
  uint32_t N, end, next;
  uint32_t* cols;
  const uint32_t* cperm;    // my columns' new ids
  __device__ void main_step(RtPm& rt) {
    // @step main
    while (next < end) {
      uint32_t c = cols[next];
      if (!rt.send(MB_REQUEST, pm_pkt_t{next, c / N}, c % N)) return;
      ++next;
    }
    rt.done(MB_REQUEST);
  
    // @step end
  }
  __device__ void process(RtPm& rt, uint32_t mb, pm_pkt_t pkt, uint32_t from) {
    // @step handler
    if (mb == MB_REQUEST) {
      pkt.val = cperm[pkt.val];
      rt.handler_send(MB_RESPONSE, pkt, from);
    } else {
      cols[pkt.idx] = pkt.val;
    }
  
    // @step end
  }
};

// ---- transpose matrix (fgc_tm): one epoch to count, one to place ------------------
struct tm_pkt_t { uint32_t row, col; };
using RtTm = fgc::Actor<tm_pkt_t, 1>;
struct TransposeCount {
  __host__ __device__ static constexpr uint32_t sends_from(uint32_t) { return 0; }
  uint32_t N, R;
  const uint32_t* offsets;
  const uint32_t* cols;
  uint32_t* cnt;            // my columns
  uint32_t y, k;
  __device__ void main_step(RtTm& rt) {
    // @step main
    while (y < R) {
      while (k < offsets[y + 1]) {
        uint32_t c = cols[k];
        if (!rt.send(0, tm_pkt_t{0, c / N}, c % N)) return;
        ++k;
      }
      ++y;
    }
    rt.done(0);
  
    // @step end
  }
  __device__ void process(RtTm&, uint32_t, tm_pkt_t pkt, uint32_t) {
    // @step handler
 ++cnt[pkt.col]; 
    // @step end
  }
};
struct TransposePlace {
  __host__ __device__ static constexpr uint32_t sends_from(uint32_t) { return 0; }
  uint32_t N, R, me;
  const uint32_t* offsets;
  const uint32_t* cols;
  const uint32_t* toff;     // my columns' offsets in my slice
  uint32_t* wrk;            // my columns
  uint32_t* trows;          // my slice
  uint32_t y, k;
  __device__ void main_step(RtTm& rt) {
    // @step main
    while (y < R) {
      while (k < offsets[y + 1]) {
        uint32_t c = cols[k];
        if (!rt.send(0, tm_pkt_t{y * N + me, c / N}, c % N)) return;
        ++k;
      }
      ++y;
    }
    rt.done(0);
  
    // @step end
  }
  __device__ void process(RtTm&, uint32_t, tm_pkt_t pkt, uint32_t) {
    // @step handler
 trows[toff[pkt.col] + wrk[pkt.col]++] = pkt.row; 
    // @step end
  }
};

// ---- kernels -----------------------------------------------------------------
__device__ __forceinline__ void stamp(const Launch& L, int which) {
  if (threadIdx.x == 0) reinterpret_cast<uint64_t*>(L.time_addr)[2 * blockIdx.x + which] = fgc::gtimer();
}

__global__ void k_hs(const Launch* __restrict__ Lp, uint32_t* counts, uint32_t lg, uint32_t M) {
  extern __shared__ __align__(16) uint8_t lmem[];
  const Launch& L = *Lp;
  uint32_t me = blockIdx.x * blockDim.x + threadIdx.x;
  __syncthreads();
  stamp(L, 0);
  RtHs rt(&L.rt, me, lmem, L.watch);
  Histogram app{lg, L.rt.num_actors << lg, M, 0, counts + ((uint64_t)me << lg)};
  rt.run(app);
  __threadfence();
  __syncthreads();
  stamp(L, 1);
}

__global__ void k_ig(const Launch* __restrict__ Lp, const uint32_t* table, uint32_t* tgt, uint32_t lg, uint32_t M) {
  extern __shared__ __align__(16) uint8_t lmem[];
  const Launch& L = *Lp;
  uint32_t me = blockIdx.x * blockDim.x + threadIdx.x;
  __syncthreads();
  stamp(L, 0);
  RtIg rt(&L.rt, me, lmem, L.watch);
  IndexGather app{lg, L.rt.num_actors << lg, M, 0, table + ((uint64_t)me << lg), tgt + (uint64_t)me * M};
  rt.run(app);
  __threadfence();
  __syncthreads();
  stamp(L, 1);
}

__global__ void k_rp(const Launch* __restrict__ Lp, uint32_t* target, uint32_t R) {
  extern __shared__ __align__(16) uint8_t lmem[];
  const Launch& L = *Lp;
  uint32_t me = blockIdx.x * blockDim.x + threadIdx.x;
  uint32_t N = L.rt.num_actors;
  __syncthreads();
  stamp(L, 0);
  RtRp rt(&L.rt, me, lmem, L.watch);
  RandPerm app{N, R, me, 2 * N * R, target + (uint64_t)me * 2 * R, 0, 0, 0};
  rt.run(app);
  __threadfence();
  __syncthreads();
  stamp(L, 1);
}

__global__ void k_ps(const Launch* __restrict__ Lp, const uint32_t* offsets, const uint32_t* cols,
                     uint32_t* rank, uint32_t* acc, uint32_t R, uint32_t iters) {
  extern __shared__ __align__(16) uint8_t lmem[];
  const Launch& L = *Lp;
  uint32_t me = blockIdx.x * blockDim.x + threadIdx.x;
  uint32_t N = L.rt.num_actors;
  __syncthreads();
  stamp(L, 0);
  const uint32_t* my_off = offsets + (uint64_t)me * R;
  uint32_t* my_rank = rank + (uint64_t)me * R;
  uint32_t* my_acc  = acc + (uint64_t)me * R;
  RtPs rt(&L.rt, me, lmem, L.watch);
  for (uint32_t it = 0; it < iters; ++it) {
    if (it != 0) rt.next_epoch();
    PageRankPush app{N, R, my_off, cols, my_rank, my_acc, 0, my_off[0]};
    rt.run(app);
    if (rt.aborted()) break;
    for (uint32_t y = 0; y < R; ++y) { my_rank[y] = ps_update(my_acc[y]); my_acc[y] = 0; }
  }
  __threadfence();
  __syncthreads();
  stamp(L, 1);
}

__global__ void k_pl(const Launch* __restrict__ Lp, const uint32_t* offsets, const uint32_t* cols,
                     float* rank, float* acc, uint32_t R, uint32_t iters) {
  extern __shared__ __align__(16) uint8_t lmem[];
  const Launch& L = *Lp;
  uint32_t me = blockIdx.x * blockDim.x + threadIdx.x;
  uint32_t N = L.rt.num_actors;
  const float base = (1.0f - PL_DAMPING) / (float)((uint64_t)N * R);
  __syncthreads();
  stamp(L, 0);
  const uint32_t* my_off = offsets + (uint64_t)me * R;
  float* my_rank = rank + (uint64_t)me * R;
  float* my_acc  = acc + (uint64_t)me * R;
  RtPl rt(&L.rt, me, lmem, L.watch);
  for (uint32_t it = 0; it < iters; ++it) {
    if (it != 0) rt.next_epoch();
    PageRankPull app{N, R, my_off, cols, my_rank, my_acc, 0, my_off[0]};
    rt.run(app);
    if (rt.aborted()) break;
    for (uint32_t y = 0; y < R; ++y) { my_rank[y] = base + PL_DAMPING * my_acc[y]; my_acc[y] = 0.0f; }
  }
  __threadfence();
  __syncthreads();
  stamp(L, 1);
}

__global__ void k_ts(const Launch* __restrict__ Lp, const uint32_t* toff, const uint32_t* trows, uint32_t* rowcnt,
                     uint32_t* rowsum, uint32_t* level, uint32_t* match, uint32_t* work, uint32_t R) {
  extern __shared__ __align__(16) uint8_t lmem[];
  const Launch& L = *Lp;
  uint32_t me = blockIdx.x * blockDim.x + threadIdx.x;
  uint32_t N = L.rt.num_actors;
  const uint64_t n = (uint64_t)N * R, mine = (uint64_t)me * R;
  uint32_t* rowq = work + mine;
  __syncthreads();
  stamp(L, 0);
  uint32_t rowlast = 0;
  for (uint32_t y = 0; y < R; ++y) if (rowcnt[mine + y] == 1) rowq[rowlast++] = y;
  RtTs rt(&L.rt, me, lmem, L.watch);
  TopoSort app{N, R, me, toff + mine, trows, rowcnt + mine, rowsum + mine, level + mine, match + mine,
               rowq, work + n + mine, work + 2 * n + mine, 0, rowlast, 0, 0, 0, 0, 0, 0, 0};
  rt.run(app);
  __threadfence();
  __syncthreads();
  stamp(L, 1);
}

// Global barrier over all CTAs (Vortex gbarrier): bar[step] counts the CTAs that arrived. Thread 0 spins and hands the
// level's sum and the watchdog's abort flag to its CTA, so that every thread takes the same branch.
__global__ void k_bf(const Launch* __restrict__ Lp, const uint32_t* offsets, const uint32_t* cols, uint32_t* pred,
                     uint32_t* visited, uint32_t* queue, uint32_t* level, uint32_t* bar, uint32_t R, uint32_t max_levels) {
  extern __shared__ __align__(16) uint8_t lmem[];
  __shared__ uint32_t sh[2];
  const Launch& L = *Lp;
  uint32_t me = blockIdx.x * blockDim.x + threadIdx.x;
  uint32_t N = L.rt.num_actors;
  const uint64_t n = (uint64_t)N * R, mine = (uint64_t)me * R;
  __syncthreads();
  stamp(L, 0);
  const uint32_t* my_off = offsets + mine;
  uint32_t* my_pred = pred + mine;
  uint32_t* my_vis  = visited + (uint64_t)me * ((R + 31) / 32);
  uint32_t* q1 = queue + mine;
  uint32_t* q2 = queue + n + mine;
  uint32_t qc = 0;
  const uint32_t root = 0;
  if (root % N == me) {
    uint32_t r = root / N;
    my_pred[r] = root;
    my_vis[r >> 5] |= 1u << (r & 31);
    q1[0] = r;
    qc = 1;
  }
  RtBf rt(&L.rt, me, lmem, L.watch);
  for (uint32_t lvl = 0; lvl < max_levels; ++lvl) {
    if (lvl != 0) rt.next_epoch();
    Bfs app{N, my_off, cols, my_pred, my_vis, q1, qc, q2, 0, 0, UINT32_MAX};
    rt.run(app);
    if (app.q2c != 0) atomicAdd(&level[lvl], app.q2c);
    __threadfence();
    __syncthreads();
    if (threadIdx.x == 0) {
      atomicAdd(&bar[lvl], 1u);
      while (fgc::ld_acq(&bar[lvl]) < gridDim.x && !fgc::ld_rlx(L.watch.abort)) {}
      sh[0] = fgc::ld_rlx(&level[lvl]);
      sh[1] = fgc::ld_rlx(L.watch.abort);
    }
    __syncthreads();
    if (sh[0] == 0 || sh[1]) break;
    uint32_t* t = q1;
    q1 = q2;
    q2 = t;
    qc = app.q2c;
  }
  __threadfence();
  __syncthreads();
  stamp(L, 1);
}

__global__ void k_pm(const Launch* __restrict__ Lp, const uint32_t* offsets, uint32_t* cols, const uint32_t* cperm, uint32_t R) {
  extern __shared__ __align__(16) uint8_t lmem[];
  const Launch& L = *Lp;
  uint32_t me = blockIdx.x * blockDim.x + threadIdx.x;
  uint32_t N = L.rt.num_actors;
  __syncthreads();
  stamp(L, 0);
  const uint32_t* my_off = offsets + (uint64_t)me * R;
  RtPm rt(&L.rt, me, lmem, L.watch);
  PermuteColumns app{N, my_off[R], my_off[0], cols, cperm + (uint64_t)me * R};
  rt.run(app);
  __threadfence();
  __syncthreads();
  stamp(L, 1);
}

__global__ void k_tm(const Launch* __restrict__ Lp, const uint32_t* offsets, const uint32_t* cols, uint32_t* cnt,
                     uint32_t* toff, uint32_t* wrk, const uint32_t* tbase, uint32_t* trows, uint32_t R) {
  extern __shared__ __align__(16) uint8_t lmem[];
  const Launch& L = *Lp;
  uint32_t me = blockIdx.x * blockDim.x + threadIdx.x;
  uint32_t N = L.rt.num_actors;
  __syncthreads();
  stamp(L, 0);
  const uint32_t* my_off = offsets + (uint64_t)me * R;
  uint32_t* my_cnt  = cnt + (uint64_t)me * R;
  uint32_t* my_toff = toff + (uint64_t)me * (R + 1);
  RtTm rt(&L.rt, me, lmem, L.watch);
  TransposeCount count{N, R, my_off, cols, my_cnt, 0, my_off[0]};
  rt.run(count);
  my_toff[0] = 0;
  for (uint32_t y = 0; y < R; ++y) my_toff[y + 1] = my_toff[y] + my_cnt[y];
  rt.next_epoch();
  TransposePlace place{N, R, me, my_off, cols, my_toff, wrk + (uint64_t)me * R, trows + tbase[me], 0, my_off[0]};
  rt.run(place);
  __threadfence();
  __syncthreads();
  stamp(L, 1);
}

// Bale's generate_toposort_input (as fgc_ts/main.cpp): upper triangular, full diagonal, rows and
// columns randomly permuted. Returns each row's column ids.
static std::vector<std::vector<uint32_t>> toposort_input(uint32_t n, double nz, uint64_t seed) {
  double p = n > 1 ? 2.0 * nz / (n - 1) : 0.0;
  if (p > 1.0) p = 1.0;
  std::mt19937_64 rng(seed);
  std::uniform_real_distribution<double> u(0.0, 1.0);
  std::vector<uint32_t> rp(n), cp(n);
  std::iota(rp.begin(), rp.end(), 0u);
  std::iota(cp.begin(), cp.end(), 0u);
  std::shuffle(rp.begin(), rp.end(), rng);
  std::shuffle(cp.begin(), cp.end(), rng);
  std::vector<std::vector<uint32_t>> m(n);
  const double lq = p > 0.0 && p < 1.0 ? std::log(1.0 - p) : 0.0;
  for (uint32_t i = 0; i < n; ++i) {
    m[rp[i]].push_back(cp[i]);
    if (p <= 0.0) continue;
    int64_t j = i;
    for (;;) {
      j += 1 + (p >= 1.0 ? 0 : (int64_t)std::floor(std::log(1.0 - u(rng)) / lq));
      if (j >= (int64_t)n) break;
      m[rp[i]].push_back(cp[(uint32_t)j]);
    }
  }
  return m;
}

// ---- host: buffers (mirrors fgc_host.h alloc_runtime) ----------------------------
struct Buf { void* p; size_t n; int fill; };
static std::vector<Buf> g_bufs;
static uint64_t dalloc(size_t n, int fill = 0) {
  void* p = nullptr;
  CK(cudaMalloc(&p, std::max<size_t>(n, 16)));
  g_bufs.push_back({p, std::max<size_t>(n, 16), fill});
  return (uint64_t)p;
}
static void reset_all() { for (auto& b : g_bufs) CK(cudaMemset(b.p, b.fill, b.n)); }
static uint32_t lg2(uint64_t x) { uint32_t l = 0; while ((1ull << l) < x) ++l; return l; }

template <typename T>
static void alloc_runtime(fgc_rt_args_t* rt, uint32_t ctas, uint32_t block, uint32_t num_mb, uint32_t lgcap,
                          uint32_t R, uint32_t K, uint32_t epochs, const uint32_t* mb_min_lgcap = nullptr) {
  const uint32_t N = ctas * block;
  const uint32_t warps = block / 32;
  memset(rt, 0, sizeof(*rt));
  rt->num_actors = N; rt->recv_batch = R; rt->term_period = K;
  rt->ring_sets = epochs > 1 ? 2 : 1;
  rt->topo = FGC_TOPO; rt->sender = FGC_SENDER; rt->term = FGC_TERM;
  rt->lg_threads = 5;
  rt->lg_block = lg2(block);
  const uint32_t lg_prod  = FGC_SENDER == FGC_SENDER_WARP ? rt->lg_threads : FGC_SENDER == FGC_SENDER_CTA ? rt->lg_block : 0;
  uint32_t lg_group = FGC_TOPO == FGC_TOPO_MPSC_WARP ? rt->lg_threads : FGC_TOPO == FGC_TOPO_MPSC_CTA ? rt->lg_block : 0;
#ifdef FGC_EXP
  if (FGC_TOPO == FGC_TOPO_MPSC_WARP && getenv("FGC_LG_GROUP")) {
    lg_group = atoi(getenv("FGC_LG_GROUP"));
    rt->pad2 = lg_group + 1;
  }
#endif
  const uint64_t queues   = FGC_TOPO == FGC_TOPO_SPSC ? (uint64_t)N * (N >> lg_prod) : (uint64_t)(N >> lg_group);
  const uint32_t lg_send  = FGC_TOPO == FGC_TOPO_SPSC ? lg2(N >> lg_prod) : 0;
  const uint32_t lg_queue = (lgcap > lg_send ? lgcap - lg_send : 0) + lg_group;
  rt->term_addr = dalloc((uint64_t)epochs * num_mb * sizeof(fgc_term_t));
  for (uint32_t set = 0; set < rt->ring_sets; ++set) {
    for (uint32_t mb = 0; mb < num_mb; ++mb) {
      auto& q = rt->mb[mb + num_mb * set];
      // as fgc_host.h: a per-actor floor an app needs for deadlock freedom (a group's queue holds the group's)
      q.lgcap = mb_min_lgcap ? std::max(lg_queue, mb_min_lgcap[mb] + lg_group) : lg_queue;
      q.slots = dalloc((queues << q.lgcap) * sizeof(Slot<T>));
      q.tail  = dalloc(queues * sizeof(uint32_t));
      q.heads = FGC_TOPO == FGC_TOPO_SPSC ? dalloc(queues * sizeof(uint32_t)) : 0;
    }
  }
  auto align8 = [](uint32_t x) { return (x + 7) & ~7u; };
  uint32_t off = 0;
  rt->lm_xchg = off;  off += warps * 2 * sizeof(uint32_t);
  rt->lm_vote = off;  off += 4 * sizeof(uint32_t);
  rt->lm_claim = off;
  if (FGC_SENDER == FGC_SENDER_CTA) off += 3 * 2 * block * sizeof(uint32_t);
  rt->lm_term = off;
  if (FGC_TERM == FGC_TERM_T2) off += 2 * num_mb * 2 * sizeof(uint32_t);
  rt->lm_gbytes = 0;
  if (lg_group != 0 || (FGC_TOPO == FGC_TOPO_MPSC_WARP)) {
    const uint32_t G = 1u << lg_group;
    const uint32_t S = std::min<uint32_t>(G, FGC_STAGE);
    rt->lm_gbytes = align8(4 * sizeof(uint32_t) + G * sizeof(uint32_t) + S * sizeof(Staged<T>));
  }
  for (uint32_t mb = 0; mb < num_mb; ++mb) {
    off = align8(off);
    rt->lm_stage[mb] = off;
    if (lg_group != 0 || (FGC_TOPO == FGC_TOPO_MPSC_WARP)) off += (block >> lg_group) * rt->lm_gbytes;
  }
  rt->lmem_size = std::max<uint32_t>(align8(off), 16);
}

static const char* design_name() {
  static char s[16];
  snprintf(s, sizeof s, "o%ds%de%d", FGC_TOPO, FGC_SENDER, FGC_TERM);
  return s;
}

static int run_one(std::string app, uint32_t ctas, uint32_t block, uint32_t size, uint32_t reps, double timeout_s,
                   uint32_t ring_slots, uint32_t R, uint32_t K) {
  const uint32_t N = ctas * block, lgcap = lg2(ring_slots), lgL = 4;  // L = 16
  char machine[64];
  snprintf(machine, sizeof machine, "%ux%ux32", ctas, block / 32);

  Launch hL{};
  uint64_t time_d = dalloc((size_t)ctas * 2 * sizeof(uint64_t));
  uint32_t* abort_d = (uint32_t*)dalloc(4);
  hL.time_addr = time_d;
  hL.watch.abort = abort_d;
#ifdef FGC_STEPS
  uint64_t steps_d = dalloc(fgc::ST_COUNT * sizeof(uint64_t));
  hL.watch.steps = (unsigned long long*)steps_d;
#endif
#ifdef FGC_EXP
  const size_t stuck_words = (size_t)N * FGC_MAX_MB * (12 + 2 * FGC_OUT);
  uint32_t* stuck_d = (uint32_t*)dalloc(stuck_words * 4);
  hL.watch.stuck = stuck_d;
#endif
  uint64_t app_a = 0, app_b = 0;  // app buffers
  const void* kfn = nullptr;
  // graph apps (ps, pl, ts): device inputs live outside g_bufs; the ones a kernel modifies are re-uploaded each rep
  std::vector<void*> inputs;
  auto upload = [&](const void* h, size_t bytes) {
    void* d = nullptr;
    CK(cudaMalloc(&d, std::max<size_t>(bytes, 16)));
    if (bytes) CK(cudaMemcpy(d, h, bytes, cudaMemcpyHostToDevice));
    inputs.push_back(d);
    return d;
  };
  const uint32_t iters = getenv("FGC_ITERS") ? atoi(getenv("FGC_ITERS")) : 3;
  const double nz = getenv("FGC_NZ") ? atof(getenv("FGC_NZ")) : (app == "ts" ? 4.0 : 8.0);
  const uint32_t gn = N * size;  // graph rows (graph apps: size = rows per actor)
  uint32_t *d_off = nullptr, *d_cols = nullptr, *d_u32 = nullptr, *d_rowcnt = nullptr, *d_rowsum = nullptr;
  float* d_f32 = nullptr;
  uint64_t d_level = 0, d_match = 0;
  fgc::Csr g;
  std::vector<uint32_t> ref_u32, rank_u32, rowcnt_h, rowsum_h, ref_level, ref_match;
  std::vector<float> rank_f32;
  std::vector<double> ref_f64;
  uint64_t nnz = 0;
  uint32_t *d_tbase = nullptr;
  uint64_t d_pred = 0, d_visited = 0, d_queue = 0, d_lvl = 0, d_bar = 0, d_cnt = 0, d_toff = 0, d_wrk = 0, d_trows = 0;
  std::vector<uint32_t> cols_h, cperm_h, tbase_h;
  std::vector<std::vector<uint32_t>> ref_cols;  // tm: each column's rows, by the column's storage index
  if (app == "hs") {
    app_a = dalloc((uint64_t)N * 16 * 4);
    alloc_runtime<uint32_t>(&hL.rt, ctas, block, 1, lgcap, R, K, 1);
    kfn = (const void*)k_hs;
  } else if (app == "ig") {
    app_b = dalloc((uint64_t)N * size * 4);
    alloc_runtime<ig_pkt_t>(&hL.rt, ctas, block, 2, lgcap, R, K, 1);
    kfn = (const void*)k_ig;
  } else if (app == "rp") {
    app_a = dalloc((uint64_t)N * 2 * size * 4, 0xFF);
    // the REPLY ring holds every dart an actor can have in flight (fgc_rp/main.cpp)
    const uint32_t min_lgcap[2] = {0, lg2(size)};
    alloc_runtime<rp_pkt_t>(&hL.rt, ctas, block, 2, lgcap, R, K, 1, min_lgcap);
    kfn = (const void*)k_rp;
  } else if (app == "ps" || app == "pl") {
    g = fgc::erdos_renyi(N, size, nz, 12345);
    nnz = g.cols.size();
    d_off  = (uint32_t*)upload(g.offsets.data(), g.offsets.size() * 4);
    d_cols = (uint32_t*)upload(g.cols.data(), nnz * 4);
    if (app == "ps") {
      ref_u32.assign(gn, (uint32_t)PS_ONE);
      std::vector<uint32_t> sum(gn);
      for (uint32_t it = 0; it < iters; ++it) {
        std::fill(sum.begin(), sum.end(), 0u);
        for (uint32_t s = 0; s < gn; ++s) {
          uint32_t deg = g.offsets[s + 1] - g.offsets[s];
          for (uint32_t k = g.offsets[s]; k < g.offsets[s + 1]; ++k) sum[g.storage(g.cols[k])] += ref_u32[s] / deg;
        }
        for (uint32_t s = 0; s < gn; ++s) ref_u32[s] = ps_update(sum[s]);
      }
      rank_u32.assign(gn, (uint32_t)PS_ONE);
      d_u32 = (uint32_t*)upload(rank_u32.data(), gn * 4);
      app_a = dalloc((uint64_t)gn * 4);  // acc
      alloc_runtime<ps_pkt_t>(&hL.rt, ctas, block, 1, lgcap, R, K, iters);
      kfn = (const void*)k_ps;
    } else {
      ref_f64.assign(gn, 1.0 / gn);
      std::vector<double> sum(gn);
      for (uint32_t it = 0; it < iters; ++it) {
        for (uint32_t s = 0; s < gn; ++s) {
          double acc = 0.0;
          for (uint32_t k = g.offsets[s]; k < g.offsets[s + 1]; ++k) {
            uint32_t c = g.storage(g.cols[k]);
            acc += ref_f64[c] / (double)(g.offsets[c + 1] - g.offsets[c]);
          }
          sum[s] = (1.0 - PL_DAMPING) / gn + PL_DAMPING * acc;
        }
        ref_f64.swap(sum);
      }
      rank_f32.assign(2 * (size_t)gn, 1.0f / gn);
      d_f32 = (float*)upload(rank_f32.data(), rank_f32.size() * 4);
      app_a = dalloc((uint64_t)gn * 4);  // acc
      alloc_runtime<pl_pkt_t>(&hL.rt, ctas, block, 2, lgcap, R, K, iters);
      kfn = (const void*)k_pl;
    }
  } else if (app == "ts") {
    auto st = [&](uint32_t x) { return (x % N) * size + x / N; };
    const auto m = toposort_input(gn, nz, 12345);
    std::vector<std::vector<uint32_t>> colrows(gn);
    rowcnt_h.assign(gn, 0); rowsum_h.assign(gn, 0);
    for (uint32_t r = 0; r < gn; ++r) {
      rowcnt_h[st(r)] = (uint32_t)m[r].size();
      for (uint32_t c : m[r]) { rowsum_h[st(r)] += c; colrows[c].push_back(r); }
    }
    std::vector<uint32_t> toff((size_t)gn + 1, 0), trows;
    for (uint32_t c = 0; c < gn; ++c) toff[st(c) + 1] = (uint32_t)colrows[c].size();
    for (uint32_t i = 0; i < gn; ++i) toff[i + 1] += toff[i];
    trows.resize(toff[gn]);
    for (uint32_t c = 0; c < gn; ++c) std::copy(colrows[c].begin(), colrows[c].end(), trows.begin() + toff[st(c)]);
    nnz = trows.size();
    // sequential reference: matches and levels do not depend on the order ready rows are taken
    ref_level.assign(gn, 0); ref_match.assign(gn, UINT32_MAX);
    {
      std::vector<uint32_t> cnt = rowcnt_h, sum = rowsum_h, ready;
      for (uint32_t s = 0; s < gn; ++s) if (cnt[s] == 1) ready.push_back(s);
      for (size_t i = 0; i < ready.size(); ++i) {
        uint32_t s = ready[i], c = sum[s], lvl = ref_level[s];
        ref_match[s] = c;
        for (uint32_t r : colrows[c]) {
          uint32_t rs = st(r);
          sum[rs] -= c;
          ref_level[rs] = std::max(ref_level[rs], lvl + 1);
          if (--cnt[rs] == 1) ready.push_back(rs);
        }
      }
    }
    d_off      = (uint32_t*)upload(toff.data(), toff.size() * 4);
    d_cols     = (uint32_t*)upload(trows.data(), nnz * 4);
    d_rowcnt   = (uint32_t*)upload(rowcnt_h.data(), gn * 4);
    d_rowsum   = (uint32_t*)upload(rowsum_h.data(), gn * 4);
    d_level    = dalloc((uint64_t)gn * 4);
    d_match    = dalloc((uint64_t)gn * 4);
    app_a      = dalloc((uint64_t)gn * 3 * 4);  // row queue, column queue, column levels
    alloc_runtime<ts_pkt_t>(&hL.rt, ctas, block, 1, lgcap, R, K, 1);
    kfn = (const void*)k_ts;
  } else if (app == "bf") {
    g = fgc::erdos_renyi(N, size, nz, 12345);
    nnz = g.cols.size();
    d_off  = (uint32_t*)upload(g.offsets.data(), g.offsets.size() * 4);
    d_cols = (uint32_t*)upload(g.cols.data(), nnz * 4);
    ref_level.assign(gn, UINT32_MAX);  // host levels, by global vertex id
    std::vector<uint32_t> fifo{0};
    ref_level[0] = 0;
    for (size_t i = 0; i < fifo.size(); ++i) {
      uint32_t u = fifo[i];
      for (uint32_t k = g.offsets[g.storage(u)]; k < g.offsets[g.storage(u) + 1]; ++k) {
        uint32_t c = g.cols[k];
        if (ref_level[c] == UINT32_MAX) { ref_level[c] = ref_level[u] + 1; fifo.push_back(c); }
      }
    }
    const uint32_t max_levels = gn + 1;
    d_pred    = dalloc((uint64_t)gn * 4, 0xFF);
    d_visited = dalloc((uint64_t)N * ((size + 31) / 32) * 4);
    d_queue   = dalloc((uint64_t)gn * 2 * 4);
    d_lvl     = dalloc((uint64_t)max_levels * 4);
    d_bar     = dalloc((uint64_t)max_levels * 4);
    alloc_runtime<bf_pkt_t>(&hL.rt, ctas, block, 1, lgcap, R, K, max_levels);
    kfn = (const void*)k_bf;
  } else if (app == "pm") {
    // as fgc_pm/main.cpp: the matrix with its rows already permuted, columns still to be relabeled
    const fgc::Csr a = fgc::erdos_renyi_directed(N, size, nz, 12345);
    std::mt19937_64 rng(54321);
    std::vector<uint32_t> rperm(gn), cperm(gn);
    std::iota(rperm.begin(), rperm.end(), 0u);
    std::iota(cperm.begin(), cperm.end(), 0u);
    std::shuffle(rperm.begin(), rperm.end(), rng);
    std::shuffle(cperm.begin(), cperm.end(), rng);
    g = fgc::Csr{N, size, std::vector<uint32_t>((size_t)gn + 1, 0), {}};
    std::vector<uint32_t> src(gn);
    for (uint32_t r = 0; r < gn; ++r) {
      uint32_t s = g.storage(rperm[r]);
      src[s] = a.storage(r);
      g.offsets[s + 1] = a.offsets[a.storage(r) + 1] - a.offsets[a.storage(r)];
    }
    for (uint32_t s = 0; s < gn; ++s) g.offsets[s + 1] += g.offsets[s];
    g.cols.resize(g.offsets[gn]);
    for (uint32_t s = 0; s < gn; ++s)
      std::copy(a.cols.begin() + a.offsets[src[s]], a.cols.begin() + a.offsets[src[s] + 1], g.cols.begin() + g.offsets[s]);
    nnz = g.cols.size();
    cperm_h = cperm;
    std::vector<uint32_t> cperm_st(gn);
    for (uint32_t c = 0; c < gn; ++c) cperm_st[g.storage(c)] = cperm[c];
    cols_h = g.cols;
    d_off  = (uint32_t*)upload(g.offsets.data(), g.offsets.size() * 4);
    d_cols = (uint32_t*)upload(g.cols.data(), nnz * 4);
    d_u32  = (uint32_t*)upload(cperm_st.data(), gn * 4);
    alloc_runtime<pm_pkt_t>(&hL.rt, ctas, block, 2, lgcap, R, K, 1);
    kfn = (const void*)k_pm;
  } else if (app == "tm") {
    g = fgc::erdos_renyi_directed(N, size, nz, 12345);
    nnz = g.cols.size();
    ref_cols.assign(gn, {});
    for (uint32_t s = 0; s < gn; ++s) {
      uint32_t r = (s / size) + (s % size) * N;  // storage index -> global row
      for (uint32_t k = g.offsets[s]; k < g.offsets[s + 1]; ++k) ref_cols[g.storage(g.cols[k])].push_back(r);
    }
    tbase_h.assign(N, 0);
    for (uint32_t a = 0, sum = 0; a < N; ++a) {
      tbase_h[a] = sum;
      for (uint32_t i = 0; i < size; ++i) sum += (uint32_t)ref_cols[(uint64_t)a * size + i].size();
    }
    for (auto& v : ref_cols) std::sort(v.begin(), v.end());
    d_off   = (uint32_t*)upload(g.offsets.data(), g.offsets.size() * 4);
    d_cols  = (uint32_t*)upload(g.cols.data(), nnz * 4);
    d_tbase = (uint32_t*)upload(tbase_h.data(), N * 4);
    d_cnt   = dalloc((uint64_t)gn * 4);
    d_toff  = dalloc((uint64_t)N * (size + 1) * 4);
    d_wrk   = dalloc((uint64_t)gn * 4);
    d_trows = dalloc(nnz * 4);
    alloc_runtime<tm_pkt_t>(&hL.rt, ctas, block, 1, lgcap, R, K, 2);
    kfn = (const void*)k_tm;
  } else { fprintf(stderr, "unknown app\n"); return 1; }
  auto cleanup = [&]() {
    for (auto& b : g_bufs) CK(cudaFree(b.p));
    g_bufs.clear();
    for (void* d : inputs) CK(cudaFree(d));
  };
  auto reload = [&]() {  // inputs that the kernels modify
    if (app == "pm") CK(cudaMemcpy(d_cols, cols_h.data(), cols_h.size() * 4, cudaMemcpyHostToDevice));
    if (app == "ps") CK(cudaMemcpy(d_u32, rank_u32.data(), rank_u32.size() * 4, cudaMemcpyHostToDevice));
    if (app == "pl") CK(cudaMemcpy(d_f32, rank_f32.data(), rank_f32.size() * 4, cudaMemcpyHostToDevice));
    if (app == "ts") {
      CK(cudaMemcpy(d_rowcnt, rowcnt_h.data(), rowcnt_h.size() * 4, cudaMemcpyHostToDevice));
      CK(cudaMemcpy(d_rowsum, rowsum_h.data(), rowsum_h.size() * 4, cudaMemcpyHostToDevice));
    }
  };
  // ig's table is input, not reset to zero: allocate outside g_bufs
  uint32_t* table_d = nullptr;
  if (app == "ig") {
    std::vector<uint32_t> t((uint64_t)N * 16);
    for (uint64_t g = 0; g < t.size(); ++g) t[g] = table_value((uint32_t)g);
    CK(cudaMalloc(&table_d, t.size() * 4));
    CK(cudaMemcpy(table_d, t.data(), t.size() * 4, cudaMemcpyHostToDevice));
  }

  const uint32_t lmem = hL.rt.lmem_size;
  CK(cudaFuncSetAttribute(kfn, cudaFuncAttributeMaxDynamicSharedMemorySize, lmem));
  int occ = 0, sms = 0, dev = 0;
  CK(cudaOccupancyMaxActiveBlocksPerMultiprocessor(&occ, kfn, block, lmem));
  CK(cudaDeviceGetAttribute(&sms, cudaDevAttrMultiProcessorCount, dev));
  if (getenv("FGC_OCC")) {
    cudaFuncAttributes fa{};
    CK(cudaFuncGetAttributes(&fa, kfn));
    fprintf(stderr, "occ %s %s N=%u: regs/thread=%d static_smem=%zu dyn_smem=%u local=%zu -> %d CTAs/SM x %d SMs = %llu (need %u)\n",
            design_name(), app.c_str(), N, fa.numRegs, fa.sharedSizeBytes, lmem, fa.localSizeBytes, occ, sms, (unsigned long long)occ * sms, ctas);
  }
  if ((uint64_t)occ * sms < ctas) {
    printf("%s,%s,%s,%u,%u,0,NOT_CORESIDENT,0\n", design_name(), app.c_str(), machine, N, size);
    cleanup();
    return 0;
  }
  Launch* L_d = nullptr;
  CK(cudaMalloc(&L_d, sizeof(Launch)));

  int timed_out = 0;
  std::vector<uint64_t> h_time((size_t)ctas * 2);
  for (uint32_t rep = 0; rep < reps; ++rep) {
    reset_all();
    reload();
    hL.watch.deadline = (uint64_t)(timeout_s * 1e9);
    CK(cudaMemcpy(L_d, &hL, sizeof(Launch), cudaMemcpyHostToDevice));
    CK(cudaDeviceSynchronize());
    if (app == "hs") k_hs<<<ctas, block, lmem>>>(L_d, (uint32_t*)app_a, lgL, size);
    else if (app == "ig") k_ig<<<ctas, block, lmem>>>(L_d, table_d, (uint32_t*)app_b, lgL, size);
    else if (app == "rp") k_rp<<<ctas, block, lmem>>>(L_d, (uint32_t*)app_a, size);
    else if (app == "ps") k_ps<<<ctas, block, lmem>>>(L_d, d_off, d_cols, d_u32, (uint32_t*)app_a, size, iters);
    else if (app == "pl") k_pl<<<ctas, block, lmem>>>(L_d, d_off, d_cols, d_f32, (float*)app_a, size, iters);
    else if (app == "bf") k_bf<<<ctas, block, lmem>>>(L_d, d_off, d_cols, (uint32_t*)d_pred, (uint32_t*)d_visited,
                                                     (uint32_t*)d_queue, (uint32_t*)d_lvl, (uint32_t*)d_bar, size, gn + 1);
    else if (app == "pm") k_pm<<<ctas, block, lmem>>>(L_d, d_off, d_cols, d_u32, size);
    else if (app == "tm") k_tm<<<ctas, block, lmem>>>(L_d, d_off, d_cols, (uint32_t*)d_cnt, (uint32_t*)d_toff, (uint32_t*)d_wrk,
                                                     d_tbase, (uint32_t*)d_trows, size);
    else k_ts<<<ctas, block, lmem>>>(L_d, d_off, d_cols, d_rowcnt, d_rowsum, (uint32_t*)d_level, (uint32_t*)d_match,
                                     (uint32_t*)app_a, size);
    CK(cudaGetLastError());
    CK(cudaDeviceSynchronize());
    uint32_t ab = 0;
    CK(cudaMemcpy(&ab, abort_d, 4, cudaMemcpyDeviceToHost));
    CK(cudaMemcpy(h_time.data(), (void*)time_d, h_time.size() * 8, cudaMemcpyDeviceToHost));
    uint64_t st = UINT64_MAX, en = 0;
    for (uint32_t c = 0; c < ctas; ++c) { st = std::min(st, h_time[2 * c]); en = std::max(en, h_time[2 * c + 1]); }
    uint64_t ns = en - st;
    // check
    uint64_t errors = 0;
    if (!ab) {
      if (app == "hs") {
        std::vector<uint32_t> got((uint64_t)N * 16), ref((uint64_t)N * 16, 0);
        CK(cudaMemcpy(got.data(), (void*)app_a, got.size() * 4, cudaMemcpyDeviceToHost));
        for (uint32_t a = 0; a < N; ++a) for (uint32_t i = 0; i < size; ++i) ++ref[hash_key(a, i, N << lgL)];
        for (size_t g = 0; g < ref.size(); ++g) errors += got[g] != ref[g];
      } else if (app == "ig") {
        std::vector<uint32_t> got((uint64_t)N * size);
        CK(cudaMemcpy(got.data(), (void*)app_b, got.size() * 4, cudaMemcpyDeviceToHost));
        for (uint32_t a = 0; a < N; ++a) for (uint32_t i = 0; i < size; ++i)
          errors += got[(uint64_t)a * size + i] != table_value(hash_key(a, i, N << lgL));
      } else if (app == "ps") {
        std::vector<uint32_t> got(gn);
        CK(cudaMemcpy(got.data(), d_u32, gn * 4, cudaMemcpyDeviceToHost));
        for (uint32_t s = 0; s < gn; ++s) {
          errors += got[s] != ref_u32[s];
          if (got[s] != ref_u32[s] && getenv("FGC_DEBUG") && errors <= 12)
            fprintf(stderr, "ps mismatch row %u (owner %u local %u): got %u ref %u deg %u\n", s, s / size, s % size, got[s], ref_u32[s],
                    g.offsets[s + 1] - g.offsets[s]);
        }
        if (errors && getenv("FGC_DEBUG")) fprintf(stderr, "ps: %llu of %u rows differ\n", (unsigned long long)errors, gn);
      } else if (app == "pl") {
        std::vector<float> got(gn);
        CK(cudaMemcpy(got.data(), d_f32, gn * 4, cudaMemcpyDeviceToHost));
        for (uint32_t s = 0; s < gn; ++s) errors += std::fabs(got[s] - ref_f64[s]) > 1e-3 * ref_f64[s] + 1e-9;
      } else if (app == "ts") {
        std::vector<uint32_t> lv(gn), mt(gn);
        CK(cudaMemcpy(lv.data(), (void*)d_level, gn * 4, cudaMemcpyDeviceToHost));
        CK(cudaMemcpy(mt.data(), (void*)d_match, gn * 4, cudaMemcpyDeviceToHost));
        for (uint32_t s = 0; s < gn; ++s) errors += lv[s] != ref_level[s] || mt[s] != ref_match[s];
      } else if (app == "bf") {
        // every reached vertex's parent is a neighbor one level closer to the root; others have none
        std::vector<uint32_t> pr(gn);
        CK(cudaMemcpy(pr.data(), (void*)d_pred, gn * 4, cudaMemcpyDeviceToHost));
        for (uint32_t v = 0; v < gn; ++v) {
          uint32_t sv = g.storage(v), p = pr[sv];
          bool ok;
          if (ref_level[v] == UINT32_MAX) ok = p == BF_UNVISITED;
          else if (v == 0) ok = p == 0;
          else ok = p < gn && ref_level[p] + 1 == ref_level[v]
                    && std::find(g.cols.begin() + g.offsets[sv], g.cols.begin() + g.offsets[sv + 1], p) != g.cols.begin() + g.offsets[sv + 1];
          errors += !ok;
        }
      } else if (app == "pm") {
        std::vector<uint32_t> got(nnz);
        CK(cudaMemcpy(got.data(), d_cols, nnz * 4, cudaMemcpyDeviceToHost));
        for (uint64_t k = 0; k < nnz; ++k) errors += got[k] != cperm_h[cols_h[k]];
      } else if (app == "tm") {
        std::vector<uint32_t> tr(nnz), to((uint64_t)N * (size + 1));
        CK(cudaMemcpy(tr.data(), (void*)d_trows, nnz * 4, cudaMemcpyDeviceToHost));
        CK(cudaMemcpy(to.data(), (void*)d_toff, to.size() * 4, cudaMemcpyDeviceToHost));
        for (uint32_t s = 0; s < gn; ++s) {
          uint32_t a = s / size, i = s % size;
          const uint32_t* t = to.data() + (uint64_t)a * (size + 1);
          std::vector<uint32_t> got;
          if (t[i + 1] >= t[i] && tbase_h[a] + (uint64_t)t[i + 1] <= nnz)
            got.assign(tr.begin() + tbase_h[a] + t[i], tr.begin() + tbase_h[a] + t[i + 1]);
          std::sort(got.begin(), got.end());
          errors += got != ref_cols[s];
        }
      } else if (app == "rp") {
        std::vector<uint32_t> got((uint64_t)N * 2 * size);
        CK(cudaMemcpy(got.data(), (void*)app_a, got.size() * 4, cudaMemcpyDeviceToHost));
        std::vector<uint8_t> seen((uint64_t)N * size, 0);
        uint64_t landed = 0;
        for (uint32_t v : got) {
          if (v == RP_EMPTY) continue;
          ++landed;
          if (v >= (uint64_t)N * size || seen[v]++) ++errors;
        }
        errors += landed != (uint64_t)N * size;
      }
    }
    printf("%s,%s,%s,%u,%u,%u,%s,%llu\n", design_name(), app.c_str(), machine, N, size, rep,
           ab ? "TIMEOUT" : (errors ? "FAIL" : "PASS"), (unsigned long long)ns);
#ifdef FGC_STEPS
    if (!ab && !errors) {  // cycles per step, summed over all threads: loop,main,claim,publish,recv,handler,term,done
      unsigned long long st_h[fgc::ST_COUNT];
      CK(cudaMemcpy(st_h, (void*)steps_d, sizeof st_h, cudaMemcpyDeviceToHost));
      printf("STEPS,%s,%s,%u,%u,%u", design_name(), app.c_str(), N, size, rep);
      for (int i = 0; i < fgc::ST_COUNT; ++i) printf(",%llu", st_h[i]);
      printf("\n");
    }
#endif
#ifdef FGC_EXP
    if (ab && getenv("FGC_DUMP")) {  // header: actors, mailbox slots, record words, lg_group, ring capacity of mailbox 0 and 1
      std::vector<uint32_t> s(stuck_words);
      CK(cudaMemcpy(s.data(), stuck_d, stuck_words * 4, cudaMemcpyDeviceToHost));
      const uint32_t lgg = getenv("FGC_LG_GROUP") && FGC_TOPO == FGC_TOPO_MPSC_WARP ? atoi(getenv("FGC_LG_GROUP"))
                         : FGC_TOPO == FGC_TOPO_MPSC_WARP ? 5 : FGC_TOPO == FGC_TOPO_MPSC_CTA ? hL.rt.lg_block : 0;
      const uint32_t hdr[6] = {N, FGC_MAX_MB, 12 + 2 * FGC_OUT, lgg, 1u << hL.rt.mb[0].lgcap, 1u << hL.rt.mb[1].lgcap};
      FILE* f = fopen(getenv("FGC_DUMP"), "wb");
      if (f) { fwrite(hdr, 4, 6, f); fwrite(s.data(), 4, s.size(), f); fclose(f); }
    }
#endif
    fflush(stdout);
    if (ab) timed_out = 1;
    if (ab || errors) break;
  }
  cleanup();
  if (table_d) CK(cudaFree(table_d));
  CK(cudaFree(L_d));
  return timed_out;
}

int main(int argc, char** argv) {
  if (argc < 7) { fprintf(stderr, "usage: %s app ctas block size[,size..] reps timeout_s [q R K]\n", argv[0]); return 1; }
  std::string app = argv[1];
  uint32_t ctas = atoi(argv[2]), block = atoi(argv[3]), reps = atoi(argv[5]);
  double timeout_s = atof(argv[6]);
  uint32_t ring_slots = argc > 7 ? atoi(argv[7]) : 32, R = argc > 8 ? atoi(argv[8]) : 8, K = argc > 9 ? atoi(argv[9]) : 16;
  std::string sizes = argv[4];
  size_t pos = 0;
  while (pos <= sizes.size()) {
    size_t c = sizes.find(',', pos);
    if (c == std::string::npos) c = sizes.size();
    // a timeout at one size skips the larger ones
    if (run_one(app, ctas, block, (uint32_t)atoi(sizes.substr(pos, c - pos).c_str()), reps, timeout_s, ring_slots, R, K)) break;
    pos = c + 1;
  }
  return 0;
}
