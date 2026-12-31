# prani — Benchmarks

Run with:

```sh
cyrius bench tests/prani.bcyr
```

Two groups. **Group A** is the historical series tracked since 2.0.0. **Group B**
mirrors the Rust oracle's criterion suite one-for-one — same species, same
vocalizations, same durations, same 44100 Hz — so the two harnesses can be lined
up mechanically. Group B was added in **2.0.7**, the milestone that had to run
before the Rust oracle could be [retired](development/roadmap.md).

## Per-apparatus coverage (Group B)

Every vocal apparatus is now benchmarked. Before 2.0.7 only the laryngeal path
was, so **a regression in syringeal, stridulatory, vibratile or noise-only
synthesis was invisible.**

x86_64 Linux, AMD Ryzen 7 5800H, single core, cyrius 6.5.36, prani 2.0.6 on
svara 3.5.4. Measured 2026-08-31.

| Apparatus | Benchmark | Time | ns/sample | × realtime |
|---|---|---:|---:|---:|
| laryngeal | `wolf_howl_1s` | 21.92 ms | 497 | 46× |
|  | `lion_roar_1s (infrasonic)` | 21.96 ms | 498 | 46× |
|  | `dragon_roar_1s (subharmonic)` | 23.29 ms | 528 | 43× |
|  | `crocodilian_rumble_1s (subharmonic)` | 21.93 ms | 497 | 46× |
|  | `wolf_howl_shout_1s (vocal effort)` | 21.35 ms | 484 | 47× |
|  | `wolf_alarm_howl_1s (intent)` | 15.29 ms | 495 | 46× |
|  | `cat_purr_500ms (purr path)` | 7.94 ms | 360 | 63× |
|  | `stream_wolf_howl_1s (streaming)` | 17.93 ms | 407 | 56× |
| syringeal | `songbird_trill_500ms` | 11.55 ms | 524 | 43× |
|  | `crow_screech_500ms` | 9.49 ms | 430 | 53× |
| stridulatory | `cricket_stridulate_300ms` | 2.36 ms | 178 | 127× |
| vibratile | `bee_buzz_300ms` | 2.52 ms | 190 | 119× |
| noise-only | `snake_hiss_500ms` | 2.73 ms | 124 | 183× |

**Per-sample cost is essentially rate-independent**, which is the useful number:
~497 ns/sample for a full laryngeal howl regardless of duration or rate. The
apparatus spread is real — noise-only is 4× cheaper per sample than laryngeal
(124 vs 497 ns) because it has no glottal source and no formant bank, just shaped
noise through one naad bandpass.

## The Rust comparison

> **Dated 2026-08-31.** Both harnesses on one host, in one sitting. This is the
> comparison [`roadmap 2.0.7`](development/roadmap.md) required before the oracle
> could be retired, because after removal it can only be run from a tag.

| Benchmark | Rust oracle (f32) | Cyrius port (f64) | Ratio |
|---|---:|---:|---:|
| `crow_screech_500ms` | 546 µs | 9.49 ms | **17.4×** |
| `stream_wolf_howl_1s` | 1.079 ms | 17.93 ms | **16.6×** |
| `crocodilian_rumble_1s` | 1.375 ms | 21.93 ms | **16.0×** |
| `wolf_howl_shout_1s` | 1.338 ms | 21.35 ms | **16.0×** |
| `dragon_roar_1s` | 1.467 ms | 23.29 ms | **15.9×** |
| `wolf_howl_1s` | 1.391 ms | 21.92 ms | **15.8×** |
| `lion_roar_1s` | 1.394 ms | 21.96 ms | **15.7×** |
| `cat_purr_500ms` | 505 µs | 7.94 ms | **15.7×** |
| `songbird_trill_500ms` | 741 µs | 11.55 ms | **15.6×** |
| `wolf_alarm_howl_1s` | 982 µs | 15.29 ms | **15.6×** |
| `bee_buzz_300ms` | 176 µs | 2.52 ms | **14.3×** |
| `snake_hiss_500ms` | 191 µs | 2.73 ms | **14.2×** |
| `cricket_stridulate_300ms` | 238 µs | 2.36 ms | **9.9×** |
| `emotion_evaluate` | 3.20 ns | 151 ns | **47×** |

