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

On iPad, pass `sharePositionOrigin` (the rect the share sheet points to).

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
fails or is cancelled. Encoding runs in a background isolate. Everything
happens on the device; only the share sheet hands the file to other apps.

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
CardRecorder.estimateMemory(cardSize: const Size(240, 340)); // ~50 MB
```

`fps` must be between 1 and 50 and `duration` positive, otherwise the call
throws an `ArgumentError`. If the card is not repainted within
`frameTimeout` (default 2 s), for example because the app went to the
background, the recording throws a `TimeoutException` and the card is
restored.

## Motions

| Motion | What it does |
| --- | --- |
| `CardMotion.orbit()` | Light circles the card, sweeping every edge (default) |
| `CardMotion.sway()` | Rocks left and right |
| `CardMotion.nod()` | Tilts toward the viewer and back |
| `CardMotion.spin(turns: 1)` | Full spin, showing the back face if there is one |
| `CardMotion((t) => CardPose(...))` | Your own: `t` goes from 0 to 1 |

All presets loop seamlessly.

## GIF vs animated PNG

| | GIF | Animated PNG |
| --- | --- | --- |
| Plays in | Everything, including chat apps | Browsers, most image viewers |
| Colours | 256 (dithered) | Full |
| Transparency | No (uses `background`) | Yes |
| Size | Smaller | Larger |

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
| [`tilt_shine_card_export`](https://pub.dev/packages/tilt_shine_card_export) | Animated GIF and APNG export, plus sharing |

## License

MIT. See [LICENSE](LICENSE). Issues:
[GitHub](https://github.com/bibekmsd/tilt_shine_card_export/issues).
