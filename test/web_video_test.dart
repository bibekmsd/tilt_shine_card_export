// Records a real card to MP4 with the browser's encoder and plays it back:
//   flutter test --platform chrome test/web_video_test.dart
@TestOn('browser')
library;

import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tilt_shine_card/tilt_shine_card.dart';
import 'package:tilt_shine_card_export/tilt_shine_card_export.dart';
import 'package:web/web.dart' as web;
import 'package:widget_motion_export_web_mp4/widget_motion_export_web_mp4.dart';

import 'support.dart';

/// Waits for [event] on [target], failing on `error` or after 10 s.
Future<void> _next(web.EventTarget target, String event) {
  final done = Completer<void>();
  void ok(web.Event _) => done.isCompleted ? null : done.complete();
  void fail(web.Event _) => done.isCompleted
      ? null
      : done.completeError(StateError('The video failed to load.'));
  target
    ..addEventListener(event, ok.toJS)
    ..addEventListener('error', fail.toJS);
  return done.future.timeout(const Duration(seconds: 10));
}

/// The colours of [video]'s current frame at its corner and centre.
({List<int> corner, List<int> centre}) _pixels(web.HTMLVideoElement video) {
  final canvas = web.HTMLCanvasElement()
    ..width = video.videoWidth
    ..height = video.videoHeight;
  final ctx = canvas.getContext('2d')! as web.CanvasRenderingContext2D;
  ctx.drawImage(video, 0, 0);
  List<int> at(int x, int y) =>
      ctx.getImageData(x, y, 1, 1).data.toDart.sublist(0, 3);
  return (corner: at(2, 2), centre: at(canvas.width ~/ 2, canvas.height ~/ 2));
}

void main() {
  testWidgets('records a spinning card to an MP4 the browser plays', (
    tester,
  ) async {
    final canEncode = await tester.runAsync(
      () => WebMp4VideoEncoder.canEncode(width: 140, height: 180),
    );
    if (!canEncode!) {
      markTestSkipped('No WebCodecs H.264 encoder in this browser.');
      return;
    }
    final controller = TiltShineController();
    await pumpBare(
      tester,
      TiltShineCard(
        controller: controller,
        shine: ShineConfig.none,
        spin: const SpinConfig(),
        back: const ColoredBox(color: Color(0xFF1414E6)),
        child: const ColoredBox(color: Color(0xFFE61414)),
      ),
      size: const Size(100, 140),
    );
    final encoder = WebMp4VideoEncoder();
    final result = await drive(
      tester,
      controller.recordVideo(
        encoder: encoder,
        motion: CardMotion.spin(),
        duration: const Duration(seconds: 1),
        pixelRatio: 1,
        // An odd width: the encoder pads it.
        padding: const EdgeInsets.fromLTRB(20, 20, 19, 20),
        background: const Color(0xFF14C814),
      ),
    );
    expect(result.error, isNull);
    final mp4 = result.value!;
    expect((encoder.encodedWidth, encoder.encodedHeight), (140, 180));

    await tester.runAsync(() async {
      final url = web.URL.createObjectURL(
        web.Blob([mp4.toJS].toJS, web.BlobPropertyBag(type: 'video/mp4')),
      );
      final video = web.HTMLVideoElement()
        ..muted = true
        ..preload = 'auto';
      try {
        final loaded = _next(video, 'loadeddata');
        video.src = url;
        await loaded;
        expect((video.videoWidth, video.videoHeight), (140, 180));
        expect(video.duration, closeTo(1, 0.05));

        Future<({List<int> corner, List<int> centre})> at(double t) async {
          final seeked = _next(video, 'seeked');
          video.currentTime = t;
          await seeked;
          return _pixels(video);
        }

        // The front, then half a turn later the back, on the background.
        final front = await at(0.02);
        final back = await at(0.52);
        // ignore: avoid_print
        print('${encoder.codecUsed}, ${mp4.length} bytes: $front, $back');
        expect(front.centre[0], greaterThan(170));
        expect(front.centre[2], lessThan(90));
        expect(back.centre[2], greaterThan(170));
        expect(back.centre[0], lessThan(90));
        for (final frame in [front, back]) {
          expect(frame.corner[1], greaterThan(150));
          expect(frame.corner[0], lessThan(100));
        }
      } finally {
        web.URL.revokeObjectURL(url);
      }
    });
  });
}
