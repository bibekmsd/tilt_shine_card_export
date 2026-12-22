## Unreleased

* **Breaking:** `recordGif()` and `recordApng()` on `TiltShineController`
  return a `CardRecording<Uint8List>`, and `shareGif()` a
  `CardRecording<ShareResult>`. It is a `Future`, so `await` still works,
  and it adds `cancel()` and `isCancelled`.
* **Breaking:** `CardRecorder.maxFrames` is now an instance field set in the
  constructor. The old static value is `CardRecorder.defaultMaxFrames`.
  The extension methods take `maxFrames` too.
* **Breaking:** `CardRecorder.isRecording` now stays `true` while frames are
  encoded, and `cancel()` also works during encoding.
* Only one recording at a time can move a card. A second one on the same
  controller, from any recorder or extension call, throws a `StateError`.
* `fps` outside 1 to 50 and a non-positive `duration` throw an
  `ArgumentError` in release builds too (was an assert). `encodeFrames`
  checks `fps` as well.
* Each frame wait times out after `CardRecorder.frameTimeout` (default 2 s)
  with a `TimeoutException`, instead of hanging when the app is in the
  background or the card is off screen.
* `dither` on `recordGif()` and `shareGif()`.
* Fix: animations play at the recorded speed. GIF delays were rounded down
  per frame (30 fps played about 10% fast); delays now follow the running
  total, alternating 3 and 4 hundredths of a second at 30 fps. APNG delays
  are exact too.
* Fix: `recordFrames(onProgress:)` now ends at 1 instead of 0.8.
* Encoding streams frame by frame instead of building every frame in
  memory first. On native platforms frames move to the background isolate
  as `TransferableTypedData`, without a copy; the web build uses no
  `dart:isolate` and encodes on the main thread, yielding between frames so
  cancelling works there during encoding too.
* `CardRecorder.estimateMemory` now estimates the peak of the whole
  recording, encoding included (it counted raw frames only, about a third
  of the real peak), takes a `format`, and accounts for the actual capture
  padding.
* `frameTimeout` on `recordGif()`, `recordApng()` and `shareGif()`.
* Docs: `sharePositionOrigin` requirements on iPad, and a web performance
  section.
* Requires `image` ^4.3.0 (was ^4.0.17): streaming APNG encoding needs
  `PngEncoder.start` (4.2.0), and `image` 4.2.0 and older allow `archive`
  versions that no longer compile on Dart 3.8; 4.3.0 needs `archive`
  3.6.1 or later, which does.
* A cancelled recording no longer captures one more frame after the cancel.

## 0.2.0

* **Breaking:** `shareImage()` and `shareGif()` moved to their own library.
  Import `package:tilt_shine_card_export/share.dart` to use them; it includes
  everything in the main library, so it can replace your existing import.
* The main library no longer depends on `share_plus`, so apps that only
  record can build for Wasm.
* The share methods are now on the `TiltShineShare` extension; recording
  stays on `TiltShineExport`.
* Clearer package description, topics and README.
* Works with `share_plus` 11, 12 and 13 (was 13 only), so apps that use
  packages still on an older `share_plus`, such as `chucker_flutter`, can
  add this package.
* Works with `image` 4.0.17 and later (was 4.13.1).
* Minimum Flutter lowered to 3.32 (Dart 3.8), matching `tilt_shine_card`.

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
