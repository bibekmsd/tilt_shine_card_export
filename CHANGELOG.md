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