**The port is ~16× slower than the oracle**, median **15.7×** across the 13
synthesis benchmarks, in a tight 9.9×–17.4× band. A uniform ratio across
unrelated code paths points at something systemic in the substrate rather than
one slow algorithm.

### Two figures this project has published were wrong

| Claim | Where | Measured |
|---|---|---|
| oracle does *~1000× realtime* | this file, since the port began | **719×** |
| port does *~236× realtime* | this file, 2.0.0–2.0.6 | **45.6×** |

The port's 236× was an **artifact of the 8 kHz benchmark**, not a throughput
figure. Per-sample cost barely moves with rate — 533 ns/sample at 0.05 s @ 8 kHz
against 497 ns/sample at 1.0 s @ 44100 Hz — so a benchmark at one eighth the
rate renders one eighth the samples and looks eight times more real-time than
the library actually is. **Quote ns/sample, or quote realtime with its rate.**

### What the 15.7× is, and is not

⚠ **Three things differ between those two columns, and only one is the port.**

| | Rust oracle | Cyrius port |
|---|---|---|
| float width | **f32** | **f64** |
| DSP stack | svara 1.0.0 / naad 1.0.0 / hisab 1.2.0 | svara **3.5.4** / naad **2.2.2** / hisab **2.11.2** |
| compiler | LLVM, `cargo --release` | cycc 6.5.36 |

Three major versions of the DSP dependency sit inside that ratio, and svara 3.x
added work 1.0.0 never did — subglottal coupling, a nasal antiformant,
source-filter interaction. **This measures the two stacks as shipped, not one
algorithm in two languages,** and it is not evidence that Cyrius is 15× slower
than Rust. The honest prior is that codegen dominates and float width is second.

The float-width variable was closed in 2.3.0, as far as prani alone can close it:
prani builds in f32 too ([ADR-0010](adr/0010-two-float-formats.md)), with svara and
naad still f64 on both sides of the per-sample calls. The f32-vs-f32 comparison
below finds that float width does not explain the gap.

## The two float formats (2.3.0)

> **Dated 2026-11-17.** Six rounds on one host, each running tag 2.2.1, this tree's
> f64 build and its f32 build back to back. The medians of the per-round ratios are
> quoted, as for every comparison in this file.

```sh
cyrius bench tests/prani.bcyr                 # the f64 build
cyrius bench -D PRANI_F32 tests/prani.bcyr    # the f32 build
```

| Benchmark | f64 build ÷ 2.2.1 | f32 build ÷ f64 build |
|---|---:|---:|
| `dcblocker_process (per-sample)` | 1.062× | 1.222× |
| `prani_rng_next_f32 (per-sample)` | 1.000× | 1.091× |
| `emotion_evaluate (per-frame)` | 1.014× | 1.311× |
| `crvoice_vocalize wolf_howl_0.05s@8k` | 0.994× | 1.055× |
| `wolf_howl_1s` | 0.996× | 1.050× |
| `cat_purr_500ms` | 0.992× | 1.063× |
| `cricket_stridulate_300ms` | 0.997× | 1.159× |
| `dragon_roar_1s` | 1.005× | 1.094× |
| `snake_hiss_500ms` | 1.009× | 1.078× |
| `songbird_trill_500ms` | 0.998× | 1.100× |
| `lion_roar_1s` | 1.003× | 1.085× |
| `wolf_alarm_howl_1s` | 0.997× | 1.051× |
| `bee_buzz_300ms` | 1.001× | 1.143× |
| `crow_screech_500ms` | 1.009× | 1.005× |
| `crocodilian_rumble_1s` | 1.002× | 1.085× |
| `wolf_howl_shout_1s` | 0.997× | 1.050× |
| `stream_wolf_howl_1s` | 1.019× | 0.997× |
| `emotion_evaluate` | 1.000× | 1.301× |

**The f64 build is 2.2.1's speed**, a median of medians of **1.001×**, every synthesis benchmark within 0.992–1.019×. Its code was
2.2.1's: through 2.3.3 `src/f64/` spelled each primitive as its builtin ([ADR-0010](adr/0010-two-float-formats.md)).

