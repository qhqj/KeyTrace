# Keyboard presets

The window process reads the layouts in Resources/Layouts on demand. The default is a compact, Mac-oriented 84-key layout based on the [Akko Air 01](https://en.akkogear.com/product/air-01-low-profile-mechanical-keyboard/) and the [manufacturer's product photographs](https://akkogear.eu/products/air01-low-profile-mechanical-keyboard). The geometry and legends are authored for this project. No product photos or vendor logos are bundled. Firmware variants can expose different codes for the top row and Fn layer. The preset follows the Mac-mode [product photos](https://akkogear.de/products/air01-low-profile-mechanical-keyboard) and [Air 01 manual](https://file.akkogear.com/Air01.pdf). Its rows contain 16, 15, 15, 14, 14 and 10 keys. The top-right group contains print screen, insert and light. The right column continues with Home, End, Page Up and Page Down. Fn and lighting can be handled entirely by firmware.

## Air 01 verification

* Run `KEYTRACE_RECEIVER=1 Scripts/test.sh` to include the optional static descriptor check for an Akko 2.4 GHz receiver with USB identifiers 38ee and 0004. This only reads IORegistry descriptors. A receiver can be shared across models and cannot identify the attached board or demonstrate that its switches work.
* Run `Scripts/check-air01.sh` for the separate, foreground-only diagnostic. Set Mac mode, pause the regular app to exclude test counts, select Start and tap the blue key once. Each correct press and release advances the highlight. Keys outside the 20 designated controls are ignored. Focus loss pauses the test. The window closes after five minutes. No global authorization is required. The app cannot establish which keyboard supplied a foreground event.
* The optional `alternate` name selects an SF Symbol for the Mac function row. Shifted punctuation follows US ANSI legends. The optional `aliases` array folds delivered media codes into the corresponding key only for display, including key history and hold totals. In a combined view this can include another keyboard. The lighting placeholder uses code 511 and `firmware`. Remapping its code clears this marker. The core counts only the delivered event codes, and switching layouts leaves stored totals unchanged.

## Editing

Select a key and expand Customize this key. Save a new layout to avoid altering a built-in preset. To swap two codes or move multiple keys, export the JSON, edit both entries together, and import it in Devices. Assign a layout from the device list. Layout changes affect only presentation and the estimated fingering for all dates. They never rewrite historical codes or send input back to the OS.

```json
{
  "id": "sample",
  "name": "Example pair",
  "keys": [
    {"code": 55, "label": "⌘", "win": "Win", "x": 0, "y": 0, "w": 1.25, "h": 1, "finger": 4},
    {"code": 49, "label": "space", "x": 1.25, "y": 0, "w": 6.25, "h": 1, "finger": 4}
  ]
}
```

* Coordinates and sizes use standard key widths. The top left is the origin. Positive Y points down. Fractional sizes allow half-height arrows, stepped positions and double-height numpad keys.
* The code is a macOS virtual hardware key number, not Unicode. Media identifiers use 256 plus the supported system-defined media number. Device firmware and remappers can change what macOS reports.
* The optional win field changes the legend only. Assign finger 0 through 4 from left pinky to thumb, then 5 through 9 from right thumb to pinky. Unmapped keys do not enter the hand denominator. The default space bar uses the left thumb.
* Import permits 1–180 distinct codes in 0–511, nonoverlapping rectangles, short labels and files under 256 KiB. Each import receives a new local UUID. The ISO and JIS presets use rectangular approximations of shaped Return keys.
* To regenerate the built-ins, run `python3 Scripts/layouts.py` and `Scripts/test.sh`. The app reads JSON directly and does not need Python.

The map clips at the 95th percentile of positive counts. Linear mode shows fractions of that threshold and logarithmic mode uses log(1 + count). Total counts, percentages, rankings and exports of numeric data are unaffected by clipping.

