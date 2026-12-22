import 'dart:typed_data';

import 'animation_encoder.dart';
import 'frame_store_base.dart';

/// Creates the store for this platform.
FrameStore createFrameStore() => _MainThreadFrameStore();

/// Keeps frames as they are and encodes them on the main thread, one frame
/// per event-loop turn so the app can paint, and a recording can be
/// cancelled, between frames.
class _MainThreadFrameStore implements FrameStore {
  final List<(Uint8List, int, int)> _frames = [];

  @override
  int get length => _frames.length;

  @override
  bool get encodesInBackground => false;

  @override
  void add(Uint8List rgba, int width, int height) =>
      _frames.add((rgba, width, height));

  @override
  Future<Uint8List> encode(
    EncodeSettings settings, {
    void Function()? checkpoint,
    void Function(double fraction)? onProgress,
  }) async {
    if (_frames.isEmpty) throw StateError('No frames to encode.');
    final frames = List<(Uint8List, int, int)?>.of(_frames);
    _frames.clear();
    final encoder = AnimationEncoder(settings, frames.length);
    for (var i = 0; i < frames.length; i++) {
      await Future<void>.delayed(Duration.zero);
      checkpoint?.call();
      final (rgba, width, height) = frames[i]!;
      // Let the frame be freed once it is encoded.
      frames[i] = null;
      encoder.add(rgba, width, height);
      onProgress?.call((i + 1) / frames.length);
    }
    return encoder.finish();
  }
}
