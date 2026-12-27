# Verification for 1.0.0

Local measurements used an Apple M6 Mac on macOS 27.3, Swift 6.4.4, Swift 5 language mode and the macOS 14 deployment target. The standalone command-line toolchain built the local artifacts. The full local Xcode license had not been accepted. Xcode project compilation was checked on GitHub Actions. No real personal input was used as test data.

## Measurements

| Scope | Workload | Observed result |
| --- | --- | --- |
| Optimized QA menu app, idle | No windows, no attached event tap, 63.000 s sample | 0.0036% CPU, peak RSS 61.81 MiB |
| Same app, synthetic Quartz fields | 60.242 s, 7,486 motion calls, 300 down/up pairs, real Secure Input check | 0.6317% CPU, peak RSS 61.81 MiB |
| Same app during synthetic load | One vmmap process sample | 14.4 M physical footprint, 14.5 M peak reported by vmmap |
| Isolated optimized counter and SQLite | 300 down/up pairs, 7,500 motion inputs, paced with 8 ms sleeps | 73.60 s wall, 0.03 s user + 0.02 s kernel, 5,308,416 B peak RSS |
| Concurrent counter | 8 producers, 400,000 synthetic pulses | 0.071 s wall, 5,598,131 pulses/s reported, all counted |
| Sustained core and file-backed SQLite | 900.13 s wall, 102,084,000 signals | 34,028,000 presses and 34,028,000 distance units, exact totals, 6,766,592 B peak RSS |
| Installed release with first-run window | One sample with no consent, after launch | 135,616 KiB RSS, 63.1 M physical footprint |

CPU percentages are process user plus system CPU time divided by elapsed time, relative to one core. A QA build compiled with optimization presented the status item and reused unposted typed CGEvent fixtures on a timer. It exercised field decoding, Secure Input checks, counters and SQLite. It did not attach an OS tap, open a physical HID device, or measure WindowServer delivery. Secure Input was active during part of that run. It excluded 3,813 motions and 152 presses. The stored 18,365 points and 148 presses match all admitted fixtures. This mixed sample cannot establish sustained CPU cost with unrestricted live capture. The separate counter test covers a full paced workload.

The menu-only RSS target of 50 MB was **missed**. RSS includes resident shared pages. The separately sampled physical footprint is a different measure. Opening views increases memory. The sustained test covers fifteen minutes of accelerated input, not multi-day use. Timing varies with the host and optimization level.

## Reproduction

```sh
Scripts/test.sh
Scripts/privacy-check.sh
.build/tests --soak 900
Scripts/benchmark.sh
Scripts/qa.sh
Scripts/package.sh
```

Run the visual check in an unlocked graphical session. Prefer a session without Secure Input for the benchmark. If Secure Input is already active, leave it enabled and rerun later. The standalone adapter test skips during system Secure Input. QA scripts use ignored project-local directories. They do not enroll the release in Input Monitoring.

## Coverage

- Simultaneous switches, duplicate downs, independent modifiers, keypad, media identifiers, repeat defaults and separate counts, aggregate hold duration, exact shortcut matching and expiry of the 60-second rate.
- Mouse buttons, double clicks, one count per drag, motion and scroll deltas, disabled mouse, shared activity seconds and combined device totals.
- Consent, pause/resume, revocation, sleep/wake and Secure Input at the counter boundary. A separate test feeds unposted typed Quartz fields. Optional HID tests use fabricated identifiers, conflicting held switches and virtual-device rejection.
- Calendar boundaries, leap day, DST fold, timezone conversion, custom intervals, weekday totals and streaks.
- Abrupt process exit in a transaction, database reopen, v1 migration, refusal of unknown schema versions, JSON round trip and malformed import rejection, CSV, range and full deletion. Assertions inspect allowed serialized field names. The privacy scan is a regression check, not a proof.
- All twelve keyboard geometries, duplicate-code and overlap checks, heat scale clipping and a year of synthetic UI data. Native rendered views were inspected in both languages, including a narrow 104-key layout, the menu content, history and PNG report. PDFKit confirmed one page. No screenshot was taken from a private database.
- The DMG was verified, mounted read-only, checked for both slices, twelve layout resources and an intact ad hoc signature, compared with the built executable and ejected. A separately installed copy launched with an empty v2 database. The process had no open network socket or open development-volume file at inspection.

## Still requires hands-on testing

Real Input Monitoring consent, revocation while listening, physical sleep/wake, Secure Input with active taps, Karabiner-Elements, multiple physical keyboards and mice, Air 01 firmware variations, trackpad behavior, media delivery, login registration, exact distance calibration, Intel execution and a macOS 14 runtime have not been verified on hardware. The first-launch release process was checked while the screen was locked. No one approved a permission dialog during verification. Downloaded-copy Gatekeeper behavior is not certified.

