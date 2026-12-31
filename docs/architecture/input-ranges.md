# prani — input ranges

> **The artifact of milestone 2.0.5.** Every public entry point that takes numeric
> input, the range it accepts, and the `PRANI_ERR_*` it returns when you go outside
> it. Generated from the 2.0.5 guard sweep and kept with the code.

## The rule

**prani reports bad numeric input; it does not fabricate a plausible answer.** That is
[ADR-0001](../adr/0001-check-svara-tract-constructor.md)'s rule applied to parameters
rather than to a dependency: *"a host that asks for 10 Hz has a bug, and silently giving
it 4000 Hz audio hides that bug."*

There is **no generic "bad parameter" code**, deliberately. The Rust oracle's five
variants already carry the range meaning by category — `PraniError::InvalidTract` is
documented as *"a vocal tract parameter is out of valid range"* — so guards map onto
them and the port does not diverge from the oracle's enum:

| Code | Used for |
|---|---|
| `PRANI_ERR_INVALID_TRACT` | sample rates, f0, tract and filter parameters |
| `PRANI_ERR_INVALID_VOCALIZATION` | durations, sample counts, vocalization parameters |
| `PRANI_ERR_INVALID_SPECIES` | species tags, voice configuration, deserialized documents |

Since 2.2.0 there is a sixth code that is not about range: `PRANI_ERR_ALLOC`, an
allocation the arena refused ([ADR-0008](../adr/0008-a-refused-allocation-is-reported.md)).
Every function in this table can return it, before or after its range checks.

## What was actually wrong (measured, not assumed)

```
f64_clamp(NaN,  lo, hi) -> NaN     NaN passes every clamp in the tree
f64_clamp(+inf, lo, hi) -> hi      infinities ARE bounded by clamp
f64_clamp(-inf, lo, hi) -> lo
f64_to(NaN)     -> 0               a legal count
f64_to(>= 2^63) -> i64::MAX        +inf included
f64_to(< -2^63) -> i64::MIN        -inf included
```

Two corrections to the 2.0.3 audit's notes, both pinned as assertions in
`tests/error.tcyr`. The hazard at a clamp site is **NaN specifically**, not
non-finiteness in general. And a sample count cannot be checked after the cast: NaN
lands on 0, a legal count, so the symptom is a silently **empty** buffer; an overflow
lands on i64::MAX, which a floor check walks past and no buffer can hold.

The `f64_to` rows are cyrius 6.6.8's. Until then all three gave i64::MIN on x86, so a
negative check caught them by accident. Since 2.0.14 every count derived from a request
is ranged in f64, **before** the cast: by `prani_sample_count_ok` for a stream's total,
`prani_buffer_count_ok` for anything that becomes one buffer, and the tighter
`prani_seq_samples_ok` on the multi-call paths.

One buffer has a hard limit of its own. A vec cannot grow past `VEC_CAP_MAX` (2^28
samples, ~101 minutes at 44.1 kHz), so a count that cannot fit is refused before anything
is rendered. The limit is `lib/vec.cyr`'s constant, not a copy, so it refuses exactly
what could never have succeeded. It is not a memory estimate: an allocation refused below
it is reported as `PRANI_ERR_ALLOC` since 2.2.0
([ADR-0008](../adr/0008-a-refused-allocation-is-reported.md)). Through cyrius 6.7.20 a
push past the limit ended the process (`vec: capacity overflow`). Since 6.7.21 a checked
push there is refused like any other, and since 2.4.0 a count reaches the vec once, when
its room is taken.

### A pitch the rate cannot represent (2.3.1)

Every synthesis path refuses a source pitched at or past Nyquist with
`PRANI_ERR_INVALID_TRACT` ([ADR-0011](../adr/0011-a-pitch-past-nyquist-is-refused.md)),
checked on the pitch it renders after its own clamp. Through 2.3.0 such a pitch came
back as success: silence at exactly sample_rate / 2, and an alias past it. At 8 kHz that
refuses the songbird, the raptor's high calls and the cricket, whose songs pass 4 kHz.

Since 2.3.2 (audit D1) that includes the two sources voice adds after the render: a
canid howl's or whine's second voice at 1.78 × f0, and the subharmonic layer at
0.5 × f0. A default wolf howl at svara's 1201 Hz floor is refused, since its 712 Hz
second voice is past 600 Hz. The stridulatory and vibratile 2 × f0 partial past Nyquist
is left out rather than refused (audit D5): the carrier still renders.

### A formant past Nyquist (2.3.2)

A formant is not refused. Each one at or past Nyquist is placed in band, halfway
between the formant below it and Nyquist, at the level its own resonance has there
([ADR-0013](../adr/0013-a-formant-past-nyquist-is-placed-in-band.md)), in `crtract_new`
and in every per-block blend. Through 2.3.1 one such formant made svara refuse all
five, and the tract rendered svara's default vowel as the species, with a WARN.
What svara still refuses, a formant or bandwidth that is not a positive finite number,
is returned: by `crtract_new` as `PRANI_ERR_SVARA`, and by `crvoice_vocalize` for a
block.

### A render at any rate (2.3.2)

A render at a rate other than 44.1 kHz is held to the same call at 44.1 kHz, cut to its
band ([ADR-0014](../adr/0014-a-render-does-not-depend-on-the-sample-rate.md)). No input
gains a range for it. A sample rate is still any positive finite value svara's tract
accepts. svara clamps the interaction strength at 0.3, and above about 265 kHz the
calibration reaches that clamp, so the source-filter feedback is weaker there than at
44.1 kHz.

### In the f32 build (2.3.0)

The table above holds in both float formats ([ADR-0010](../adr/0010-two-float-formats.md)):
`pr_clamp` passes a NaN through and bounds an infinity, and `pr_to` saturates, exactly
as `f64_clamp` and `f64_to` do (`tests/real.tcyr`). What differs is the range of the
format itself:

- **A finite f64 beyond f32's range is an infinity in the f32 build.** An f64 document
  holding 1e300 reads as +inf and is refused as non-finite, where the f64 build ranges
  it as a finite value. The guards are the same; the value they see is the format's.
- **f32 holds every integer to 2^24 and then every other one.** A sample count past
  2^24 (6.3 minutes at 44.1 kHz) is what f32 can represent, so a request at the edge of
  a limit is the format's nearest count. The boundary tests state the next count past
  each limit per format: 2^28 + 1 in f64, 2^28 + 32 in f32.
- **The tiniest positive value is the format's.** 1e-300 is 0 in f32. The "a tiny rate
  is accepted, not floored" control uses f32's smallest normal, 2^-126, there.
- **A builder's ceiling is at or below the decimal (2.3.2, audit B3).** `crvoice_with_jitter`
  and `crvoice_with_shimmer` clamp to the f32 just below 0.05 and 0.1, and
  `crvoice_with_f0_offset` to its range rounded toward zero, so a voice saved at a
  maximum by the f32 build is in range in the f64 build. The deserializers' bounds are
  the decimals rounded to nearest, so each build reads the other's documents.

### A JSON document (2.4.0)

What a document may hold is decided before any range below: for the four hand-written
decoders by the stdlib's bayan, and for the ten `#derive(Serialize)` types by the code
cyrius writes for them. A hand-written decoder refuses with its own code
([ADR-0002](../adr/0002-deserializers-report-parse-failure.md)), a derived one with 0.
bayan checks the whole text as JSON. A derived decoder reads the first object in it, up to
its closing brace.

**The derived decoders are the toolchain's**, and prani adds no check of its own to them.
Read the two tables as what was found, not as everything they do with a document. How it
was looked for is under the second one.

| In the document | The four hand-written | The ten derived |
|---|---|---|
| a string or key with a raw control byte (below 0x20), or bytes that are not UTF-8 | refused since 2.4.0 | refused since 2.4.0 |
| a key given twice, also when one is spelled with an escape | refused since 2.1.1 | refused since 2.4.0; the last value won, or the plain spelling's |
| the end before the closing brace | refused | refused since 2.4.0; the members before the cut decoded, and a cut inside a key was read past its end, which could end the process |
| a key with no quotes, no value, or no colon or two; or any other byte where a key belongs | refused | refused since 2.4.0 |
| more than 128 levels of arrays and objects | refused | refused since 2.4.0 |
| a bracket closed by the wrong kind, `[}` | refused | refused since 2.4.0; it was skipped |
| a comma missing right after a number, `true`, `false` or `null` | refused | refused since 2.4.0; the member after it read as 0 |
| a comma missing after a space, a string or a bracket | refused | ignored since 2.4.0; the member after it read as 0 |
| an extra comma, or text outside the braces | refused | ignored |
| in a member it does not read, a nested object with a key twice, or with no colon | refused | ignored: only its strings, brackets and depth are checked |
| `-0` in an integer field | refused since 2.4.0; it read as 0 | 0 |
| a fraction in an integer field (`1.5`) | refused | the integer part, 1 |
| a number past the largest double (`1e400`) in a member it does not read | refused since 2.4.0 | ignored |
| an integer outside 64 signed bits in a member it does not read | ignored since 2.4.0; it was refused | ignored |
| a leading zero (`05`) | refused since 2.1.1 | read as 5 |

