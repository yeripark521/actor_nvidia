#ifndef _FGC_ACTOR_CUH_
#define _FGC_ACTOR_CUH_

// CUDA port of vortex-actor (branch ispass) tests/regression/fgc_common/fgc_actor.h.
//
// The structure, the algorithms and the compile-time design switches
// (FGC_TOPO, FGC_SENDER, FGC_TERM) follow the Vortex runtime line by line.
// What changes for NVIDIA:
//   - Vortex lr.w "read at the L2" loads become ld.relaxed.gpu / ld.acquire.gpu,
//     and the slot sequence word is published with st.release.gpu.
//   - Warp votes map to __all_sync / __any_sync / __ballot_sync (32 lanes).
//   - The warp claim hands the leader's queue and ticket out with __shfl_sync
//     instead of a word pair in local memory.
//   - The MPSC-warp group barrier is __syncwarp() (Vortex warps run in lockstep;
//     NVIDIA warps since Volta do not).
//   - A watchdog: past a deadline every actor leaves, and the run is reported
//     as a timeout instead of hanging the GPU.

#include <cstdint>
#include "fgc_actor_args.h"

namespace fgc {

constexpr uint32_t kFull = 0xffffffffu;

__device__ __forceinline__ uint32_t ld_rlx(const void* p) {
  uint32_t v;
  asm volatile("ld.relaxed.gpu.global.u32 %0, [%1];" : "=r"(v) : "l"(p) : "memory");
  return v;
}
__device__ __forceinline__ uint32_t ld_acq(const void* p) {
  uint32_t v;
  asm volatile("ld.acquire.gpu.global.u32 %0, [%1];" : "=r"(v) : "l"(p) : "memory");
  return v;
}
__device__ __forceinline__ uint64_t ld_acq64(const void* p) {
  uint64_t v;
  asm volatile("ld.acquire.gpu.global.u64 %0, [%1];" : "=l"(v) : "l"(p) : "memory");
  return v;
}
__device__ __forceinline__ uint64_t ld_rlx64(const void* p) {
  uint64_t v;
  asm volatile("ld.relaxed.gpu.global.u64 %0, [%1];" : "=l"(v) : "l"(p) : "memory");
  return v;
}
// acquire after a relaxed probe that succeeded (probes that fail pay nothing)
__device__ __forceinline__ void fence_acq() { asm volatile("fence.acq_rel.gpu;" ::: "memory"); }
__device__ __forceinline__ void st_rel(void* p, uint32_t v) {
  asm volatile("st.release.gpu.global.u32 [%0], %1;" :: "l"(p), "r"(v) : "memory");
}
__device__ __forceinline__ uint64_t gtimer() {
  uint64_t t;
  asm volatile("mov.u64 %0, %%globaltimer;" : "=l"(t));
  return t;
}

// Reads a message another SM wrote, word by word at the L2.
template <typename T>
__device__ __forceinline__ T l2_load(const T* p) {
  static_assert(sizeof(T) % 4 == 0, "messages are whole words");
  union { T t; uint32_t w[sizeof(T) / 4]; } u;
#pragma unroll
  for (uint32_t i = 0; i < sizeof(T) / 4; ++i)
    u.w[i] = ld_rlx(reinterpret_cast<const uint32_t*>(p) + i);
  return u.t;
}

// Optional per-step time split (compile with -DFGC_STEPS), mirroring the @step regions of the Vortex runtime (steps.csv). Each
// thread charges clock64() cycles to exactly one step at a time (exclusive: a handler's time is not also receive time) and adds
// its totals to a global array when run() returns. This is lane wall time, not SimX's per-warp-instruction attribution: a lane
// that waits for other lanes of its warp is charged to the step it is waiting in.
enum { ST_LOOP, ST_MAIN, ST_CLAIM, ST_PUBLISH, ST_RECV, ST_HANDLER, ST_TERM, ST_DONE, ST_COUNT };
#ifdef FGC_STEPS
#define FGC_SCOPE(step) StepScope step_scope_(*this, step)
#else
#define FGC_SCOPE(step) do {} while (0)
#endif

// Watchdog shared by all actors of a launch.
struct Watch {
  uint32_t* abort;     // set to 1 once any actor saw the deadline pass
  uint64_t  deadline;  // timeout in ns, relative to the actor's start
#ifdef FGC_STEPS
  unsigned long long* steps;  // [ST_COUNT] cycles summed over all threads
#endif
#ifdef FGC_EXP
  uint32_t* stuck;     // [actors * FGC_MAX_MB * kRec] state of every actor at a timeout
#endif
};

template <typename T, uint32_t NMB>
class Actor {
  static constexpr uint32_t kTopo   = FGC_TOPO;
  static constexpr uint32_t kSender = FGC_SENDER;
  static constexpr uint32_t kTerm   = FGC_TERM;
  static constexpr bool kGroup = kTopo == FGC_TOPO_MPSC_WARP || kTopo == FGC_TOPO_MPSC_CTA;
  static constexpr bool kCta = kSender == FGC_SENDER_CTA || kTopo == FGC_TOPO_MPSC_CTA;
  static constexpr uint32_t kOut = FGC_OUT;
  static_assert((kOut & (kOut - 1)) == 0, "FGC_OUT is a power of two");

public:
  __device__ Actor(const fgc_rt_args_t* rt, uint32_t me, uint8_t* lmem, Watch w)
      : rt_(rt), me_(me), lmem_(lmem), watch_(w) {
    watch_.deadline += gtimer();
    term_     = reinterpret_cast<fgc_term_t*>(rt->term_addr);
    set_      = 0;
    epoch_    = 0;
    pass_     = 0;
    lane_     = threadIdx.x & 31;
    local_    = me & ((1u << rt->lg_block) - 1);
    lg_prod_  = kSender == FGC_SENDER_WARP ? rt->lg_threads
              : kSender == FGC_SENDER_CTA  ? rt->lg_block : 0;
    lg_group_ = kTopo == FGC_TOPO_MPSC_WARP ? rt->lg_threads
              : kTopo == FGC_TOPO_MPSC_CTA  ? rt->lg_block : 0;
#ifdef FGC_EXP
    // experiment: receiver-group size of the MPSC-warp code path (1..32 lanes), instead of the full warp
    if (kTopo == FGC_TOPO_MPSC_WARP && rt->pad2) lg_group_ = rt->pad2 - 1;
#endif
    nprod_    = rt->num_actors >> lg_prod_;
    aborted_  = false;
    polls_    = 0;
    for (uint32_t mb = 0; mb < 2 * NMB; ++mb) head_[mb] = 0;
    for (uint32_t mb = 0; mb < NMB; ++mb) {
      rr_[mb] = 0; pdst_[mb] = 0; pend_[mb] = false; claimed_[mb] = false;
      ofront_[mb] = 0; on_[mb] = 0; oc_[mb] = 0;
      for (uint32_t e = 0; e < kOut; ++e) odst_[mb][e] = 0;
    }
    reset();
    auto w32 = reinterpret_cast<volatile uint32_t*>(lmem_);
    for (uint32_t i = local_; i < rt->lmem_size / 4; i += 1u << rt->lg_block) w32[i] = 0;
    __syncthreads();
  }

