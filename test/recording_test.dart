import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:tilt_shine_card/tilt_shine_card.dart';
import 'package:tilt_shine_card_export/tilt_shine_card_export.dart';

Future<TiltShineController> _pumpCard(WidgetTester tester) async {
  final controller = TiltShineController();
  await tester.pumpWidget(
    MaterialApp(
      home: Center(
        child: SizedBox(
          width: 60,
          height: 80,
          child: TiltShineCard(
            controller: controller,
            // Many colours, so dithering changes the GIF.
            shine: const ShineConfig.holographic(useShader: false),
            child: const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Colors.indigo, Colors.amber, Colors.teal],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  return controller;
}

/// Runs [future], started in the test's fake-async zone, to completion:
/// pumps frames for the recorder to wait on, and gives the engine real time
/// for image readback and encoding. Returns the value or the error.
Future<({T? value, Object? error})> _drive<T>(
  WidgetTester tester,
  Future<T> future,
) async {
  T? value;
  Object? error;
  var done = false;
  unawaited(
    future.then<void>(
      (v) {
        value = v;
        done = true;
      },
      onError: (Object e) {
        error = e;
        done = true;
      },
    ),
  );

  for (var i = 0; i < 500 && !done; i++) {
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2)),
    );
  }
  expect(done, isTrue, reason: 'the recording did not finish');
  return (value: value, error: error);
}

void main() {
  group('CardRecording from extension methods', () {
    testWidgets('recordGif can be awaited', (tester) async {
      final controller = await _pumpCard(tester);
      final recording = controller.recordGif(
        duration: const Duration(milliseconds: 300),
        fps: 10,
        pixelRatio: 1,
      );
      expect(recording, isA<Future<Uint8List>>());
      final result = await _drive(tester, recording);
      expect(result.error, isNull);
      expect(img.decodeGif(result.value!)!.numFrames, 3);
      expect(recording.isCancelled, isFalse);
      expect(controller.isFrozen, isFalse);
    });

    for (final format in ['recordGif', 'recordApng']) {
      testWidgets('$format can be cancelled', (tester) async {
        final controller = await _pumpCard(tester);
        controller.setTilt(const Offset(0.3, -0.2), animate: false);
        await tester.pump();

        final recording = format == 'recordGif'
            ? controller.recordGif(fps: 10, pixelRatio: 1)
            : controller.recordApng(fps: 10, pixelRatio: 1);
        recording.cancel();
        expect(recording.isCancelled, isTrue);

        final result = await _drive(tester, recording);
        expect(result.error, isA<CardRecordingCancelled>());
        // The card is back where it was and takes input again.
        expect(controller.tilt, const Offset(0.3, -0.2));
        expect(controller.spin, 0);
        expect(controller.isFrozen, isFalse);

        // Cancelling a finished recording does nothing.
        recording.cancel();
        expect(recording.isCancelled, isTrue);
      });
    }

    testWidgets('cancel after the recording is done does nothing', (
      tester,
    ) async {
      final controller = await _pumpCard(tester);
      final recording = controller.recordApng(
        duration: const Duration(milliseconds: 100),
        fps: 10,
        pixelRatio: 1,
      );
      final result = await _drive(tester, recording);
      recording.cancel();
      expect(recording.isCancelled, isFalse);
      expect(result.value, isNotNull);
    });

    testWidgets('dither is forwarded', (tester) async {
      final controller = await _pumpCard(tester);
      Future<Uint8List> record({required bool dither}) async {
        final result = await _drive(
          tester,
          controller.recordGif(
            duration: const Duration(milliseconds: 100),
            fps: 10,
            pixelRatio: 2,
            dither: dither,
          ),
        );
        return result.value!;
      }

      final dithered = await record(dither: true);
      final flat = await record(dither: false);
      expect(dithered, isNot(flat));

      // Same result as CardRecorder with the same setting.
      final direct = await _drive(
        tester,
        CardRecorder(controller).recordGif(
          duration: const Duration(milliseconds: 100),
          fps: 10,
          pixelRatio: 2,
          dither: false,
        ),
      );
      expect(direct.value, flat);
    });

    testWidgets('maxFrames is forwarded', (tester) async {
      final controller = await _pumpCard(tester);
      // 2 s at 20 fps is 40 frames.
      final result = await _drive(tester, controller.recordGif(maxFrames: 10));
      expect(result.error, isArgumentError);
      expect('${result.error}', contains('maximum is 10'));
    });
  });

  group('one recording per card', () {
    testWidgets('a second recording is rejected until the first ends', (
      tester,
    ) async {
      final controller = await _pumpCard(tester);
      // Created inside runAsync: a Completer completes through the zone it
      // was made in, and the fake-async zone does not run there.
      late Completer<void> gate;
      final first = CardRecorder(controller, waitForFrame: () => gate.future);

      await tester.runAsync(() async {
        gate = Completer<void>();
        final firstDone = first.recordFrames(
          duration: const Duration(milliseconds: 200),
          fps: 10,
          pixelRatio: 1,
        );

        // Another recorder on the same card.
        await expectLater(
          CardRecorder(controller).recordFrames(fps: 10),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('Another recording'),
            ),
          ),
        );
        // An extension call on the same card.
        await expectLater(controller.recordGif(fps: 10), throwsStateError);
        // The same recorder again.
        await expectLater(first.recordFrames(fps: 10), throwsStateError);

        gate.complete();
        expect(await firstDone, hasLength(2));

        // Free again once it has finished.
        final next = CardRecorder(controller, waitForFrame: () async {});
        expect(
          await next.recordFrames(
            duration: const Duration(milliseconds: 100),
            fps: 10,
            pixelRatio: 1,
          ),
          hasLength(1),
        );
      });
    });

    testWidgets('a cancelled recording frees the card', (tester) async {
      final controller = await _pumpCard(tester);
      late CardRecorder first;
      first = CardRecorder(
        controller,
        waitForFrame: () async => first.cancel(),
      );
      await tester.runAsync(() async {
        await expectLater(
          first.recordFrames(fps: 10),
          throwsA(isA<CardRecordingCancelled>()),
        );
        final next = CardRecorder(controller, waitForFrame: () async {});
        expect(
          await next.recordFrames(
            duration: const Duration(milliseconds: 100),
            fps: 10,
            pixelRatio: 1,
          ),
          hasLength(1),
        );
      });
    });

    test('other cards can record at the same time', () async {
      final gate = Completer<void>();
      final a = TiltShineController();
      final b = TiltShineController();
      final first = CardRecorder(
        a,
        waitForFrame: () => gate.future,
      ).recordFrames(fps: 10);
      // The second card's recorder gets past the lock and is cancelled in
      // its first frame wait. Neither card is on screen, so no capture.
      late CardRecorder second;
      second = CardRecorder(b, waitForFrame: () async => second.cancel());
      await expectLater(
        second.recordFrames(fps: 10),
        throwsA(isA<CardRecordingCancelled>()),
      );
      gate.complete();
      // The first one now tries to capture a card that is not on screen.
      await expectLater(
        first,
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('not attached'),
          ),
        ),
      );
    });
  });

  group('argument checks', () {
    test('fps outside 1..50 throws ArgumentError', () async {
      final recorder = CardRecorder(TiltShineController());
      for (final fps in [0, -5, 51]) {
        await expectLater(
          recorder.recordFrames(fps: fps),
          throwsA(isA<RangeError>()),
        );
        await expectLater(recorder.recordGif(fps: fps), throwsArgumentError);
        await expectLater(
          encodeFrames([CardFrame(Uint8List(4), 1, 1)], fps: fps),
          throwsArgumentError,
        );
        expect(
          () => CardRecorder.estimateMemory(
            cardSize: const Size(10, 10),
            fps: fps,
          ),
          throwsArgumentError,
        );
      }
      // Nothing was started, so the recorder is free.
      expect(recorder.isRecording, isFalse);
    });

    test('duration must be positive', () async {
      await expectLater(
        CardRecorder(
          TiltShineController(),
        ).recordFrames(duration: Duration.zero),
        throwsArgumentError,
      );
    });

    test('maxFrames and frameTimeout are checked', () {
      final controller = TiltShineController();
      expect(() => CardRecorder(controller, maxFrames: 0), throwsRangeError);
      expect(
        () => CardRecorder(controller, frameTimeout: Duration.zero),
        throwsArgumentError,
      );
      expect(CardRecorder(controller).maxFrames, CardRecorder.defaultMaxFrames);
    });

    test('a higher maxFrames allows longer recordings', () async {
      // 15 s at 20 fps is 300 frames: over the default, within 300.
      const duration = Duration(seconds: 15);
      final controller = TiltShineController();
      await expectLater(
        CardRecorder(controller).recordFrames(duration: duration),
        throwsArgumentError,
      );
      late CardRecorder recorder;
      recorder = CardRecorder(
        controller,
        maxFrames: 300,
        waitForFrame: () async => recorder.cancel(),
      );
      // Gets past the limit; cancelled before capturing anything.
      await expectLater(
        recorder.recordFrames(duration: duration),
        throwsA(isA<CardRecordingCancelled>()),
      );
    });
  });

  test('a frame that never comes times out and restores the card', () async {
    final controller = TiltShineController()
      ..setTilt(const Offset(0.4, 0.1))
      ..spinTo(90);
    final recorder = CardRecorder(
      controller,
      frameTimeout: const Duration(milliseconds: 50),
      waitForFrame: () => Completer<void>().future,
    );
    await expectLater(
      recorder.recordFrames(fps: 10),
      throwsA(
        isA<TimeoutException>().having(
          (e) => e.message,
          'message',
          contains('Keep it on screen'),
        ),
      ),
    );
    expect(recorder.isRecording, isFalse);
    expect(controller.tilt, const Offset(0.4, 0.1));
    expect(controller.spin, 90);
    expect(controller.isFrozen, isFalse);

    // The lock was released.
    final next = CardRecorder(controller, waitForFrame: () async {});
    // Not on screen, so it fails at capture, past the lock.
    await expectLater(
      next.recordFrames(fps: 10),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          contains('not attached'),
        ),
      ),
    );
  });
}
