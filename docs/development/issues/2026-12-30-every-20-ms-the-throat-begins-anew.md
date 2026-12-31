# Every 20 ms the throat begins anew: a buzz of 50 Hz in every voiced call, and clicks where the mouth moves

**Status:** repaired in 2.4.1 (2026-12-30), [ADR-0016](../../adr/0016-a-voice-goes-on-from-block-to-block.md).
**Placement:** unpinned.
**Discovered:** 2026-12-30, letting animals be heard in kiran (phase 7.3).
**Severity:** High for whoever listens. All numbers that the suites look at are right.
**Affects:** prani 2.4.0 (tag `2.4.0`, also `main`) on svara 3.15.0, `crvoice_vocalize_with_intent` and the stream. The Rust original has the first two as well, since it built a new source for every block.
**Needed by:** kiran 2.0.0. It has a stand-in (`src/calls.cyr`, `UPSTREAM(L43)`), which goes when this is repaired.

## Summary

A call is made in blocks of 20 ms, and three things don't go on from one block to the next:

1. **The source.** `crtract_glottal_start` restarts it for every block, with its phase, its jitter and shimmer, and the seed of its noise. A call of one pitch is then the same 20 ms again and again: what is heard is a tone of 50 Hz with the timbre of the voice. A lion or a crocodile below 50 Hz never gets to a second period.
2. **What rings in the mouth.** `crtract_set_formant_blend` calls `svara_tract_set_formants_from_target`, which builds the filters anew and sets their state and that of the DC blocker to 0. So every block begins with a click, two to five times as loud as anything else in it. That concerns the howl and the whine of a cat, the howl of a wolf and a dog, and every call of a bird.
3. **The two tones of a bird above 2,000 Hz.** `crtract_synthesize_syringeal_into` takes `sin(TAU * f0 * t)` with `t` from the start of the call. When `f0` changes from one block to the next, the phase jumps, the farther the later in the call.

## Repro

```cyrius
include "lib/hisab.cyr"
include "lib/goonj.cyr"
include "lib/naad.cyr"
include "lib/svara.cyr"
include "lib/prani.cyr"

const BLOCK = 960;                                         # 20 ms at 48,000 Hz

# How alike block k and the one after it are: 1 when they are the same.
fn alike(v, k): f64 {
    var ab: f64 = 0.0;
    var aa: f64 = 0.0;
    var bb: f64 = 0.0;
    for (var i = k * BLOCK; i < (k + 1) * BLOCK; i += 1) {
        var a: f64 = vec_get(v, i);
        var b: f64 = vec_get(v, i + BLOCK);
        ab = ab + a * b;
        aa = aa + a * a;
        bb = bb + b * b;
    }
    return ab / f64_sqrt(aa * bb);
}

fn main(): i64 {
    alloc_init();
    # A growl has one pitch from its beginning to its end.
    var dog = crvoice_vocalize(crvoice_new(PRANI_SP_DOG), PRANI_VOC_GROWL, 48000.0, 0.6);
    print("dog, growl, f0 ", 15);
    fmt_float(crvoice_effective_f0(crvoice_new(PRANI_SP_DOG)), 0);
    print(" Hz: blocks 10 to 14 are alike by ", 34);
    for (var k = 10; k < 14; k += 1) { fmt_float(alike(dog, k), 3); print(" ", 1); }
    println("");
    # Where the mouth moves: how loud a block's first sample is, against all others in it.
    var howl = crvoice_vocalize(crvoice_new(PRANI_SP_CAT), PRANI_VOC_HOWL, 48000.0, 0.6);
    for (var k = 8; k < 14; k += 1) {
        var most: f64 = 0.0;
        for (var i = 5; i < BLOCK; i += 1) { most = f64_max(most, f64_abs(vec_get(howl, k * BLOCK + i))); }
        var first: f64 = 0.0;
        for (var i = 0; i < 5; i += 1) { first = f64_max(first, f64_abs(vec_get(howl, k * BLOCK + i))); }
        print("cat, howl, block ", 17);
        fmt_int(k);
        print(": first 5 samples ", 18);
        fmt_float(first * 1000.0, 1);
        print("e-3, the other 955 ", 19);
        fmt_float(most * 1000.0, 1);
        println("e-3");
    }
    return 0;
}
var r = main();
sys_exit_group(r);
```

```
dog, growl, f0 300 Hz: blocks 10 to 14 are alike by 1.000 1.000 1.000 1.000
cat, howl, block 8: first 5 samples 35.9e-3, the other 955 7.3e-3
cat, howl, block 9: first 5 samples 12.3e-3, the other 955 7.3e-3
cat, howl, block 10: first 5 samples 14.1e-3, the other 955 6.9e-3
```

## What would do

1. Restart the source for the first block of a call only. For the others `svara_glottal_set_f0` and `crtract_glottal_set` are enough. `kiran/src/calls.cyr`, `_kiran_call_own`, is `crtract_synthesize_laryngeal_into` with just that.
2. `svara_tract_retarget` in place of `svara_tract_set_formants_from_target`: it is there since svara 3.12.0 (its ADR-0015) and keeps the state. `crtract_place_amps` then has to leave the state alone too, as it goes through `svara_tract_set_formants`.
3. Add up the phase of each tone, `phase += f0 / sr`, in the tract, as the purr has it.

With all three, and blocks of 5 ms so that a howl glides, the loudest sample of a wolf's howl falls from 1.0 to 0.19 at the same loudness (measured in kiran, all voices brought to one level).

**Done when** two neighbouring blocks of a growl differ, and no block of a howl begins with its loudest sample.

## What was done

All three as above, in the tract (`src/tract.cyr`), and blocks of 5 ms. The repro prints on
2.4.1:

```
dog, growl, f0 300.0 Hz: blocks 10 to 14 are alike by 0.869 0.869 0.843 0.869
cat, howl, block 8: first 5 samples 19.0e-3, the other 955 81.9e-3
cat, howl, block 9: first 5 samples 20.1e-3, the other 955 81.4e-3
cat, howl, block 10: first 5 samples 43.9e-3, the other 955 62.4e-3
```

One thing differs from "Done when": a block of a howl can begin with its loudest sample by
chance, since a wave has a peak somewhere. One in 149 of a wolf's does, by 1%, where 106 did
by up to 10 times. `tests/calls.tcyr` asks for a quarter, and for no bend at any border
between blocks that is more than 1.5 times as sharp as the sound's own.