  __device__ bool aborted() const { return aborted_; }

  __device__ void next_epoch() {
    term_ += NMB;
    ++epoch_;
    if (rt_->ring_sets == 2) set_ ^= 1;
    reset();
  }

  // @step main
  __device__ bool send(uint32_t mb, const T& msg, uint32_t dst) {
    if (pend_[mb]) return false;
    stage(mb, msg, dst, false);
    ++sent_[mb];
    return true;
  }

  // @step handler
  __device__ void handler_send(uint32_t mb, const T& msg, uint32_t dst) {
    ++sent_[mb];
    enqueue(mb, msg, dst);
  }
  // @step end

  __device__ void done(uint32_t mb) {
    if (done_[mb]) return;
    FGC_SCOPE(ST_DONE);
    done_[mb] = true;
    // @step done
    if (kTerm == FGC_TERM_T0) {
      mark_next_[mb] = 0;
    } else if (kTerm == FGC_TERM_T1) {
      atomicAdd(&term_[mb].sent, sent_[mb]);
      __threadfence();
      atomicAdd(&term_[mb].done, 1u);
    } else {
      auto c = reinterpret_cast<uint32_t*>(lmem_ + rt_->lm_term) + 2 * (mb + NMB * (epoch_ & 1));
      atomicAdd(&c[1], sent_[mb]);
      __threadfence_block();
      uint32_t n = atomicAdd(&c[0], 1u);
      if (n + 1 == (1u << rt_->lg_block)) {
        __threadfence_block();
        auto vc = reinterpret_cast<volatile uint32_t*>(c);
        uint32_t total = vc[1];
        vc[0] = 0;
        vc[1] = 0;
        atomicAdd(&term_[mb].sent, total);
        __threadfence();
        atomicAdd(&term_[mb].done, 1u);
      }
    }
    // @step end
  }

