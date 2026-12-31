# prani — Current State

> Refreshed every release. CLAUDE.md is preferences/process/procedures
> (durable); this file is **state** (volatile).

## Version

**2.4.2** — the memory of a call comes from where the host says. Every constructor has a form
that takes an Allocator, `..._a(al, ...)`, and an object takes from it what it needs later
([ADR-0019](../adr/0019-constructors-take-an-allocator.md)). kiran asked for it: a program
that has started a thread can't lead `alloc` elsewhere any more, and each howl left 8 kB
behind. prani makes the storage of svara's tract and source itself for it, so a refused
allocation anywhere in a tract is `PRANI_ERR_ALLOC`, where svara ended the process at 18 of
29. No sample changed, in either format.
**4620 assertions / 24 suites, in each format.** Consumers need **cyrius 6.7.23
or later**, in either format. Audit exit 0, and both builds are warning-free.

On top of **2.4.1** — three repairs to how prani sounds, from the first time its animals were heard,
in kiran. A voice goes on from block to block, where its source, what rang in its mouth and
a bird's two tones began anew every 20 ms
([ADR-0016](../adr/0016-a-voice-goes-on-from-block-to-block.md)). All voices are at one
level before anything is added to them: the calls that the species are known for lie within
5.3 dB, from 47 ([ADR-0017](../adr/0017-all-voices-at-one-level.md)). A stream is the whole
call, to the last bit, since there is one loop for both
([ADR-0018](../adr/0018-a-stream-is-the-whole-call.md)). Every call's samples changed.
**2940 assertions / 23 suites, in each format.** Consumers need **cyrius 6.7.23
or later**, in either format. Audit exit 0, and both builds are warning-free.

