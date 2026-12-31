# 0017 — All voices are at one level, before anything is added to them

**Status**: Accepted
**Date**: 2026-12-30

## Context

What a call adds to its voice has amplitudes of its own, from the Rust: 0.4 for the
subharmonic of a lion, a dragon and a crocodilian, 0.15 for its chaos and for the second
voice of a canid's howl, up to 0.4 for a dragon's breath. They are for a voice that goes up
to about 1, which is an RMS of 0.3 or so. The voices came out of their tracts 6 dB (a
cricket's) to 59 dB (a cat's purr) below that. How far depends on how a species' harmonics
fall on its formants, which [ADR-0007](0007-the-corrected-pulse-at-the-oracles-level.md)
solved one gain for, at the median of 56 renders, and left the spread.

So a roar was its subharmonic, with the lion's voice 44 dB under it, the second voice of a
wolf's howl was 19 dB over the first, and there were 58 dB between the loudest call and the
quietest ([issue](../development/issues/2026-12-30-voices-lie-40-db-apart.md)). A dog could not be
heard beside a lion, and a purr not at all. `crvoice_vocalize(…, 48000, 0.5)` at 2.4.0,
the middle half, RMS in dB of full scale (a cricket: its chirp):

| | howl | bark | growl | roar | hiss | chirp | trill | whine | rumble | purr | yelp | screech | stridulate | buzz |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| wolf | −29 | −47 | −44 | −45 | −44 | −44 | −49 | −29 | −45 | −44 | −47 | −45 | | |
| dog | −29 | −50 | −52 | −51 | −52 | −52 | −54 | −29 | −51 | −52 | −50 | −52 | | |
| cat | −51 | −49 | −52 | −51 | −52 | −52 | −54 | −47 | −51 | −76 | −49 | −51 | | |
| lion | −18 | −18 | −18 | −18 | −18 | −18 | −21 | −18 | −18 | −18 | −18 | −18 | | |
| songbird | −24 | −29 | −27 | −26 | −27 | −27 | −29 | −25 | −26 | −27 | −29 | −25 | | |
| crow | −42 | −46 | −46 | −45 | −45 | −45 | −49 | −40 | −46 | −45 | −46 | −44 | | |
| raptor | −34 | −28 | −31 | −30 | −30 | −30 | −33 | −29 | −31 | −30 | −28 | −31 | | |
| snake | | | −35 | | −35 | | | | | | | | | |
| crocodilian | −18 | −18 | −18 | −18 | −18 | −18 | −21 | −18 | −18 | −18 | −18 | −18 | | |
| cricket | | | | | | −25 | | | | | | | −25 | −25 |
| bee | | | | | | −26 | | | | | | | | −26 |
| dragon | −17 | −17 | −17 | −17 | −17 | −17 | −20 | −17 | −17 | −17 | −17 | −17 | | |
| fantasy | −51 | −60 | −60 | −57 | −60 | −60 | −61 | −53 | −57 | −60 | −60 | −55 | | |

## Decision

**Each call's voice is brought to an RMS of 0.3 before anything is added to it**
(`PR_ST_VOICE_RMS`), which is as loud as a subharmonic of 0.4. The layers keep the Rust's
amplitudes.

**The level is measured, once a call, on the call in miniature** (`stream_find_level`): the
same voice, call and intent, all of its pitch contour and all that its mouth does, in 4/30
of a second. That is as long as a cricket's chirp, so that the pause after it is not in it.
A trill is measured with its tremolo. The tract then goes back to its beginning
(`crtract_restart`). A miniature that fails, or has no sound, leaves the level at 1:
whether a call can be rendered stays with its own blocks.

Over the 127 pairs of species and call, 0.15 to 3 s long, the RMS of the miniature is that
of the whole voice within 1.3 dB (0.44 dB RMS). It depends on the voice and on what is
called, and not on how long.

**The finished call is multiplied by 0.25** (`PR_ST_OUT_GAIN`), to leave room above.

The same table with 2.4.1:

