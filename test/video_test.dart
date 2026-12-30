import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tilt_shine_card/tilt_shine_card.dart';
import 'package:tilt_shine_card_export/tilt_shine_card_export.dart';

import 'support.dart';

/// Records the calls it gets, and can fail or pause in any of them.
class _FakeEncoder implements MotionVideoEncoder {
  _FakeEncoder({this.failIn, this.failCancel = false, this.onCall});

  final String? failIn;
  final bool failCancel;

  /// Runs at the start of every call, with its name.
  final FutureOr<void> Function(String call)? onCall;

  final calls = <String>[];
  final timestamps = <Duration>[];

  /// The first pixel of each frame.
  final corners = <List<int>>[];
  final frames = <Uint8List>[];
  int? width;
  int? height;
  int? fps;
  int? totalFrames;

  Future<void> _call(String name) async {
    calls.add(name);
    await onCall?.call(name);
    if (failIn == name) throw FormatException('$name failed');
  }

  @override
  String get mimeType => 'video/mp4';

  @override
  Future<void> start({
    required int width,
    required int height,
    required int fps,
    required int totalFrames,
  }) async {
    this.width = width;
    this.height = height;
    this.fps = fps;
    this.totalFrames = totalFrames;
    await _call('start');
  }

  @override
  Future<void> addFrame(Uint8List rgbaBytes, Duration timestamp) async {
    // Runs while the test pumps, where expect() is not allowed.
    expectSync(rgbaBytes, hasLength(width! * height! * 4));
    timestamps.add(timestamp);
    corners.add(rgbaBytes.sublist(0, 4));
    frames.add(Uint8List.fromList(rgbaBytes));
    await _call('add');
  }

  @override
  Future<Uint8List> finish() async {
    await _call('finish');
    return Uint8List.fromList([1, 2, 3]);
  }

  @override
  Future<void> cancel() async {
    calls.add('cancel');
    if (failCancel) throw StateError('cancel failed');
  }
}

Future<TiltShineController> _pumpCard(
  WidgetTester tester, {
  Size? size,
  TiltShineController? controller,
}) async {
  final c = controller ?? TiltShineController();
  await pumpBare(
    tester,
    TiltShineCard(
      controller: c,
      shine: const ShineConfig.gold(),
      child: const ColoredBox(color: Colors.teal),
    ),
    size: size,
  );
  return c;
}

const _short = Duration(milliseconds: 300);

