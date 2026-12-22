import 'dart:typed_data';

import 'animation_encoder.dart';

/// Holds captured frames until they are encoded.
abstract class FrameStore {
  /// Number of frames added.
  int get length;

  /// Whether the frames are encoded off the main thread.
  bool get encodesInBackground;

  /// Adds a frame of straight RGBA pixels. [rgba] is not modified; the
  /// store may copy it.
  void add(Uint8List rgba, int width, int height);

  /// Encodes the frames and empties the store.
  ///
  /// [checkpoint] runs between frames where encoding happens in steps on
  /// this isolate, and may throw to stop it. [onProgress] gets the fraction
  /// of frames encoded, where that is known.
  Future<Uint8List> encode(
    EncodeSettings settings, {
    void Function()? checkpoint,
    void Function(double fraction)? onProgress,
  });
}
