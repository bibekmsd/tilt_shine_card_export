# tilt_shine_card_export

[![pub package](https://img.shields.io/pub/v/tilt_shine_card_export.svg)](https://pub.dev/packages/tilt_shine_card_export)
[![pub points](https://img.shields.io/pub/points/tilt_shine_card_export)](https://pub.dev/packages/tilt_shine_card_export/score)
[![CI](https://github.com/bibekmsd/tilt_shine_card_export/actions/workflows/ci.yml/badge.svg)](https://github.com/bibekmsd/tilt_shine_card_export/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

Export and share [`tilt_shine_card`](https://pub.dev/packages/tilt_shine_card)
cards as **PNG**, **animated GIF** and **animated PNG**, with motion presets.
Turn a holographic or metallic 3D card into a shareable GIF in one call.

<p align="center">
  <img src="https://raw.githubusercontent.com/bibekmsd/tilt_shine_card_export/main/screenshots/recorded_spin.gif" width="300" alt="A spin recorded with recordGif.">
</p>

This is a separate package so the core stays dependency-free: it adds
[`image`](https://pub.dev/packages/image) for encoding and
[`share_plus`](https://pub.dev/packages/share_plus) for the share sheet.

## Install

```sh
flutter pub add tilt_shine_card tilt_shine_card_export
```

## Share

Sharing has its own import, which also includes everything else:

```dart
import 'package:tilt_shine_card_export/share.dart';

await controller.shareImage();                      // PNG, current angle
await controller.shareGif(motion: CardMotion.spin()); // animated GIF
```

Pass `sharePositionOrigin`: the global rect of the button that opened the
share sheet. It must be non-empty and inside the app's view.

```dart
final box = context.findRenderObject()! as RenderBox;
await controller.shareImage(
  sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
);
```

> **iPad (and older iOS 26 builds):** the share sheet is a popover anchored
> to that rect. With `share_plus` before 13.3, which is what apps on Flutter
> before 3.38.1 resolve, a missing or `Rect.zero` origin, or one outside the
> view, makes the share fail with a `PlatformException`; before 12.0.1 it
> could also crash iPhones on iOS 26. Newer `share_plus` falls back to the
> centre of the screen, but an accurate origin is still the better
> experience.

If you only record, import `package:tilt_shine_card_export/tilt_shine_card_export.dart`.
That library does not use `share_plus`, so it also works in Wasm web builds.

## Record without sharing

```dart
import 'package:tilt_shine_card_export/tilt_shine_card_export.dart';

final Uint8List gif = await controller.recordGif(
  motion: CardMotion.orbit(),
  duration: const Duration(seconds: 2),
  fps: 20,
  pixelRatio: 1.5,
  background: Colors.black,      // GIF has no soft transparency
  onProgress: (p) => print(p),   // 0..1
);

final Uint8List apng = await controller.recordApng(
  motion: CardMotion.sway(),     // full colour, keeps transparency
);
```

The card must be on screen while recording. It moves on its own, ignores
touches until done, and then returns to where it was, also when recording
fails or is cancelled. On Android, iOS and desktop, encoding runs in a
background isolate; on the web it runs on the main thread (see below).
Everything happens on the device; only the share sheet hands the file to
other apps.

GIF frame delays are in hundredths of a second, so frames at 30 fps
alternate 3 and 4 hundredths: the animation lasts exactly as long as
recorded, at any `fps`.

### Web: encoding blocks the UI

Browsers give Flutter web apps no background isolate, so GIF and APNG
encoding runs on the main thread. The package encodes one frame at a time
and yields between frames, so the progress bar moves and **Cancel** works,
but each frame still blocks the UI while it is quantized and compressed.
For reference, 40 frames of a 240x340 card at 1.5x take about 5 s to encode
as a dithered GIF on a fast laptop with native code; on the web expect
longer.

On the web:

- Pass `dither: false`. Dithering is the slowest step; it roughly halves
  GIF encoding time.
- Keep frames small and few: a lower `pixelRatio` (1 is fine for most
  previews), a lower `fps` (15) and short durations.
- APNG encodes faster than a dithered GIF but makes larger files.

### Cancelling, limits and errors

Each extension call returns a `CardRecording`. Await it like a `Future`, or
keep it to cancel:

```dart
final recording = controller.recordGif(motion: CardMotion.spin());
// ...
recording.cancel(); // the await below throws CardRecordingCancelled

try {
  final gif = await recording;
} on CardRecordingCancelled {
  // The card is back where it was.
}
```

`cancel()` works while frames are captured or encoded. It does nothing once
the file is ready, including while a share sheet opened by `shareGif` is
showing. `CardRecorder` has the same `cancel()` for recordings it starts.

Only one recording at a time can move a card. Starting another on the same
controller throws a `StateError`, whether it comes from another
`CardRecorder` or another extension call. The card is free again once the
first recording's frames are captured, even while they are still encoding.

Frames are kept in memory until encoded, so a recording is limited to
`maxFrames` (default `CardRecorder.defaultMaxFrames`, 200: 10 s at 20 fps).
Raise it on desktop, or lower `pixelRatio`, `fps` or `duration` on low-end
devices:

```dart
controller.recordGif(duration: const Duration(seconds: 15), maxFrames: 300);
CardRecorder(controller, maxFrames: 300);

// Peak memory from capture to finished file, for the default 2 s at 20 fps
// and 1.5x: about 89 MB as GIF, 117 MB as APNG.
CardRecorder.estimateMemory(cardSize: const Size(240, 340));
CardRecorder.estimateMemory(
  cardSize: const Size(240, 340),
  format: CardAnimationFormat.apng,
);
```

The estimate is deliberately on the high side. It counts the raw frames
(about 56 MB here: 40 frames of 524x674 pixels, padding included), a few
frames of working memory, and the encoder's output buffer, with the file
taken at about twice the size typical cards produce. On native platforms the
frames move to the encoding isolate without being copied.

`fps` must be between 1 and 50 and `duration` positive, otherwise the call
throws an `ArgumentError`. If the card is not repainted within
`frameTimeout` (default 2 s, settable on `CardRecorder` and on every
extension call), for example because the app went to the background, the
recording throws a `TimeoutException` and the card is restored.

## Motions

| Motion | What it does |
| --- | --- |
| `CardMotion.orbit()` | Light circles the card, sweeping every edge (default) |
| `CardMotion.sway()` | Rocks left and right |
| `CardMotion.nod()` | Tilts toward the viewer and back |
| `CardMotion.spin(turns: 1)` | Full spin, showing the back face if there is one |
| `CardMotion((t) => CardPose(...))` | Your own: `t` goes from 0 to 1 |

All presets loop seamlessly.

<p align="center">
  <img src="https://raw.githubusercontent.com/bibekmsd/tilt_shine_card_export/main/doc/media/export_modes.gif" width="640" alt="The orbit, sway, nod and spin presets side by side.">
</p>

## GIF vs animated PNG

| | GIF | Animated PNG |
| --- | --- | --- |
| Plays in | Everything, including chat apps | Browsers, most image viewers |
| Colours | 256 (dithered) | Full |
| Transparency | No (uses `background`) | Yes |
| Size | Smaller | Larger |

<p align="center">
  <img src="https://raw.githubusercontent.com/bibekmsd/tilt_shine_card_export/main/screenshots/transparency_apng_note.png" width="560" alt="Left: a recordApng frame on a checkerboard, transparent with a soft shadow. Right: a recordGif frame on a solid background.">
</p>

## Need MP4?

This package stays pure Dart so it runs on all six platforms and in Wasm
web builds, and MP4 (H.264 or HEVC) encoding needs native code. If your
app needs video, record raw frames and encode them yourself:

```dart
final frames = await CardRecorder(controller).recordFrames(
  motion: CardMotion.spin(),
  fps: 30,
);
// Each CardFrame has straight RGBA bytes plus width and height.
```

Then pass the frames to a device video encoder such as
[`video_frames`](https://pub.dev/packages/video_frames) (Android, iOS and
macOS), or to an FFmpeg-based package where its platforms and licence suit
your app.

## Example

```sh
cd example
flutter run
```

## Related packages

| Package | What it does |
| --- | --- |
| [`tilt_shine_card`](https://pub.dev/packages/tilt_shine_card) | The core: 3D tilt, shine, parallax, spin and PNG capture |
| [`tilt_shine_card_sensors`](https://pub.dev/packages/tilt_shine_card_sensors) | Tilt cards with the gyroscope and accelerometer |

## License

MIT. See [LICENSE](LICENSE). Issues:
[GitHub](https://github.com/bibekmsd/tilt_shine_card_export/issues).
