# prani — Roadmap

> **What is still to do**, in release order. State lives in [`state.md`](state.md),
> and everything shipped lives in [`../../CHANGELOG.md`](../../CHANGELOG.md). The port
> ledger is [`port-audit.md`](port-audit.md).
>
> ⛔ marks work blocked outside this repo, with the blocker named. Everything else can
> start today. Every item carries its provenance; an item with no source in the tree
> is not on this roadmap.

| Release | Lane | Status |
|---|---|---|
| **2.x.x** | [A raw C ABI](#2xx--a-raw-c-abi-conditional) | conditional on a host that needs it |
| ⛔ | [Blocked upstream](#-blocked-upstream) | waiting on other repos |

---

## 2.x.x — a raw C ABI (conditional)

**Source**: the 2.0.0 roadmap's "Out of scope (for 2.0.0)" note.

- [ ] **Only if a non-Cyrius host needs one.** The `ffi` module is re-expressed in
      Cyrius conventions (handles are pointers, buffers are vecs), so it is not
      ABI-compatible with the old Rust `extern "C"` surface. No such host exists
      today. Recorded so the decision is not rediscovered.

---

## ⛔ Blocked upstream

- [ ] ⛔ **Consumer-green: kiran and joshua.** The one 2.0.0 criterion still open.
      Nothing has yet driven `prani_ffi_stream_start` / `_fill` / `_is_finished` from a
      host callback, which is where the stream contract (ADR-0003, and since 2.2.0
      `prani_ffi_stream_last_error`) would meet threading, callback timing and lifetime
      across frames. 2.0.6's `docs/examples/streaming.cyr` stands in for the lifecycle;
      an example is not a host. **Blocked on kiran and joshua porting up the stack.**
- [ ] ⛔ **svara's tract and source from svara.** `src/tract.cyr` makes the storage of
      both, and naad's filter, itself, because the constructors of svara 3.15.0 and naad
      2.3.6 know no Allocator ([ADR-0019](../adr/0019-constructors-take-an-allocator.md)).
      svara 3.15.2 has `svara_tract_new_a` and `svara_glottal_new_a`, and naad 2.3.9
      `filter_biquad_new_a`. When the pins move there, call those, drop the four
      `_prani_svara_*` and `_prani_biquad_new_a`, and the first groups of
      `tests/allocator.tcyr` with them. **Blocked on the pins, which move together.**
- [ ] **An Allocator for the rest.** `emotion_*`, `spatial`, the bridge's perturbation,
      the FFI and the JSON decoders still take the global heap. Waits for a host that
      asks.
- [ ] ⛔ **The derive-generated decoders accept `05`.** `#derive(Serialize)` is the
      compiler's, so `PrRng`, `DcBlocker`, the fatigue and emotion types,
      `IntentModifiers`, `SpeciesParams`, `CallElement` and `CallBout` read a number
      with a leading zero, which JSON does not allow and prani's four hand-written
      decoders refuse. Found at 2.1.1, together with the last of two equal keys
      winning, which cyrius 6.7.21 repaired (`tests/hardening.tcyr`'s duplicate-key
      group covers it since 2.4.0). **Blocked on cyrius's derive.** When it changes,
      add the case there.
- ⛔ **Codegen.** The gap to the Rust is cycc against LLVM plus svara 3.x's extra work,
  and it belongs to cyrius. 2.3.0 measured it f32 against f32: 10.2× for prani's f32
  build and 9.3× for its f64 build (`docs/benchmarks.md`), so float width does not
  explain it. The f32 build's own share is nearly gone: cyrius 6.7.23 stopped copying
  an `#inline` body's arguments, and it now runs 1.014× the f64 build's instructions.

---

## Watch items — not scheduled, but written down

Each is deliberately left alone, with the condition that would change that.

- **Two duplications held at two instances.** `crtract_synthesize_stridulatory`'s bee
  branch is byte-identical to `crtract_synthesize_vibratile`, and the pitch contours'
  tables are in `voice.cyr` (`crvoice_pitch_contour`, which nothing in `src/` calls since
  2.4.1) and in `stream.cyr`, whose suites hold one to the other. CLAUDE.md waits for the
  third instance. **Extract on the third, not before.**
- **ADR-0003's retirement rule.** A failed fill retires the stream; 2.2.0 kept that
  for a refused allocation, because the bump arena frees nothing, so a refusal is not
  one a later fill could wait out. A host can now route prani's allocations to an arena
  of its own (`alloc_push`, cyrius 6.7.19), but since 2.4.0 a fill allocates nothing, so
  none is left to refuse. **Revisit if a fill ever allocates again.**
- **svara's sample-rate floor is a measurement.** It moved once, from >1000 Hz to
  >1200 Hz at svara 3.5.4. `tests/hardening.tcyr`'s F12 group pins 1200/1201 and
  7500/7501 with controls. **If those controls fail, re-measure; do not hardcode the
  floor in prani** (ADR-0001).
- **prani's excitation gain is solved against svara's pulse.** `PR_TR_EXC_GAIN`
  (ADR-0007) divides svara's `SV_G_ROSENBERG_GAIN` back out, so a recalibration of that
  constant flows through, but a change to the pulse's shape does not.
  `tests/voice.tcyr` pins the calibration and `tests/tract.tcyr` the svara facts it
  rests on. **If either fails on a svara bump, re-solve the gain by the method in
  `src/tract.cyr`. Do not nudge it.**
- **Re-running the Rust comparison depends on crates.io.** The tree at tag `2.0.3`
  has no `Cargo.lock`. 2.3.0 built it offline from the local cargo cache, which
  resolved svara 1.0.0, naad 1.2.5 and hisab 1.4.0, and recorded the f32-vs-f32
  comparison in `docs/benchmarks.md`. **Revisit only for a fresh comparison.**