  template <typename App>
  __device__ void run(App& app) {
    uint32_t idle = 0;
#ifdef FGC_STEPS
    for (uint32_t i = 0; i < ST_COUNT; ++i) st_acc_[i] = 0;
    st_cur_ = ST_LOOP;
    st_last_ = clock64();
#endif
    for (;;) {
      // @step loop
      // watchdog, checked every 256 passes (warp-uniform: lanes pass together)
      if ((++polls_ & 255) == 0 && !aborted_) {
        if (gtimer() > watch_.deadline) atomicExch(watch_.abort, 1u);
        if (ld_rlx(watch_.abort)) aborted_ = true;
      }
      bool all_ended = true;
      for (uint32_t mb = 0; mb < NMB; ++mb) all_ended = all_ended && ended_[mb];
      all_ended = all_ended || aborted_;
      if (leave(all_ended)) break;
      if (kTerm == FGC_TERM_T0) {
        for (uint32_t mb = 0; mb < NMB; ++mb) {
          if (!pend_[mb] && !fifo_busy<App>(mb) && mark_next_[mb] < rt_->num_actors) {
            stage(mb, T{}, mark_next_[mb]++, true);
          }
        }
      }
      bool progress = false;
      bool pending = false;
      for (uint32_t mb = 0; mb < NMB; ++mb) {
        progress = flush<App>(mb) || progress;
        pending = pending || pend_[mb] || fifo_busy<App>(mb);
      }
      if (!all_ended && !pending) { FGC_SCOPE(ST_MAIN); app.main_step(*this); }
      for (uint32_t mb = 0; mb < NMB; ++mb) progress = receive(app, mb, all_ended) || progress;
      if (all_ended) continue;
      if (progress) {
        idle = 0;
      } else if (++idle >= rt_->term_period) {
        idle = 0;
        // @step term
        FGC_SCOPE(ST_TERM);
        for (uint32_t mb = 0; mb < NMB; ++mb) {
          if (!ended_[mb] && done_[mb] && !pend_[mb] && !fifo_busy<App>(mb) && ended(mb)) {
            ended_[mb] = true;
            if (mb + 1 < NMB) done(mb + 1);
          }
        }
        // @step end
      }
    }
#ifdef FGC_EXP
    if (aborted_) dump_state<App>();
#endif
#ifdef FGC_STEPS
    st_enter(ST_LOOP);
#ifdef FGC_CNT
    st_acc_[0] = cnt_msgs_;  // reported in the "loop" and "main" columns of the STEPS line
    st_acc_[1] = cnt_iters_;
#endif
    for (uint32_t i = 0; i < ST_COUNT; ++i) atomicAdd(&watch_.steps[i], (unsigned long long)st_acc_[i]);
#endif
  }

  __device__ uint32_t id() const { return me_; }

private:
  // @step main
  __device__ void stage(uint32_t mb, const T& msg, uint32_t dst, bool marker) {
    pdst_[mb] = dst; pmsg_[mb] = msg; pmark_[mb] = marker; pend_[mb] = true; claimed_[mb] = false;
  }
  // @step end

  template <typename App>
  __device__ static constexpr bool has_fifo(uint32_t mb) {
    uint32_t m = 0;
    for (uint32_t i = 0; i < NMB; ++i) m |= App::sends_from(i);
    return (m >> mb) & 1;
  }

  template <typename App>
  __device__ bool fifo_busy(uint32_t mb) const { return has_fifo<App>(mb) && on_[mb] != 0; }

  // @step handler
  __device__ void enqueue(uint32_t mb, const T& msg, uint32_t dst) {
    uint32_t e = (ofront_[mb] + on_[mb]) & (kOut - 1);
    odst_[mb][e] = dst;
    omsg_[mb][e] = msg;
    ++on_[mb];
  }
  // @step end

  __device__ bool leave(bool all_ended) {
    bool warp_ended = __all_sync(kFull, all_ended);
    if constexpr (!kCta) return warp_ended;
    return !cta_any(!warp_ended);
  }

  __device__ bool cta_any(bool w) {
    auto v = reinterpret_cast<volatile uint32_t*>(lmem_ + rt_->lm_vote);
    uint32_t p = pass_;
    pass_ = (p == 2) ? 0 : p + 1;
    if (w && lane_ == 0) atomicAdd(const_cast<uint32_t*>(&v[p]), 1u);
    __syncthreads();
    bool any = v[p] != 0;
    if (local_ == 0) v[pass_ == 2 ? 0 : pass_ + 1] = 0;
    return any;
  }

