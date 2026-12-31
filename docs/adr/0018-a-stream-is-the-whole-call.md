# 0018 — A stream is the whole call, and a call is its stream

**Status**: Accepted
**Date**: 2026-12-30

## Context

The Rust had two loops. `vocalize_with_intent` made a call with all that belongs to it, and
the stream one with the pitch contour, the tilt and the loudness only. prani kept both, and
[ADR-0009](0009-renders-do-not-depend-on-how-they-are-cut.md) gave them the same blocks and
named the rest as a difference that stays.

It does not serve a host. A wolf's howl of 3 s takes longer than a frame of a game, so a
game has to make a call bit by bit, which is what a stream is for. The stream left out how
the mouth moves, the subharmonic with its chaos, a dragon's breath, the second voice of a
howl, the notch of the nose and the trill's tremolo. It had no envelope, so it began and
ended at full loudness, and it purred at 27 Hz whatever the size of the cat. kiran wrote a
stream of its own from prani's parts
([issue](../development/issues/2026-12-30-a-stream-of-the-whole-call.md)).

## Decision

**There is one loop, the stream's.** `stream_render_block` makes a block of all that a call
is: the voice with its mouth, its level ([ADR-0017](0017-all-voices-at-one-level.md)), the
layers, the notch, the tremolo, the tilt, the loudness and the envelope. It can, because
everything after the tract depends on a sample's number and the call's length alone, or on
a state that goes on: a generator, or a filter's last values.

- `stream_plan` works out and allocates what a call needs, once, so a fill still allocates
  nothing. `stream_new` is its guards and a plan. `crvoice_vocalize_with_intent` and
  `crvoice_synthesize_cat_purr` are theirs, a plan, and `stream_drain`, which renders what
  is left of a stream into one vec.
- The layers are functions of a piece of a call (`crvoice_add_subharmonics`,
  `crvoice_add_fire_breath`, `crvoice_add_second_voice`), and the notch, the tremolo and the
  envelope have forms for a piece beside the ones for a whole buffer, which call them:
  `crvoice_apply_nasal_antiformant_from`, `crvoice_apply_am_pattern_from` and
  `crvoice_apply_vocalization_envelope_from`.

## Consequences

- **Positive.** A stream's samples are the whole call's, to the last bit, at any size of the
  host's buffer. `tests/stream.tcyr` holds that for every pair of species and call, over
  the intents, three efforts and four sizes. It also holds both to the call put together
  from its public parts over the whole buffer, as it was made before.
- **Positive.** Making the change moved no sample. With the level left out, the new loop
  gave what the old one, with ADR-0016's repairs, had given: 5,334 calls at six rates from
  1.9 to 96 kHz, 318 of them refused with the same code, in each format.
- **Negative.** Streams change, by design, and cost more: a wolf's howl 1.5 times the
  instructions, which is what a call costs.
- **Negative.** `stream_new` can refuse more: a rate with no room for the pitch of a layer
  ([ADR-0011](0011-a-pitch-past-nyquist-is-refused.md)), which the whole call refuses with
  the same `PRANI_ERR_INVALID_TRACT`.
- **Neutral.** `voice.cyr` calls two functions of `stream.cyr`, which comes after it, as
  `sequence.cyr` calls `voice.cyr`. Cyrius resolves a function over the whole unit. A suite
  that includes modules one by one needs both.
- **Neutral.** `stream_new` still takes some values that a whole call refuses, and that no
  builder makes: a vocalization or an intent that is no tag, an effort outside [0, 1]
  ([input ranges](../architecture/input-ranges.md)).

## Alternatives considered

- **Give the stream the missing layers, and leave the two loops.** Two copies of 200 lines
  that have to agree to the last bit.
- **A module of its own for the loop, below both.** The state is a stream's, and
  `SynthStream`'s fields are part of its public accessors, so it would hold a second struct
  that mirrors the first.
- **Render the whole call in `stream_new` and hand it out.** That is the frame that is
  missed.