**The f32 build is **1.085×** the f64 build today, and the cost is cycc's `#inline`,
not f32 arithmetic.** Before the generated twins, the f64 build compiled the same
primitives the f32 build does, and measured 1.087× 2.2.1, with `emotion_evaluate` at
1.30×, the cricket at 1.18× and the bee at 1.14×. The f32 build's profile against
f64 is the same: `emotion_evaluate` 1.30–1.31×, the cricket 1.16×, the bee 1.14×, 1.085× overall. cycc 6.7.18 copies each argument of an `#inline`
replay into a slot of its own, so a primitive costs a store and a load that the
builtin does not. When cycc stops copying, the f32 build stops paying it.
`crow_screech` and the stream run at parity, because most of their time is in svara,
which is f64 in both.

*Since 2.4.0:* cycc stopped copying in cyrius 6.7.23, and both builds compile the same
source. The next section has the figures.

### What 2.4.1's repairs cost

> **Dated 2026-12-30.** Seven rounds on one host, 2.4.0 and 2.4.1 alternating in both
> formats, the fastest of the seven quoted. The load was 5 to 7 on 16 threads.

| Benchmark | 2.4.0 | 2.4.1 | f64 | f32 |
|---|---:|---:|---:|---:|
| `crvoice_vocalize wolf_howl_0.05s@8k` | 0.076 ms | 0.248 ms | 3.26× | 3.26× |
| `wolf_howl_1s` | 7.26 ms | 8.36 ms | 1.15× | 1.16× |
| `cat_purr_500ms` | 2.08 ms | 3.04 ms | 1.46× | 1.44× |
| `cricket_stridulate_300ms` | 1.32 ms | 1.98 ms | 1.50× | 1.49× |
| `dragon_roar_1s` | 8.09 ms | 9.01 ms | 1.11× | 1.14× |
| `snake_hiss_500ms` | 1.24 ms | 1.71 ms | 1.39× | 1.39× |
| `songbird_trill_500ms` | 4.55 ms | 5.62 ms | 1.24× | 1.26× |
| `lion_roar_1s` | 7.53 ms | 8.31 ms | 1.10× | 1.14× |
| `wolf_alarm_howl_1s` | 5.09 ms | 6.04 ms | 1.19× | 1.21× |
| `bee_buzz_300ms` | 1.53 ms | 2.26 ms | 1.48× | 1.47× |
| `crow_screech_500ms` | 2.63 ms | 3.54 ms | 1.34× | 1.34× |
| `crocodilian_rumble_1s` | 7.46 ms | 8.29 ms | 1.11× | 1.15× |
| `wolf_howl_shout_1s` | 6.94 ms | 8.05 ms | 1.16× | 1.19× |
| `stream_wolf_howl_1s` | 5.08 ms | 8.26 ms | 1.63× | 1.64× |

The four rows that render no call did not move. A call now begins with 4/30 s of its voice,
to find its level (ADR-0017): 10 million instructions, 0.63 ms, whatever its length, which
is why the short ones grow most. Blocks of 5 ms add 3% (ADR-0016), and a stream makes the
whole call (ADR-0018). For a stream, `stream_new` pays for the level, and a block of 5 ms
is some 0.04 ms of a howl.

| Instructions retired, the whole suite | f64 | f32 |
|---|---:|---:|
| 2.4.0 | 23,370 M | 23,694 M |
| 2.4.1 | 30,369 M | 30,760 M |

### Both formats on cyrius 6.7.24 (2.4.0)

> **Dated 2026-12-25.** Seven rounds on one host, each running 2.3.3 on cyrius 6.7.18
> and 2.4.0 on 6.7.24 back to back in both formats, the fastest of the seven quoted. The
> host was busy (load about 70 on 16 threads), so read the ratios, not the times.

| Benchmark | f64: 2.4.0 ÷ 2.3.3 | f32: 2.4.0 ÷ 2.3.3 |
|---|---:|---:|
| `dcblocker_process (per-sample)` | 0.46× | 0.44× |
| `prani_rng_next_f32 (per-sample)` | 0.66× | 0.59× |
| `emotion_evaluate (per-frame)` | 0.66× | 0.50× |
| `crvoice_vocalize wolf_howl_0.05s@8k` | 0.59× | 0.51× |
| `wolf_howl_1s` | 0.54× | 0.56× |
| `cat_purr_500ms` | 0.51× | 0.53× |
| `cricket_stridulate_300ms` | 0.58× | 0.58× |
| `dragon_roar_1s` | 0.58× | 0.52× |
| `snake_hiss_500ms` | 0.62× | 0.55× |
| `songbird_trill_500ms` | 0.53× | 0.51× |
| `lion_roar_1s` | 0.53× | 0.51× |
| `wolf_alarm_howl_1s` | 0.54× | 0.50× |
| `bee_buzz_300ms` | 0.57× | 0.59× |
| `crow_screech_500ms` | 0.53× | 0.58× |
| `crocodilian_rumble_1s` | 0.54× | 0.52× |
| `wolf_howl_shout_1s` | 0.53× | 0.51× |
| `stream_wolf_howl_1s` | 0.50× | 0.53× |
| `emotion_evaluate` | 0.59× | 0.50× |