On top of **2.4.0** — cyrius 6.7.24. Both float formats now compile the same source: cyrius 6.7.23
made an `#inline` body free, so the generated f64 build is gone
([ADR-0010](../adr/0010-two-float-formats.md)). A render takes the room it needs once,
which cyrius 6.7.21 made possible: a 1 s howl retains 363,144 B, from 1,095,760. A tract
keeps one svara glottal source and restarts it, which svara 3.15.0 made possible, so a
stream fill retains nothing. No sample moved: a sweep of 33.2 million hashes the same as
2.3.3's in each format, on x86_64 and, under qemu, on aarch64. The JSON decoders refuse
more: text that is not UTF-8 (a preset's name included), raw control bytes, and for the
derived ones a cut document or a repeated key. The derived ones also read some values
differently with no error: a number in quotes was that number in the pairs form, and is 0
([input-ranges.md](../architecture/input-ranges.md#a-json-document-240)).

On top of **2.3.3** — the specified formant widths
([ADR-0015](../adr/0015-a-formant-renders-the-width-it-is-specified.md)). svara renders
a bandwidth b about b · sin(2πf/sr) wide, so a wolf's 100 Hz F1 was 6 Hz wide at
44.1 kHz. prani now hands svara the bandwidth at which it renders the width specified,
at every rate, and ADR-0007's gain is re-solved for the wider resonances (−3.78 dB, from
+7.37).

On top of **2.3.2** — the 2.3 sweep ([audit](../audit/2026-11-17-2.3-audit.md)): 25 findings
and six surviving mutants in the 2.3 work, and one older defect verification found, all
repaired. A formant past Nyquist is
placed in band rather than costing the voice all five
([ADR-0013](../adr/0013-a-formant-past-nyquist-is-placed-in-band.md)), a render at any
rate is held to the same call at 44.1 kHz, where 8 kHz was 19 dB louder
([ADR-0014](../adr/0014-a-render-does-not-depend-on-the-sample-rate.md)), voice's own
biphonation and subharmonic sources are held to Nyquist, and the f32 build keeps
every absolute position in f64, the Doppler resampler's included.

On top of **2.3.1** — the deferred decisions. A pitch the sample rate cannot represent is
refused ([ADR-0011](../adr/0011-a-pitch-past-nyquist-is-refused.md)), and a steady
wind adds no Doppler shift
([ADR-0012](../adr/0012-a-steady-wind-does-not-shift-the-pitch.md)). CI and the
release workflow fetch cyrius's installer at the pinned tag.

On top of **2.3.0** — two float formats
([ADR-0010](../adr/0010-two-float-formats.md)). A real is f64 by default and f32 when
the build defines `PRANI_F32`, from one bundle. The f32 build is held to accuracy
against the f64 build. Its render levels are within a relative 6.4e-7, its single
computations within an ulp or two, and an oscillator's time and phase stay f64.
Documents carry f64 bit patterns in both builds. The 2.2.1 work
underneath is unchanged ([audit](../audit/2026-11-17-audit.md),
[ADR-0009](../adr/0009-renders-do-not-depend-on-how-they-are-cut.md)).

Standing facts from 2.0.14: `f64_to` saturates, so a count is ranged in f64 before the
cast, and one vec holds at most `VEC_CAP_MAX` (2^28 samples), so every path that builds
one buffer refuses a longer count first (`prani_buffer_count_ok`).
`stream_new` keeps 2^53 and carries anything longer.

## Toolchain

- **Cyrius pin**: `6.7.24` (in `cyrius.cyml [package].cyrius`).
- `lib/` is a clean resolve at that pin: 47 files, 43 byte-identical to the
  snapshot (sakshi **2.7.1**, bayan **1.11.7** and ganita **1.5.1** among them) and
  svara/naad/hisab/goonj byte-identical to their tags' `dist/`. `cyrius deps --verify`
  passes all 47, and `cyrius deps --locked` confirms `lib/` and the lock are what the
  tags resolve. After a pin move, delete `cyrius.lock` and re-run `cyrius lib sync`
  then `cyrius deps`: deps keeps old commit rows beside the new ones. Then drop
  `lib/hashmap_fast.cyr`, which `lib sync` copies and nothing includes:
  `rm lib/hashmap_fast.cyr && cyrius deps --lock`, or `cyrius deps` names it on every
  build. `--full` copies the whole snapshot, which this project does not want.
- Build: `cyrius build src/main.cyr build/prani` (f64); add `-D PRANI_F32` for f32.
- **Two formats** (ADR-0010): every suite runs in each, `cyrius test` and
  `cyrius test -D PRANI_F32`. Both compile `src/`; `sh scripts/check-format.sh` fails on
  an f64 value in the code they share.
- Test ONE suite: `cyrius test tests/<mod>.tcyr`; all of them: `cyrius test tests`.
  `cyrius tests` is gone since cyrius 6.7.12.
- Bundle: `cyrius distlib` → `dist/prani.cyr` (reads `[lib].modules`). There is no
  `dist/prani.deps`: distlib 6.6.18+ names only what a fold needs beyond its named
  deps, and for prani that is nothing. `src/main.cyr`, the benches and the examples
  include the bundle, so run `distlib` after a `src/` change or they see stale code.
- Gate: `cyrius audit` (fmt · lint · docs · tests · bench). Since cyrius 6.7.12 its
  fmt stage takes `cyrfmt --check`'s verdict, so the per-file check and the audit
  agree: a 4-space continuation step passes, as does the canonical 2.
- **Parallel-porting concurrency**: every `cyrius …` call re-resolves deps and
  races on `cyrius.lock`. Serialize all toolchain calls behind
  `flock <scratch>/prani-build.lock cyrius …`.

## Source

- Rust reference: 3,527 lines across 17 files, frozen at tag `2.0.3` and read
  with `git show 2.0.3:rust-old/src/<file>.rs`
  ([ADR-0004](../adr/0004-cite-the-oracle-by-tag.md)). `lib.rs`
  (organization/prelude) and `math.rs` (f32 transcendental wrappers, folded into
  `f64_*` builtins) carry no independent Cyrius module.
- Cyrius port: `src/main.cyr` (smoke) + 15 per-module `src/*.cyr` (+
  `logging.cyr`, which has no Rust counterpart), each validated by `tests/*.tcyr`.
  Since 2.3.0, `src/real.cyr` (the float format) comes first.

## Dependencies

Consumed as Cyrius distlib bundles (git+tag in `cyrius.cyml`):

- **svara** 3.15.0 — glottal source, formant filter, vocal tract (the excitation
  + resonance engine tract/voice bridge to). Its pulse peaks at
  `SV_G_ROSENBERG_GAIN`, which `src/tract.cyr` divides back out (ADR-0007).
- **naad** 2.3.6 — biquad filters (noise-only bandpass shaping).
- **hisab** 3.6.0 — `ease_in_out_smooth` (envelope curves) + transitive math.
- **goonj** 2.4.0 — referenced transitively by the svara/naad bundles.
- stdlib: syscalls, string, alloc, str, fmt, vec, io, args, assert, math, ganita,
  hashmap, bayan, tagged, fnptr, callback, bench, **sakshi**. sakshi (2.7.1, the
  snapshot's copy) is called by svara, goonj and `src/logging.cyr`. It is a leaf
  since 2.1.2; through 2.1.1 it was a `[deps.sakshi]` package.

This is the matched set for cyrius 6.7.24, and it moves together. svara 3.15.0, naad
2.3.6, hisab 3.6.0 and goonj 2.4.0 each pin 6.7.24 exactly, svara pins the other
three at these tags, and naad and goonj both pin hisab 3.6.0. As of 2.4.0 each was
also its project's newest tag. hisab 3.6.0 sets the consumers' floor: it declares
functions that return `f32`, which cyrius takes since 6.7.23.

## Port progress

**15 / 15 Rust modules ported (+ `logging.cyr`) — PORT COMPLETE.** Parity
per-module in [`port-audit.md`](port-audit.md).

| Layer | Modules | Status |
|-------|---------|--------|
| L0 foundation | error, rng, dsp | ✅ |
| L0/L1 leaves | spatial, vocalization, fatigue, emotion | ✅ |
| L1 spine | sequence, species, bridge | ✅ |
| L2 svara bridge | tract | ✅ |
| L3 orchestration | voice | ✅ |
| L4 composites | preset, stream | ✅ |
| L5 FFI | ffi | ✅ |

Delivered solo (foundation + keystone vocalization/sequence) + dependency-ordered
parallel workflow waves (leaves → tract+bridge → voice → preset+stream → ffi),
each integrated and independently re-verified in the main tree against the
oracle at `2.0.3`.

## Tests

`cyrius audit` is green end to end as of 2.4.2: fmt · lint · docs · tests · bench,
**exit 0**. 24 suites / **4620 assertions, in each format** (770 at 2.0.3;
2.0.4 added 430 closing the parity shortfalls — see
[`rust-test-parity.md`](rust-test-parity.md)), plus the decoders' fuzz harness,
`tests/prani.fcyr` (2.2.1). Measured with `for t in tests/*.tcyr; do cyrius test $t;
done` and the same with `-D PRANI_F32`, summing each total. CI runs the audit and a
`dist/` bundle-coherence check on every push, as of 2.0.4 — plus
`scripts/run-examples.sh` (2.0.6), `scripts/bench-check.sh` (2.0.11), and since 2.3.0
the f32 build's suites, examples and fuzz harness, and since 2.4.0
`scripts/check-format.sh`.
Before 2.0.4 it ran only build + test, so fmt · lint · docs · bench were local-only.

`tests/real.tcyr` (2.3.0, **49** assertions at 2.4.0) is the format layer's suite: the
primitives' NaN, signed-zero and saturation behaviour in both formats, integers in
the format, the f64 time base, and document portability (the same bytes from either
build). `tests/realt.cyr` holds the shared helpers: `assert_real` is exact in the f64
build and within a measured ulp budget in the f32 build; since 2.3.2 a NaN, or an
f32-build word with high bits set, fails it in both.

`tests/hardening.tcyr` (added 2.0.3 at 53 assertions, **350** at 2.4.1) is the
P(-1) sweeps' regression suite — one group per repaired finding, each written so it FAILS on
the tree before it (the memory-safety groups crash the process there). Every group
carries controls so it cannot pass vacuously. It also holds the two allocation
budgets, measured with `alloc_used()` rather than asserted as wall-clock.

`tests/allocrefused.tcyr` (2.2.0, **185** assertions at 2.4.2) is the allocation contract's
proof. It redefines `prani_alloc_raw` to refuse each of prani's own requests in
every public path, singly and from then on, and requires exactly `PRANI_ERR_ALLOC`
back. It redefines the stdlib `alloc` too, and refuses there each request that a whole
tract makes, so one that went past prani's allocator would be found. Eight mutants each fail it (CHANGELOG 2.2.0, *Verified*).
`scripts/check-alloc.sh` (CI) keeps every allocation where the suite can see it.

`tests/allocator.tcyr` (2.4.2, 1,687 assertions) runs every form that takes an Allocator against
the one without `_a`, out of an Allocator whose bytes arrive full of 0x41: the same bits, for
every call of every species, nothing taken from `alloc`, and `PRANI_ERR_ALLOC` for each request
refused, alone and with all after it. Then two threads make a wolf howl at once, each in an arena
of its own. Its first groups hold the tract, the source and the filter that prani builds to
svara's and naad's own, word for word.

`tests/layers.tcyr` (2.2.1, 45 assertions) pins the RMS of 15 renders to a relative
1e-9 in the f64 build (1e-6 in f32): every synthesis layer past the tract. A level move
is a failure there, and the 14 mutants in the 2.2.1 audit report each fail it **in the
f64 build**. At the f32 build's tolerance not all do: the file says so for the
fire-breath mutant (audit C6, 2.3.2). Re-record a level only with the
change that moves it, and name it in that release's notes.

`tests/calls.tcyr` (2.4.1, 22 assertions) asks of whole calls what a listener would notice:
no block over and over, no click where two blocks meet, one level for all voices, nothing
past full scale. Of 2.4.0's calls it fails 18.

One `tests/<module>.tcyr` per module, cross-checked against the Rust oracle
serde roundtrip tests INCLUDED (serde restored in 2.0.1 via `#derive(Serialize)`
+bayan, f64 fields as lossless i64 bit patterns); Display-string tests dropped.
svara-independent math asserted at exact f64 bit patterns; full synthesis paths
(through svara's DSP, where f32→f64 diverges) asserted structurally
(non-error + exact length + all-finite + bit-identical determinism) **and, since
2.0.4, by magnitude** — peak / energy against the oracle's own bars. Before that,
an all-zero buffer satisfied every synthesis assertion in the project.

## Consumers

- **kiran** (game engine), **joshua** (game manager) — once they port up the stack.

## In flight

Nothing. The port is complete, on the cyrius 6.7.24 matched dep set, audited
(2.0.3), re-verified against the oracle's tests (2.0.4), and range-guarded (2.0.5), exercised by runnable examples (2.0.6), measured against the oracle (2.0.7), no longer carrying it (2.0.8), with its two measured perf defects repaired (2.0.10), with a gate that would catch the next one (2.0.11), reporting a refused allocation (2.2.0), swept a second time (2.2.1), built in two float formats (2.3.0), its 2.3 work swept (2.3.2), its formants rendered the widths specified (2.3.3), its renders held to one allocation each (2.4.0), and its calls repaired as they are heard (2.4.1).

**Open work lives in [`roadmap.md`](roadmap.md)**, not here. It is open work
only, and **2.0.x was one arc with one destination: retiring `rust-old/`** — it
reached it in 2.0.8, and 2.0.9–2.0.11 then repaired what the arc's own
measurements found. The gate was preserve-first, the same one svara and goonj
used — nothing the oracle still held could be lost:

| | |
|---|---|
| ~~**2.0.4**~~ | ✅ **Done** — parity re-verification + all 41 shortfalls closed; recovery rule in [ADR-0004](../adr/0004-cite-the-oracle-by-tag.md). Ledger: [`rust-test-parity.md`](rust-test-parity.md). |
| ~~**2.0.5**~~ | ✅ **Done** — input-range validation (109 guards, [`input-ranges.md`](../architecture/input-ranges.md)), plus the svara 3.5.4 bump that fixed the (1000, 7500] abort. |
| ~~**2.0.6**~~ | ✅ **Done** — five examples, run by CI; `streaming.cyr` drives the full FFI lifecycle, satisfying the consumer-green condition. |
| ~~**2.0.7**~~ | ✅ **Done** — the Rust comparison, captured while the oracle still builds. **The arc's only hard ordering constraint.** |
| ~~**2.0.8**~~ | ✅ **Done** — `rust-old/` retired, after a **297-citation** reference sweep across 53 maintained files (the gate's own estimate of 83 across 42 was stale), tags pushed to `origin`, and a green tree with the directory moved aside. **The arc is complete.** |
| ~~**2.0.9 + 2.0.10**~~ | ✅ **Done** — stream allocation 8,800 → 512 B/call; `emotion_evaluate` 154 → 114 ns. |
| ~~**2.0.11**~~ | ✅ **Done** — allocation hard-gated (`allocbudget.tcyr`), timing recorded against a committed baseline. |

**Decided 2026-08-31: consumer-green is not a hard gate on 2.0.8**, on the
condition that 2.0.6's `streaming.cyr` drives the full FFI lifecycle. The arc now
has an end date rather than being blocked on kiran/joshua ports with no date.

**2.x** carries what changes the public surface (2.3.0's f32 lane; 2.2.0's
allocation-failure contract has shipped) or is blocked outside this repo
(consumer-green). Five watch items
are recorded there too, with the condition that would schedule each.