  // @step claim
  __device__ uint32_t queue_of(uint32_t dst) const {
    switch (kTopo) {
      case FGC_TOPO_SPSC:      return dst * nprod_ + (me_ >> lg_prod_);
      case FGC_TOPO_MPSC_WARP: return dst >> lg_group_;
      case FGC_TOPO_MPSC_CTA:  return dst >> rt_->lg_block;
      default:                 return dst;
    }
  }
  // @step claim_h
  __device__ uint32_t queue_of_h(uint32_t dst) const {
    switch (kTopo) {
      case FGC_TOPO_SPSC:      return dst * nprod_ + (me_ >> lg_prod_);
      case FGC_TOPO_MPSC_WARP: return dst >> lg_group_;
      case FGC_TOPO_MPSC_CTA:  return dst >> rt_->lg_block;
      default:                 return dst;
    }
  }
  // @step end

#ifdef FGC_ILV
  static constexpr uint32_t kStride = kTopo == FGC_TOPO_MPSC_ACTOR ? 32 : 1;
#else
  static constexpr uint32_t kStride = 1;
#endif
  // @step recv
  __device__ Slot<T>* ring_of(uint32_t mb, uint32_t q) const {
    auto slots = reinterpret_cast<Slot<T>*>(args(mb).slots);
    uint32_t lg = args(mb).lgcap;
    if (kStride == 1) return slots + ((uint64_t)q << lg);
    return slots + ((uint64_t)(q & ~31u) << lg) + (q & 31u);
  }
  // @step publish
  __device__ Slot<T>* ring_of_w(uint32_t mb, uint32_t q) const {
    auto slots = reinterpret_cast<Slot<T>*>(args(mb).slots);
    uint32_t lg = args(mb).lgcap;
    if (kStride == 1) return slots + ((uint64_t)q << lg);
    return slots + ((uint64_t)(q & ~31u) << lg) + (q & 31u);
  }
  // @step publish_h
  __device__ Slot<T>* ring_of_h(uint32_t mb, uint32_t q) const {
    auto slots = reinterpret_cast<Slot<T>*>(args(mb).slots);
    uint32_t lg = args(mb).lgcap;
    if (kStride == 1) return slots + ((uint64_t)q << lg);
    return slots + ((uint64_t)(q & ~31u) << lg) + (q & 31u);
  }
  // @step end

  // @step claim
  __device__ uint32_t take(uint32_t* tail, uint32_t q, uint32_t n) const {
    if (kTopo == FGC_TOPO_SPSC) {
      // the producer (thread, warp or CTA, all on one SM) alone owns the tail
      volatile uint32_t* vt = tail;
      uint32_t t = vt[q];
      vt[q] = t + n;
      return t;
    }
    return atomicAdd(&tail[q], n);
  }
  // @step claim_h
  __device__ uint32_t take_h(uint32_t* tail, uint32_t q, uint32_t n) const {
    if (kTopo == FGC_TOPO_SPSC) {
      // the producer (thread, warp or CTA, all on one SM) alone owns the tail
      volatile uint32_t* vt = tail;
      uint32_t t = vt[q];
      vt[q] = t + n;
      return t;
    }
    return atomicAdd(&tail[q], n);
  }
  // @step end

  template <typename App>
  __device__ bool flush(uint32_t mb) {
    const bool fifo = has_fifo<App>(mb);
    // @step claim
    auto tail = reinterpret_cast<uint32_t*>(args(mb).tail);
    if (kSender == FGC_SENDER_THREAD) {
      if (pend_[mb] && !claimed_[mb]) {
        FGC_SCOPE(ST_CLAIM);
        pq_[mb]      = queue_of(pdst_[mb]);
        pticket_[mb] = take(tail, pq_[mb], 1);
        claimed_[mb] = true;
      }
    } else {
      FGC_SCOPE(ST_CLAIM);
      for (;;) {
        bool main = pend_[mb] && !claimed_[mb];
        bool want = main || (fifo && oc_[mb] < on_[mb]);
        bool any  = __any_sync(kFull, want);
        if (kSender == FGC_SENDER_CTA) any = cta_any(any);
        if (!any) break;
        uint32_t e = (ofront_[mb] + oc_[mb]) & (kOut - 1);
        uint32_t q = queue_of(main ? pdst_[mb] : odst_[mb][e]);
        uint32_t t = kSender == FGC_SENDER_CTA ? cta_claim(want, q, tail) : warp_claim(want, q, tail);
        if (main) {
          pq_[mb] = q; pticket_[mb] = t; claimed_[mb] = true;
        } else if (want) {
          oq_[mb][e] = q; oticket_[mb][e] = t; ++oc_[mb];
        }
      }
    }
    // @step end
    bool sent = false;
    if (pend_[mb] && claimed_[mb] && write_slot(mb, pq_[mb], pticket_[mb], pmsg_[mb], pdst_[mb], pmark_[mb])) {
      pend_[mb] = false;
      sent = true;
    }
    if (fifo && on_[mb] != 0) sent = flush_fifo(mb) || sent;
    return sent;
  }