**Both builds take about half the time they did.** Instructions retired do not depend on
the host's load, and say the same for the whole suite:

| | f64 | f32 |
|---|---:|---:|
| 2.3.3 on cyrius 6.7.18 | 44,196 M | 45,848 M |
| 2.3.3's source on cyrius 6.7.24, with its dependencies | 23,850 M | 24,214 M |
| 2.4.0 | 23,371 M | 23,695 M |

So the gain is the compiler's and svara's, and prani's own part of it is 2%: the
glottal source each block no longer builds, and the buffers that no longer grow. The f32
build runs **1.014×** the f64 build's instructions. `src/f64/` could go because the f64
build runs 23,371 M through the primitives and 23,373 M with each spelled as its builtin.

The comparison with the Rust below was not repeated.

### The Rust comparison, f32 against f32 (2.3.0)

> **Dated 2026-11-17**, one sitting, on a host another session was loading (load
> 3.3–4.0, single-threaded harnesses on an 8-core part). prani's f32 bench ran
> immediately before and after criterion; the faster of the two is quoted, and they
> agreed within 3.2%. The oracle is tag `2.0.3`, built offline from the local cargo
> cache, which resolved svara 1.0.0, naad 1.2.5 and hisab 1.4.0 (there is no
> `Cargo.lock` in the tree), with cargo 1.100.

| Benchmark | Rust oracle (f32) | prani f32 build | Ratio |
|---|---:|---:|---:|
| `bee_buzz_300ms` | 195 µs | 3.22 ms | **16.5×** |
| `songbird_trill_500ms` | 759 µs | 8.61 ms | **11.3×** |
| `snake_hiss_500ms` | 212 µs | 2.41 ms | **11.3×** |
| `cricket_stridulate_300ms` | 257 µs | 2.73 ms | **10.6×** |
| `dragon_roar_1s` | 1.55 ms | 16.3 ms | **10.5×** |
| `crocodilian_rumble_1s` | 1.46 ms | 14.9 ms | **10.2×** |
| `lion_roar_1s` | 1.47 ms | 15.0 ms | **10.2×** |
| `wolf_howl_1s` | 1.46 ms | 14.3 ms | **9.8×** |
| `wolf_howl_shout_1s` | 1.42 ms | 13.8 ms | **9.7×** |
| `wolf_alarm_howl_1s` | 1.04 ms | 10.0 ms | **9.6×** |
| `crow_screech_500ms` | 568 µs | 5.30 ms | **9.3×** |
| `stream_wolf_howl_1s` | 1.13 ms | 10.0 ms | **8.9×** |
| `cat_purr_500ms` | 556 µs | 4.33 ms | **7.8×** |
| `emotion_evaluate` | 6.84 ns | 95 ns | 13.9× (timer floor: not comparable) |

**Float width is not the gap.** Across the 13 synthesis benchmarks the f32 build is a
median **10.2×** the oracle (7.8–16.5×), and the f64 build, from the same sitting's
rounds, **9.3×** (7.3–14.4×). Matching the oracle's width moved the ratio the wrong
way, by the f32 build's 1.085× above. What remains is codegen and the stacks
themselves: svara 3.14.0 does work svara 1.0.0 never did (above), and the oracle's
naad and hisab resolved to newer 1.x releases than 2.0.7's.

The ratio is smaller than 2.0.7's 15.7× (f32 oracle against the f64 port then). Many
things moved between the two sittings: two and a half months of cyrius releases
(6.5.36 → 6.7.18), svara 3.5.4 → 3.14.0, ADR-0007's and ADR-0009's render changes, the oracle's
dependency resolution, and the host's load. This comparison does not separate them,
and no figure here is a claim about one of them alone.

