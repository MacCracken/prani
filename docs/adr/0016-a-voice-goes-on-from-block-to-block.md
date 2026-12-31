# 0016 — A voice goes on from block to block

**Status**: Accepted
**Date**: 2026-12-30

## Context

A call is made in blocks, each at one pitch and with the mouth in one place. kiran, the
first host to let prani's animals be heard, found that three things did not go on from
one block to the next
([issue](../development/issues/2026-12-30-every-20-ms-the-throat-begins-anew.md)). All
numbers that the suites looked at (lengths, peaks, the RMS of 15 renders) were right.

1. **The source.** The Rust built a new glottal source for every block
   (`2.0.3:rust-old/src/tract.rs`), and prani restarted its own, with its phase, its
   jitter and shimmer and the seed of its noise. A call of one pitch was then the same
   20 ms over and over: two neighbouring blocks of a dog's growl correlated by 1.000,
   which is a tone of 50 Hz with the timbre of the voice. A lion or a crocodilian below
   50 Hz never got to a second period.
2. **What rings in the mouth.** `crtract_set_formant_blend` went through
   `svara_tract_set_formants_from_target`, which builds the resonators anew, silent. So
   every block of a call whose mouth moves began with a click: the howl and the whine of
   a cat, the howl of a wolf and a dog, and every call of a bird, whose first formant
   follows its pitch. In 3 s of a wolf's howl, 106 of 149 blocks began with their loudest
   sample, up to 10 times as loud as anything else in them. A formant past Nyquist
   ([ADR-0013](0013-a-formant-past-nyquist-is-placed-in-band.md)) had the bank rebuilt
   once more.
3. **The two tones of a syrinx above 2 kHz** were `sin(2π f t)` with `t` on the tract's
   clock ([ADR-0009](0009-renders-do-not-depend-on-how-they-are-cut.md)). When `f` changed
   from one block to the next, the phase jumped by that change times all the time gone by.

With the three repaired, a fourth is left to hear: the pitch itself moves in steps, one
per block. A meow of 0.6 s climbs 28 Hz, a semitone, every 20 ms.

ADR-0009 set the rule: a render does not depend on how it is cut. It gave the oscillators
a clock and left the source alone, since carrying it on changes every voiced call.

## Decision

**What sounds in a tract goes on until `crtract_reset`, whatever the blocks it is rendered
in, and a block is 5 ms.**

1. **The source starts once.** The first voiced render of a tract starts it
   (`crtract_glottal_start`), and each later one gives it a new pitch, breathiness, jitter
   and shimmer and lets it run (`crtract_glottal_next`). svara takes a new pitch at the
   source's next period.
2. **The mouth moves under what rings in it.** `crtract_shape`, now the one place that
   gives svara five formants, uses `svara_tract_retarget` (svara 3.12.0, its ADR-0015),
   and `svara_formant_filter_update` for the levels of placed formants. Both change
   coefficients and keep the state. For a new tract, which is silent, they are the same
   as before.
3. **A tone's phase is added up**, `phase += f / sr`, one for each tone, in f64 in both
   builds ([ADR-0010](0010-two-float-formats.md)). They are prani's own state, so they
   are in a tract's JSON, as `"tone1"` and `"tone2"`, optional
   ([ADR-0005](0005-serialized-tract-rebuilds-dsp-state.md)). The source is svara's, and
   like the filters it begins anew in a tract that is read back.
4. **A block is 5 ms**, from 20. The meow's steps are then 7 Hz, and a howl's of 3 s
   1.1 Hz, less than its jitter moves each period.
5. **The f32 build's phase is not rounded between blocks.** `CreatureTract_phase` is
   still the rounded one; the next render begins from what it was before that
   (`crtract_phase64`). A purr begun from the rounded phase reached its pause a sample
   early or late, and drew other noise from there on.

`crtract_restart` is new: a tract as `crtract_new` leaves it, in the storage it has.

**ADR-0007's gain is re-solved**, by its own method, since a voice that goes on is not
quite as loud: the median of its 56 renders moved by −0.22 dB. It is −3.56 dB, from −3.78.

## Consequences

- **Positive.** Neighbouring blocks of a growl differ: 1.00 to −0.41 alike at 210 Hz, and
  to 0.88 at 300 Hz, where 20 ms are six whole periods. No block of a howl begins with its
  loudest sample, but for a peak that happens to lie there (one of a wolf's 149, by 1%).
  Where two blocks meet, no call bends more sharply than 1.3 times what it does elsewhere,
  from up to 14.5 times. `tests/calls.tcyr` holds all of this over the 127 pairs of
  species and call, and `tests/tract.tcyr` holds a render in blocks to the render in one
  call, bit for bit, for each kind of source.
- **Positive.** A callback's cost is more even: a fill renders at most 5 ms more than it
  hands over, from 20 (ADR-0009 names the unevenness as its price).
- **Negative.** Every voiced call and every bird's changes. Anyone who holds 2.4.0's output
  will not match it. A caller of `crtract_synthesize` who relied on a restart at each call
  has to ask for it, with `crtract_reset`.
- **Negative.** Four times as many blocks set the formants and the pitch: 3% more
  instructions over 3 s of a wolf's howl.
- **Negative.** A finer look at the pitch finds peaks that 20 ms stepped over. A raptor's
  roar and rumble of 0.05 s at 8 kHz, which rise past Nyquist between two of the old
  blocks, are now refused ([ADR-0011](0011-a-pitch-past-nyquist-is-refused.md)), as longer
  ones were.
- **Neutral.** A raptor's rumble falls through 2 kHz, where a syrinx changes from its two
  tones to its source. That border is the 1.3 above. It is the Rust's design, and one
  change in a call.

## Alternatives considered

- **Restart the source at a period's end.** The jitter and the noise would still repeat.
- **Crossfade the blocks.** That hides a click under two voices for some milliseconds, and
  does nothing for the 50 Hz.
- **Ramp the pitch within a block, at 20 ms.** svara's source takes a pitch per period, so
  only the tones of a bird would gain, and the formants would still step.
- **Keep the 20 ms, for the Rust's sake.** They were a control rate there too, and its
  steps are what one hears.
