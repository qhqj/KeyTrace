# Changelog

## 1.0.1

- Keep capture in one resident process. Release chart and window resources after the last interface closes. Reuse committed hourly cells for live sessions.
- Correct Air 01 navigation, bottom row, firmware keys and Mac media aliases. Combine matching HID collections from the same device group.
- Choose hidden, standard or extended key legends independently of numeric labels. Darken unused outlines and label 24-hour charts, including sparse days.
- Add receiver metadata checks, unposted input fixtures, a foreground key diagnostic and process lifecycle regression tests.
- Existing statistics and preferences remain compatible. macOS may require a fresh Input Monitoring grant for this ad hoc signed build.

## 1.0.0

First public release for macOS 14 and later.

- Native menu-bar application with Chinese and English interfaces, light and dark appearances and an original icon.
- Consent-gated input aggregation, optional shortcut allowlist, separate repeat counts and optional device grouping.
- Twelve JSON keyboard presets, editable mappings, heatmap PNG export and calibrated pointer estimates.
- Historical comparisons, active hours, year calendar and local PNG/PDF reports.
- SQLite versioning, retention controls, JSON backup and restore, CSV export and range deletion.
- Shared Xcode scheme, command-line builds, synthetic tests, application snapshots and macOS CI.

The release is ad hoc signed for local testing. Read the known limitations and [test record](docs/TESTING.md) before enabling monitoring.