  __device__ __noinline__ bool flush_fifo(uint32_t mb) {
    if (kSender == FGC_SENDER_THREAD) {
      // @step claim_h
      auto tail = reinterpret_cast<uint32_t*>(args(mb).tail);
      FGC_SCOPE(ST_CLAIM);
      while (oc_[mb] < on_[mb]) {
        uint32_t e = (ofront_[mb] + oc_[mb]) & (kOut - 1);
        oq_[mb][e]      = queue_of_h(odst_[mb][e]);
        oticket_[mb][e] = take_h(tail, oq_[mb][e], 1);
        ++oc_[mb];
      }
      // @step end
    }
    bool sent = false;
    while (oc_[mb] != 0 && publish(mb)) {
      ofront_[mb] = (ofront_[mb] + 1) & (kOut - 1);
      --on_[mb];
      --oc_[mb];
      sent = true;
    }
    return sent;
  }

  // Warp claims through shuffles: the leader's queue is broadcast, the lanes
  // with that queue share one take, the leader broadcasts the base ticket.
  __device__ uint32_t warp_claim(bool want, uint32_t q, uint32_t* tail) {
    uint32_t ticket = 0;
    uint32_t todo = __ballot_sync(kFull, want);
    while (todo != 0) {
      uint32_t leader = __ffs(todo) - 1;
      uint32_t key = __shfl_sync(kFull, q, leader);
      bool mine = want && q == key;
      uint32_t group = __ballot_sync(kFull, mine);
      uint32_t base = 0;
      if (lane_ == leader) base = take(tail, key, __popc(group));
      base = __shfl_sync(kFull, base, leader);
      if (mine) {
        ticket = base + __popc(group & ((1u << lane_) - 1));
        want = false;
      }
      todo &= ~group;
    }
    return ticket;
  }

  __device__ uint32_t cta_claim(bool want, uint32_t q, uint32_t* tail) {
    const uint32_t lg_h = rt_->lg_block + 1;
    const uint32_t H = 1u << lg_h;
    auto key  = reinterpret_cast<uint32_t*>(lmem_ + rt_->lm_claim);
    auto cnt  = key + H;
    auto base = cnt + H;
    uint32_t e = 0, rank = 0;
    if (want) {
      e = (q * 0x9E3779B1u) >> (32 - lg_h);
      for (;;) {
        uint32_t old = atomicCAS(&key[e], 0u, q + 1);
        if (old == 0 || old == q + 1) break;
        e = (e + 1) & (H - 1);
      }
      rank = atomicAdd(&cnt[e], 1u);
    }
    __syncthreads();
    volatile uint32_t* vkey = key;
    volatile uint32_t* vcnt = cnt;
    volatile uint32_t* vbase = base;
    for (uint32_t i = local_; i < H; i += 1u << rt_->lg_block) {
      uint32_t k = vkey[i];
      if (k != 0) {
        vbase[i] = take(tail, k - 1, vcnt[i]);
        vkey[i] = 0;
        vcnt[i] = 0;
      }
    }
    __syncthreads();
    return want ? vbase[e] + rank : 0;
  }

  __device__ bool publish(uint32_t mb) {
    uint32_t e = ofront_[mb];
    return write_slot_h(mb, oq_[mb][e], oticket_[mb][e], omsg_[mb][e], odst_[mb][e], false);
  }

  __device__ bool write_slot(uint32_t mb, uint32_t q, uint32_t t, const T& msg, uint32_t dst, bool marker) {
    // @step publish
    FGC_SCOPE(ST_PUBLISH);
    uint32_t lg  = args(mb).lgcap;
    auto ring    = ring_of_w(mb, q);
    auto slot    = ring + (uint64_t)(t & ((1u << lg) - 1)) * kStride;
    uint32_t lap = (t >> lg) << 1;
    if (ld_rlx(&slot->seq) != lap) return false;
    fence_acq();
    slot->from = marker ? (me_ | kMarker) : me_;
    if constexpr (kGroup) slot->to = dst;
    slot->msg = msg;
    st_rel(&slot->seq, lap + 1);
    // @step end
    return true;
  }