## Method

- **Host**: x86_64 Linux 7.1.10, AMD Ryzen 7 5800H, single core, no pinning, no
  governor changes. Both harnesses run back to back on an otherwise idle machine.
- **Rust**: `cargo bench --bench benchmarks` at `--release`, criterion defaults
  (3 s warmup, 100 samples), `CARGO_TARGET_DIR` **outside the repo** so the
  oracle tree stayed unmodified. The point estimate is quoted.
- **Cyrius**: `cyrius bench tests/prani.bcyr`, batch pattern
  (`bench_batch_start` / loop / `bench_batch_stop`), one batch mean per benchmark.
- ⚠ **The two harnesses do not measure identically.** `lib/bench.cyr` **measures
  the timer floor and subtracts it from every sample** (cyrius 6.5.19+; 1.33 µs
  on this host); criterion does not. Criterion also warms up, adapts its sample
  count and rejects outliers; the Cyrius harness reports one batch mean, so its
  min/max columns equal the mean by construction and must not be read as a
  distribution. At millisecond scale the floor is noise, but at
  `emotion_evaluate`'s 3 ns it is **400× the measurement** — which is why that
  row's 47× ratio is not comparable to the synthesis rows and is reported
  separately.
- **Voice construction is outside the timed loop** in Group B, matching
  criterion. Group A's `wolf_howl_0.05s@8k` deliberately builds a voice per
  iteration (a cold call from a game engine), which is why the two groups'
  wolf-howl numbers are not comparable to each other either.
- **`wolf_alarm_howl_1s` renders 0.7 s, not 1.0 s** — Alarm's `duration_scale`
  is 0.7. Its realtime figure is computed on the audio actually produced;
  reading it as a 1.0 s call would overstate it by 43%.
- **Three known mirror inexactnesses**, all small against a millisecond: the
  oracle's `voice.clone()` into `SynthStream::new` has no port analogue (the
  handle is passed directly); `vec![0.0f32; 512]` becomes `vec_new()` + 512
  pushes, so ~6 doubling reallocs against Rust's one allocation, inside the
  timed region as criterion has it; and `black_box` has no equivalent, so results
  are assigned to a sink — cycc's DCE is function-granularity, so a call is never
  elided, but this is a difference in kind rather than spelling.

## Group A — the historical series

Tracked since 2.0.0 on the same host and harness. Kept unchanged so the series
stays comparable; **do not renumber or reparameterise these.**

| Benchmark | 2.0.11 | 2.0.7 | 2.0.3 | 2.0.2 | 2.0.0 | Notes |
|---|---|---|---|---|---|---|
| `dcblocker_process` | **19 ns/sample** | 19 ns | 19 ns | 20 ns | 19 ns | Single-pole DC blocker on every synthesis buffer. |
| `prani_rng_next_f32` | **14 ns/sample** | 14 ns | 14 ns | 14 ns | 15 ns | PCG32 draw (aspiration / jitter / shimmer). |
| `emotion_evaluate` (per-frame) | **114 ns** | 151 ns | 69 ns | 70 ns | 83 ns | 2.0.10 recovered 37 of the 82 ns 2.0.5's guards cost; the rest is guarded evaluation. |
| `crvoice_vocalize` wolf howl 0.05 s @ 8 kHz | **~216 µs** | ~213 µs | 211 µs | 214 µs | 227 µs | Cold call: builds a fresh voice each iteration. |

The 2.0.11 column is re-measured, three consecutive runs on the host in Method
below: 19–20, 14–15, 111–113 ns and 215.6–222.1 µs. Treat a single-digit-percent
move between columns as host noise, not as a result —
[`benches/baseline.csv`](../benches/baseline.csv) is what
`scripts/bench-check.sh` actually diffs against.

**`emotion_evaluate`: 69 → 151 → 114 ns.** 2.0.5's input-range guards cost 82 ns
on a per-frame path by validating the same two fields **four times** per call —
`evaluate` reaches both zone functions twice, through `select_vocalization` and
`select_intent`. 2.0.10 split each into a public checked wrapper over an internal
unchecked core (the `species_params_into` shape) and validates once at the entry
point, recovering 37 ns. **The remaining ~45 ns is the entry-point validation
itself and is not a defect** — guarded evaluation costs what it costs. Output is
bit-identical across a 6,451-state sweep.

