## 0.2.0

* **Breaking:** `shareImage()` and `shareGif()` moved to their own library.
  Import `package:tilt_shine_card_export/share.dart` to use them; it includes
  everything in the main library, so it can replace your existing import.
* The main library no longer depends on `share_plus`, so apps that only
  record can build for Wasm.
* The share methods are now on the `TiltShineShare` extension; recording
  stays on `TiltShineExport`.
* Clearer package description, topics and README.

## 0.1.0

* First release.
* `CardRecorder`: record a card performing a `CardMotion` as GIF, animated
  PNG or raw frames, with progress reporting and background-isolate encoding.
* Motion presets: orbit, sway, nod and spin.
* Cancellation (`CardRecorder.cancel`), a frame limit and
  `CardRecorder.estimateMemory`; the card's state is restored on success,
  failure and cancellation.
* `shareImage()`, `shareGif()`, `recordGif()` and `recordApng()` on
  `TiltShineController`.