  __device__ bool write_slot_h(uint32_t mb, uint32_t q, uint32_t t, const T& msg, uint32_t dst, bool marker) {
    // @step publish_h
    FGC_SCOPE(ST_PUBLISH);
    uint32_t lg  = args(mb).lgcap;
    auto ring    = ring_of_h(mb, q);
    auto slot    = ring + (uint64_t)(t & ((1u << lg) - 1)) * kStride;
    uint32_t lap = (t >> lg) << 1;
    if (ld_rlx(&slot->seq) != lap) return false;
    fence_acq();
    slot->from = marker ? (me_ | kMarker) : me_;
    if constexpr (kGroup) slot->to = dst;
    slot->msg = msg;
    st_rel(&slot->seq, lap + 1);
    // @step end
    return true;
  }

  template <typename App>
  __device__ bool blocked(uint32_t mb) const {
    uint32_t pending = 0;
    for (uint32_t m = 0; m < NMB; ++m) pending |= (uint32_t)(has_fifo<App>(m) && on_[m] == kOut) << m;
    return (App::sends_from(mb) & pending) != 0;
  }

  template <typename App>
  __device__ void deliver(App& app, uint32_t mb, const T& msg, uint32_t from) {
    if (from & kMarker) {
      ++marks_[mb];
      return;
    }
    ++unpub_[mb];
    FGC_SCOPE(ST_HANDLER);
    // @step process
    app.process(*this, mb, msg, from);
    // @step recv
  }

  template <typename App>
  __device__ bool receive(App& app, uint32_t mb, bool all_ended) {
    FGC_SCOPE(ST_RECV);
    if constexpr (kGroup) return group_receive(app, mb);
#ifdef FGC_THR
    return thr_receive(app, mb, !all_ended);  // every lane of the warp takes part in the votes
#endif
    if (all_ended) return false;
    if (kTopo == FGC_TOPO_SPSC) return spsc_receive(app, mb);
    return owner_receive(app, mb);
  }

  template <typename App>
  __device__ uint32_t drain(App& app, uint32_t mb, Slot<T>* ring, uint32_t& head, uint32_t k) {
    uint32_t lg   = args(mb).lgcap;
    uint32_t mask = (1u << lg) - 1;
    while (k < rt_->recv_batch && !blocked<App>(mb)) {
      auto slot    = ring + (uint64_t)(head & mask) * kStride;
      uint32_t lap = (head >> lg) << 1;
      uint64_t hdr = ld_rlx64(slot);
      if ((uint32_t)hdr != lap + 1) break;
      fence_acq();
      T msg = l2_load(&slot->msg);
      st_rel(&slot->seq, lap + 2);
      ++head;
      ++k;
      deliver(app, mb, msg, (uint32_t)(hdr >> 32));
    }
    return k;
  }

#ifdef FGC_THR
  // experiment (MPSC-actor only): after the first message of a pass, the warp keeps draining only while at least FGC_THR
  // of its lanes have another one. FGC_THR=1 is the normal loop with a vote added; 33 behaves like R=1.
  template <typename App>
  __device__ bool thr_receive(App& app, uint32_t mb, bool active) {
    static_assert(kTopo == FGC_TOPO_MPSC_ACTOR, "FGC_THR is for MPSC-actor");
    auto ring      = ring_of(mb, me_);
    uint32_t& head = head_[mb + NMB * set_];
    uint32_t lg = args(mb).lgcap, mask = (1u << lg) - 1;
    uint32_t k = 0;
    for (uint32_t it = 0;; ++it) {
      auto slot    = ring + (uint64_t)(head & mask) * kStride;
      uint32_t lap = (head >> lg) << 1;
      uint64_t hdr = 0;
      bool have = active && k < rt_->recv_batch && !blocked<App>(mb);
      if (have) {
        hdr  = ld_rlx64(slot);
        have = (uint32_t)hdr == lap + 1;
      }
      uint32_t votes = __ballot_sync(kFull, have);
      if (votes == 0 || (it > 0 && __popc(votes) < FGC_THR)) break;
#ifdef FGC_CNT
      ++cnt_iters_;
      cnt_msgs_ += have;
#endif
      if (!have) {
        active = false;
        continue;
      }
      fence_acq();
      T msg = l2_load(&slot->msg);
      st_rel(&slot->seq, lap + 2);
      ++head;
      ++k;
      deliver(app, mb, msg, (uint32_t)(hdr >> 32));
    }
    return k != 0;
  }
#endif

