# tilt_shine_card_export

Export and share [`tilt_shine_card`](https://github.com/bibekmsd/tilt_shine_card)
cards as **PNG**, **animated GIF** and **animated PNG**, with motion presets.

This is a separate package so the core stays dependency-free: it adds
[`image`](https://pub.dev/packages/image) for encoding and
[`share_plus`](https://pub.dev/packages/share_plus) for the share sheet.

## Share

```dart
import 'package:tilt_shine_card_export/tilt_shine_card_export.dart';

await controller.shareImage();                      // PNG, current angle
await controller.shareGif(motion: CardMotion.spin()); // animated GIF
```

On iPad, pass `sharePositionOrigin` (the rect the share sheet points to).

## Record without sharing

```dart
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
touches until done, and then returns to where it was. Encoding runs in a
background isolate.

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

## Video

MP4 export is not included. Encoding H.264 needs native code on every
platform, and the only maintained Flutter option for that is a large native
dependency. If you need MP4, use `CardRecorder.recordFrames()` to get the raw
frames and pass them to the video encoder of your choice.

## Example

```sh
cd example
flutter run
```