`<Type>_from_json(pairs)`, the derived types' second form, takes what `bayan_json_parse`
returns and answers as the last column says. A document that is refused is a null `pairs`
there, which gives 0; through 2.3.3 it gave a zero-filled struct. Where the last column
says what a document did before 2.4.0, that is the string form, `<Type>_from_json_str`. The
pairs form then gave the members before the one the defect touches (a comma missing right
after a number, or a cut there, lost that number's member too), a zero-filled struct for a
repeated key, and every member where a comma was missing after a space, a string or a
bracket.

⚠ **These answers changed with no error on either side.** The two forms disagreed about
each of them, and agree since 2.4.0:

| A member a derived decoder reads | Form | 2.3.3 | 2.4.0 |
|---|---|---|---|
| ⚠ a number in quotes, `"5"` | pairs | 5 | 0 |
| ⚠ any other text with digits in it, `"v2x3"` | pairs | its digits, 23 | 0 |
| ⚠ an array or an object, `[1,2]` or `{"a":7}` | pairs | its digits, 12 and 7 | 0 |
| a fraction or an exponent, `1.5` or `1e3` | pairs | its digits, 15 and 13 | 1 and 1 |
| a number with a byte in it that no number has, `+5` or `5x7` (not JSON) | pairs | its digits, 5 and 57 | 0 and 5 |
| 5, with a tab, line feed or carriage return beside its colon | string | 0 | 5 |
| 5, after a key that holds an escaped quote, `{"a\"b":1,"state":5}` | string | 0, for most such documents | 5 |
| 5, after a missing comma that is ignored | string | 0 | 5 |

Through 2.3.3 the pairs form alone read a quoted number, so a writer that counts on it has
to write the number bare. In 2.3.3 the escaped quote also sent the string form past the end
of some whole documents, such as `{"q\"":1,"z":"a,b"}`, which could end the process.

How it was looked for: 2.3.3 built on cyrius 6.7.18 and 2.4.0 each read 59,432 documents
in both forms. Each was one document of one of the ten types with one thing changed:
whitespace in each place that takes it, each kind of value in each member, a member that is
not read in each position, keys of each kind, members missing, moved and repeated; and, one
at a time, a cut at each byte and each byte taken out, or, for three of the types, another
put in or in its place. That was done in both float formats. In the f64 build each also
read 320,000 random well-formed documents, with several of these in one document. On 2.4.0
both forms gave the same answer for every document. A change that needs something not tried
there is not in the tables.

`tests/hardening.tcyr` holds each "refused" of the first table for every decoder in its
column, and every row of the second but `+5` for each derived type.

"Since 2.4.0" is since the toolchain 2.4.0 needs: bayan and the derive are cyrius's, and
2.3.3's bundle built on cyrius 6.7.24 answers the same.

## Guards

### `src/error.cyr`

| Function | Parameter | Accepted range | Rejects with |
|---|---|---|---|
| `prani_vec_with_capacity` (2.4.0) | `n` | [0, VEC_CAP_MAX] — n == 0 is VALID: an empty vec that takes its room at the first push | `PRANI_ERR_INVALID_VOCALIZATION` |
| `prani_vec_reserve` (2.4.0) | `n` | [0, VEC_CAP_MAX], with len + n within the same limit — n == 0 is VALID and changes nothing; a refused count leaves the vec unchanged | `PRANI_ERR_INVALID_VOCALIZATION` |

<details><summary>Deliberate divergences from the Rust oracle in this module</summary>

- **`prani_vec_with_capacity` and `prani_vec_reserve` / `n`** — Neither has an oracle function behind it. Rust's `Vec` took a `usize`, which cannot be negative, and had no 2^28 limit.

</details>

### `src/dsp.cyr`

| Function | Parameter | Accepted range | Rejects with |
|---|---|---|---|
| `prani_vec_push_zeros` | `n` | [0, VEC_CAP_MAX], with len + n within the same limit — n == 0 is VALID and unchanged; the rest is rejected | `PRANI_ERR_INVALID_VOCALIZATION` |

<details><summary>Deliberate divergences from the Rust oracle in this module</summary>

- **`prani_vec_push_zeros` / `n`** — Not a divergence in accepted values — a state the oracle could not represent. Rust open-coded this loop over a `usize` count, and a usize cannot be negative; the negative count is an artifact of the port's i64 (f64_to saturating to i64::MIN, and i64 arithmetic wrapping). Every value the oracle could actually pass is still accepted, zero included.

</details>

### `src/emotion.cyr`

| Function | Parameter | Accepted range | Rejects with |
|---|---|---|---|
| `emotion_valence_zone` | `valence (read from the state)` | [-1.0, 1.0] inclusive, exact (PRE_NEG_1_0 .. PRE_1_0) | `PRANI_ERR_INVALID_VOCALIZATION` |
| `emotion_arousal_zone` | `arousal (read from the state)` | [0.0, 1.0] inclusive, exact (PRE_0_0 .. PRE_1_0) | `PRANI_ERR_INVALID_VOCALIZATION` |
| `emotion_select_vocalization` | `valence + arousal` | valence [-1.0, 1.0], arousal [0.0, 1.0] | `PRANI_ERR_INVALID_VOCALIZATION` |
| `emotion_select_intent` | `valence + arousal` | valence [-1.0, 1.0], arousal [0.0, 1.0] | `PRANI_ERR_INVALID_VOCALIZATION` |
| `emotion_evaluate` | `smoothing, plus valence + arousal` | smoothing [0.0, 0.95] inclusive exact (PRE_0_0 .. PRE_0_95); valence [-1.0, 1.0]; arousal [0.0, 1.0] | `PRANI_ERR_INVALID_VOCALIZATION` |

> **Where these fire changed in 2.0.10; what they accept did not.** 2.0.5 reached
> the ranges by *propagation* — the selectors called the zone functions, and
> `evaluate` called both selectors, so the same two fields were validated four
> times per call and the path cost 82 ns more than it had. 2.0.10 split each
> public function into a checked wrapper over an internal `*_unchecked` core and
> validates once, at the entry point, via `emotion_state_in_range`. Every range
> and every `PRANI_ERR_*` in this table is unchanged, and output is bit-identical
> across a 6,451-state sweep — only the number of times the check runs moved.

<details><summary>Deliberate divergences from the Rust oracle in this module</summary>

- **`emotion_valence_zone` / `valence (read from the state)`** — Yes. valence_zone is private in the oracle and infallible; Rust's f32::clamp propagates NaN identically, so the oracle also stores and classifies a NaN. No oracle test covers it (all six emotion tests in `git show 2.0.3:rust-old/tests/integration.rs` lines 723-773 use in-range values).
- **`emotion_arousal_zone` / `arousal (read from the state)`** — Yes, same class as valence_zone: private and infallible in the oracle, NaN propagates through f32::clamp there too.
- **`emotion_select_vocalization` / `valence + arousal (via the two zone calls)`** — Yes: private and infallible in the oracle (`fn select_vocalization(&self) -> Vocalization`).
- **`emotion_select_intent` / `valence + arousal (via the two zone calls)`** — Yes: private and infallible in the oracle (`fn select_intent(&self) -> CallIntent`).
- **`emotion_evaluate` / `smoothing (checked directly), plus valence + arousal (propagated from the selectors)`** — Yes, and this is the signature-shaped one: the oracle's `EmotionState::evaluate()` returns EmotionOutput, not Result. It is the same call ADR-0001 made for crtract_new - "pointer or negative code" - and it is what lets the module report at all. serde's derived Deserialize in the oracle likewise accepts any float for any field, so every state rejected here is one the oracle accepted.

</details>

### `src/fatigue.cyr`

| Function | Parameter | Accepted range | Rejects with |
|---|---|---|---|
| `fatigue_record_call` | `duration` | [0.0, 1e9] seconds, inclusive at both ends (PR_FAT_MAX_DURATION_S = 0x41cdcd6500000000) | `NONE — record_call has no error channel. Guard fires prani_log_error("prani: fatigue record_call duration out of range, call not recorded") and drops the whole call event with an early `return 0;`; state left bit-identical. No signature change (callers already discard the return).` |
| `fatigue_rest` | `duration` | [0.0, 1e9] seconds, inclusive at both ends (same PR_FAT_MAX_DURATION_S) | `NONE — rest has no error channel. Guard fires prani_log_error("prani: fatigue rest duration out of range, rest not recorded") and drops the rest event with an early `return 0;`. No signature change.` |
| `fatigue_modifiers_make` | `pitch_offset, breathiness_delta, amplitude_scale, jitter_scale (all four)` | finite (prani_finite2 twice) | `PRANI_ERR_INVALID_VOCALIZATION` (since 2.2.0, when constructors gained an error channel; through 2.1.2 it only logged and returned the values unaltered) |
| `fatigue_modifiers` / `fatigue_modifiers_into` | `the state's fatigue and alarm_habituation` | each in [0.0, 1.0], the range record_call and rest maintain | `PRANI_ERR_INVALID_VOCALIZATION` (2.2.1, audit C6: a state poisoned through the raw setters returned NaN modifiers) |

<details><summary>Deliberate divergences from the Rust oracle in this module</summary>

- **`fatigue_record_call` / `duration`** — YES. `2.0.3:rust-old/src/fatigue.rs`'s record_call(duration: f32, ...) accepted every one of NaN, ±inf, negative and 1e300 and poisoned itself identically — f32 could represent all of them. Rejecting them is deliberate. Dropping the event rather than substituting a value is not ADR-0001 fabrication: no value is invented, and the log line reports the failure through the channel prani already has (precedent: tract.cyr:117, tract.cyr:136).
- **`fatigue_rest` / `duration`** — YES. The f32 oracle's rest(duration: f32) accepted NaN, ±inf and negatives with the same consequences. Rejecting them is deliberate.
- **`fatigue_modifiers_make` / `pitch_offset, breathiness_delta, amplitude_scale, jitter_scale (all four)`** — YES, since 2.2.0. The oracle built the struct from whatever it was given; the port refuses a non-finite field with `PRANI_ERR_INVALID_VOCALIZATION` (ADR-0008 gave constructors the error channel this needed). A finite input still gives a struct bit-identical to the oracle's.

</details>

### `src/ffi.cyr`

| Function | Parameter | Accepted range | Rejects with |
|---|---|---|---|
| `prani_ffi_voice_set_effort` | `effort` | finite (any IEEE-754 real); finite out-of-range still CLAMPS to [0,1] | `no error channel exists (Rust returned (), the port returns a constant 0) — rejection is expressed as a total no-op: the voice is byte-for-byte what the last accepted call left it, observable via crvoice_vocal_effort` |
| `prani_ffi_voice_set_size` | `size` | finite; finite out-of-range still CLAMPS to [0.1, 10] | `no error channel — no-op, voice unchanged; observable via CreatureVoice_size_scale and crvoice_effective_f0` |
| `prani_ffi_voice_apply_lombard` | `ambient_spl_db` | finite — ANY finite dB SPL is accepted, no magnitude bound | `no error channel — no-op, voice unchanged; observable via crvoice_vocal_effort` |
| `prani_ffi_stream_start` | `sample_rate` | (0, +inf) — finite and strictly positive | `0 (null handle) — this function's own documented error return, 'Returns a null pointer on error (invalid voice, unsupported vocalization, etc.)'. No PRANI_ERR_* is used: the FFI convention here is handle-or-0, not negative codes.` |
| `prani_ffi_stream_start` | `duration` | [0, +inf) — finite and non-negative; ZERO IS VALID | `0 (null handle) — same handle-or-0 convention as above` |
| `prani_ffi_stream_fill` | `buffer_len` | buffer_len >= 0 — a sample count cannot be negative | `0 (count written) — the same value the function already returns on a null handle, a null buffer, a zero length, or a finished stream. Per ADR-0003 the stream is NOT retired: a bad length is a caller mistake, not a property of the stream, so a corrected call still drains it (asserted).` |

<details><summary>Deliberate divergences from the Rust oracle in this module</summary>

- **`prani_ffi_stream_start` / `sample_rate`** — Rust's `as usize` cast saturates, so the oracle folded a negative or NaN rate into total_samples = 0 and returned a stream that produced an empty buffer. The port now returns null instead. Deliberate: the oracle could not represent the state (usize), i64 can, and the port refuses it rather than folding it to 0. (f64_to saturates as Rust's cast does -- measured on cyrius 6.7.18, see the table at the top -- so the difference is the refusal, not the cast.)
- **`prani_ffi_stream_start` / `duration`** — DELIBERATE: the oracle accepted a negative duration (usize saturation folded it into 0 and handed back a stream). The port rejects it with null. Justification: i64 can represent the state the oracle could not, so the port would otherwise build a stream whose total_samples is negative and whose finished-ness is an accident of a signed compare rather than a real zero. A host that asks for -1 seconds has a bug (ADR-0001).

