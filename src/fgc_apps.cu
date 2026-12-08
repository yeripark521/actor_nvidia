// NVIDIA port of the vortex-actor ISPASS apps: histogram (fgc_hs), index
// gather (fgc_ig), random permutation (fgc_rp). One binary per design
// (FGC_TOPO, FGC_SENDER, FGC_TERM compiled in, as on Vortex).
//
// Usage: fgc_apps <app hs|ig|rp> <ctas> <threads/cta> <size> <reps> <timeout_s> [ring_slots R K]
//   hs, ig: size = M (messages per actor), L = 16 entries per actor (-l16)
//   rp:     size = darts per actor (-l)
// One CSV line per repetition on stdout:
//   design,app,machine,actors,size,rep,status,ns
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>
#include <algorithm>
#include <cuda_runtime.h>
#include "fgc_actor.cuh"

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
    while (next < num_msgs) {
      uint32_t g = hash_key(rt.id(), next, range);
      if (!rt.send(0, g & ((1u << lg) - 1), g >> lg)) return;
      ++next;
    }
    rt.done(0);
  }
  __device__ void process(RtHs&, uint32_t, uint32_t idx, uint32_t) { mine[idx] += 1; }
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
    while (next < num_msgs) {
      uint32_t g = hash_key(rt.id(), next, range);
      if (!rt.send(MB_REQUEST, ig_pkt_t{next, g & ((1u << lg) - 1)}, g >> lg)) return;
      ++next;
    }
    rt.done(MB_REQUEST);
  }
  __device__ void process(RtIg& rt, uint32_t mb, ig_pkt_t pkt, uint32_t from) {
    if (mb == MB_REQUEST) {
      pkt.val = mine[pkt.val];
      rt.handler_send(MB_RESPONSE, pkt, from);
    } else {
      tgt[pkt.idx] = pkt.val;
    }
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
    while (next < R) {
      uint32_t r = rp_slot(me, draws, range);
      if (!rt.send(MB_THROW, rp_pkt_t{r / N, next * N + me}, r % N)) return;
      ++draws;
      ++next;
    }
  }
  __device__ void process(RtRp& rt, uint32_t mb, rp_pkt_t pkt, uint32_t from) {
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
                          uint32_t R, uint32_t K, uint32_t epochs) {
  const uint32_t N = ctas * block;
  const uint32_t warps = block / 32;
  memset(rt, 0, sizeof(*rt));
  rt->num_actors = N; rt->recv_batch = R; rt->term_period = K;
  rt->ring_sets = epochs > 1 ? 2 : 1;
  rt->topo = FGC_TOPO; rt->sender = FGC_SENDER; rt->term = FGC_TERM;
  rt->lg_threads = 5;
  rt->lg_block = lg2(block);
  const uint32_t lg_prod  = FGC_SENDER == FGC_SENDER_WARP ? rt->lg_threads : FGC_SENDER == FGC_SENDER_CTA ? rt->lg_block : 0;
  const uint32_t lg_group = FGC_TOPO == FGC_TOPO_MPSC_WARP ? rt->lg_threads : FGC_TOPO == FGC_TOPO_MPSC_CTA ? rt->lg_block : 0;
  const uint64_t queues   = FGC_TOPO == FGC_TOPO_SPSC ? (uint64_t)N * (N >> lg_prod) : (uint64_t)(N >> lg_group);
  const uint32_t lg_send  = FGC_TOPO == FGC_TOPO_SPSC ? lg2(N >> lg_prod) : 0;
  const uint32_t lg_queue = (lgcap > lg_send ? lgcap - lg_send : 0) + lg_group;
  rt->term_addr = dalloc((uint64_t)epochs * num_mb * sizeof(fgc_term_t));
  for (uint32_t set = 0; set < rt->ring_sets; ++set) {
    for (uint32_t mb = 0; mb < num_mb; ++mb) {
      auto& q = rt->mb[mb + num_mb * set];
      q.lgcap = lg_queue;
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
  if (lg_group != 0) {
    const uint32_t G = 1u << lg_group;
    const uint32_t S = std::min<uint32_t>(G, FGC_STAGE);
    rt->lm_gbytes = align8(4 * sizeof(uint32_t) + G * sizeof(uint32_t) + S * sizeof(Staged<T>));
  }
  for (uint32_t mb = 0; mb < num_mb; ++mb) {
    off = align8(off);
    rt->lm_stage[mb] = off;
    if (lg_group != 0) off += (block >> lg_group) * rt->lm_gbytes;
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
  uint64_t app_a = 0, app_b = 0;  // app buffers
  const void* kfn = nullptr;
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
    alloc_runtime<rp_pkt_t>(&hL.rt, ctas, block, 2, lgcap, R, K, 1);
    kfn = (const void*)k_rp;
  } else { fprintf(stderr, "unknown app\n"); return 1; }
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
  if ((uint64_t)occ * sms < ctas) {
    printf("%s,%s,%s,%u,%u,0,NOT_CORESIDENT,0\n", design_name(), app.c_str(), machine, N, size);
    for (auto& b : g_bufs) CK(cudaFree(b.p));
    g_bufs.clear();
    return 0;
  }
  Launch* L_d = nullptr;
  CK(cudaMalloc(&L_d, sizeof(Launch)));

  int timed_out = 0;
  std::vector<uint64_t> h_time((size_t)ctas * 2);
  for (uint32_t rep = 0; rep < reps; ++rep) {
    reset_all();
    hL.watch.deadline = (uint64_t)(timeout_s * 1e9);
    CK(cudaMemcpy(L_d, &hL, sizeof(Launch), cudaMemcpyHostToDevice));
    CK(cudaDeviceSynchronize());
    if (app == "hs") k_hs<<<ctas, block, lmem>>>(L_d, (uint32_t*)app_a, lgL, size);
    else if (app == "ig") k_ig<<<ctas, block, lmem>>>(L_d, table_d, (uint32_t*)app_b, lgL, size);
    else k_rp<<<ctas, block, lmem>>>(L_d, (uint32_t*)app_a, size);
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
      } else {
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
    fflush(stdout);
    if (ab) timed_out = 1;
    if (ab || errors) break;
  }
  for (auto& b : g_bufs) CK(cudaFree(b.p));
  g_bufs.clear();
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
