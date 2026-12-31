# svara / naad bridge API — for porting tract.rs & voice.rs

The prani modules `tract` and `voice` wrap svara's vocal-synthesis primitives
(and naad's filters under `naad-backend`). This maps the Rust API those modules
call to the **ported Cyrius symbol names** in `lib/svara.cyr` / `lib/naad.cyr`
(resolved via cyrius.cyml). Verify against `../svara/src/{glottal,formant,tract}.cyr`
and `../naad/src/filter.cyr` if a signature looks off.

**Checked against svara 3.15.0 / naad 2.3.6** — the tags pinned in `cyrius.cyml`. The
check, made for 2.4.0, compared the body of each function below, and of everything it
calls, with svara 3.14.0's and naad 2.3.5's. No name or argument changed, and no sample
prani renders moved. One return gained a case: the two formant setters can answer
`SVARA_ERR_COMPUTATION`, noted on their rows. `svara_glottal_restart` is new.
Written as a porting map, kept as the standing description of the surface prani
consumes: **re-verify it on every svara or naad bump.** 2.0.3's CRITICAL was a
return value whose name and arity did not change while its *meaning* did.

## Return convention (svara)

svara constructors return **a heap pointer on success or a negative
`SVARA_ERR_*` code on failure** (pointers are large positives; errors are −1..−7, and
−7, `SVARA_ERR_STOPPED` since svara 3.15.0, comes only from `svara_sequence_stream`,
which prani does not call).
Detect failure with `svara_is_err(result)` or `result < 0`. prani maps any svara
failure to its own code via `prani_from_svara(result)` (→ `PRANI_ERR_SVARA`) or,
where the Rust used `PraniError::SynthesisFailed`, to `PRANI_ERR_SYNTHESIS_FAILED`.

> **Since 2.4.2 prani calls neither `svara_glottal_new` nor `svara_tract_new`**, the first row of
> each table below. It makes the storage of both itself, from the Allocator it was given
> (`_prani_svara_glottal_new_a`, `_prani_svara_tract_new_a` in `src/tract.cyr`), and has
> `svara_glottal_restart` and `svara_tract_restart` put the values of a new one in
> ([ADR-0019](../adr/0019-constructors-take-an-allocator.md)). They accept and refuse the same
> arguments. So prani depends on the fields of `SvGlottalSource`, `SvVocalTract`, `SvFormantFilter`,
> `SvFormantBank`, `SvDcBlocker`, `SvSmoothedParam` and `SvRng` that hold a pointer, and
> `tests/allocator.tcyr` fails if svara adds one.

## GlottalSource  (svara::glottal::GlottalSource)

| Rust | Cyrius |
|---|---|
| `GlottalSource::new(f0, sr)? ` | `svara_glottal_new(f0, sr)` → ptr or `SVARA_ERR_INVALID_PITCH`/`_FORMANT` (valid f0 ∈ [20,2000], sr>0 finite), or `SVARA_ERR_COMPUTATION` if naad refuses an allocation (svara 3.6.4) |
| (no Rust form) | `svara_glottal_restart(g, f0)` (svara 3.15.0) → 0, or `SVARA_ERR_INVALID_PITCH` with `g` unchanged. `g` becomes exactly what `svara_glottal_new(f0, sr)` returns for its own rate, settings included, and nothing is allocated. prani starts a tract's one source this way (`crtract_glottal_start`, 2.4.0), once: through 2.4.0 it did so for each block (ADR-0016) |
| (no Rust form) | `svara_glottal_set_f0(g, f0)` → 0, or `SVARA_ERR_INVALID_PITCH` with `g` unchanged. The new pitch begins with the source's next period. For every voiced block after a tract's first (`crtract_glottal_next`, 2.4.1) |
| `g.set_breathiness(a)` | `svara_glottal_set_breathiness(g, a)` |
| `g.set_jitter(j)` | `svara_glottal_set_jitter(g, j)` |
| `g.set_shimmer(s)` | `svara_glottal_set_shimmer(g, s)` |
| `g.next_sample()` | `svara_glottal_next_sample(g)`. Since svara 3.11.0 (its ADR-0014) the Rosenberg pulse is the full B, peaking at `SV_G_ROSENBERG_GAIN` (7.13) where the oracle's peaked at 1, and the aspiration noise is not scaled with it. prani does not feed this to its tract raw: `crtract_glottal_set` and `crtract_excitation_scale` put it back at the oracle's peak and breathiness balance, then apply prani's own level gain (`src/tract.cyr`, THE EXCITATION LEVEL) |
| (no Rust form) | `svara_glottal_model(g)` → the source's model. `crtract_pulse_peak` reads it: `SV_G_ROSENBERG_GAIN` is the peak of `SVARA_GLOTTAL_ROSENBERG` only |

## VocalTract  (svara::tract::VocalTract)

| Rust | Cyrius |
|---|---|
| `VocalTract::new(sr)` | `svara_tract_new(sr)` → ptr **or a negative `SVARA_ERR_*`** — `_INVALID_FORMANT` if no formant bank builds, `_COMPUTATION` (via `svara_map_naad_error`) if a fixed biquad does not. **Check it.** Rust returned `Self` infallibly; svara 3.x made it checkable, and the port using the return as a pointer regardless is the SIGSEGV 2.0.3 repaired ([ADR-0001](../adr/0001-check-svara-tract-constructor.md)). |
| `t.set_formants_from_target(&target)?` | `svara_tract_retarget(t, target)` (svara 3.12.0, its ADR-0015) → `SVARA_ERR_NONE`(0) or negative. It keeps what rings in the resonators, where the Rust's name, `svara_tract_set_formants_from_target`, which prani called through 2.4.0, silences them (ADR-0016). It calls that one for a tract with another number of formants. Since svara 3.6.3 an infinite bandwidth is negative too, and since svara 3.6.5 (its ADR-0010) so is a finite one whose coefficients overflow `sinh`, such as `f64::MAX`. Since svara 3.15.0 it is `SVARA_ERR_COMPUTATION` when memory is refused for a record of another length, which prani meets only where `svara_tract_new` fell back to one formant (7500 Hz and below) |
| (no Rust form) | `svara_formant_filter_update(filter, formants)` → 0 or negative; the count must be the filter's. `formants` is a vec of SvFormant ptrs. prani passes the tract's own, `SvVocalTract_filter(t)` and `SvVocalTract_formants(t)`, after changing amplitudes in place, so that the bank takes them and keeps its state (`crtract_place_amps`; through 2.4.0 `svara_tract_set_formants`, which rebuilds the bank) |
| (no Rust form) | `svara_tract_set_lip_radiation(t, c)` and `svara_tract_set_interaction_strength(t, s)` → nothing; clamped to [0, 1] and [0, 0.3]. prani moves both from 44.1 kHz to the tract's rate ([ADR-0014](../adr/0014-a-render-does-not-depend-on-the-sample-rate.md)), with the tract's output gain, `SvVocalTract_gain(t)` (`crtract_calibrate_rate`) |
| `t.process_sample(x)` | `svara_tract_process_sample(t, x)` |
| `t.synthesize(&mut g, n)` → Vec | `svara_tract_synthesize(t, g, n)` → **raw `alloc(n*8)` buffer, or `0`** if `n` is not an allocatable sample count (NOT a stdlib vec; read with `load64(buf+i*8)`). Internals = per-sample loop `store64(out+i*8, process_sample(t, glottal_next_sample(g)))`. **Prefer inlining that loop to push into a `vec` directly**, avoiding the raw-buffer/vec mismatch when you then DC-block. |
| `t.reset()` | `svara_tract_reset(t)` |

**The sample-rate floor is `> 1200 Hz`, and it has moved once.** `svara_tract_new`
builds two *fixed-frequency* biquads — a 250 Hz nasal notch and a 600 Hz
subglottal bandpass — and naad rejects a centre frequency at or above nyquist. The
notch therefore needs `sr > 500`, the bandpass `sr > 1200`, and the bandpass is
what binds. Before svara **3.5.4** the whole band 1001–7500 Hz
**aborted the process** on the first render instead of erroring, from two
defects prani found: those biquad returns were stored *unchecked* (bites below
1200 Hz), and a five-formant write ran off the one-element fallback bank (bites
at or below 7500 Hz, where the schwa's 3750 Hz F5 cannot be carried). 1000 and
below rejected cleanly, which is where the old "`≤ 1000 Hz` floor" came from.
Since 3.5.4, `≤ 1200` returns an error and 1201–7500 Hz renders.
Per [ADR-0001](../adr/0001-check-svara-tract-constructor.md) prani does **not**
restate the threshold in its own source — the duplicate is what goes stale.
`tests/hardening.tcyr`'s **F12** group pins the 1200/1201 and 7500/7501
boundaries with controls; if those fail, the floor moved again, so **re-measure
it here rather than hardcoding a new number.**

## Formant / VowelTarget / FormantFilter  (svara::formant)

| Rust | Cyrius |
|---|---|
| `Formant::new(freq, bw, amp)` | `svara_formant_new(freq, bw, amp)` → ptr (SvFormant) |
| `VowelTarget::with_bandwidths([f1..f5],[b1..b5])` | `svara_vowel_target_with_bandwidths(f1,f2,f3,f4,f5, b1,b2,b3,b4,b5)` — **10 scalar args, not arrays**. prani writes the same ten into storage of its own with `svara_vowel_target_set(dst, …)`, which allocates nothing |
| `FormantFilter::new(&formants, sr)?` | `svara_formant_filter_new(formants_vec, sr)` → ptr or `SVARA_ERR_INVALID_FORMANT`. `formants_vec` is a stdlib `vec` of SvFormant ptrs (build with vec_new/vec_push). |
| `ff.process_sample(x)` | `svara_formant_filter_process_sample(ff, x)` |

## naad BiquadFilter  (naad::filter, `naad-backend` only)

| Rust | Cyrius |
|---|---|
| `BiquadFilter::new(FilterType::BandPass, sr, freq, q)?` | `filter_biquad_new(filter_type, sr, freq, q)` → ptr or a negative naad code — check with `naad_is_err`. FilterType consts are `NAAD_FILTER_LOWPASS/HIGHPASS/BANDPASS/NOTCH/ALLPASS/LOWSHELF/HIGHSHELF/PEAK` in `lib/naad.cyr` (bare `FILTER_*` until naad 2.2.0 renamed them). |
| `f.process_sample(x)` | `filter_biquad_process_sample(f, x)` |

**naad-backend note:** prani's default features included `naad-backend`. In tract,
NoiseOnly species pre-build a naad
`filter_biquad_new(NAAD_FILTER_BANDPASS, sr, formants[0], 2.0)` for noise shaping;
the svara `FormantFilter` path was the fallback. **Resolved at the port:** the
Cyrius `crtract_*` keeps the naad bandpass path (the default-feature behaviour)
and **drops the fallback** — a documented deviation, recorded on the `tract` row
of [`port-audit.md`](port-audit.md).

## math note for tract/voice

`crate::math::f32::sin/cos(x)` → `f64_sin`/`f64_cos` builtins; `core::f32::consts::TAU`
→ `F64_TAU`, `::PI` → `F64_PI`. Phase accumulators, AM/FM carriers, pulse envelopes
port directly (f32→f64). `x as usize` truncation → `f64_to_i64`/`f64_trunc` per the
stdlib (check math.cyr); `i as f32` → `f64_from(i)`.
