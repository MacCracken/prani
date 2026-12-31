# Voices lie 40 dB apart, and the tone that goes with a roar drowns the roar

**Status:** repaired in 2.4.1 (2026-12-30), [ADR-0017](../../adr/0017-all-voices-at-one-level.md).
**Placement:** unpinned.
**Discovered:** 2026-12-30, letting animals be heard in kiran (phase 7.3).
**Severity:** Medium: a dog can't be heard beside a lion, and a purr not at all.
**Affects:** prani 2.4.0 on svara 3.15.0.
**Needed by:** kiran 2.0.0. It has a stand-in (`src/calls.cyr`, `_kiran_call_even`).

## Summary

`crvoice_vocalize(crvoice_new(species), call, 48000.0, 0.5)`, the middle half of it, as RMS in dB of full scale:

| | howl | bark | growl | roar | purr | hiss | buzz |
|---|---|---|---|---|---|---|---|
| wolf | -29 | -47 | -44 | -45 | -44 | -44 | |
| dog | -29 | -50 | -52 | -51 | -52 | -52 | |
| cat | -51 | -49 | -52 | -51 | **-76** | -52 | |
| crow | -42 | -46 | -46 | -45 | -45 | -45 | |
| raptor | -34 | -28 | -31 | -30 | -30 | -30 | |
| lion, crocodilian, dragon | -18 | -18 | -18 | -18 | -18 | -18 | |
| snake | | | -35 | | | -35 | |
| bee | | | | | | | -26 |
| fantasy | -51 | -60 | -60 | -57 | -60 | -60 | |

The three at -18 dB are that loud whatever they do because of the subharmonic: a sine of 0.4, 25 dB louder than the voice that it is to go with. The second voice of a wolf's and a dog's howl (0.15) is 15 dB louder than the first one, for the same reason. ADR-0007 notes that the lion's level comes from its sine.

## What would do

The amplitudes of what is added (0.4, 0.15, the dragon's breath) are for a voice that goes up to about 1, and the voices are 20 to 40 dB below that. Bringing each voice to one level before anything is added settles both. kiran does so by the RMS of 100 ms from the middle of a call: 0.3 before the layers.

**Done when** the calls that a species is known for (`species_bout_template`) lie within 6 dB of each other at the same intent, and in a roar the voice is as loud as its subharmonic.

## What was done

Each voice is brought to an RMS of 0.3 before anything is added, measured on the call in
miniature, all of it in 4/30 of a second. A tenth of a second from the middle misses a whole
call's level by up to 9.3 dB, the miniature by 1.3. The ADR has the table for every species
and call, before and after: those that the species are known for lie within 5.3 dB of each
other at any one intent, and in a roar the voice is 0.7 to 1.2 dB over its subharmonic.

Two numbers above are smaller than what 2.4.0 did, measured before the layers: the lion's
voice was 44 dB under its subharmonic, not 25, and a wolf's second voice 19 dB over its
first, not 15.