  template <typename App>
  __device__ bool owner_receive(App& app, uint32_t mb) {
    // @step recv
    auto ring = ring_of(mb, me_);
    uint32_t k = drain(app, mb, ring, head_[mb + NMB * set_], 0);
    // @step end
    return k != 0;
  }

  template <typename App>
  __device__ bool spsc_receive(App& app, uint32_t mb) {
    // @step recv
    uint32_t lg = args(mb).lgcap;
    uint64_t q0 = (uint64_t)me_ * nprod_;
    auto heads  = reinterpret_cast<uint32_t*>(args(mb).heads) + q0;
    auto slots  = reinterpret_cast<Slot<T>*>(args(mb).slots);
    uint32_t k  = 0;
    for (uint32_t i = 0; i < nprod_ && k < rt_->recv_batch && !blocked<App>(mb); ++i) {
      uint32_t p = rr_[mb];
      rr_[mb] = (p + 1 == nprod_) ? 0 : p + 1;
      uint32_t head = heads[p];
      k = drain(app, mb, slots + ((q0 + p) << lg), head, k);
      if (head != heads[p]) heads[p] = head;
    }
    // @step end
    return k != 0;
  }

  __device__ volatile uint32_t* group_ctl(uint32_t mb) const {
    return reinterpret_cast<volatile uint32_t*>(lmem_ + rt_->lm_stage[mb] + (local_ >> lg_group_) * rt_->lm_gbytes);
  }

  __device__ void group_sync() const {
    if constexpr (kTopo == FGC_TOPO_MPSC_CTA) __syncthreads();
#ifdef FGC_EXP
    else __syncwarp(lg_group_ == 5 ? kFull : ((1u << (1u << lg_group_)) - 1) << (lane_ & ~((1u << lg_group_) - 1)));
#else
    else __syncwarp();
#endif
  }

  template <typename App>
  __device__ bool group_receive(App& app, uint32_t mb) {
    // @step recv
    const uint32_t G = 1u << lg_group_;
    const uint32_t S = G < FGC_STAGE ? G : FGC_STAGE;
    const uint32_t m = local_ & (G - 1);
    auto ctl   = group_ctl(mb);
    auto list  = ctl + 4;
    auto stage = reinterpret_cast<Staged<T>*>(const_cast<uint32_t*>(list + G));
    bool took  = false;
    group_sync();
    uint32_t rem = ctl[1];
    group_sync();
    if (rem == 0) {
      uint32_t lg    = args(mb).lgcap;
      auto ring      = reinterpret_cast<Slot<T>*>(args(mb).slots) + ((uint64_t)(me_ >> lg_group_) << lg);
      uint32_t& head = head_[mb + NMB * set_];
      if (m == 0) ctl[2] = S;
      group_sync();
      auto slot    = ring + ((head + m) & ((1u << lg) - 1));
      uint32_t lap = ((head + m) >> lg) << 1;
      uint64_t hdr = 0;
      if (m < S) {
        hdr = ld_rlx64(slot);
        if ((uint32_t)hdr != lap + 1) atomicMin(const_cast<uint32_t*>(&ctl[2]), m);
        else fence_acq();
      }
      group_sync();
      uint32_t c = ctl[2];
      if (m < c) {
        T msg = l2_load(&slot->msg);
        uint32_t to = ld_rlx(&slot->to);
        st_rel(&slot->seq, lap + 2);
        stage[m].from = (uint32_t)(hdr >> 32);
        stage[m].msg  = msg;
        stage[m].next = atomicExch(const_cast<uint32_t*>(&list[to & (G - 1)]), m + 1);
      }
      head += c;
      if (m == 0) ctl[1] = c;
      took = c != 0;
      group_sync();
    }
    uint32_t k = 0;
    while (k < rt_->recv_batch && !blocked<App>(mb)) {
      uint32_t i = list[m];
      if (i == 0) break;
      list[m] = stage[i - 1].next;
      T msg = stage[i - 1].msg;
      uint32_t from = stage[i - 1].from;
      ++k;
      deliver(app, mb, msg, from);
    }
    if (k != 0) atomicSub(const_cast<uint32_t*>(&ctl[1]), k);
    // @step end
    return took || k != 0;
  }

  __device__ const fgc_mb_args_t& args(uint32_t mb) const { return rt_->mb[mb + NMB * set_]; }

