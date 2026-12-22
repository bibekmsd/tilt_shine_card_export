import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tilt_shine_card_export/src/encoding/animation_encoder.dart';
import 'package:tilt_shine_card_export/src/encoding/frame_store_base.dart';
import 'package:tilt_shine_card_export/src/encoding/frame_store_io.dart'
    as native;
import 'package:tilt_shine_card_export/src/encoding/frame_store_web.dart'
    as web;
import 'package:tilt_shine_card_export/tilt_shine_card_export.dart';

import 'support.dart';

const _settings = EncodeSettings(
  format: CardAnimationFormat.gif,
  fps: 20,
  background: 0xFFFFFFFF,
  dither: true,
);

void _fill(FrameStore store, int count) {
  for (var i = 0; i < count; i++) {
    store.add(
      Uint8List.fromList([
        for (var p = 0; p < 16; p++) ...[i * 20, p * 15, 255 - i * 20, 200],
      ]),
      4,
      4,
    );
  }
}

void main() {
  test('the web and native stores produce the same file', () async {
    final a = native.createFrameStore();
    final b = web.createFrameStore();
    expect(a.encodesInBackground, isTrue);
    expect(b.encodesInBackground, isFalse);
    _fill(a, 5);
    _fill(b, 5);
    final fromIsolate = await a.encode(_settings);
    final fromMain = await b.encode(_settings);
    expect(fromMain, fromIsolate);
    expect(gifDelays(fromMain), [5, 5, 5, 5, 5]);
    // Encoding empties the store.
    expect(a.length, 0);
    expect(b.length, 0);
  });

  test('the web store reports progress and can stop between frames', () async {
    final store = web.createFrameStore();
    _fill(store, 4);
    final progress = <double>[];
    final done = store.encode(_settings, onProgress: progress.add);
    await done;
    expect(progress, [0.25, 0.5, 0.75, 1]);

    _fill(store, 4);
    var frames = 0;
    final stopped = store.encode(
      _settings,
      checkpoint: () {
        if (++frames == 3) throw const CardRecordingCancelled();
      },
    );
    await expectLater(stopped, throwsA(isA<CardRecordingCancelled>()));
  });

  test('the native store rejects frames of another size at once', () {
    final store = native.createFrameStore();
    store.add(Uint8List(16), 2, 2);
    expect(() => store.add(Uint8List(36), 3, 3), throwsArgumentError);
  });
}
