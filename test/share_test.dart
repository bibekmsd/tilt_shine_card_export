import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';
import 'package:tilt_shine_card/tilt_shine_card.dart';
import 'package:tilt_shine_card_export/share.dart';

import 'support.dart';

/// Records what would be shared instead of opening a share sheet.
class _FakeSharePlatform extends SharePlatform {
  final List<ShareParams> calls = [];
  final List<Uint8List> files = [];

  /// Completes the next share; the default completes it at once.
  Completer<ShareResult>? pending;

  /// Runs when the share sheet would open.
  void Function()? onShare;

  @override
  Future<ShareResult> share(ShareParams params) async {
    calls.add(params);
    files.add(await params.files!.single.readAsBytes());
    onShare?.call();
    final completer = pending;
    if (completer != null) return completer.future;
    return const ShareResult('done', ShareResultStatus.success);
  }
}

/// Returns a fixed file, with its own MIME type.
class _FakeEncoder implements MotionVideoEncoder {
  int frames = 0;

  @override
  String get mimeType => 'video/webm';

  @override
  Future<void> start({
    required int width,
    required int height,
    required int fps,
    required int totalFrames,
  }) async {}

  @override
  Future<void> addFrame(Uint8List rgbaBytes, Duration timestamp) async =>
      frames++;

  @override
  Future<Uint8List> finish() async => Uint8List.fromList([7, 8, 9]);

  @override
  Future<void> cancel() async {}
}

const _origin = Rect.fromLTWH(10, 20, 100, 40);

