# A stream that is the whole call: the present one leaves out the mouth, the second tones, the trill and the envelope

**Status:** repaired in 2.4.1 (2026-12-30), [ADR-0018](../../adr/0018-a-stream-is-the-whole-call.md).
**Placement:** unpinned.
**Discovered:** 2026-12-30, letting animals be heard in kiran (phase 7.3).
**Severity:** Medium: a game has to choose between a call without its character and a frame that is missed.
**Affects:** prani 2.4.0, `stream_new` and `stream_fill_buffer`.
**Needed by:** kiran 2.0.0. It has a stand-in (`src/calls.cyr`, `UPSTREAM(L41)`).

## Summary

`crvoice_vocalize_with_intent` takes some 28 ms for a wolf's howl of 3 s at 48 kHz (x86_64, busy machine). A game at 60 frames a second has 16 ms for everything, so it has to make a call bit by bit. That is what the stream is for, but `stream_render_block` only does the pitch contour, the tilt and the loudness. Missing are:

- how the mouth moves (`crvoice_formant_transition_contour`) and the coupling of a bird's throat,
- the subharmonic with its chaos, the dragon's breath, and the second voice of a howl,
- the notch of the nose, the trill's tremolo, and `crvoice_apply_vocalization_envelope`: a streamed call begins and ends at full loudness.

## What would do

All of these can be made block by block. `kiran/src/calls.cyr` does it with prani's public functions, and `kiran/tests/voice/calls.tcyr` holds it to `crvoice_vocalize_with_intent` for more than 110 calls, each to the last bit of an f32:

- Every layer depends on the sample's number and the call's length alone, or on a random generator that goes on.
- The notch works on the first tenth or fifth of a call. That part is made at once, and `crvoice_apply_nasal_antiformant` with a fraction of 1.0 over just these samples gives the same bits.
- The envelope is that of a list of ones, made once.

A stream that does this could also be what `crvoice_vocalize_with_intent` calls, so that there is one copy of the loop.

## What was done

The stream has the one loop there is, and `crvoice_vocalize_with_intent` drains it. The notch
runs block by block too, with its state carried, so nothing of a call is made at once.
`stream_new` takes 0.6 ms on a Ryzen 7 5800H at 44.1 kHz, for the level of the voice, and 5 ms
of a howl some 0.04 ms.
