# Memory that can be given back: constructors that take an Allocator

**Status:** repaired in 2.4.2 (2026-12-31), [ADR-0019](../../adr/0019-constructors-take-an-allocator.md).
**Placement:** 2.4.2.
**Discovered:** 2026-12-31, animals that call in kiran, in a program with threads.
**Severity:** Low to medium: 8 kB for each call.
**Affects:** prani 2.4.1 and all before it.
**Needed by:** kiran 2.0.0. It has a stand-in (`src/mix.cyr`, `_kiran_heap_open`, `UPSTREAM(L33)`, used by `src/calls.cyr`).

## Summary

For each call of an animal kiran makes a voice, a plan and a stream. They come from `alloc()`, which keeps everything until the program ends. kiran leads `alloc()` into an arena with `alloc_push`, and gives it back when the call is over. By the stdlib's design `alloc_push` refuses for good once a program has started a thread. From then on 8 kB stay behind for each howl (measured in kiran on 2026-12-31; without a thread nothing does).

## What would do

`..._a(al, ...)` beside the present names, which would call them with `default_alloc()`, as the stdlib, hisab, shabda 3.6.0, shravan 2.12.8, ghurni 2.8.2 and dhvani 2.12.8 have it. What an object takes later has to come from the same Allocator, and without memory the answer is an error. kiran calls what `src/calls.cyr` names: the voice of a species with its changes, the plan of a call, and the stream with its blocks.

## What was done

2.4.2 has the forms: `crvoice_new_a`, `preset_all_a`, `preset_build_a`, `fatigue_new_a`,
`fatigue_modifiers_a`, `species_bout_template_a`, `stream_new_a`, `prani_vec_with_capacity_a` and
`prani_vec_push_zeros_a` are those that `src/calls.cyr` needs. The `crvoice_with_*` take nothing. A stream
keeps its Allocator, and a fill still asks for nothing. A refusal is `PRANI_ERR_ALLOC`, also where
svara's constructors ended the process. No sample changed.

`tests/allocator.tcyr` makes calls as kiran does, all that every species has, out of an Allocator whose
bytes arrive full of 0x41, refuses each request in turn, and makes a wolf howl on two threads at once.

`emotion_*`, `spatial`, the FFI and the JSON decoders still take the global heap.
