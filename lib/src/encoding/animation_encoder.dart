import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Animated image formats supported by `encodeFrames`.
enum CardAnimationFormat {
  /// Animated GIF: plays everywhere, 256 colours, no soft transparency.
  gif,

  /// Animated PNG: full colour and transparency; plays in browsers and most
  /// image viewers.
  apng,
}

/// What to encode. Plain values only, so it can be sent to an isolate.
class EncodeSettings {
  /// Creates settings.
  const EncodeSettings({
    required this.format,
    required this.fps,
    required this.background,
    required this.dither,
  });

  /// The output format.
  final CardAnimationFormat format;

  /// Frames per second.
  final int fps;

  /// Opaque ARGB colour to composite frames over, or `null` to keep alpha.
  final int? background;

  /// Whether GIF colours are dithered.
  final bool dither;
}

/// The delay of each of [count] frames at [fps], in units of
/// 1/[unitsPerSecond] s.
///
/// Rounds the running total rather than each frame, so the delays add up to
/// the exact duration: at 30 fps in hundredths of a second they alternate
/// 3, 3, 4, ... and 30 frames last exactly 100.
List<int> frameDelays(int count, int fps, int unitsPerSecond) => [
  for (var i = 0; i < count; i++)
    ((i + 1) * unitsPerSecond / fps).round() -
        (i * unitsPerSecond / fps).round(),
];

/// Encodes an animation one frame at a time, so only the frame being
/// encoded needs extra memory.
class AnimationEncoder {
  /// Creates an encoder for [frameCount] frames.
  AnimationEncoder(this.settings, this.frameCount)
    : _delays = frameDelays(
        frameCount,
        settings.fps,
        settings.format == CardAnimationFormat.gif ? 100 : 1000,
      ) {
    if (settings.format == CardAnimationFormat.apng) _png.start(frameCount);
  }

  /// What to encode.
  final EncodeSettings settings;

  /// How many frames [add] will be called with.
  final int frameCount;

  final List<int> _delays;
  late final img.GifEncoder _gif = img.GifEncoder(
    dither: settings.dither
        ? img.DitherKernel.floydSteinberg
        : img.DitherKernel.none,
  );
  late final img.PngEncoder _png = img.PngEncoder(level: 6);

  int _added = 0;
  int? _width;
  int? _height;
  Uint8List? _scratch;

  /// Encodes the next frame: straight RGBA pixels, [width] by [height].
  /// [rgba] is not modified or kept.
  void add(Uint8List rgba, int width, int height) {
    if (_added == frameCount) throw StateError('All frames were added.');
    if (_width == null) {
      _width = width;
      _height = height;
    } else if (width != _width || height != _height) {
      throw ArgumentError('All frames must have the same size.');
    }
    if (rgba.length != width * height * 4) {
      throw ArgumentError('Frame $_added has ${rgba.length} bytes.');
    }
    final background = settings.background;
    final pixels = background == null
        ? rgba
        : compositeOver(rgba, background, _scratch ??= Uint8List(rgba.length));
    final image = img.Image.fromBytes(
      width: width,
      height: height,
      bytes: pixels.buffer,
      bytesOffset: pixels.offsetInBytes,
      numChannels: 4,
      order: img.ChannelOrder.rgba,
    );
    final delay = _delays[_added++];
    switch (settings.format) {
      case CardAnimationFormat.gif:
        _gif.addFrame(image, duration: delay);
      case CardAnimationFormat.apng:
        _png.addFrame(image..frameDuration = delay);
    }
  }

  /// Returns the encoded file. Call after all frames were added.
  Uint8List finish() {
    if (_added != frameCount) {
      throw StateError('$_added of $frameCount frames were added.');
    }
    _scratch = null;
    final bytes = switch (settings.format) {
      CardAnimationFormat.gif => _gif.finish()!,
      CardAnimationFormat.apng => _png.finish()!,
    };
    // The encoder's buffer grows in steps of 3x; return only what is used,
    // so a caller that keeps the file does not keep the spare capacity.
    return Uint8List.fromList(bytes);
  }
}

/// Composites straight RGBA [rgba] over an opaque ARGB [background] into
/// [out], which must have the same length, and returns [out].
Uint8List compositeOver(Uint8List rgba, int background, Uint8List out) {
  final br = (background >> 16) & 0xFF;
  final bg = (background >> 8) & 0xFF;
  final bb = background & 0xFF;
  for (var i = 0; i < rgba.length; i += 4) {
    final a = rgba[i + 3];
    final ia = 255 - a;
    out[i] = (rgba[i] * a + br * ia + 127) ~/ 255;
    out[i + 1] = (rgba[i + 1] * a + bg * ia + 127) ~/ 255;
    out[i + 2] = (rgba[i + 2] * a + bb * ia + 127) ~/ 255;
    out[i + 3] = 255;
  }
  return out;
}