void main() {
  // SharePlus.instance reads the platform once, on first use.
  final platform = _FakeSharePlatform();
  SharePlatform.instance = platform;

  setUp(() {
    platform
      ..calls.clear()
      ..files.clear()
      ..pending = null
      ..onShare = null;
  });

  Future<TiltShineController> pumpCard(WidgetTester tester) async {
    final controller = TiltShineController();
    await pumpBare(
      tester,
      TiltShineCard(
        controller: controller,
        child: const ColoredBox(color: Colors.teal),
      ),
    );
    return controller;
  }

  testWidgets('shareImage shares a PNG with name, text and origin', (
    tester,
  ) async {
    final controller = await pumpCard(tester);
    final result = await drive(
      tester,
      controller.shareImage(
        pixelRatio: 1,
        fileName: 'my card.png',
        text: 'Look',
        subject: 'Card',
        sharePositionOrigin: _origin,
      ),
    );
    expect(result.error, isNull);
    expect(result.value!.status, ShareResultStatus.success);

    final params = platform.calls.single;
    final file = params.files!.single;
    expect(file.mimeType, 'image/png');
    // share_plus names the file from fileNameOverrides; XFile.fromData
    // drops the name on native platforms.
    expect(params.fileNameOverrides, ['my card.png']);
    expect(params.text, 'Look');
    expect(params.subject, 'Card');
    expect(params.sharePositionOrigin, _origin);
    expect(platform.files.single.take(4), [0x89, 0x50, 0x4E, 0x47]);
  });

  testWidgets('shareGif shares a GIF and returns the share result', (
    tester,
  ) async {
    final controller = await pumpCard(tester);
    platform.pending = Completer()
      ..complete(const ShareResult('', ShareResultStatus.dismissed));
    final recording = controller.shareGif(
      duration: const Duration(milliseconds: 200),
      fps: 10,
      pixelRatio: 1,
      fileName: 'spin.gif',
      sharePositionOrigin: _origin,
    );
    final result = await drive(tester, recording);
    expect(result.error, isNull);
    expect(result.value!.status, ShareResultStatus.dismissed);

    final params = platform.calls.single;
    expect(params.files!.single.mimeType, 'image/gif');
    expect(params.fileNameOverrides, ['spin.gif']);
    expect(params.sharePositionOrigin, _origin);
    expect(String.fromCharCodes(platform.files.single.take(6)), 'GIF89a');
  });

  testWidgets('shareVideo shares the encoded file', (tester) async {
    final controller = await pumpCard(tester);
    final encoder = _FakeEncoder();
    final result = await drive(
      tester,
      controller.shareVideo(
        encoder: encoder,
        duration: const Duration(milliseconds: 200),
        fps: 10,
        pixelRatio: 1,
        fileName: 'spin.webm',
        text: 'Look',
        sharePositionOrigin: _origin,
      ),
    );
    expect(result.error, isNull);
    expect(result.value!.status, ShareResultStatus.success);
    expect(encoder.frames, 2);

    final params = platform.calls.single;
    expect(params.files!.single.mimeType, 'video/webm');
    expect(params.fileNameOverrides, ['spin.webm']);
    expect(params.text, 'Look');
    expect(params.sharePositionOrigin, _origin);
    expect(platform.files.single, [7, 8, 9]);
  });

  testWidgets('cancelling shareVideo shares nothing', (tester) async {
    final controller = await pumpCard(tester);
    final recording = controller.shareVideo(encoder: _FakeEncoder())..cancel();
    final result = await drive(tester, recording);
    expect(result.error, isA<CardRecordingCancelled>());
    expect(platform.calls, isEmpty);
  });

  testWidgets('cancelling shareGif while capturing shares nothing', (
    tester,
  ) async {
    final controller = await pumpCard(tester);
    final recording = controller.shareGif(fps: 10, pixelRatio: 1);
    recording.cancel();
    final result = await drive(tester, recording);
    expect(result.error, isA<CardRecordingCancelled>());
    expect(platform.calls, isEmpty);
    expect(controller.isFrozen, isFalse);
  });

  testWidgets('cancelling shareGif while encoding shares nothing', (
    tester,
  ) async {
    final controller = await pumpCard(tester);
    late final CardRecording<ShareResult> recording;
    var capturing = false;
    void onControllerChange() {
      // The card is unfrozen when its frames are captured; encoding follows.
      if (controller.isFrozen) {
        capturing = true;
      } else if (capturing) {
        capturing = false;
        recording.cancel();
      }
    }

    controller.addListener(onControllerChange);
    recording = controller.shareGif(
      duration: const Duration(milliseconds: 300),
      fps: 10,
      pixelRatio: 1,
    );
    final result = await drive(tester, recording);
    controller.removeListener(onControllerChange);
    expect(recording.isCancelled, isTrue);
    expect(result.error, isA<CardRecordingCancelled>());
    expect(platform.calls, isEmpty);
  });

  testWidgets('cancel does nothing once the share sheet is open', (
    tester,
  ) async {
    final controller = await pumpCard(tester);
    late final CardRecording<ShareResult> recording;
    final sheet = Completer<ShareResult>();
    platform
      ..pending = sheet
      ..onShare = () {
        recording.cancel();
        sheet.complete(const ShareResult('x', ShareResultStatus.success));
      };
    recording = controller.shareGif(
      duration: const Duration(milliseconds: 200),
      fps: 10,
      pixelRatio: 1,
    );
    final result = await drive(tester, recording);
    expect(result.error, isNull);
    expect(result.value!.status, ShareResultStatus.success);
    expect(recording.isCancelled, isFalse);
    expect(platform.calls, hasLength(1));
  });

  testWidgets('frameTimeout reaches the recorder', (tester) async {
    final controller = await pumpCard(tester);
    final recording = controller.shareGif(
      fps: 10,
      pixelRatio: 1,
      frameTimeout: const Duration(milliseconds: 50),
    );
    // Listen before the error can happen.
    final outcome = recording.then<Object?>(
      (_) => null,
      onError: (Object e) => e,
    );
    // The clock passes 50 ms before the next frame is drawn.
    await tester.pump(const Duration(milliseconds: 100));
    final error = (await drive(tester, outcome)).value;
    expect(error, isA<TimeoutException>());
    expect(
      (error! as TimeoutException).duration,
      const Duration(milliseconds: 50),
    );
    expect(platform.calls, isEmpty);
    expect(controller.isFrozen, isFalse);
  });
}
