# Security Policy

## Reporting a Vulnerability

If you discover a security vulnerability, please report it responsibly:

1. **Do not** open a public issue
2. Email security concerns to: security@agnos.org
3. Include a detailed description and reproduction steps
4. Allow 90 days for a fix before public disclosure

## Supported Versions

Only the current release is supported. Fixes land forward; nothing is backported.

| Version | Supported | |
|---------|-----------|---|
| 2.4.2 | Yes | current release; needs cyrius 6.7.23 or later |
| 2.4.1 | No | superseded; when memory runs out while a tract is made, 18 of 29 refusals end the process inside svara |
| 2.4.0 | No | superseded; every block of 20 ms begins the voice anew, and voices lie up to 58 dB apart |
| 2.1.1 – 2.3.3 | No | superseded; they need cyrius 6.7.2 or later, and 2.3.3 is the last release that builds below cyrius 6.7.23. Built on cyrius 6.7.18 or older, their derived JSON decoders (`SpeciesParams_from_json_str`, for one) read past the end of a document cut inside a key, and of some whole ones where a key holds an escaped quote |
| 2.1.0 | No | superseded; `crtract_set_formant_blend` accepts an infinite target bandwidth and then renders NaN, through svara 3.6.0 |
| 2.0.14 | No | superseded; the same bandwidth defect, through svara 3.5.6. It is the last release that builds below cyrius 6.7.2 |
| 2.0.6 – 2.0.13 | No | superseded; `crvoice_vocalize` aborts the process past 2^28 samples on any toolchain, and on an overflowing sample count when built with cyrius 6.6.8 or later, or for aarch64 |
| 2.0.0 – 2.0.5 | No | ships defects repaired in 2.0.3, 2.0.5 and 2.0.6 |
| 1.x | No | the pre-port Rust crate, frozen in git history and unmaintained |

The 2.0.x arc repaired reachable memory-safety and silent-wrong-answer defects
in shipped versions — two CRITICALs (a `crvoice_vocalize` segfault on any sample
rate svara rejects; a process abort for *every* rate in (1000, 7500]), an
all-NaN buffer returned as success, three further process aborts and two null
dereferences. Each is written up under its release in
[`CHANGELOG.md`](CHANGELOG.md). If you are pinned below 2.0.14, upgrade rather
than asking for a patch.