</details>

### `src/preset.cyr`

| Function | Parameter | Accepted range | Rejects with |
|---|---|---|---|
| `preset_from_json_str` | `name` | must be a JSON string node (present + string-typed), and UTF-8, as every string in a document (2.4.0). `preset_make` takes any non-null name and `preset_to_json` writes its bytes, so a preset whose name is not UTF-8 writes a document this refuses | `PRANI_ERR_INVALID_SPECIES` |
| `preset_from_json_str` | `species` | integer node, [0, PRANI_SP_COUNT) i.e. 0..12 | `PRANI_ERR_INVALID_SPECIES` |
| `preset_from_json_str` | `size` | integer node, f64 in [0.1, 10.0] | `PRANI_ERR_INVALID_SPECIES` |
| `preset_from_json_str` | `f0_offset` | integer node, f64 in +/-(f0_max - f0_min) FOR THE DECLARED SPECIES (Wolf +/-1050, Cricket +/-5000, Lion +/-160, ...) | `PRANI_ERR_INVALID_SPECIES` |
| `preset_from_json_str` | `breathiness` | integer node, f64 in [0.0, 1.0] | `PRANI_ERR_INVALID_SPECIES` |

<details><summary>Deliberate divergences from the Rust oracle in this module</summary>

- **`preset_from_json_str` / `size`** — PARTIAL divergence, deliberate. NaN/inf: restoration - JSON has no NaN/Infinity literal and serde_json rejects them, so the oracle could not carry a non-finite size through its codec at all (the port can, because the wire format is the f64 bit pattern as an integer). Finite out-of-range (e.g. 20.0): a real divergence - the oracle deserialized it and with_size clamped to 10.0. Rejected per decision 1 + ADR-0001.
- **`preset_from_json_str` / `f0_offset`** — Same split as size: non-finite is a restoration (unrepresentable in the oracle's JSON), finite-out-of-range is the deliberate divergence (the oracle clamped).
- **`preset_from_json_str` / `breathiness`** — Same split as size: non-finite restoration, finite-out-of-range deliberate divergence.

</details>

### `src/sequence.cyr`

| Function | Parameter | Accepted range | Rejects with |
|---|---|---|---|
| `sequence_call_element_new` | `duration` | finite, [0, 3600] s (PRANI_SEQ_MAX_SECONDS) | `PRANI_ERR_INVALID_VOCALIZATION` |
| `sequence_call_element_new` | `gap` | finite, [0, 3600] s | `PRANI_ERR_INVALID_VOCALIZATION` |
| `sequence_call_bout_new` | `count` | [0, 1024] (PRANI_SEQ_MAX_COUNT) | `PRANI_ERR_INVALID_VOCALIZATION` |
| `sequence_call_bout_new` | `call_duration` | finite, [0, 3600] s | `PRANI_ERR_INVALID_VOCALIZATION` |
| `sequence_call_bout_new` | `interval` | finite, [0, 3600] s | `PRANI_ERR_INVALID_VOCALIZATION` |
| `sequence_call_bout_synthesize` | `sample_rate` | finite, > 0 (no upper bound) | `PRANI_ERR_INVALID_TRACT` |
| `sequence_call_bout_synthesize` | `CallBout_count(self)` | [0, 1024] | `PRANI_ERR_INVALID_VOCALIZATION` |
| `sequence_call_bout_synthesize` | `CallBout_call_duration(self) / CallBout_interval(self)` | finite, [0, 3600] s each | `PRANI_ERR_INVALID_VOCALIZATION` |
| `sequence_call_bout_synthesize` | `count * (call_duration + interval) * sample_rate` | [0, 16777216] samples (PRANI_SEQ_MAX_SAMPLES = 2^24) | `PRANI_ERR_INVALID_VOCALIZATION` |
| `sequence_call_phrase_synthesize` | `sample_rate` | finite, > 0 | `PRANI_ERR_INVALID_TRACT` |
| `sequence_call_phrase_synthesize` | `vec_len(elements)` | [0, 1024] | `PRANI_ERR_INVALID_VOCALIZATION` |
| `sequence_call_phrase_synthesize` | `each element's duration and gap` | finite, [0, 3600] s each | `PRANI_ERR_INVALID_VOCALIZATION` |
| `sequence_call_phrase_synthesize` | `sum(duration + gap) * sample_rate` | [0, 16777216] samples | `PRANI_ERR_INVALID_VOCALIZATION` |
| `sequence_synthesize_chorus` | `sample_rate` | finite, > 0 | `PRANI_ERR_INVALID_TRACT` |
| `sequence_synthesize_chorus` | `duration` | finite, [0, 3600] s | `PRANI_ERR_INVALID_VOCALIZATION` |
| `sequence_synthesize_chorus` | `timing_spread` | finite, [0, 3600] s | `PRANI_ERR_INVALID_VOCALIZATION` |
| `sequence_synthesize_chorus` | `vec_len(voices)` | [0, 1024] | `PRANI_ERR_INVALID_VOCALIZATION` |
| `sequence_synthesize_chorus` | `(duration + 2 * timing_spread) * voice_count * sample_rate` | [0, 16777216] samples | `PRANI_ERR_INVALID_VOCALIZATION` |
| `sequence_call_phrase_from_json_str` | `intent` | [0, PRANI_INTENT_COUNT) = [0, 7) | `PRANI_ERR_INVALID_VOCALIZATION` |
| `sequence_call_phrase_from_json_str` | `each element's vocalization` | [0, PRANI_VOC_COUNT) = [0, 14) | `PRANI_ERR_INVALID_VOCALIZATION` |
| `sequence_call_phrase_from_json_str` | `each element's duration and gap` | finite, [0, 3600] s | `PRANI_ERR_INVALID_VOCALIZATION` |
| `sequence_call_phrase_from_json_str` | `elements array length` | [0, 1024] | `PRANI_ERR_INVALID_VOCALIZATION` |

<details><summary>Deliberate divergences from the Rust oracle in this module</summary>

- **`sequence_call_element_new` / `duration`** — Divergence. Rust's f32 duration accepted NaN, inf, negative and 1e9 alike; the saturating `as usize` turned them into 0 samples. The oracle could not report them because Self construction was infallible.
- **`sequence_call_element_new` / `gap`** — Same divergence as duration.
- **`sequence_call_bout_new` / `count`** — Negative count: the oracle's `count: u32` could not represent it at all. Upper bound 1024: no oracle counterpart — Rust would have looped 4 billion times.
- **`sequence_call_bout_new` / `call_duration`** — Same as element duration.
- **`sequence_call_bout_new` / `interval`** — Same as element gap.
- **`sequence_call_bout_synthesize` / `sample_rate`** — No divergence in outcome (an invalid rate was already an error); the code moved from whatever the tract layer reported to INVALID_TRACT, and the report now arrives before any synthesis.
- **`sequence_call_bout_synthesize` / `count * (call_duration + interval) * sample_rate`** — Divergence: Rust attempted the allocation and would OOM/abort. Nothing in the oracle bounded it.
- **`sequence_call_phrase_synthesize` / `vec_len(elements)`** — Divergence; the oracle's Vec<CallElement> had no length bound.
- **`sequence_synthesize_chorus` / `timing_spread`** — Divergence: Rust's f32 spread accepted NaN and 1e6 alike; `(NaN * sr) as usize` saturated to 0, so the oracle's chorus also dropped the spread silently. Reporting it is new.
- **`sequence_synthesize_chorus` / `(duration + 2 * timing_spread) * voice_count * sample_rate`** — Divergence: `vec![0.0f32; total_len]` in Rust would attempt the allocation and abort.
- **`sequence_call_phrase_from_json_str` / `intent`** — RESTORES the oracle: serde deserializing the CallIntent enum rejects an unknown discriminant. The port's bayan codec had silently accepted any integer.
- **`sequence_call_phrase_from_json_str` / `each element's vocalization`** — RESTORES the oracle (serde rejects an unknown Vocalization variant).
- **`sequence_call_phrase_from_json_str` / `each element's duration and gap`** — Divergence: serde would have accepted any f32, NaN included.
- **`sequence_call_phrase_from_json_str` / `elements array length`** — Divergence; serde had no length bound.

</details>

### `src/spatial.cyr`

| Function | Parameter | Accepted range | Rejects with |
|---|---|---|---|
| `spatial_apply_distance_attenuation` | `samples` | a live vec handle (> 0) | `PRANI_ERR_INVALID_VOCALIZATION` |
| `spatial_apply_distance_attenuation` | `distance` | finite, >= 0 metres (no upper bound) | `PRANI_ERR_INVALID_VOCALIZATION` |
| `spatial_apply_distance_attenuation` | `reference_distance` | finite, > 0 metres (no upper bound) | `PRANI_ERR_INVALID_VOCALIZATION` |
| `spatial_apply_distance_attenuation` | `sample_rate` | finite, > 0 Hz (no upper bound) | `PRANI_ERR_INVALID_TRACT` |
| `spatial_apply_distance_attenuation` | `sample_rate (derived: dt = 1/sample_rate)` | 1/sample_rate must be finite, i.e. sample_rate >~ 5.6e-309 | `PRANI_ERR_INVALID_TRACT` |
| `spatial_apply_doppler_shift` | `samples` | a live vec handle (> 0) | `PRANI_ERR_INVALID_VOCALIZATION` |
| `spatial_apply_doppler_shift` | `velocity` | ANY finite value -- explicitly not [-308.7, +308.7] | `PRANI_ERR_INVALID_VOCALIZATION` |
| `spatial_apply_doppler_shift` | `out_len (derived: len / ratio)` | [0, VEC_CAP_MAX] | `PRANI_ERR_INVALID_VOCALIZATION` |

<details><summary>Deliberate divergences from the Rust oracle in this module</summary>

- **`spatial_apply_distance_attenuation` / `distance`** — Negative distance: the oracle's distance.max(reference_distance) silently clamped -5 m up to the reference and returned full-volume audio (measured bit-equal to the distance-1.0 result). Rejecting it is deliberate -- a negative distance is not a distance, and the clamp's documented job is 'don't blow up inside the reference radius', not 'accept sign errors'.
- **`spatial_apply_distance_attenuation` / `reference_distance`** — The f32 oracle accepted all four and produced those buffers. Deliberate divergence: none of them is the audio the caller asked for.
- **`spatial_apply_distance_attenuation` / `sample_rate`** — The oracle accepted 0 / negative / non-finite rates and returned the NaN, overshooting or silent buffers above.
- **`spatial_apply_distance_attenuation` / `sample_rate (derived: dt = 1/sample_rate)`** — f32's smallest subnormal is 1e-45 and 1/1e-45 also overflows, so the oracle had the same hole; it is unreachable in practice either way.
- **`spatial_apply_doppler_shift` / `velocity`** — f32 could hold NaN and inf too, so the oracle had the same empty-buffer and silent-saturation behaviour; reporting them is the divergence.

</details>

### `src/species.cyr`

| Function | Parameter | Accepted range | Rejects with |
|---|---|---|---|
| `species_params_in_range (via species_params_from_node / species_params_validate)` | `apparatus` | integer 0..4 (PRANI_APP_LARYNGEAL..PRANI_APP_NOISE_ONLY) | `PRANI_ERR_INVALID_SPECIES` |
| `species_params_in_range` | `f0_min` | finite, [0.0, 20000.0] Hz | `PRANI_ERR_INVALID_SPECIES` |
| `species_params_in_range` | `f0_max` | finite, [0.0, 20000.0] Hz | `PRANI_ERR_INVALID_SPECIES` |
| `species_params_in_range` | `f0_default` | finite, [0.0, 20000.0] Hz | `PRANI_ERR_INVALID_SPECIES` |
| `species_params_in_range` | `f0_min / f0_default / f0_max ordering` | f0_min <= f0_default <= f0_max | `PRANI_ERR_INVALID_SPECIES` |
| `species_params_in_range` | `tract_scale` | finite, (0.0, 100.0] - strictly positive | `PRANI_ERR_INVALID_SPECIES` |
| `species_params_in_range` | `formant0, formant1, formant2` | finite, (0.0, 20000.0] Hz each | `PRANI_ERR_INVALID_SPECIES` |
| `species_params_in_range` | `bandwidth0, bandwidth1, bandwidth2` | finite, (0.0, 20000.0] Hz each | `PRANI_ERR_INVALID_SPECIES` |
| `species_params_in_range` | `breathiness` | finite, [0.0, 1.0] | `PRANI_ERR_INVALID_SPECIES` |
| `species_params_in_range` | `jitter` | finite, [0.0, 0.05] | `PRANI_ERR_INVALID_SPECIES` |
| `species_params_in_range` | `shimmer` | finite, [0.0, 0.1] | `PRANI_ERR_INVALID_SPECIES` |
| `species_params_in_range` | `spectral_tilt` | finite only - NO magnitude bound, deliberately | `PRANI_ERR_INVALID_SPECIES` |
| `species_params_from_node` | `the whole parsed node (return contract)` | returns the SpeciesParams pointer, or NEGATIVE PRANI_ERR_INVALID_SPECIES when species_params_in_range fails | `PRANI_ERR_INVALID_SPECIES` |

<details><summary>Deliberate divergences from the Rust oracle in this module</summary>

- **`species_params_in_range` / `f0_min`** — The 20000 Hz ceiling is a DELIBERATE NARROWING - Rust f32 held any value and nothing rejected it. Non-finite and negative are not a divergence in spirit: the oracle's f32::clamp panics on a NaN bound.
- **`species_params_in_range` / `f0_max`** — Ceiling is a deliberate narrowing; see f0_min.
- **`species_params_in_range` / `f0_default`** — Ceiling is a deliberate narrowing; see f0_min.
- **`species_params_in_range` / `tract_scale`** — DELIBERATE DIVERGENCE. Rust f32 could hold 0.0 and negatives and nothing in the oracle rejected them - but the oracle also never constructed one, and 0.0 is the fabricated-zero case ADR-0002 named. NOTE: the task brief's premise that tract_scale is a divisor is INCORRECT and I did not rest the guard on it - I checked every f64_div in src/ and tract_scale is never a denominator; its only prani consumer multiplies it (`crvoice_effective_tract_scale`).
- **`species_params_in_range` / `formant0, formant1, formant2`** — Both bounds are a deliberate narrowing - Rust's `formants: [f32; 3]` was unconstrained.
- **`species_params_in_range` / `bandwidth0, bandwidth1, bandwidth2`** — Deliberate narrowing; Rust's `bandwidths: [f32; 3]` was unconstrained.
- **`species_params_from_node` / `the whole parsed node (return contract)`** — Contract change in the ADR-0002 direction: Rust's serde_json returned Result here too, so 'pointer or negative code' RESTORES the oracle's fallibility rather than diverging. Both call sites already check - verified in the tree: `crtract_from_json_str` propagates prani_is_err(params) before crtract_new, and `crvoice_from_json_str` routes through crvoice_params_in_range, which rejects p == 0 and prani_is_err(p) before any dereference.

</details>

### `src/stream.cyr`

| Function | Parameter | Accepted range | Rejects with |
|---|---|---|---|
| `stream_new` | `voice` | > 0 (a live heap handle); an error code passes through unchanged (2.2.0) | `PRANI_ERR_INVALID_SPECIES` |
| `stream_new` | `the voice's species tag (ADDED 2.0.6)` | integer in [0, PRANI_SP_COUNT) | `PRANI_ERR_INVALID_SPECIES` |
| `stream_new` | `sample_rate` | finite and > 0; NO upper bound and no lower bound of prani's own | `PRANI_ERR_INVALID_TRACT` |
| `stream_new` | `duration` | finite and >= 0 seconds (ZERO IS VALID) | `PRANI_ERR_INVALID_VOCALIZATION` |
| `stream_new` | `duration * duration_scale * sample_rate (the derived sample count)` | [0, 2^53] == [0, 9007199254740992] | `PRANI_ERR_INVALID_VOCALIZATION` |
| `stream_new` | `f0 / effort_amp / spectral_tilt (the voice snapshots)` | all three finite | `PRANI_ERR_INVALID_SPECIES` |
| `stream_new` | `the pitches a call adds: 1.78 x f0 of a canid's howl or whine, 0.5 x f0 of a species with a subharmonic` (2.4.1, ADR-0018; `crvoice_vocalize_with_intent` since 2.3.2) | below sample_rate / 2 (ADR-0011) | `PRANI_ERR_INVALID_TRACT` |
| `stream_fill_buffer` | `self, buffer (handles)` | both > 0 | `0 written, stream NOT retired` |
| `stream_fill_buffer` | `contour (point-of-use, derived from f0)` | finite | `0 written + stream retired (ADR-0003's arm verbatim)` |
| `stream_next_block` | `self (handle)` | > 0 | `PRANI_ERR_INVALID_VOCALIZATION` |
| `stream_next_block` | `block_size` | >= 0, and at most VEC_CAP_MAX after clamping to the remaining samples; a refused block renders nothing | `PRANI_ERR_INVALID_VOCALIZATION` |
| `stream_pitch_contour_at` | `t` | any finite value (clamped to [0,1] as before); NaN propagates as NaN | `none - NaN is propagated, NOT an error code` |

<details><summary>Deliberate divergences from the Rust oracle in this module</summary>

- **`stream_new` / `voice`** — Rust took CreatureVoice by value; a null/dangling voice was unrepresentable. Guard has no oracle counterpart and rejects nothing the oracle accepted.
- **`stream_new` / `duration`** — DELIBERATE: a NEGATIVE duration is now rejected. Rust's float->usize `as` cast saturates a negative product to 0, so the oracle returned a silent empty stream; Cyrius's f64_to keeps the sign, so the port would hand the host total_samples == -44100. Reporting beats both.
- **`stream_new` / `duration * duration_scale * sample_rate (the derived sample count)`** — The oracle could not reach this state the same way: `as usize` saturates to usize::MAX (a 64-bit unsigned count) rather than to a negative. Rejecting is a divergence from 'silently enormous' to 'reported'.
- **`stream_new` / `f0 / effort_amp / spectral_tilt (the voice snapshots)`** — f32 could carry NaN identically; the oracle had no guard, so this is a divergence from 'NaN audio' to 'reported'. It rejects only inputs the oracle would have turned into NaN samples.
- **`stream_fill_buffer` / `contour (point-of-use, derived from f0)`** — The oracle handed an inf f0 to svara and applied tilt+amp to a stale buffer while returning to_render - the exact defect ADR-0003 already fixed for the error arm.
- **`stream_next_block` / `block_size`** — DELIBERATE, and only possible in the port: the oracle's block_size was `usize`, so a negative one could not be expressed. Also a return-CONTRACT extension (no signature change): stream_next_block now returns 'vec handle or negative PRANI_ERR_*', which is the convention crvoice_vocalize already uses and tests already check with prani_is_err. Documented in the function's header comment. No caller anywhere in src/ or tests/ passes a negative block_size, and the FFI does not call it at all.
- **`stream_pitch_contour_at` / `t`** — Rust returned base_f0 * 0.6 for a NaN t as well (same fallthrough). Propagating NaN instead of a plausible f0 is a deliberate divergence for invalid input only.

</details>

### `src/tract.cyr`

| Function | Parameter | Accepted range | Rejects with |
|---|---|---|---|
| `crtract_synthesize_laryngeal` | `f0` | finite (any finite value; the existing clamp to [max(f0_min,20), min(f0_max,2000)] bounds it), and the clamped f0 below sample_rate / 2 (2.3.1, ADR-0011) | `PRANI_ERR_INVALID_TRACT` |
| `crtract_synthesize_laryngeal` | `num_samples` | [0, VEC_CAP_MAX] (0 is VALID) | `PRANI_ERR_INVALID_VOCALIZATION` |
| `crtract_synthesize_laryngeal` | `subharmonic_amp, perturbation_scale (SynthesisOptions)` | finite | `PRANI_ERR_INVALID_VOCALIZATION` |
| `crtract_synthesize_syringeal` | `f0` | finite; the pitch rendered below sample_rate / 2: the clamped f0 to 2 kHz, the second source (1.498 x f0) above it (2.3.1, ADR-0011) | `PRANI_ERR_INVALID_TRACT` |
| `crtract_synthesize_syringeal` | `num_samples` | [0, VEC_CAP_MAX] (0 is VALID) | `PRANI_ERR_INVALID_VOCALIZATION` |
| `crtract_synthesize_syringeal` | `subharmonic_amp, perturbation_scale (SynthesisOptions)` | finite | `PRANI_ERR_INVALID_VOCALIZATION` |
| `crtract_synthesize_noise` | `num_samples` | [0, VEC_CAP_MAX] (0 is VALID) | `PRANI_ERR_INVALID_VOCALIZATION` |
| `crtract_synthesize_stridulatory` | `f0` | finite, and \|f0\| below sample_rate / 2 (2.3.1, ADR-0011) | `PRANI_ERR_INVALID_TRACT` |
| `crtract_synthesize_stridulatory` | `num_samples` | [0, VEC_CAP_MAX] (0 is VALID) | `PRANI_ERR_INVALID_VOCALIZATION` |
| `crtract_synthesize_vibratile` | `f0` | finite, and \|f0\| below sample_rate / 2 (2.3.1, ADR-0011) | `PRANI_ERR_INVALID_TRACT` |
| `crtract_synthesize_vibratile` | `num_samples` | [0, VEC_CAP_MAX] (0 is VALID) | `PRANI_ERR_INVALID_VOCALIZATION` |
| `crtract_synthesize_purr` | `purr_f0` | finite, in [0, sample_rate / 2) (2.2.1 bounded it by sample_rate; 2.3.1, ADR-0011) | `PRANI_ERR_INVALID_TRACT` |
| `crtract_synthesize_purr` | `num_samples` | [0, VEC_CAP_MAX] (0 is VALID) | `PRANI_ERR_INVALID_VOCALIZATION` |
| `crtract_apply_spectral_tilt` | `tilt_db` | finite | `PRANI_ERR_INVALID_TRACT` |
| `crtract_apply_spectral_tilt` | `sample_rate` (2.3.2, ADR-0014; read only when the tilt is applied) | finite and > 0 | `PRANI_ERR_INVALID_TRACT` |
| `crtract_from_json_str` | `phase` | [0, 1] inclusive | `PRANI_ERR_INVALID_TRACT` |
| `crtract_from_json_str` | `tone1, tone2` (2.4.1, ADR-0016; optional, 0 when absent) | [0, 1] inclusive, as f64 bits | `PRANI_ERR_INVALID_TRACT` |
| `crtract_from_json_str` | `dcb_x_prev, dcb_y_prev` | finite | `PRANI_ERR_INVALID_TRACT` |
| `crtract_from_json_str` | `dcb_r` | [0, 1) -- non-negative and strictly less than 1 | `PRANI_ERR_INVALID_TRACT` |
| `crtract_from_json_str` | `params (nested SpeciesParams node)` | propagates species.cyr's own 2.0.5 verdict | `propagated (PRANI_ERR_INVALID_SPECIES from species.cyr)` |

<details><summary>Deliberate divergences from the Rust oracle in this module</summary>

- **`crtract_synthesize_laryngeal` / `f0`** — Behaviourally none on this path: MEASURED pre-guard, a NaN f0 already came back as an error here (the clamp passes NaN through and svara_glottal_new refuses it). Only the code changes, PRANI_ERR_SVARA -> PRANI_ERR_INVALID_TRACT, which is the more accurate category (prani's own parameter, not a svara failure). f0 = 0 and negative f0 stay VALID as in the oracle.
- **`crtract_synthesize_laryngeal` / `num_samples`** — The oracle's num_samples was usize and could not be negative, so this is a state the port can reach and the Rust could not. Zero is NOT rejected: the oracle's test_zero_duration_synthesis asserts an empty buffer, not an error.
- **`crtract_synthesize_laryngeal` / `subharmonic_amp, perturbation_scale (SynthesisOptions)`** — The oracle accepted a NaN f32 here and produced the same silently-degraded block. Deliberate divergence: report rather than fabricate (ADR-0001's rule).
- **`crtract_synthesize_syringeal` / `num_samples`** — usize could not be negative; the port can. Zero stays valid.
- **`crtract_synthesize_syringeal` / `subharmonic_amp, perturbation_scale (SynthesisOptions)`** — Same as the laryngeal options guard: the oracle accepted NaN and degraded silently.
- **`crtract_synthesize_noise` / `num_samples`** — usize could not be negative.
- **`crtract_synthesize_stridulatory` / `num_samples`** — usize could not be negative.
- **`crtract_synthesize_vibratile` / `num_samples`** — usize could not be negative.
- **`crtract_synthesize_purr` / `purr_f0`** — CONTRACT CHANGE: this function was documented 'never fails' and now returns a negative code. The oracle's Result<Vec> shape accommodates it, but two in-tree call sites did not check -- both are provably safe today (see notes), and voice.cyr has since added upstream guards that make its arguments unreachable.
- **`crtract_synthesize_purr` / `num_samples`** — usize could not be negative; zero stays valid per test_zero_duration_synthesis.
- **`crtract_apply_spectral_tilt` / `tilt_db`** — The Rust returned () and had no error channel at all; the port already returned 0, so this uses the existing '0 or negative' return with no signature change. Rejecting +-inf is a deliberate divergence -- the oracle silently no-opped (+inf) or silently applied maximum lowpass (-inf).
- **`crtract_from_json_str` / `phase`** — serde_json would have accepted any f32 the document named; the oracle had no field validation at all (ADR-0002 deferred this to 2.0.5). KNOWN EDGE, documented in the source rather than hidden: a purr driven at purr_f0 > sample_rate (phase_inc > 1) can leave phase above 1, and such a tract's own json would be rejected on read. No in-tree path reaches it -- voice.cyr clamps purr_f0 to [20,35], stream.cyr passes the constant 27.
- **`crtract_from_json_str` / `dcb_x_prev, dcb_y_prev`** — The oracle validated nothing here.
- **`crtract_from_json_str` / `dcb_r`** — The oracle validated nothing here. Note a document that simply OMITS dcb_r reads as 0 and is accepted (r = 0 is stable); missing-field detection is field-presence, not range, and is out of this milestone's scope.

</details>

### `src/voice.cyr`

| Function | Parameter | Accepted range | Rejects with |
|---|---|---|---|
| `crvoice_vocalize_with_intent` | `voc` | integer in [0, PRANI_VOC_COUNT) | `PRANI_ERR_INVALID_VOCALIZATION` |
| `crvoice_vocalize_with_intent` | `intent` | integer in [0, PRANI_INTENT_COUNT) | `PRANI_ERR_INVALID_VOCALIZATION` |
| `crvoice_vocalize_with_intent` | `self's species tag (ADDED 2.0.6)` | integer in [0, PRANI_SP_COUNT) | `PRANI_ERR_INVALID_SPECIES` |
| `crvoice_vocalize_with_intent` | `sample_rate` | finite and > 0 (NO upper or lower threshold) | `PRANI_ERR_INVALID_TRACT` |
| `crvoice_vocalize_with_intent` | `duration` | finite and >= 0 (zero is VALID) | `PRANI_ERR_INVALID_VOCALIZATION` |
| `crvoice_vocalize_with_intent` | `num_samples (derived: effective_duration * sample_rate)` | [0, VEC_CAP_MAX] == [0, 268435456] | `PRANI_ERR_INVALID_VOCALIZATION` |
| `crvoice_vocalize_with_intent` | `self's params (all 16 SpeciesParams fields, via crvoice_params_in_range)` | apparatus [0,4]; f0_min/f0_max finite >= 0 with f0_min <= f0_max; f0_default in [f0_min, f0_max]; tract_scale finite > 0; formant0..2 and bandwidth0..2 finite > 0; breathiness [0,1]; jitter [0,0.05]; shimmer [0,0.1]; spectral_tilt finite | `PRANI_ERR_INVALID_SPECIES` |
| `crvoice_vocalize_with_intent` | `crvoice_effective_f0(self) and crvoice_effective_tract_scale(self)` | both finite | `PRANI_ERR_INVALID_TRACT` |
| `crvoice_vocalize_with_intent` | `the biphonation (canid HOWL/WHINE, 1.78 x f0) and subharmonic (0.5 x f0) sources` | below sample_rate / 2, checked after the tract is built (2.3.2, audit D1) | `PRANI_ERR_INVALID_TRACT` |
| `crvoice_synthesize_cat_purr` | `sample_rate` | finite and > 0 | `PRANI_ERR_INVALID_TRACT` |
| `crvoice_synthesize_cat_purr` | `num_samples` | [0, VEC_CAP_MAX] (zero is VALID) | `PRANI_ERR_INVALID_VOCALIZATION` |
| `crvoice_synthesize_cat_purr` | `self's size_scale` | finite and > 0 | `PRANI_ERR_INVALID_SPECIES` |
| `crvoice_apply_nasal_antiformant` | `iteration bound nasal_len (LIVE CRASH)` | min(nasal_len, len), in integers since 2.4.1 (clamped in f64 before the f64_to until then, and since 2.3.2 again after it: in f32, pr_from(len) can round up past 2^24; audit B2) | `n/a -- parity repair, not a rejection` |
| `crvoice_apply_nasal_antiformant` | `sample_rate` | finite and > 0 | `PRANI_ERR_INVALID_TRACT` |
| `crvoice_apply_nasal_antiformant` | `nasal_fraction` | finite and >= 0 | `PRANI_ERR_INVALID_VOCALIZATION` |
| `crvoice_apply_am_pattern` | `sample_rate` | finite and > 0 | `PRANI_ERR_INVALID_TRACT` |
| `crvoice_apply_nasal_antiformant_from`, `crvoice_apply_am_pattern_from` (2.4.1) | `sample_rate` | finite and > 0; the second reads it for a trill only | `PRANI_ERR_INVALID_TRACT` |
| `crvoice_from_json_str` | `species` | integer in [0, PRANI_SP_COUNT) | `PRANI_ERR_INVALID_SPECIES` |
| `crvoice_from_json_str` | `params (all 16 nested SpeciesParams fields, via crvoice_params_in_range)` | the same table as the vocalize guard above -- ONE helper serves both call sites so the deserializer's gate and the point-of-use gate cannot drift apart | `PRANI_ERR_INVALID_SPECIES` |
| `crvoice_from_json_str` | `f0_offset` | [-(f0_max - f0_min), +(f0_max - f0_min)], read off the params just validated | `PRANI_ERR_INVALID_SPECIES` |
| `crvoice_from_json_str` | `size_scale` | [0.1, 10.0] | `PRANI_ERR_INVALID_SPECIES` |
| `crvoice_from_json_str` | `vocal_effort` | [0, 1] | `PRANI_ERR_INVALID_SPECIES` |

<details><summary>Deliberate divergences from the Rust oracle in this module</summary>

- **`crvoice_vocalize_with_intent` / `voc`** — DELIBERATE. The oracle's Vocalization was an enum -- 99 was unrepresentable, so it never had to decide. The port carries the tag as i64. Rejecting is forced by the enum->int erasure.
- **`crvoice_vocalize_with_intent` / `intent`** — DELIBERATE, same enum->int erasure as voc.
- **`crvoice_vocalize_with_intent` / `duration`** — DELIBERATE. Rust's saturating `as usize` turned NaN and negatives into 0, so the oracle also returned an empty buffer as a success. We report instead of fabricating a plausible empty answer (ADR-0001's philosophy). For +inf the oracle saturated to usize::MAX and would have tried to render it; both behaviours are bugs.
- **`crvoice_vocalize_with_intent` / `num_samples (derived: effective_duration * sample_rate)`** — DELIBERATE, same class as the duration guard. The ceiling is a further divergence: the oracle's `Vec` had no 2^28 limit. Nothing that worked is lost: past it a render ended the process through cyrius 6.7.20, and has been an error since. `stream_new` carries longer renders.
- **`crvoice_apply_nasal_antiformant` / `nasal_fraction`** — DELIBERATE but inert. Rust's saturating cast made NaN and negatives 0, so the oracle also no-opped. We report.

</details>

**111 guards across 11 modules** — 109 from the 2.0.5 sweep (the number ADR-0006
records), plus the two species point-of-use guards 2.0.6 added to `voice.cyr` and
`stream.cyr`, marked ADDED 2.0.6 in the tables above. Rows that later releases added are
not in that count.

## Not guarded, and why

> **2.2.0 (ADR-0008) closed most of what this section deferred.** It was written at
> 2.0.5, when the builders and constructors had no error channel. 2.2.0 gave every
> constructor a negative return, so the rows below that say "roadmap 2.2.0" are now
> settled:
> - **Settled.** The six `crvoice_with_*` builders, `emotion_with_values` and
>   `emotion_with_smoothing` refuse a **NaN**. An infinity still clamps to the rail, and
>   so does a finite out-of-range value, as decided here.
> - **Settled.** `preset_make` refuses a NaN or an unknown species, and
>   `crvoice_new` refuses an unknown tag.
> - **Settled.** `species_params_make` ranges what it built, and `fatigue_modifiers_make`
>   refuses a non-finite field.
> - **Settled.** `stream_is_finished` answers 1 for a null or error handle; the two
>   stream counters pass an error on.
> - **Unchanged.** The mutators (`set_vocal_effort`, `apply_lombard_effect`,
>   `emotion_set`, `emotion_update`, `fatigue_record_call`) still return nothing.
>   Since 2.2.1 each answers a null or error handle without reading it, and
>   `set_vocal_effort` and `apply_lombard_effect` ignore a NaN (audits A6, C1).
> - **2.2.1** (the [2026-11-17 sweep](../audit/2026-11-17-audit.md)) added the voice's own
>   `vocal_effort` and `size_scale` to the point-of-use guards (A1, A5), and field
>   presence to the four hand-written decoders (A2, B5, C4, C5). `crvoice_from_json_str`
>   also refuses a `params.apparatus` that is not its species' (the vocalization gate
>   reads the species, the tract renders the params).
>
> The point-of-use guards all stay, for a NaN that arrives through a raw setter or a
> document. The rows below are left as the 2.0.5 record.

The 7 `crvoice_with_*` builders return `self` with no error channel, so rejecting a NaN
there means making them fallible — an API break every consumer must handle. Roadmap
**2.2.0** already has to put a fallible return on every constructor for the
allocation-failure contract, so the signature change happens once, there. Until then a
NaN smuggled in through a builder is caught at the **point of use**: the fallible
function that consumes it checks the voice's own derived values.

**`src/dsp.cyr`**

- dcblocker_process(b, x) — x: any f64 INCLUDING non-finite. NOT guarded, for two reasons. COST: this is the module's hot path at 19 ns/sample (docs/benchmarks.md); prani_is_finite is an f64_abs + f64_lt, so a per-sample guard would be a large fraction of the work it protects, on every sample of every synthesis — the brief rules this out and I agree. PLACE: x is never host data. It is prani's own tract output, so a non-finite x means a host number (sample_rate, f0, velocity) already got through an entry point upstream — that is where the range guard belongs. It also has no error channel to report through: every f64 bit pattern is a legal sample, so a negative return is not representable.
- dcblocker_process_buffer(b, samples) — no error return added. THE GUARD BELONGS AT THE CALLERS (crtract_synthesize* in tract.cyr, which take the host's sample_rate and f0 and already return value-or-negative-code). This function has never had an error channel, and inventing one would be the signature change 2.0.5 forbids — and it would be inert anyway, since I cannot touch tract.cyr to make anyone read it. A latch DETECTOR was added instead (see notes).
- prani_vec_extend(dst, src) — there is no range here to check. It copies opaque f64 bit patterns and never interprets one as a number. An O(n) non-finite scan would add a pass over the audio to the block-accumulation path (`crvoice_vocalize_with_intent`'s block loop) to reject a value the entry point should have refused before any of it was synthesized: wrong layer, at a cost proportional to the buffer. Pinned with a test asserting a NaN element is copied VERBATIM, so the decision is visible rather than an omission.
- prani_vec_extend's OTHER hazard (src being a negative error code rather than a vec, which would deref a small negative address) — deliberately out of scope: that is F1's class, not an input range, and all three call sites check prani_is_err before extending.
- prani_vec_push_zeros — no upper bound on n. A cap would be an arbitrary magic number the oracle never had (Vec/usize), and F10's overflow is an arithmetic bug at its own site in sequence.cyr, not a range violation here. The negative-n guard already catches F10's observable symptom, because the overflow wraps negative.
- prani_map_naad_error(naad_code) — naad_code is a foreign error code, not a numeric range. Unchanged.
- DcBlocker_from_json_str (derive-generated) — noted, not guarded. It cannot validate r (an unstable pole) or a NaN field, but DcBlocker was pub(crate) in the oracle and this module is crate-private: the type is unreachable from the FFI and from every public entry point, and adding a validating wrapper would be new API surface, not a guard on an existing one.

**`src/emotion.cyr`**

- emotion_with_values(valence, arousal) - returns the struct, no error channel. Per decision 2 the builder is left alone (roadmap 2.2.0 constructor contract); the NaN it can smuggle in is caught at the point of use by all five guards above, asserted in tests/emotion.tcyr.
- emotion_with_smoothing(self, smoothing) - same: returns self. Its clamped NaN is caught by emotion_evaluate (asserted), and the one update() tick it survives turns valence NaN, which the zone guards then reject (also asserted).
- emotion_set(self, valence, arousal) and emotion_update(self, tv, ta) - neither has a return statement, so neither already returns "value or negative code". Adding one would be worse than the status quo: no caller checks a return here, so a rejection would silently become a no-op mutation - a new silent failure in place of the old one. Their clamped NaNs are caught at the point of use instead (a NaN via set() is asserted).
- emotion_valence(self) / emotion_arousal(self) - return a raw f64 bit pattern. Every i64 is a legal f64, and a negative return is a legitimate negative valence, so there is no error channel to use without a signature change.
- emotion_new() - takes no input.
- PrEmotion_from_json_str / PrEmotion_set_* - derive-generated, not written by me and not in my two files. They are the only doors an out-of-range (as opposed to NaN) value can come through, which is precisely why the range test lands at the consumer. A foreign document with valence 5.0 parsing unclamped and then being rejected by all four checkable entry points is asserted.

**`src/fatigue.cyr`**

- fatigue_fatigue / fatigue_alarm_habituation — getters returning a raw f64 bit pattern. Every i64 is a legal f64, so there is no value space left to carry a negative PRANI_ERR_*. Cannot be guarded without a signature change.
- fatigue_new / fatigue_reinforce_alarm / fatigue_clear_reinforcement / fatigue_reset — take no numeric input; nothing to range-check.
- fatigue_record_call's `is_alarm` — a 0/1 bool, not a float. `if (is_alarm != 0)` treats any nonzero as true, which is what the Rust `bool` parameter meant after conversion. Constraining it would be a divergence with no defect behind it.
- FatigueState_from_json_str / FatigueModifiers_from_json_str — derive-generated by #derive(Serialize) and not in a file I own. They accept ANY i64 per field, including NaN and inf bit patterns, so a document prani did not write can still rebuild a poisoned FatigueState (verified: a well-formed doc with fatigue = 9221120237041090560 parses, and modifiers() off it is still NaN). This is the deserializer-field-range half of milestone 2.0.5 and it belongs with the derive. Pinned as a known gap in the last test group so it is not believed fixed; the modifiers_make log line is the only report available from this module.
- fatigue_modifiers — cannot return a PRANI_ERR_* (pointer-only contract). Its poisoned-state path is covered by the modifiers_make log rather than by a second check, since every non-finite state field propagates into at least one of the four derived values (verified for NaN and for ±inf fatigue/habituation).

**`src/ffi.cyr`**

- FINITE out-of-range values on all three RTPC setters (effort 1.5, size 100, ambient 200 dB) — they still CLAMP, unchanged. This is the oracle's documented RTPC saturation, tests/ffi.tcyr already pins 'set_effort(1.5) clamps to 1.0' as an existing assertion, and hard rule 2 forbids changing valid-input behaviour. Rejecting a finite out-of-range builder argument is roadmap 2.2.0's builder/constructor-contract work.
- A finite, positive sample_rate BELOW svara's floor (e.g. 999.0) — deliberately still accepted by prani_ffi_stream_start. (Since svara 3.5.4 that floor is **above 1200 Hz**, not the ~1000 Hz this section was written against: svara's fixed 600 Hz subglottal bandpass sits exactly at nyquist at 1200. 1201 Hz is the lowest rate that renders. Measured, and pinned by F12 in `tests/hardening.tcyr`.) ADR-0001 rejected duplicating svara's threshold in prani because the duplicate is what goes stale. The rejection surfaces at the first fill per ADR-0003 (0 written, stream retires), and a new test group asserts that whole path end-to-end so the range guard cannot swallow it.
- A buffer_len that DISAGREES with vec_len(buffer) in either direction (e.g. buffer_len 64 against a 2205-element vec still writes and reports 2205; buffer_len 99999 against a 64-element vec writes and reports 64). This is not a range violation but a disagreement between two length sources, and the module header already documents the deviation that 'the vec's own length is the real bound' with buffer_len retained for C signature parity. Reconciling them would change that documented contract rather than validate a range — out of scope for 2.0.5. Worth noting for a future milestone: at a real C ABI the buffer_len < vec_len direction is the overrun case, and in the Cyrius port it is safe only because the vec is the allocation.
- species_index / voc_index / intent_index on prani_ffi_voice_create and prani_ffi_stream_start — already fully range-checked by the three *_from_index helpers (including the negative indices the oracle's u32 could not represent), with existing assertions.
- prani_ffi_stream_is_finished, prani_ffi_voice_destroy, prani_ffi_stream_destroy — no numeric parameters beyond the handle, which each already null-checks.

**`src/preset.cyr`**

- preset_make(name, species, size, f0_offset, breathiness) - returns a VoicePreset with NO error channel, the same shape as the crvoice_with_* builders it feeds. Guarding it would require inventing a channel, which decision 2 excludes and roadmap 2.2.0 owns. Its unchanged contract is PINNED in the test file (preset_make with a NaN size still returns a preset and stores the NaN verbatim) so 2.2.0 has to notice it is changing this.
- preset_build(self) - the point of use the brief flagged, but it returns a CreatureVoice and nothing else, so it also has no error channel; giving it one is the same 2.2.0 constructor-contract change. A preset from the codec can no longer carry an out-of-range field; a preset assembled by hand through preset_make still can, and its NaN passes every f64_clamp in the chain (F11). That remaining path to svara is closed at the fallible consumers downstream (crvoice_vocalize / the tract constructor, both of which return PRANI_ERR_*) - voice.cyr's and tract.cyr's files, not mine. Reasoning is written into the function's doc comment.
- preset_to_json(self, sb) - it does return a code (0), so a null-self/null-sb guard would fit without a signature change, but null pointers are not numeric-range input and no other *_to_json in the port guards them; guarding only preset's would make the four codecs inconsistent. Left for the same constructor-contract pass.
- The 11 built-in preset constructors and preset_all - trusted input, no caller-supplied numbers. Asserted to sit inside every range above (all 11 serialize and deserialize back bit-identically), which is what makes the guards 'only ever reject a document prani did not write' true rather than assumed. (Since 2.4.0 the parser refuses one prani did write: a preset whose name is not UTF-8.)

**`src/sequence.cyr`**

- sequence_call_phrase_new — no numeric parameter to range. Its elements were ranged when built and are ranged again by the synthesize pre-pass (which is also where the element count is bounded); documented in the function comment.
- vocalization / intent discriminants at the CONSTRUCTORS (guarded only at the JSON codec). An unsupported vocalization is already reported at synthesis by species_supports_vocalization -> PRANI_ERR_INVALID_VOCALIZATION, and 'unknown intent -> neutral, preserving totality' is vocalization.cyr's stated port contract for a #[non_exhaustive] Rust enum — not this module's to redefine. The codec is different: that is where a nonsense discriminant arrives from outside prani, and serde rejected it there too.
- An UPPER bound on sample_rate. ADR-0001 refuses to restate svara's threshold in prani ('a constant derived from a dependency goes stale silently'); the MAX_SAMPLES product test catches an absurd rate through the thing it actually drives.
- The intent duration_scale (<= 2.0) inside the bout's allocation estimate — a deliberate <=2x under-estimate, documented, leaving the effective ceiling still 8x below the 2^28 samples one vec holds. Including it would couple sequence.cyr to prani_intent_modifiers for no safety gain.
- CallBout_from_json_str / CallElement_from_json_str — #derive(Serialize)-generated, so no guard can be written inside them. Covered instead by the point-of-use recheck in sequence_call_bout_synthesize / sequence_call_phrase_synthesize, which is every path from those codecs to svara.
- The RESULT of prani_vec_push_zeros is now checked at all three call sites, but as defense in depth only: after the guards its count cannot be negative. Flagged as unreachable in the comments rather than presented as a fix.

**`src/spatial.cyr`**

- _sample_rate on spatial_apply_doppler_shift -- the parameter is unused (the oracle carries it for signature parity only). Measured: a NaN there returns the same 100 finite identity samples as 48000 does. A guard would reject input that provably cannot reach the output, which is rejection without a defect behind it. Asserted as a control instead (3 assertions) so the non-guard is a decision, not an omission.
- An upper bound on distance, reference_distance or sample_rate. Once the guards hold, every derived value is finite by construction: max() floors dist at reference so gain = ref/dist is in (0,1] and cannot overflow; cutoff is floored at 200 Hz so rc <= 8e-4; only 1/sample_rate can overflow and that is checked where computed. Measured controls at 8.99e307 for both distance and sample_rate return finite output.
- \|velocity\| > 343 m/s (supersonic). The oracle's +/-0.9c clamp saturates them to a well-defined 10x decimation, and tests/spatial.tcyr already asserts v = +343 -> out_len 15; rejecting them would be a parity regression on valid input. Three controls now assert v = -308.7, -343 and -1e6 all give out_len 10 on a 100-sample buffer.
- distance == 0 and an empty samples buffer -- both VALID and asserted as controls (distance 0 clamps up to reference and still yields the gain-1.0 result; empty in still gives empty out with valid parameters).
- Output-side NaN (a NaN inside the samples buffer itself). It propagates to the output, but scanning every sample is an O(n) cost on an audio path and the buffer is prani's own product, not a range parameter; the milestone is about input ranges.

**`src/species.cyr`**

- resonance_seed - it is a PCG seed and every one of the 2^64 bit patterns is legal; the table itself carries five negative seeds. Asserted accepted at i64::MIN and -1 so a later 'tidying' guard cannot be mistaken for a fix.
- species_params_make / species_params_make_into - builders that return the struct with no error channel. Per the milestone rule these are 2.2.0 constructor-contract work; guarding them needs a signature change. Their only in-tree callers are the 13-row table (valid by construction) and crvoice_clone_params (a field-for-field copy of already-validated params), so nothing can smuggle a bad value in through them that species_params_validate at the point of use does not catch.
- species_params / species_params_into - table-driven, take only a species discriminant, and every row is asserted in range by the 13-species sweep. An out-of-range species falls through to the Fantasy arm, which is the oracle's #[non_exhaustive] totality behaviour, not a defect.
- species_params_resonance_seed / species_supports_vocalization / species_bout_template - no numeric input; the first two take an already-built params or an integer discriminant, and bout_template returns constants.
- spectral_tilt magnitude - finite-checked only, on purpose. See the guard entry: its consumer already saturates.

**`src/stream.cyr`**

- voc / intent (stream_new): enum-shaped i64 constants, not numeric ranges. species_supports_vocalization already rejects an unsupported voc (unchanged, still the first check and still PRANI_ERR_INVALID_VOCALIZATION), and prani_intent_modifiers is documented total - an unknown intent falls back to the neutral 1.0/1.0/1.0/0.0 arm, preserving the oracle's #[non_exhaustive] behaviour. Rejecting an out-of-enum intent would diverge from that documented totality.
- amplitude_scale (stream_new's fourth snapshot): comes from prani_intent_modifiers, a fixed table of finite constants on every arm including the fallback. There is no input path that makes it non-finite, so a guard would be unreachable code. f0/effort_amp/spectral_tilt ARE guarded because they mix in voice state the caller controls.
- stream_is_finished / stream_total_samples / stream_samples_rendered: pure accessors with no error channel. Returning 0 or 1 for a null handle is exactly the 'fabricated plausible answer' ADR-0001 forbids - a host cannot tell it from a real empty stream. The FFI already null-checks at its own boundary (prani_ffi_stream_is_finished returns 1 for null, matching the Rust None arm), and a real fix is 2.2.0's constructor-contract work. Unchanged from today, where they also deref.
- sample_rate upper bound: none. svara owns tract-side validation (ADR-0001) and the total-samples range already bounds the only arithmetic in this module that a huge rate can break. Inventing a ceiling here would be a constant derived from a dependency, which is what ADR-0001 rejected.
- block_size upper bound: none - it is clamped to `remaining`, which stream_new bounded at 2^53. Asserted with block_size 100000 clamping to the remaining 2205.
- purr_f0 in the cat-purr path: clamp(27.0 / size_scale, 20.0, 35.0) (2.4.1; through 2.4.0 the stream left the size out). The clamp bounds any size, and a NaN one is refused with the f0 that it makes.
- t inside stream_fill_buffer: computed as f64_from(rendered) / f64_from(max(total,1)), both bounded i64s, so it is finite by construction. Only the contour it feeds needed the point-of-use guard.

**`src/tract.cyr`**

- crtract_new's sample_rate -- svara owns that threshold and crtract_new already reports its rejection (ADR-0001). Restating the constant here is exactly what ADR-0001 refused, because the duplicate is the thing that goes stale. Pinned: a document naming a 10 Hz sample rate is still rejected, by svara, via crtract_new.
- crtract_set_formant_blend's blend / target / target_bw -- MEASURED on the pre-guard tree: svara ALREADY rejects a NaN blend and a NaN target formant (both come back as PRANI_ERR_SVARA through prani_from_svara), and the tract is left synthesizing finite audio afterwards with its old formants. A guard here would restate a dependency's rule. Pinned as four assertions so that if svara ever stops refusing, prani's suite fails and says it now needs its own guard.
- ~~crtract_apply_spectral_tilt's sample_rate -- the function never reads it.~~ **Reversed in 2.3.2** ([ADR-0014](../adr/0014-a-render-does-not-depend-on-the-sample-rate.md)): the coefficient is the 44.1 kHz one moved to the rate, with its corner in Hz, so the function reads sample_rate, and refuses one that is not positive and finite with `PRANI_ERR_INVALID_TRACT` whenever the tilt is applied. A neutral tilt reads no rate and is not refused. Pinned in `tests/tract.tcyr`.
- options on the stridulatory path -- never read there (the oracle writes `let _ = options;`), so there is nothing with a range. Pinned: NaN options with a cricket still succeed.
- f0 on the noise path -- crtract_synthesize_noise takes no f0, so a snake's synthesis never looks at it. This is why the guards live in the five apparatus paths rather than in the crtract_synthesize dispatcher: a dispatcher-level guard would reject a NaN f0 for a snake, a failure that cannot happen. Pinned, so moving the guard up fails the suite and says why.
- from_json_str rng_state -- every 64-bit pattern is a reachable PCG32 state; it is not a number with a range. ~~rng_inc likewise~~ **Reversed in 2.2.1 (audit B5):** prani_rng_new always makes `inc` odd, and state 0 with inc 0 is a fixed point, so a document spelling both as 0 (or omitting them) gave a tract whose noise path rendered exact silence as success. An even `inc` is now refused with `PRANI_ERR_INVALID_TRACT`.
- Null/short-vec checks on apply_spectral_tilt's `samples` and set_formant_blend's 3-slot vecs -- pointer and length validity, not numeric range. Out of this milestone's scope; flagged rather than silently skipped.
- ~~Missing-field detection in from_json_str~~ **Done in 2.2.1 (audits A2, B5, C4, C5).** bayan reads an absent key as 0, so a document omitting `phase` or `dcb_r` read as 0.0 and passed the ranges. Every hand-written decoder (`crvoice_from_json_str`, its nested params via `species_params_node_ok`, `crtract_from_json_str`, `sequence_call_phrase_from_json_str`) now requires each field to be present and integer-typed, as `preset_from_json_str` has since 2.0.5. `spectral_tilt` alone stays optional, as the oracle's `#[serde(default)]` made it.

**`src/voice.cyr`**

- crvoice_new and the crvoice_with_* builders -- **superseded in 2.2.0**: they return a negative code (ADR-0008), and each builder refuses a NaN argument with `PRANI_ERR_INVALID_SPECIES`; a finite one is clamped as in the oracle. crvoice_set_vocal_effort and crvoice_apply_lombard_effect return nothing, so they ignore a NaN instead (2.2.1, audit A6). What a raw `CreatureVoice_set_*` setter can still smuggle in is refused at the point of use: `species_params_in_range` plus the two derived values at the top of vocalize_with_intent, and since 2.2.1 the voice's own `vocal_effort` in [0, 1] and `size_scale` > 0 there and in synthesize_cat_purr (audits A1, A5). Through 2.2.0 a raw-set effort of 2.0 or a NaN size rendered as success.
- crvoice_effective_f0, crvoice_effective_tract_scale -- return an f64 audio quantity; a negative return is a legal value, not a code. They are the things GUARDED, at their consumer.
- crvoice_pitch_contour, crvoice_pitch_contour_f0_at, crvoice_formant_transition_contour, crvoice_formant_transition_at, crvoice_make_cat_meow_howl, crvoice_make_wolf_howl, crvoice_nasal_phase_fraction, crvoice_vocalization_spectral_offset, crvoice_lerp_kf, crvoice_contour_push, crvoice_keyframe_push, crvoice_clone_params, crvoice_species_has_subharmonics, crvoice_species_is_canid, crvoice_voc_is_howl_or_whine -- pure table lookups and interpolation returning a pointer or an f64, with no error channel. Their only inputs are a tag and a normalized t that f64_clamp already bounds; the tag is validated by the caller.
- crvoice_apply_vocalization_envelope -- its sample_rate parameter is UNUSED (kept for signature parity with the oracle), and attack_len/release_len are already min-clamped against len by the existing a_lim/r_lim logic, so it has neither a divisor nor an unbounded index. Nothing to guard.
- crvoice_to_json -- serializing has no range hazard; it writes whatever the struct holds, and the deserializer is where the contract is enforced.
- ~~The species tag stored on a CreatureVoice, at vocalize time.~~ **Reversed in 2.0.6, and the reasoning below was wrong.** 2.0.5 argued that species_params' DOCUMENTED fallthrough to the Fantasy row ('preserves totality since the Rust enum is #[non_exhaustive]') made an unknown species species.cyr's choice rather than voice.cyr's defect. `error_handling.cyr` then showed what that cost: `crvoice_new(99)` returned a voice and `crvoice_vocalize` rendered 2205 samples for it **as a success**. Totality in the table is not the same as accepting a tag the caller cannot have meant. The guard now sits at the point of use — `src/voice.cyr` and `src/stream.cyr` in the tables above — exactly where ADR-0006 puts a builder's range check, since crvoice_new returns a pointer with no error channel. Pinned as F13 in `tests/hardening.tcyr`. The tag is still separately range-checked in crvoice_from_json_str, where the deserializer contract (decision 1) applies.
- SpeciesParams.resonance_seed -- an RNG seed. Every i64 bit pattern is a legal one, and pinned as accepted (a -1 seed round-trips) so a future tightening cannot creep in unnoticed.
- Nyquist upper bounds on formant0..2 / bandwidth0..2 in the deserializer. The sample rate is not known at deserialize time, so any bound would be a guess; they are checked finite and > 0 only. Since 2.3.2 the tract places a formant past Nyquist in band instead (ADR-0013).
- An upper bound on duration itself. A long call is a legitimate request, so the limit is on the derived sample count, one vec's worth, rather than an invented maximum call length. A longer render goes through `stream_new`.

