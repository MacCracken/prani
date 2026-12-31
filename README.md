# prani

**prani** (Sanskrit: प्राणी — living being / creature) — Creature and animal vocal synthesis for [Cyrius](https://github.com/MacCracken/cyrius) / AGNOS.

Procedural synthesis of non-human voices: wolves, cats, lions, birds, snakes, insects, dragons, and fantasy creatures. Built on [svara](https://github.com/MacCracken/svara)'s glottal/formant engine with species-specific vocal tract models, bioacoustic call patterns, and behavioral vocalization mapping.

> **v2.0.0 is a Rust → Cyrius port.** The original Rust crate (through 1.1.0) is
> frozen in git history as the parity oracle — read it with
> `git show 2.0.3:rust-old/src/voice.rs`
> ([ADR-0004](docs/adr/0004-cite-the-oracle-by-tag.md)). Every Cyrius module is
> cross-checked against it function-for-function. See
> [`docs/development/port-audit.md`](docs/development/port-audit.md).

## Features

- **13 species** with bioacoustically-derived vocal parameters
- **5 vocal apparatus types**: Laryngeal, Syringeal, Stridulatory, Vibratile, NoiseOnly
- **14 vocalization types**: Howl, Bark, Growl, Roar, Hiss, Chirp, Trill, and more
- **7 behavioral intents**: Alarm, Territorial, Mating, Distress, Idle, Threat, Social
- **Bioacoustic realism**: cat purr (25-30 Hz cycling), formant transitions, cricket pulse-train chirps, biphonation, nasal resonance, spectral tilt
- **Subharmonics** with time-varying amplitude and deterministic chaos for lions, dragons, crocodilians
- **Dual-source syrinx** for songbirds (two simultaneous pitches)
- **Dragon fire-breath** noise component
- **Spatial audio**: Doppler shift, distance attenuation with atmospheric HF absorption
- **Sequencing**: call bouts, phrases, multi-voice chorus synthesis
- **Streaming**: the same call, to the last bit, a few milliseconds at a time, for an audio callback or a game's frame
- **11 built-in voice presets**: Alpha Wolf, Wolf Pup, House Cat, Kitten, Male Lion, Ancient/Young Dragon, Bald Eagle, Raven, Field Cricket, American Alligator
- **Emotion & fatigue** drive: valence/arousal → vocalization + intent + effort; vocal fatigue + alarm habituation

## Quick Start

prani is a Cyrius library. Build the smoke binary and run a suite:

```sh
cyrius deps                              # resolve svara/naad/hisab/goonj
cyrius build src/main.cyr build/prani    # compile
cyrius test tests/voice.tcyr             # run one parity suite
```

Synthesize a wolf howl (Cyrius):

```
# a fresh Wolf voice → a 2-second howl at 44.1 kHz
var voice = crvoice_new(PRANI_SP_WOLF);
var samples = crvoice_vocalize(voice, PRANI_VOC_HOWL, pr_from(44100), pr_from(2));
# samples is a vec of reals (or a negative PRANI_ERR_* on failure)

# a preset character with a territorial intent
var alpha = preset_build(preset_alpha_wolf());
var call = crvoice_vocalize_with_intent(alpha, PRANI_VOC_HOWL, PRANI_INTENT_TERRITORIAL, pr_from(44100), pr_from(3));

# a wolf-pack chorus
var pack = vec_new();
vec_push(pack, crvoice_new(PRANI_SP_WOLF));
vec_push(pack, crvoice_new(PRANI_SP_WOLF));
var chorus = sequence_synthesize_chorus(pack, PRANI_VOC_HOWL, PRANI_INTENT_SOCIAL, pr_from(44100), pr_from(3), PR_HALF);
```

**Two float formats** ([ADR-0010](docs/adr/0010-two-float-formats.md)). A *real* is
prani's float: an f64 by default, or an f32 when the build defines `PRANI_F32`
(`defines = ["PRANI_F32"]` in your `[build]`, or `-D PRANI_F32`). Every prani value
follows the choice: samples, rates, durations, parameters. Write your own arithmetic
over `pr_*` (`pr_mul`, `pr_from`, `pr_of64` for an f64 literal) and it builds in
either. The f64 build is the reference, and the f32 build is held to it for accuracy:
render levels within a relative 1e-6, single computations within an ulp or two. JSON
documents carry f64 bit patterns in both, so one build reads the other's. A document is
UTF-8 text, so give a preset you mean to save a UTF-8 name.

Every constructor returns a negative `PRANI_ERR_*` on failure, including
`PRANI_ERR_ALLOC` for a refused allocation (2.2.0), and every renderer passes an
error handle straight back. So checking the final result with `prani_is_err` is
enough.

Nothing is freed on its own. A host that makes calls all the time gives each an arena, and
takes it back afterwards: every constructor has a form that takes the Allocator first
(2.4.2, [ADR-0019](docs/adr/0019-constructors-take-an-allocator.md)), and it works beside
running threads:

```cyrius
var al = arena_allocator_growable(1 << 16);   # once
var voice = crvoice_with_size(crvoice_new_a(al, PRANI_SP_WOLF), pr_of64(1.1));
var howl = stream_new_a(al, voice, PRANI_VOC_HOWL, PRANI_INTENT_SOCIAL, pr_from(48000), pr_from(2));
if (prani_is_err(howl) == 1) { return howl; }  # also when the arena has nothing left
# ... stream_fill_buffer until stream_is_finished ...
reset_via(al);                                 # the voice and the stream are gone
```

Five worked programs live in [`docs/examples/`](docs/examples/) — start with
`basic.cyr`. Each one includes the published `dist/prani.cyr` exactly as a
consumer would, and CI builds and runs all five on every push, so they cannot
rot against the API.

## Consuming prani

Downstream Cyrius projects include the distlib bundle and resolve prani's
dependencies from their own `cyrius.cyml`. They need cyrius 6.7.23 or later (2.3.3
needed 6.7.2), because hisab 3.6.0 declares functions that return `f32`:

```
include "lib/hisab.cyr"
include "lib/goonj.cyr"
include "lib/sakshi.cyr"
include "lib/naad.cyr"
include "lib/svara.cyr"
include "lib/prani.cyr"
```

```toml
[deps.prani]
git = "https://github.com/MacCracken/prani.git"
tag = "2.4.2"
modules = ["dist/prani.cyr"]
```

`sakshi` is a stdlib leaf, not a package: list it in your `[deps].stdlib` (with
`bayan`, which prani's decoders call), and do not declare `[deps.sakshi]`.

## License

GPL-3.0-only
