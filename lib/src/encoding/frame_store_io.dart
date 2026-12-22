import 'dart:isolate';
import 'dart:typed_data';

import 'animation_encoder.dart';
import 'frame_store_base.dart';

/// Creates the store for this platform.
FrameStore createFrameStore() => _IsolateFrameStore();

/// Keeps frames as [TransferableTypedData], which a background isolate
/// takes over without copying.
class _IsolateFrameStore implements FrameStore {
  final List<TransferableTypedData> _frames = [];
  int _width = 0;
  int _height = 0;

  @override
  int get length => _frames.length;

  @override
  bool get encodesInBackground => true;

  @override
  void add(Uint8List rgba, int width, int height) {
    if (_frames.isEmpty) {
      _width = width;
      _height = height;
    } else if (width != _width || height != _height) {
      throw ArgumentError('All frames must have the same size.');
    }
    // One copy, out of the Dart heap; [rgba] can be freed afterwards.
    _frames.add(TransferableTypedData.fromList([rgba]));
  }

  @override
  Future<Uint8List> encode(
    EncodeSettings settings, {
    void Function()? checkpoint,
    void Function(double fraction)? onProgress,
  }) async {
    if (_frames.isEmpty) throw StateError('No frames to encode.');
    final frames = List.of(_frames);
    _frames.clear();
    final width = _width, height = _height;
    // The closure captures only sendable values. The result comes back
    // through Isolate.exit, without a copy.
    final bytes = await Isolate.run(
      () => _encode(frames, width, height, settings),
      debugName: 'tilt_shine_card_export encoder',
    );
    onProgress?.call(1);
    return bytes;
  }
}

Uint8List _encode(
  List<TransferableTypedData> frames,
  int width,
  int height,
  EncodeSettings settings,
) {
  final encoder = AnimationEncoder(settings, frames.length);
  for (var i = 0; i < frames.length; i++) {
    final rgba = frames[i].materialize().asUint8List();
    encoder.add(rgba, width, height);
    // [rgba] is garbage now; the list must not keep it alive either.
  }
  frames.clear();
  return encoder.finish();
}
