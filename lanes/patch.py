# Adds Vortex-style "// @step" tags to a copy of the CUDA runtime and apps (positions follow vortex-actor fgc_actor.h at
# ab6de5998), plus the few helper duplicates needed to tell sends from handlers apart. Behavior is unchanged.
import re, sys
def rep(s, old, new, n=1):
    assert s.count(old) == n, (s.count(old), old)
    return s.replace(old, new)

p = 'lanes/src/fgc_actor.cuh'; s = open(p).read()
# send / handler_send
s = rep(s, '  __device__ bool send(uint32_t mb, const T& msg, uint32_t dst) {', '  // @step main\n  __device__ bool send(uint32_t mb, const T& msg, uint32_t dst) {')
s = rep(s, '  __device__ void handler_send(uint32_t mb, const T& msg, uint32_t dst) {\n    ++sent_[mb];\n    enqueue(mb, msg, dst);\n  }\n',
        '  // @step handler\n  __device__ void handler_send(uint32_t mb, const T& msg, uint32_t dst) {\n    ++sent_[mb];\n    enqueue(mb, msg, dst);\n  }\n  // @step end\n')
# done
s = rep(s, '    done_[mb] = true;\n    if (kTerm == FGC_TERM_T0) {\n      mark_next_[mb] = 0;', '    done_[mb] = true;\n    // @step done\n    if (kTerm == FGC_TERM_T0) {\n      mark_next_[mb] = 0;')
s = rep(s, '        atomicAdd(&term_[mb].done, 1u);\n      }\n    }\n  }\n\n  template <typename App>\n  __device__ void run(App& app) {',
        '        atomicAdd(&term_[mb].done, 1u);\n      }\n    }\n    // @step end\n  }\n\n  template <typename App>\n  __device__ void run(App& app) {')
# run loop
s = rep(s, '    for (;;) {\n      // watchdog, checked every 256 passes', '    for (;;) {\n      // @step loop\n      // watchdog, checked every 256 passes')
s = rep(s, '        idle = 0;\n        FGC_SCOPE(ST_TERM);\n', '        idle = 0;\n        // @step term\n        FGC_SCOPE(ST_TERM);\n')
s = rep(s, '            if (mb + 1 < NMB) done(mb + 1);\n          }\n        }\n      }\n    }\n', '            if (mb + 1 < NMB) done(mb + 1);\n          }\n        }\n        // @step end\n      }\n    }\n')
# stage / enqueue
s = rep(s, '  __device__ void stage(uint32_t mb, const T& msg, uint32_t dst, bool marker) {\n    pdst_[mb] = dst; pmsg_[mb] = msg; pmark_[mb] = marker; pend_[mb] = true; claimed_[mb] = false;\n  }\n',
        '  // @step main\n  __device__ void stage(uint32_t mb, const T& msg, uint32_t dst, bool marker) {\n    pdst_[mb] = dst; pmsg_[mb] = msg; pmark_[mb] = marker; pend_[mb] = true; claimed_[mb] = false;\n  }\n  // @step end\n')
s = rep(s, '  __device__ void enqueue(uint32_t mb, const T& msg, uint32_t dst) {', '  // @step handler\n  __device__ void enqueue(uint32_t mb, const T& msg, uint32_t dst) {')
s = rep(s, '    ++on_[mb];\n  }\n', '    ++on_[mb];\n  }\n  // @step end\n')
# queue_of / ring_of / take (+ duplicates for the handler-send path and for publish)
m = re.search(r'  __device__ uint32_t queue_of\(uint32_t dst\) const \{.*?\n  \}\n', s, re.S); q = m.group(0)
s = s.replace(q, '  // @step claim\n' + q + q.replace('queue_of', 'queue_of_h').join(['  // @step claim_h\n', '  // @step end\n']))
m = re.search(r'  __device__ Slot<T>\* ring_of\(uint32_t mb, uint32_t q\) const \{.*?\n  \}\n', s, re.S); r = m.group(0)
s = s.replace(r, '  // @step recv\n' + r + '  // @step publish\n' + r.replace('ring_of', 'ring_of_w') + '  // @step publish_h\n' + r.replace('ring_of', 'ring_of_h') + '  // @step end\n')
m = re.search(r'  __device__ uint32_t take\(uint32_t\* tail, uint32_t q, uint32_t n\) const \{.*?\n  \}\n', s, re.S); t = m.group(0)
s = s.replace(t, '  // @step claim\n' + t + '  // @step claim_h\n' + t.replace('take', 'take_h') + '  // @step end\n')
# flush
s = rep(s, '    const bool fifo = has_fifo<App>(mb);\n    auto tail = reinterpret_cast<uint32_t*>(args(mb).tail);\n    if (kSender == FGC_SENDER_THREAD) {\n      if (pend_[mb] && !claimed_[mb]) {',
        '    const bool fifo = has_fifo<App>(mb);\n    // @step claim\n    auto tail = reinterpret_cast<uint32_t*>(args(mb).tail);\n    if (kSender == FGC_SENDER_THREAD) {\n      if (pend_[mb] && !claimed_[mb]) {')
