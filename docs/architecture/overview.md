# Architecture Overview

> **v2.0.0 is the Cyrius port.** The pipeline below is unchanged from the Rust
> line; names are Cyrius (`crvoice_*`, `PRANI_SP_*`, structs via
> `#derive(accessors)`). The frozen Rust oracle is read from the `2.0.3` tag
> (`git show 2.0.3:rust-old/src/voice.rs`), per
> [ADR-0004](../adr/0004-cite-the-oracle-by-tag.md).

## Module Map

17 `.cyr` library modules under `src/` (dependency-ordered; bundled into
`dist/prani.cyr`), the first being `real.cyr`, the float format
([ADR-0010](../adr/0010-two-float-formats.md)): f64 by default, f32 under
`PRANI_F32`. Both builds compile these files. `math.rs` folded into the `pr_*`
primitives; `lib.rs` had no logic.

```text
prani/ src/
  L0  error.cyr        — PRANI_ERR_* codes, prani_from_svara, tolerances, is_finite,
                         the allocation funnel (prani_alloc and the prani_vec_* helpers, ADR-0008,
                         and their forms with an Allocator, ADR-0019)
      logging.cyr      — prani_log_* wrappers over sakshi (the `tracing` replacement)
      rng.cyr          — PrRng: PCG32 PRNG (stochastic synthesis)
      dsp.cyr          — DcBlocker (applied to every synthesis buffer)
      spatial.cyr      — Doppler shift, distance attenuation (+ HF absorption)
      vocalization.cyr — PRANI_VOC_* (14), PRANI_INTENT_* (7), IntentModifiers
      fatigue.cyr      — FatigueState / FatigueModifiers (vocal fatigue, habituation)
  L1  emotion.cyr      — PrEmotion valence/arousal → vocalization + intent + output
      sequence.cyr     — CallElement / CallBout / CallPhrase, synthesize_chorus
      species.cyr      — PRANI_SP_* (13), PRANI_APP_* (5), SpeciesParams, resonance_seed
      bridge.cyr       — pure science→param conversions (mass, temp, threat, SPL, wind)
  L2  tract.cyr        — CreatureTract (wraps svara VocalTract/Glottal/Formant + naad biquad)
  L3  voice.cyr        — CreatureVoice, pitch/formant contours, a call's layers, notch, envelope
  L4  preset.cyr       — VoicePreset, 11 built-in presets
      stream.cyr       — SynthStream: the one loop that makes a call, block by block, for a
                         host's callback or, drained, for crvoice_vocalize (ADR-0018)
  L5  ffi.cyr          — prani_ffi_* C buffer-callback API (handles=pointers, buffers=vecs)
```

## Data Flow

```text
species_params(species) -> SpeciesParams
                               |
crvoice_new(species)
    |-- stores SpeciesParams + individual offsets (f0, size, breathiness, effort)
    |
crvoice_vocalize(voc, sample_rate, duration)   # or crvoice_vocalize_with_intent, or
    |                                          # stream_new + stream_fill_buffer
    |-- validates species supports vocalization (else PRANI_ERR_INVALID_VOCALIZATION)
    |-- applies intent modifiers (pitch, amplitude, duration, urgency)
    |-- stream_plan: crtract_new(SpeciesParams, sr), contours, storage, and the voice's
    |     level, measured on the call in miniature (4/30 s, ADR-0017)
    |-- stream_render_block, 5 ms at a time (ADR-0016), all state carried between blocks:
    |     |-- pitch contour (vocalization-specific f0 envelope)
    |     |-- formant transitions (cat meow mouth shape, wolf howl)
    |     |-- selects synthesis path by VocalApparatus:
    |     |     |-- Laryngeal:    svara glottal source -> vocal tract
    |     |     |-- Syringeal:    glottal (<=2kHz) or dual-sine (>2kHz) -> vocal tract
    |     |     |-- NoiseOnly:    PRNG noise -> naad bandpass (svara FormantFilter fallback dropped)
    |     |     |-- Stridulatory: pulse-train chirps (cricket) or continuous AM
    |     |     |-- Vibratile:    wing-beat AM modulation (bee)
    |     |     |-- [Cat Purr:    25-30 Hz laryngeal cycling -> tract; none of the layers]
    |     |-- the voice brought to its level (RMS 0.3)
    |     |-- time-varying subharmonics + deterministic chaos (Lion, Dragon, Croc)
    |     |-- fire-breath noise (Dragon); biphonation (Wolf/Dog howls/whines)
    |     |-- nasal anti-formant (Cat/Wolf/Dog onset); AM (bird trills)
    |     |-- spectral tilt (species + vocalization + effort); amplitude x 0.25; envelope
    v
vec of output samples, reals (f64, or f32 under PRANI_F32; or a negative PRANI_ERR_*)
    |
    |-- optional: spatial_apply_distance_attenuation / spatial_apply_doppler_shift
    |-- optional: sequence_call_bout_synthesize / _call_phrase_synthesize / _synthesize_chorus
```

## Consumers

- **kiran** (game engine) — real-time creature audio
- **joshua** (game manager) — triggered vocalizations
- Any AGNOS component needing non-human vocal synthesis

## Key Dependencies (Cyrius distlib bundles)

> The shape of the stack, without versions: `cyrius.cyml` pins them, and
> [`development/state.md`](../development/state.md) lists the current set.

- **svara** — glottal source, formant filter, vocal tract, vowel target
- **naad** — biquad filters (NoiseOnly bandpass shaping; `NAAD_FILTER_BANDPASS`)
- **hisab** — `ease_in_out_smooth` (envelope curves)
- **goonj** — referenced transitively by svara/naad
- **sakshi** — called by svara, goonj and directly by `src/logging.cyr`; a stdlib leaf
  since 2.1.2, not a package
