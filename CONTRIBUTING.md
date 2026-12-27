# Contributing

Use a macOS 14 or later development machine with a recent Swift toolchain and macOS SDK. The runtime has no third-party dependencies. Run the following commands at the repository root.

```sh
Scripts/test.sh
Scripts/privacy-check.sh
Scripts/build.sh
```

The test executable uses preconditions and an isolated SQLite file. It never installs a live input tap. Run `Scripts/qa.sh` with an unlocked graphical login to capture the native views into a fresh ignored QA directory. Run `Scripts/benchmark.sh` for an optimized menu-only synthetic workload. Keep the test bundle separate from the installed application. Never post events to the session for tests.

## Code map

| Path | Responsibility |
| --- | --- |
| Sources/Capture | Private run loop, permission gates, passive Quartz tap and optional HID state |
| Sources/Core | Numeric aggregation, calendar periods, device matching, layout validation and SQLite archive format |
| Sources/App | AppKit lifecycle, menu bar, model and preferences |
| Sources/Views | SwiftUI pages, Charts, keyboard surface, PNG and PDF rendering |
| Resources/Layouts | Editable geometry definitions |
| Tests | Synthetic regression tests and isolated visual checks |

Keep callbacks short. Never carry an input event across an asynchronous boundary. Changes to observed fields, aggregate precision or durable schemas require privacy review, a migration test and a PRIVACY.md update. Keep new dependencies out of the runtime unless there is a compelling reason. Add new Swift sources to the Xcode target and the appropriate CLI test glob.

Use the synthetic fixtures for screenshots. Do not attach personal data, profiles, local paths, provisioning files, signing keys or app support files. Report sensitive issues privately to the maintainer rather than attaching private material to an issue.

See [layout format](docs/LAYOUTS.md) and [test record](docs/TESTING.md).
