# Keyboard presets

KeyTrace reads the layouts in Resources/Layouts at launch. The default is a compact, Mac-oriented 84-key layout based on the [Akko Air 01](https://en.akkogear.com/product/air-01-low-profile-mechanical-keyboard/) and the [manufacturer's product photographs](https://akkogear.eu/products/air01-low-profile-mechanical-keyboard). The geometry and legends are authored for this project. No product photos or vendor logos are bundled. Firmware variants can expose different codes for the top row and Fn layer. This preset has not been calibrated against an attached Air 01.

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