⚠ **This row is why the benchmark harness cannot be trusted without a fresh
bundle.** `tests/prani.bcyr` measures `dist/prani.cyr` — deliberately, since that
is what consumers get — so a stale bundle reports the last bundled code. While
fixing this, `cyrius audit` read **155 ns** from a stale `dist/` for a change that
actually measured **114 ns**. CI now runs bundle coherence *before* the audit;
locally, run `cyrius distlib` before believing a bench number after editing
`src/`. Shipped in 2.0.11, along with the allocation gate below.

## Allocation budget

Cyrius's allocator is a bump arena that never frees, so an allocation on a
per-frame or per-block path is retained for the life of the process. These are
measured with `alloc_used()`, not calculated.

Since **2.0.11** they are a **hard gate**, not a note: `tests/allocbudget.tcyr`
budgets every benchmarked path and `cyrius audit` runs it. That is the deliberate
half of the split — `alloc_used()` is deterministic (same tree, same byte count,
any host, any load), so it can fail a build with no false-positive risk, whereas
wall-clock on a shared runner cannot. Timing is *recorded* instead, by
`scripts/bench-check.sh` against `benches/baseline.csv`. The cost is stated rather
than hidden: **2.0.5's `emotion_evaluate` regression would not have failed this
gate.** What it buys is a gate nobody will be tempted to switch off.

| Path | Budget | Why |
|---|---|---|
| `dcblocker_process`, `prani_rng_next_f32` | **0 B** | per-sample; one byte here is 44 KB/s retained |
| `prani_ffi_voice_set_size` | **0 B** | an RTPC a host calls per frame, per creature (pins 2.0.3's F7) |
| `emotion_evaluate` | ≤ **40 B/call** | one `PrEmotionOut`, which the caller receives — it is the result, not waste |
| `emotion_evaluate_into`, `fatigue_modifiers_into`, `bridge_perturbation_from_urgency_into` | **0 B** | 2.2.1's per-frame forms: the caller owns the result struct |
| `stream_fill_buffer` | **0 B** | the audio-callback path, the first fill included. **Was 8,800 B at 2.0.6** and up to 560 B at 2.3.3 |
| `crvoice_vocalize` | **its samples + ≤ 12 KB** | the returned buffer takes its room once since 2.4.0; the rest is the tract. A 1 s howl at 44.1 kHz retains 358,192 B, from 1,095,760 at 2.3.3 |
| `stream_next_block`, the two spatial effects | **one vec of the output's length** | exact |
| a bout, a chorus | **their calls + one vec of the output's length** | exact; a chorus keeps 48 B more |

Every budget carries a **control** — a `<= N` assertion passes trivially if the
path never runs — and the `crvoice_vocalize` budget is expressed as the marginal
cost of doubling the duration rather than an absolute byte count, so it cancels
fixed setup and survives any buffer-growth change while still catching per-block
overhead being retained.

**`stream_fill_buffer` retained one svara glottal source per 20 ms block through 2.3.3**,
560 B of it: 560, 560, 0, 560, 0 B across a 2,205-sample drain. Keeping one source and
carrying it on would have changed the audio, because a new source starts with a fresh
phase, jitter and shimmer. svara 3.15.0's `svara_glottal_restart` puts a source exactly
where a new one starts, so 2.4.0's tract kept one, each block restarted it, and the
samples were the ones a new source gave. 2.4.1 carries it on, as a decision of its own
([ADR-0016](adr/0016-a-voice-goes-on-from-block-to-block.md)): the restart was a buzz.

The two rows that started this, still asserted in `tests/hardening.tcyr` as O1/O2:

| Path | 2.0.2 | 2.0.3 |
|---|---|---|
| `prani_ffi_voice_set_size` | **168 B retained per call** (`sizeof(CreatureVoice)` 40 + `sizeof(SpeciesParams)` 128; 168,000 B over 1000 calls) | **0 B** |
| `crvoice_vocalize` block loop | one `SynthesisOptions` per 20 ms of audio, i.e. 50 per second, each retained | one per call |

At 60 fps across 100 creatures the first row was about 1 MB/second retained
permanently. svara's `streaming.cyr` states the rule it broke: *an allocation
inside an audio callback is not a leak that grows slowly, it is one that ends the
process.*