void main() {
  testWidgets('streams every frame to the encoder in order', (tester) async {
    final controller = await _pumpCard(tester);
    controller.setTilt(const Offset(0.3, -0.2), animate: false);
    await tester.pump();
    final encoder = _FakeEncoder();
    final progress = <double>[];
    final result = await drive(
      tester,
      controller.recordVideo(
        encoder: encoder,
        duration: const Duration(milliseconds: 100),
        pixelRatio: 1,
        padding: const EdgeInsets.all(10),
        background: const Color(0xFF102030),
        onProgress: progress.add,
      ),
    );
    expect(result.error, isNull);
    expect(result.value, [1, 2, 3]);
    expect(encoder.calls, ['start', 'add', 'add', 'add', 'finish']);
    expect((encoder.width, encoder.height), (80, 100));
    expect((encoder.fps, encoder.totalFrames), (30, 3));
    // Rounded to the microsecond from the running total.
    expect(encoder.timestamps.map((t) => t.inMicroseconds), [0, 33333, 66667]);
    // The transparent corner shows the background; the card is opaque.
    expect(encoder.corners, everyElement([0x10, 0x20, 0x30, 0xFF]));
    for (final frame in encoder.frames) {
      for (var i = 3; i < frame.length; i += 4) {
        if (frame[i] != 255) fail('Byte $i is not opaque.');
      }
    }
    // The card moved between frames.
    expect(encoder.frames[0], isNot(encoder.frames[1]));

    expect(progress.last, 1);
    expect(progress, orderedEquals([...progress]..sort()));
    expect(controller.tilt, const Offset(0.3, -0.2));
    expect(controller.isFrozen, isFalse);
  });

  testWidgets('takes frames beyond maxFrames, and up to 60 fps', (
    tester,
  ) async {
    final controller = await _pumpCard(tester);
    final recorder = CardRecorder(controller, maxFrames: 2);
    final encoder = _FakeEncoder();
    final result = await drive(
      tester,
      recorder.recordVideo(
        encoder: encoder,
        duration: const Duration(milliseconds: 100),
        fps: CardRecorder.maxVideoFps,
        pixelRatio: 1,
      ),
    );
    expect(result.error, isNull);
    expect(encoder.timestamps, hasLength(6));
    expect(recorder.isRecording, isFalse);
  });

  testWidgets('rejects a bad fps or duration before touching the encoder', (
    tester,
  ) async {
    final controller = await _pumpCard(tester);
    final encoder = _FakeEncoder();
    for (final fps in [0, 61]) {
      await expectLater(
        controller.recordVideo(encoder: encoder, fps: fps),
        throwsArgumentError,
      );
    }
    await expectLater(
      controller.recordVideo(encoder: encoder, duration: Duration.zero),
      throwsArgumentError,
    );
    expect(encoder.calls, isEmpty);
    expect(controller.isFrozen, isFalse);
  });

  testWidgets('the card waits for a slow encoder', (tester) async {
    final controller = await _pumpCard(tester);
    final gate = Completer<void>();
    final encoder = _FakeEncoder(
      onCall: (call) => call == 'add' ? gate.future : null,
    );
    final result = controller.recordVideo(
      encoder: encoder,
      duration: _short,
      fps: 10,
      pixelRatio: 1,
    );
    for (var i = 0; i < 20; i++) {
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
    }
    expect(encoder.calls, ['start', 'add']);
    gate.complete();
    expect((await drive(tester, result)).error, isNull);
    expect(encoder.calls, ['start', 'add', 'add', 'add', 'finish']);
  });

  for (final (call, expected) in [
    ('start', ['start', 'cancel']),
    ('add', ['start', 'add', 'cancel']),
    // A failed finish frees the encoder itself.
    ('finish', ['start', 'add', 'add', 'add', 'finish']),
  ]) {
    testWidgets('an error in $call reaches the caller', (tester) async {
      final controller = await _pumpCard(tester);
      final encoder = _FakeEncoder(failIn: call, failCancel: true);
      final recorder = CardRecorder(controller);
      final result = await drive(
        tester,
        recorder.recordVideo(
          encoder: encoder,
          duration: _short,
          fps: 10,
          pixelRatio: 1,
        ),
      );
      // Not the error cancel() throws.
      expect(result.error, isA<FormatException>());
      expect(encoder.calls, expected);
      expect(recorder.isRecording, isFalse);
      expect(controller.isFrozen, isFalse);
      expect(controller.tilt, Offset.zero);
    });
  }

  for (final (call, expected) in [
    ('start', ['start', 'cancel']),
    ('add', ['start', 'add', 'cancel']),
    ('finish', ['start', 'add', 'add', 'add', 'finish']),
  ]) {
    testWidgets('can be cancelled during $call', (tester) async {
      final controller = await _pumpCard(tester);
      late final CardRecording<Uint8List> recording;
      final encoder = _FakeEncoder(
        onCall: (c) {
          if (c == call) recording.cancel();
        },
      );
      recording = controller.recordVideo(
        encoder: encoder,
        duration: _short,
        fps: 10,
        pixelRatio: 1,
      );
      final result = await drive(tester, recording);
      expect(result.error, isA<CardRecordingCancelled>());
      expect(recording.isCancelled, isTrue);
      expect(encoder.calls, expected);
      expect(controller.isFrozen, isFalse);
    });
  }

  testWidgets('cancelling before the first frame leaves the encoder unused', (
    tester,
  ) async {
    final controller = await _pumpCard(tester);
    final encoder = _FakeEncoder();
    final recording = controller.recordVideo(encoder: encoder)..cancel();
    final result = await drive(tester, recording);
    expect(result.error, isA<CardRecordingCancelled>());
    expect(encoder.calls, isEmpty);
  });

  testWidgets('fails clearly when the card changes size', (tester) async {
    final controller = await _pumpCard(tester);
    final gate = Completer<void>();
    final encoder = _FakeEncoder(
      onCall: (call) => call == 'add' ? gate.future : null,
    );
    final recording = controller.recordVideo(
      encoder: encoder,
      duration: _short,
      fps: 10,
      pixelRatio: 1,
    );
    // Listen before the error can happen.
    final outcome = recording.then<Object?>(
      (_) => null,
      onError: (Object e) => e,
    );
    for (var i = 0; i < 100 && !encoder.calls.contains('add'); i++) {
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
    }
    await _pumpCard(tester, size: const Size(80, 100), controller: controller);
    gate.complete();
    final error = (await drive(tester, outcome)).value;
    expect(
      error,
      isA<StateError>().having((e) => e.message, 'message', contains('size')),
    );
    expect(encoder.calls, ['start', 'add', 'cancel']);
  });

  testWidgets('the card is free while the encoder finishes', (tester) async {
    final controller = await _pumpCard(tester);
    bool? frozen;
    final encoder = _FakeEncoder(
      onCall: (call) {
        if (call == 'finish') frozen = controller.isFrozen;
      },
    );
    await drive(
      tester,
      controller.recordVideo(
        encoder: encoder,
        duration: _short,
        fps: 10,
        pixelRatio: 1,
      ),
    );
    expect(frozen, isFalse);
  });
}