| | howl | bark | growl | roar | hiss | chirp | trill | whine | rumble | purr | yelp | screech | stridulate | buzz |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| wolf | −28 | −30 | −29 | −28 | −29 | −29 | −30 | −31 | −28 | −29 | −30 | −28 | | |
| dog | −29 | −28 | −29 | −29 | −29 | −29 | −29 | −30 | −29 | −29 | −28 | −29 | | |
| cat | −30 | −29 | −30 | −30 | −30 | −30 | −29 | −31 | −30 | −28 | −29 | −31 | | |
| lion | −26 | −27 | −27 | −26 | −26 | −26 | −28 | −26 | −26 | −26 | −27 | −27 | | |
| songbird | −28 | −31 | −30 | −30 | −29 | −29 | −30 | −30 | −30 | −30 | −31 | −28 | | |
| crow | −28 | −30 | −30 | −30 | −29 | −29 | −30 | −29 | −30 | −30 | −30 | −31 | | |
| raptor | −32 | −29 | −30 | −29 | −29 | −29 | −29 | −29 | −29 | −30 | −29 | −31 | | |
| snake | | | −30 | | −30 | | | | | | | | | |
| crocodilian | −26 | −27 | −26 | −26 | −26 | −26 | −28 | −26 | −26 | −26 | −27 | −27 | | |
| cricket | | | | | | −30 | | | | | | | −30 | −30 |
| bee | | | | | | −29 | | | | | | | | −29 |
| dragon | −26 | −27 | −26 | −26 | −26 | −26 | −28 | −26 | −26 | −26 | −27 | −26 | | |
| fantasy | −27 | −31 | −30 | −30 | −30 | −30 | −30 | −28 | −30 | −30 | −31 | −30 | | |

## Consequences

- **Positive.** The calls that the 13 species are known for (`species_bout_template`) lie
  within 5.3 dB of each other at each of the seven intents, from 35 to 47, and all 127
  pairs within 6.1, from 58. In a roar, all that is not the subharmonic is 0.7 to 1.2 dB
  over it, from 7 to 11 dB under. `tests/calls.tcyr` holds both.
- **Positive.** No call passes full scale: the loudest sample of the 889 at full effort,
  every pair at every intent, is 0.87. At 2.4.0 153 of them did, up to 1.43.
- **Positive.** The level of a call no longer depends on the sample rate, the size or the
  breathiness of a voice. What it does follow is what a caller asks for: the intent and
  the effort.
- **Negative.** Every call changes its level, by −9 dB (a lion's) to +47 dB (a cat's purr)
  at the same intent and effort. A host that made up for the old levels has to stop.
- **Negative.** A call costs 4/30 s of its voice more, when it is planned: 10 M
  instructions of the 127 M for 1 s of a wolf's howl at 44.1 kHz. A bark of 0.15 s costs
  1.8 times what it did, a call of 3 s 1.1 times. `stream_new` is where a stream pays it,
  and not a fill.
- **Neutral.** ADR-0007's gain is still the level at which a tract renders, for whoever
  drives one directly. A call divides it out again. `tests/voice.tcyr` still holds the gain
  to its 56 renders, by taking the call's level back.
- **Neutral.** The chaos and the breath are drawn from [0, 1), as in the Rust, so half of
  each is a constant. That is as it was.

## Alternatives considered

- **A table of levels, a species and a call each.** 127 solved constants, wrong for a voice
  of another size, breathiness or pitch, and to be solved again at each change of a tract.
  ADR-0007 turned down 13 for less.
- **A tenth of a second from the middle of the call**, as kiran does. It misses by up to
  9.3 dB where the pitch passes a formant there, and by more the longer the call is.
- **The whole call, measured and then scaled.** Exact, and it doubles the cost, and a
  stream has no whole call to measure.
- **An automatic gain that follows the sound.** It would flatten what a howl does between
  its beginning and its end, and make a call depend on what was before it.
- **Scale the layers down to the voices instead.** The spread between species would stay.