s = rep(s, '    bool sent = false;\n    if (pend_[mb] && claimed_[mb] && write_slot(', '    // @step end\n    bool sent = false;\n    if (pend_[mb] && claimed_[mb] && write_slot(')
# flush_fifo: thread-sender claim and publish go to the handler-send steps
s = rep(s, '      auto tail = reinterpret_cast<uint32_t*>(args(mb).tail);\n      FGC_SCOPE(ST_CLAIM);\n      while (oc_[mb] < on_[mb]) {\n        uint32_t e = (ofront_[mb] + oc_[mb]) & (kOut - 1);\n        oq_[mb][e]      = queue_of(odst_[mb][e]);\n        oticket_[mb][e] = take(tail, oq_[mb][e], 1);\n        ++oc_[mb];\n      }\n    }',
        '      // @step claim_h\n      auto tail = reinterpret_cast<uint32_t*>(args(mb).tail);\n      FGC_SCOPE(ST_CLAIM);\n      while (oc_[mb] < on_[mb]) {\n        uint32_t e = (ofront_[mb] + oc_[mb]) & (kOut - 1);\n        oq_[mb][e]      = queue_of_h(odst_[mb][e]);\n        oticket_[mb][e] = take_h(tail, oq_[mb][e], 1);\n        ++oc_[mb];\n      }\n      // @step end\n    }')
# publish (main path) and publish_h (fifo path)
m = re.search(r'  __device__ bool write_slot\(.*?\n  \}\n', s, re.S); w = m.group(0)
w1 = w.replace('    FGC_SCOPE(ST_PUBLISH);\n', '    // @step publish\n    FGC_SCOPE(ST_PUBLISH);\n', 1).replace('    return true;\n  }\n', '    // @step end\n    return true;\n  }\n')
w2 = w.replace('write_slot', 'write_slot_h').replace('ring_of(', 'ring_of_h(').replace('    FGC_SCOPE(ST_PUBLISH);\n', '    // @step publish_h\n    FGC_SCOPE(ST_PUBLISH);\n', 1).replace('    return true;\n  }\n', '    // @step end\n    return true;\n  }\n')
w1 = w1.replace('ring_of(', 'ring_of_w(')
s = s.replace(w, w1 + '\n' + w2)
s = rep(s, '    return write_slot(mb, oq_[mb][e], oticket_[mb][e], omsg_[mb][e], odst_[mb][e], false);', '    return write_slot_h(mb, oq_[mb][e], oticket_[mb][e], omsg_[mb][e], odst_[mb][e], false);')
# deliver / receive
s = rep(s, '    FGC_SCOPE(ST_HANDLER);\n    app.process(*this, mb, msg, from);\n  }', '    FGC_SCOPE(ST_HANDLER);\n    // @step process\n    app.process(*this, mb, msg, from);\n    // @step recv\n  }')
s = rep(s, '    auto ring = ring_of(mb, me_);\n    uint32_t k = drain(app, mb, ring, head_[mb + NMB * set_], 0);\n    return k != 0;', '    // @step recv\n    auto ring = ring_of(mb, me_);\n    uint32_t k = drain(app, mb, ring, head_[mb + NMB * set_], 0);\n    // @step end\n    return k != 0;')
s = rep(s, '    uint32_t lg = args(mb).lgcap;\n    uint64_t q0 = (uint64_t)me_ * nprod_;', '    // @step recv\n    uint32_t lg = args(mb).lgcap;\n    uint64_t q0 = (uint64_t)me_ * nprod_;')
s = rep(s, '      if (head != heads[p]) heads[p] = head;\n    }\n    return k != 0;', '      if (head != heads[p]) heads[p] = head;\n    }\n    // @step end\n    return k != 0;')
s = rep(s, '    const uint32_t G = 1u << lg_group_;\n    const uint32_t S = G < FGC_STAGE ? G : FGC_STAGE;\n    const uint32_t m = local_ & (G - 1);\n    auto ctl   = group_ctl(mb);', '    // @step recv\n    const uint32_t G = 1u << lg_group_;\n    const uint32_t S = G < FGC_STAGE ? G : FGC_STAGE;\n    const uint32_t m = local_ & (G - 1);\n    auto ctl   = group_ctl(mb);')
s = rep(s, '    if (k != 0) atomicSub(const_cast<uint32_t*>(&ctl[1]), k);\n    return took || k != 0;', '    if (k != 0) atomicSub(const_cast<uint32_t*>(&ctl[1]), k);\n    // @step end\n    return took || k != 0;')
open(p, 'w').write(s)

# applications: main_step -> main, process -> handler (as the Vortex kernels)
p = 'lanes/src/fgc_apps.cu'; s = open(p).read()
out, i = [], 0
pat = re.compile(r'__device__ void (main_step|process)\([^)]*\) \{')
while True:
    m = pat.search(s, i)
    if not m: out.append(s[i:]); break
    j, depth = m.end(), 1
    while depth:
        depth += {'{': 1, '}': -1}.get(s[j], 0); j += 1
    body_end = j - 1
    tag = 'main' if m.group(1) == 'main_step' else 'handler'
    out.append(s[i:m.end()] + f'\n    // @step {tag}\n' + s[m.end():body_end].strip('\n') + '\n    // @step end\n  }')
    i = j
open(p, 'w').write(''.join(out))
print('patched')