  __device__ void reset() {
    for (uint32_t mb = 0; mb < NMB; ++mb) {
      sent_[mb] = 0; unpub_[mb] = 0; marks_[mb] = 0;
      mark_next_[mb] = rt_->num_actors;
      done_[mb] = false; ended_[mb] = false;
    }
  }

  __device__ bool ended(uint32_t mb) {
    if (kTerm == FGC_TERM_T0) {
      return marks_[mb] == rt_->num_actors && mark_next_[mb] == rt_->num_actors
          && (!kGroup || group_ctl(mb)[4 + (local_ & ((1u << lg_group_) - 1))] == 0);
    }
    if (unpub_[mb] != 0) {
      atomicAdd(&term_[mb].recvd, unpub_[mb]);
      unpub_[mb] = 0;
    }
    uint32_t target = kTerm == FGC_TERM_T2 ? rt_->num_actors >> rt_->lg_block : rt_->num_actors;
    if (ld_rlx(&term_[mb].done) != target) return false;
    fence_acq();
    return ld_rlx(&term_[mb].recvd) == ld_rlx(&term_[mb].sent);
  }

#ifdef FGC_EXP
  static constexpr uint32_t kRec = 12 + 2 * kOut;
  // what each actor holds and waits for when the watchdog fires (read by scripts/waitfor.py)
  template <typename App>
  __device__ void dump_state() {
    for (uint32_t mb = 0; mb < NMB; ++mb) {
      uint32_t* r = watch_.stuck + ((uint64_t)me_ * FGC_MAX_MB + mb) * kRec;
      uint32_t e = ofront_[mb], staged = 0, rem = 0;
      if constexpr (kGroup) {
        auto ctl = group_ctl(mb);
        staged = ctl[4 + (local_ & ((1u << lg_group_) - 1))] != 0;
        rem = ctl[1];
      }
      r[0] = on_[mb];  r[1] = oc_[mb];  r[2] = oc_[mb] ? oq_[mb][e] : 0;  r[3] = oc_[mb] ? oticket_[mb][e] : 0;
      r[4] = pend_[mb] && claimed_[mb];  r[5] = pq_[mb];  r[6] = pticket_[mb];  r[7] = staged;
      r[8] = head_[mb + NMB * set_];  r[9] = rem;  r[10] = blocked<App>(mb);  r[11] = NMB;
      for (uint32_t i = 0; i < kOut; ++i) {  // every ticket the out-FIFO already holds, front first
        uint32_t j = (ofront_[mb] + i) & (kOut - 1);
        r[12 + 2 * i] = i < oc_[mb] ? oq_[mb][j] : 0xffffffffu;
        r[13 + 2 * i] = i < oc_[mb] ? oticket_[mb][j] : 0;
      }
    }
  }
#endif
#ifdef FGC_STEPS
  __device__ uint32_t st_enter(uint32_t step) {
    long long now = clock64();
    st_acc_[st_cur_] += now - st_last_;
    st_last_ = now;
    uint32_t prev = st_cur_;
    st_cur_ = step;
    return prev;
  }
  struct StepScope {
    Actor& a;
    uint32_t prev;
    __device__ StepScope(Actor& actor, uint32_t step) : a(actor), prev(actor.st_enter(step)) {}
    __device__ ~StepScope() { a.st_enter(prev); }
  };
#ifdef FGC_CNT
  long long cnt_msgs_ = 0, cnt_iters_ = 0;
#endif
  long long st_last_;
  long long st_acc_[ST_COUNT];
  uint32_t st_cur_;
#endif
  const fgc_rt_args_t* rt_;
  uint32_t me_;
  uint8_t* lmem_;
  Watch watch_;
  fgc_term_t* term_;
  uint32_t local_, lane_, set_, epoch_, pass_, lg_prod_, lg_group_, nprod_, polls_;
  bool aborted_;
  uint32_t head_[2 * NMB];
  uint32_t rr_[NMB], sent_[NMB], unpub_[NMB], marks_[NMB], mark_next_[NMB];
  uint32_t pticket_[NMB], pdst_[NMB], pq_[NMB];
  T pmsg_[NMB];
  bool pmark_[NMB], pend_[NMB], claimed_[NMB];
  uint32_t ofront_[NMB], on_[NMB], oc_[NMB];
  uint32_t oticket_[NMB][kOut], odst_[NMB][kOut], oq_[NMB][kOut];
  T omsg_[NMB][kOut];
  bool done_[NMB], ended_[NMB];
};

} // namespace fgc

#endif
