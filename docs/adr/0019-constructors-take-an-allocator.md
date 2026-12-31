# 0019 — Constructors take an Allocator

**Status**: Accepted
**Date**: 2026-12-31

## Context

For each call of an animal kiran makes a voice, a stream and a buffer, and drops them when the call
is over. They come from `alloc()`, which keeps everything until the program ends. kiran led `alloc()`
into an arena with `alloc_push` and took the arena back after the call. `alloc_push` refuses for good
once a program has started a thread, by the stdlib's design, and from then on 8 kB stayed behind for
each howl. It filed
[the issue](../development/issues/2026-12-31-constructors-that-take-an-allocator.md).

prani's own allocations all go through one funnel since 2.2.0
([ADR-0008](0008-a-refused-allocation-is-reported.md)), but not all of a call's memory is prani's: a
tract stands on svara's tract and source, 26 allocations, and a snake's on naad's filter. The constructors of
svara 3.15.0 and naad 2.3.6, which prani pins, only know `alloc()`. Those of svara also end the process
at 18 of these 26 when one is refused, which has been on the roadmap, blocked on svara.

## Decision

**What makes an object has a form `..._a(al, ...)` that takes everything from the Allocator `al`.**
The name without `_a` calls it with `prani_allocator()`, so `alloc_push` works on it as before. The
stdlib, hisab, naad, svara, shabda, shravan, ghurni, garjan and dhvani name theirs so.

- voices and calls: `crvoice_new_a`, the eleven presets, `preset_all_a`, `preset_build_a`,
  `stream_new_a`, `species_params_a`, `species_bout_template_a`, `sequence_call_bout_new_a`,
  `sequence_call_element_new_a`, `sequence_call_phrase_new_a`
- `fatigue_new_a`, `fatigue_modifiers_a`, `prani_intent_modifiers_a`
- tracts and what they are made of: `crtract_new_a`, `crtract_options_new_a`, `dcblocker_new_a`,
  `prani_rng_new_a`, the contours of `voice.cyr`
- the funnel: `prani_alloc_a`, `prani_vec_new_a`, `prani_vec_with_capacity_a`,
  `prani_vec_reserve_a`, `prani_vec_push_a`, and `prani_vec_push_zeros_a`, `prani_vec_extend_a`

The `crvoice_with_*` change a voice where it lies and take nothing.

**What an object takes later comes from the same one.** A voice, a stream and a tract keep their
Allocator in a new last field, `al`. A voice's whole calls, and the bouts, phrases and choruses it
sings, come from the voice's; the vecs of `stream_next_block` from the stream's; a tract's fresh
renders from the tract's. `stream_new_a` takes its own, which need not be the voice's. A fill still
takes nothing.

**A vec that a caller hands in grows in prani's own Allocator**, if it is too short: only its owner
knows where it came from. Give a render a vec with the room, as `stream_fill_buffer`'s callers do.

**prani makes the storage of svara's tract and source, and of naad's filter, itself**
(`src/tract.cyr`). svara puts its values in: `svara_tract_restart` and `svara_glottal_restart` leave a
tract and a source exactly where a new one starts, and allocate nothing, so what is copied is which
blocks there are and how they hang together, and no number of svara's but the DC blocker's corner.
`tests/allocator.tcyr` holds each to what the libraries' own constructors build, word for word and in
what they sound like, at seven rates. svara 3.15.2 and naad 2.3.9 have constructors that take an
Allocator. With those pins these go.

Such a struct is zeroed before it is filled. A program can link prani with a newer svara than prani
pins, and svara 3.15.2 ends a tract and a source with a field for their Allocator. 0 means the global
heap there. Neither asks for memory again in prani's hands: the tract has slots for any number of
formants from the start, and nothing gives the source a tone.

**A refused allocation is `PRANI_ERR_ALLOC`**, as ADR-0008 has it, now for every allocation of a
creature's tract, with `_a` and without.

## Consequences

- **Positive** — a call's memory comes back, with threads or without. Eighty howls on two threads at
  once, each in an arena of its own, are the same samples as alone.
- **Positive** — a refusal anywhere in `crtract_new` is an error. It ended the process 18 times out of
  29, and answered `PRANI_ERR_SVARA`, svara's own code folded, 8 times.
- **Positive** — no sample changes, in either format.
- **Negative** — a second copy of how two of svara's objects are put together, until the pin moves.
- **Negative** — nothing is freed one by one. A constructor that is refused half way leaves what it had
  taken, and the memory comes back with the reset. An arena is what this is for.
- **Neutral** — these still take the global heap: `emotion_*`, `spatial` (Doppler and distance), the
  bridge's perturbation, the FFI's handles, and everything read from or written to JSON.

## Alternatives considered

- **Move the pin of svara first.** 3.15.2 is not released as this is written, and pins move for all
  projects together.
- **A module-wide "current Allocator", set around a call.** Two threads would share it, which is what
  stops `alloc_push`.
- **Copy a tract that svara built once and kept.** It saves nothing: the copy has to know every pointer
  as well, and the first of two threads to ask would have to build it under a lock.
- **Let a caller's vec grow in the tract's Allocator.** One from the global heap would then point into an
  arena that its owner knows nothing of.
