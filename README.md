# tilt_shine_card_export

[![pub package](https://img.shields.io/pub/v/tilt_shine_card_export.svg)](https://pub.dev/packages/tilt_shine_card_export)
[![pub points](https://img.shields.io/pub/points/tilt_shine_card_export)](https://pub.dev/packages/tilt_shine_card_export/score)
[![CI](https://github.com/bibekmsd/tilt_shine_card_export/actions/workflows/ci.yml/badge.svg)](https://github.com/bibekmsd/tilt_shine_card_export/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

Export and share [`tilt_shine_card`](https://pub.dev/packages/tilt_shine_card)
cards as **PNG**, **animated GIF**, **animated PNG** and **MP4**, with motion
presets.
Turn a holographic or metallic 3D card into a shareable GIF in one call.

<p align="center">
  <img src="https://raw.githubusercontent.com/bibekmsd/tilt_shine_card_export/main/screenshots/recorded_spin.gif" width="300" alt="A spin recorded with recordGif.">
</p>

This is a separate package so the core stays dependency-free: it adds
[`image`](https://pub.dev/packages/image) for encoding and
[`share_plus`](https://pub.dev/packages/share_plus) for the share sheet.
MP4 encoders are separate packages again; see [MP4 video](#mp4-video).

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

The card must be on screen while recording, unless you
[record it off-screen](#record-a-card-that-is-not-on-screen). It moves on its own, ignores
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

`fps` must be between 1 and 50 (60 for video) and `duration` positive, otherwise the call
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
| `CardMotion.bounce(bounces: 3)` | Drops back and settles, as if it was tapped |
| `CardMotion.float()` | Drifts in a slow figure of eight |
| `CardMotion.swing(degrees: 40)` | Swings like a shop sign, leaning into it |
| `CardMotion((t) => CardPose(...))` | Your own: `t` goes from 0 to 1 |

All presets loop seamlessly.

<p align="center">
  <img src="https://raw.githubusercontent.com/bibekmsd/tilt_shine_card_export/main/doc/media/export_modes.gif" width="640" alt="The orbit, sway, nod and spin presets side by side.">
</p>

<p align="center">
  <img src="https://raw.githubusercontent.com/bibekmsd/tilt_shine_card_export/main/screenshots/new_motions.gif" width="480" alt="The bounce, float and swing presets side by side.">
</p>

## Social media sizes

Pass a `CardCanvas` to any recording to get a picture of an exact size, with
the card centred on it:

```dart
await controller.shareVideo(
  encoder: Mp4VideoEncoder(),
  motion: CardMotion.spin(),
  canvas: CardCanvas.story,
  background: Colors.black,
);
await controller.shareImage(canvas: CardCanvas.square, background: Colors.black);
```

| Canvas | Pixels | For |
| --- | --- | --- |
| `CardCanvas.story` | 1080x1920 | Instagram, Facebook and WhatsApp stories |
| `CardCanvas.reel` | 1080x1920 | Reels, TikTok and Shorts: the card sits higher, clear of captions |
| `CardCanvas.square` | 1080x1080 | Feed posts |
| `CardCanvas.portrait` | 1080x1350 | Taller feed posts |
| `CardCanvas.landscape` | 1920x1080 | YouTube, X, LinkedIn |
| `CardCanvas.linkPreview` | 1200x630 | Link previews (Open Graph) |

The card is rendered at its final size, so it is sharp however small it is in
your app. `pixelRatio` and `padding` are not used. Change a preset, or make
your own:

```dart
CardCanvas.story.copyWith(
  gradient: const LinearGradient(colors: [Colors.indigo, Colors.black]),
  cardFraction: 0.6,                           // of the safe area
);
const CardCanvas(1200, 1200, safeArea: EdgeInsets.all(80));
```

- **Safe areas are approximate.** They keep the card clear of the buttons and
  captions the apps draw on top. The apps move those, so check a post, and
  set `safeArea` if you need other margins.
- **GIF and animated PNG get big at these sizes.** Two seconds of a story
  hold about 330 MB of raw frames. Use MP4, or
  `CardCanvas.story.scaled(0.5)`, which needs a quarter.
  `CardRecorder.estimateMemory` takes a `canvas` too.

## Record a card that is not on screen

`CardRecorder.offscreen` builds a card, records it and throws it away, while
the app shows something else:

```dart
final recorder = CardRecorder.offscreen(
  size: const Size(240, 340),
  context: context,                 // optional: its themes and text direction
  builder: (controller) => TiltShineCard(
    controller: controller,         // required
    shine: const ShineConfig.holographic(),
    child: const MyCard(),
  ),
);

final gif = await recorder.recordGif(motion: CardMotion.orbit());
final mp4 = await recorder.recordVideo(
  encoder: Mp4VideoEncoder(),
  canvas: CardCanvas.story,
);
final png = await recorder.capturePng(
  pose: const CardPose(tilt: Offset(-0.5, 0.3)),
  canvas: CardCanvas.linkPreview,
);
recorder.cancel(); // stops the recording in progress
```

- It has every method of a normal `CardRecorder`, and the frames look the
  same as on screen. It does not wait for the screen's frames, so it is
  usually faster.
- **Shaders and images** in `Image` widgets, decorations and shine textures
  are loaded before the first frame. If they take longer than `loadTimeout`
  (10 s), recording throws a `TimeoutException`. Load anything else, such as
  images a `CustomPainter` draws, yourself first.
- **Animations inside the card stand still.** Only the card moves.
- `builder` runs twice per recording: once to load, once to record. The card
  is outside your widget tree, so wrap it in the providers it needs.
- Keep the app in the foreground; some platforms stop rendering in the
  background.

`capturePng` also works for a card on screen:
`CardRecorder(controller).capturePng(canvas: CardCanvas.square)`.

## GIF, animated PNG or MP4

| | GIF | Animated PNG | MP4 |
| --- | --- | --- | --- |
| Plays in | Everything, including chat apps | Browsers, most image viewers | Everything that plays video, social apps |
| Colours | 256 (dithered) | Full | Full |
| Transparency | No (uses `background`) | Yes | No (uses `background`) |
| Loops by itself | Yes | Yes | Depends on the player |
| Needs | Nothing more | Nothing more | An encoder package |

<p align="center">
  <img src="https://raw.githubusercontent.com/bibekmsd/tilt_shine_card_export/main/screenshots/transparency_apng_note.png" width="560" alt="Left: a recordApng frame on a checkerboard, transparent with a soft shadow. Right: a recordGif frame on a solid background.">
</p>

## MP4 video

`recordVideo` hands each frame to a video encoder as it is captured. The
encoder comes from a separate package, because video needs platform code
and this package stays pure Dart:

| Where | Add | Encoder |
| --- | --- | --- |
| Android, iOS, macOS | [`widget_motion_export_mp4`](https://pub.dev/packages/widget_motion_export_mp4) | `Mp4VideoEncoder()` |
| Chrome, Edge, Safari, Firefox | [`widget_motion_export_web_mp4`](https://pub.dev/packages/widget_motion_export_web_mp4) | `WebMp4VideoEncoder()` |
| Windows, Linux | None yet | Your own `MotionVideoEncoder` |

```dart
import 'package:tilt_shine_card_export/tilt_shine_card_export.dart';
import 'package:widget_motion_export_mp4/widget_motion_export_mp4.dart';

final Uint8List mp4 = await controller.recordVideo(
  encoder: Mp4VideoEncoder(),    // a new one for each recording
  motion: CardMotion.spin(),
  duration: const Duration(seconds: 4),
  fps: 30,                       // up to 60
  pixelRatio: 2,
  background: Colors.black,      // video has no transparency
);
```

With `package:tilt_shine_card_export/share.dart`, `shareVideo` records and
opens the share sheet:

```dart
await controller.shareVideo(
  encoder: Mp4VideoEncoder(),
  motion: CardMotion.spin(),
  sharePositionOrigin: box.localToGlobal(Offset.zero) & box.size,
);
```

Both encoder packages can be imported on every platform, so an app that
targets mobile and web can add both and choose:

```dart
final encoder = kIsWeb ? WebMp4VideoEncoder() : Mp4VideoEncoder();
```

- **Requirements.** `widget_motion_export_mp4` needs Flutter 3.47, Android
  7.0 (API 24), iOS 15 and macOS 12. The web encoder needs a browser with
  WebCodecs; check `WebMp4VideoEncoder.isSupported` first.
- **Length.** Only one raw frame is in memory at a time, so `maxFrames` does
  not apply and long recordings are fine.
- **Speed.** The card waits for the encoder, so a slow device takes longer
  to record but never drops frames.
- **Errors.** `cancel()` works as for GIF. An encoder's own errors, such as
  `Mp4EncoderException` on an unsupported platform, reach your `await`, and
  the card is restored.

## Example

```sh
cd example
flutter run
```

The example records MP4 in the browser (`flutter run -d chrome`).

## Related packages

| Package | What it does |
| --- | --- |
| [`tilt_shine_card`](https://pub.dev/packages/tilt_shine_card) | The core: 3D tilt, shine, parallax, spin and PNG capture |
| [`widget_motion_export`](https://pub.dev/packages/widget_motion_export) | Export any animated widget; defines the video encoder interface |
| [`tilt_shine_card_sensors`](https://pub.dev/packages/tilt_shine_card_sensors) | Tilt cards with the gyroscope and accelerometer |

## License

MIT. See [LICENSE](LICENSE). Issues:
[GitHub](https://github.com/bibekmsd/tilt_shine_card_export/issues).
