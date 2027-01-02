## 1.2.0 - 2027-01-02

* New motions: `CardMotion.bounce()`, `CardMotion.float()` and
  `CardMotion.swing()`. Like the others, they loop seamlessly.

## 1.1.1 - 2026-12-31

* Fixed: frames of an off-screen recording could be smaller than those of the
  same card on screen, and cut off its corners: with an `edge`, another
  `pivot` or a `light`, and for every card with `tilt_shine_card` 1.3.0. They
  now have the padding that the installed version of `tilt_shine_card` uses.
* Needs `tilt_shine_card` 1.2.0 or later.

## 1.1.0 - 2026-12-30

### New

* MP4 video: `recordVideo()` on `TiltShineController` and `CardRecorder`,
  and `shareVideo()` in `share.dart`. Pass an encoder: `Mp4VideoEncoder`
  from `widget_motion_export_mp4` (Android, iOS, macOS),
  `WebMp4VideoEncoder` from `widget_motion_export_web_mp4` (browsers), or
  your own `MotionVideoEncoder`, which this package now exports.
* Video streams to the encoder one frame at a time, so it is not limited by
  `maxFrames`, and may use up to `CardRecorder.maxVideoFps` (60) fps.
* Off-screen recording: `CardRecorder.offscreen` records a card that is never
  shown, in every format, with its shaders and images loaded first.
* Social media sizes: `canvas` on every recording and share method, with the
  presets `CardCanvas.story`, `reel`, `square`, `portrait`, `landscape` and
  `linkPreview`, safe areas and gradient backgrounds.
* `CardRecorder.capturePng` takes a PNG in a given `CardPose`, on a canvas or
  a background. `shareImage()` takes a `canvas` and `background` too.

### Dependencies

* Adds `widget_motion_export`, which is pure Dart, for the encoder
  interface. The encoders are not dependencies: this package still runs on
  all six platforms and needs Flutter 3.32.

## 1.0.0 - 2026-12-23

First stable release.

### Breaking changes

* Requires `tilt_shine_card` ^1.0.0.
* `recordGif()` and `recordApng()` on `TiltShineController` return a
  `CardRecording<Uint8List>`, and `shareGif()` a
  `CardRecording<ShareResult>`. It is a `Future`, so `await` still works,
  and it adds `cancel()` and `isCancelled`.
* `CardRecorder.maxFrames` is now an instance field set in the
  constructor. The old static value is `CardRecorder.defaultMaxFrames`.
  The extension methods take `maxFrames` too.
* `CardRecorder.isRecording` now stays `true` while frames are encoded,
  and `cancel()` also works during encoding.
* Only one recording at a time can move a card. A second one on the same
  controller, from any recorder or extension call, throws a `StateError`.
* `fps` outside 1 to 50 and a non-positive `duration` throw an
  `ArgumentError` in release builds too (was an assert). `encodeFrames`
  checks `fps` as well.
* Requires `image` ^4.3.0 (was ^4.0.17): streaming APNG encoding needs
  `PngEncoder.start` (4.2.0), and `image` 4.2.0 and older allow `archive`
  versions that no longer compile on Dart 3.8; 4.3.0 needs `archive`
  3.6.1 or later, which does.

### New

* Each frame wait times out after `CardRecorder.frameTimeout` (default
  2 s) with a `TimeoutException`, instead of hanging when the app is in
  the background or the card is off screen. `frameTimeout` on
  `recordGif()`, `recordApng()` and `shareGif()`.
* `dither` on `recordGif()` and `shareGif()`.
* `CardRecorder.estimateMemory` now estimates the peak of the whole
  recording, encoding included (it counted raw frames only, about a third
  of the real peak), takes a `format`, and accounts for the actual
  capture padding.

### Fixes and performance

* Animations play at the recorded speed. GIF delays were rounded down
  per frame (30 fps played about 10% fast); delays now follow the
  running total, alternating 3 and 4 hundredths of a second at 30 fps.
  APNG delays are exact too.
* `recordFrames(onProgress:)` now ends at 1 instead of 0.8.
* A cancelled recording no longer captures one more frame after the
  cancel.
* Encoding streams frame by frame instead of building every frame in
  memory first. On native platforms frames move to the background
  isolate as `TransferableTypedData`, without a copy; the web build uses
  no `dart:isolate` and encodes on the main thread, yielding between
  frames so cancelling works there during encoding too.

### Docs

* `sharePositionOrigin` requirements on iPad, and a web performance
  section.
* README visuals recorded with the package: the four motion presets, and
  animated PNG transparency next to a GIF on a solid background.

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
