import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:tilt_shine_card/tilt_shine_card.dart';
import 'package:tilt_shine_card_export/tilt_shine_card_export.dart';

import 'support.dart';

const _size = Size(60, 80);
const _short = Duration(milliseconds: 300);

/// An image that takes a while to load, or never does.
class _SlowImage extends ImageProvider<_SlowImage> {
  _SlowImage({this.never = false});

  final bool never;

  @override
  Future<_SlowImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_SlowImage key, ImageDecoderCallback decode) =>
      OneFrameImageStreamCompleter(_load());

  Future<ImageInfo> _load() async {
    if (never) return Completer<ImageInfo>().future;
    await Future<void>.delayed(const Duration(milliseconds: 60));
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawColor(const Color(0xFFFF0000), BlendMode.src);
    return ImageInfo(image: await recorder.endRecording().toImage(4, 4));
  }
}

/// Counts frames with a ticker, and when it is disposed.
class _Ticking extends StatefulWidget {
  const _Ticking(this.values, this.onDispose);

  final List<double> values;
  final VoidCallback onDispose;

  @override
  State<_Ticking> createState() => _TickingState();
}

class _TickingState extends State<_Ticking>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 1),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    widget.onDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) {
      widget.values.add(_controller.value);
      return const SizedBox.expand();
    },
  );
}

Widget _card(
  TiltShineController controller, {
  Widget child = const ColoredBox(color: Colors.teal),
  ShineConfig shine = ShineConfig.none,
}) => TiltShineCard(
  controller: controller,
  shine: shine,
  shadow: const ShadowConfig(),
  back: const ColoredBox(color: Colors.indigo),
  child: child,
);

/// Runs [body] in real time, with no frames being drawn.
Future<T> _real<T>(WidgetTester tester, Future<T> Function() body) async =>
    (await tester.runAsync(body)) as T;

List<int> _centre(CardFrame frame) {
  final i = (frame.height ~/ 2 * frame.width + frame.width ~/ 2) * 4;
  return frame.rgba.sublist(i, i + 4);
}

void main() {
  testWidgets('records without anything on screen or a frame drawn', (
    tester,
  ) async {
    await tester.pumpWidget(const SizedBox());
    final recorder = CardRecorder.offscreen(size: _size, builder: _card);
    final gif = await _real(
      tester,
      () => recorder.recordGif(
        motion: CardMotion.spin(),
        duration: _short,
        fps: 10,
        pixelRatio: 1,
      ),
    );
    expect(img.decodeGif(gif)!.numFrames, 3);
    expect(find.byType(TiltShineCard), findsNothing);
    expect(recorder.isRecording, isFalse);
    expect(recorder.controller.isAttached, isFalse);
    expect(recorder.controller.isFrozen, isFalse);
  });

  for (final (name, shine) in [
    ('holographic shader', const ShineConfig.holographic()),
    ('galaxy shader', const ShineConfig.galaxy()),
    ('gold gradient', const ShineConfig.gold()),
  ]) {
    testWidgets('looks exactly like a recording on screen: $name', (
      tester,
    ) async {
      const child = DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [Colors.deepOrange, Colors.purple]),
        ),
      );
      Widget card(TiltShineController c) =>
          _card(c, shine: shine, child: child);
      final offscreen = await _real(
        tester,
        () => CardRecorder.offscreen(
          size: _size,
          builder: card,
        ).recordFrames(motion: CardMotion.spin(tilt: 0.4), duration: _short),
      );

      final controller = TiltShineController();
      await pumpBare(tester, card(controller));
      // Load the shader.
      await tester.runAsync(() => Future<void>.delayed(_short));
      await tester.pump();
      final onscreen = (await drive(
        tester,
        CardRecorder(
          controller,
        ).recordFrames(motion: CardMotion.spin(tilt: 0.4), duration: _short),
      )).value!;

      expect(offscreen, hasLength(onscreen.length));
      for (var i = 0; i < onscreen.length; i++) {
        expect(
          (offscreen[i].width, offscreen[i].height),
          (onscreen[i].width, onscreen[i].height),
        );
        var most = 0;
        for (var b = 0; b < onscreen[i].rgba.length; b++) {
          final d = (onscreen[i].rgba[b] - offscreen[i].rgba[b]).abs();
          if (d > most) most = d;
        }
        // Rounding only: the card is at another place on the screen.
        expect(most, lessThanOrEqualTo(2), reason: 'frame $i');
      }
    });
  }

  for (final (name, build) in <(String, Widget Function(TiltShineController))>[
    ('a shadow', _card),
    (
      'an edge',
      (c) => TiltShineCard(
        controller: c,
        edge: const EdgeConfig(thickness: 30),
        child: const ColoredBox(color: Colors.teal),
      ),
    ),
    (
      'another pivot',
      (c) => TiltShineCard(
        controller: c,
        tilt: const TiltConfig(pivot: Alignment.centerRight),
        child: const ColoredBox(color: Colors.teal),
      ),
    ),
  ]) {
    testWidgets('has the size of a recording on screen with $name', (
      tester,
    ) async {
      final offscreen = await _real(
        tester,
        () => CardRecorder.offscreen(
          size: _size,
          builder: build,
        ).recordFrames(motion: CardMotion.spin(), duration: _short),
      );
      final controller = TiltShineController();
      await pumpBare(tester, build(controller));
      final onscreen = (await drive(
        tester,
        CardRecorder(
          controller,
        ).recordFrames(motion: CardMotion.spin(), duration: _short),
      )).value!;
      expect(
        [for (final f in offscreen) (f.width, f.height)],
        [for (final f in onscreen) (f.width, f.height)],
      );
    });
  }

  testWidgets('has the shader from the first frame', (tester) async {
    Future<Uint8List> first({required bool useShader}) async => (await _real(
      tester,
      () => CardRecorder.offscreen(
        size: _size,
        builder: (c) =>
            _card(c, shine: ShineConfig.holographic(useShader: useShader)),
      ).recordFrames(duration: const Duration(milliseconds: 50)),
    )).first.rgba;
    expect(await first(useShader: true), isNot(await first(useShader: false)));
  });

  for (final (name, build) in <(String, Widget Function(ImageProvider))>[
    ('Image', (p) => Image(image: p, fit: BoxFit.fill)),
    (
      'BoxDecoration',
      (p) => DecoratedBox(
        decoration: BoxDecoration(
          image: DecorationImage(image: p, fit: BoxFit.fill),
        ),
      ),
    ),
    (
      'Image that fades in',
      (p) => Image(
        image: p,
        fit: BoxFit.fill,
        frameBuilder: (_, child, frame, sync) => sync
            ? child
            : AnimatedOpacity(
                opacity: frame == null ? 0 : 1,
                duration: const Duration(seconds: 1),
                child: child,
              ),
      ),
    ),
  ]) {
    testWidgets('waits for the image of $name', (tester) async {
      final provider = _SlowImage();
      final frames = await _real(
        tester,
        () => CardRecorder.offscreen(
          size: _size,
          builder: (c) => _card(c, child: build(provider)),
        ).recordFrames(duration: const Duration(milliseconds: 50)),
      );
      expect(_centre(frames.first), [255, 0, 0, 255]);
      imageCache.clear();
    });
  }

  testWidgets('fails when an image does not load in time', (tester) async {
    final recorder = CardRecorder.offscreen(
      size: _size,
      loadTimeout: const Duration(milliseconds: 80),
      builder: (c) => _card(c, child: Image(image: _SlowImage(never: true))),
    );
    await tester.runAsync(
      () => expectLater(recorder.recordGif(), throwsA(isA<TimeoutException>())),
    );
    expect(recorder.isRecording, isFalse);
    expect(recorder.controller.isAttached, isFalse);
  });

  testWidgets('can be cancelled while loading and while capturing', (
    tester,
  ) async {
    final loading = CardRecorder.offscreen(
      size: _size,
      builder: (c) => _card(c, child: Image(image: _SlowImage(never: true))),
    );
    await tester.runAsync(() async {
      final result = expectLater(
        loading.recordGif(),
        throwsA(isA<CardRecordingCancelled>()),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      loading.cancel();
      await result;
    });
    expect(loading.isRecording, isFalse);

    final capturing = CardRecorder.offscreen(size: _size, builder: _card);
    await tester.runAsync(
      () => expectLater(
        capturing.recordApng(onProgress: (_) => capturing.cancel()),
        throwsA(isA<CardRecordingCancelled>()),
      ),
    );
    expect(capturing.isRecording, isFalse);
  });

  testWidgets('says so when the builder ignores the controller', (
    tester,
  ) async {
    final recorder = CardRecorder.offscreen(
      size: _size,
      builder: (_) => const TiltShineCard(child: SizedBox.expand()),
    );
    await tester.runAsync(
      () => expectLater(
        recorder.recordGif(),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('controller'),
          ),
        ),
      ),
    );
  });

  testWidgets('stops animations of its own, and disposes the widgets', (
    tester,
  ) async {
    final values = <double>[];
    var built = 0;
    var disposed = 0;
    final frames = await _real(
      tester,
      () => CardRecorder.offscreen(
        size: _size,
        builder: (c) {
          built++;
          return _card(c, child: _Ticking(values, () => disposed++));
        },
      ).recordFrames(duration: _short, fps: 10, pixelRatio: 1),
    );
    expect(frames, hasLength(3));
    expect(values.toSet(), {0});
    expect((built, disposed), (2, 2));
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('starts from the pose of its controller, again and again', (
    tester,
  ) async {
    final recorder = CardRecorder.offscreen(size: _size, builder: _card);
    recorder.controller.spinTo(180);
    for (var i = 0; i < 2; i++) {
      final frames = await _real(
        tester,
        () => recorder.recordFrames(
          motion: CardMotion.spin(),
          duration: const Duration(milliseconds: 200),
          fps: 10,
        ),
      );
      // The back, then half a turn later the front.
      expect(_centre(frames[0]), [63, 81, 181, 255]);
      expect(_centre(frames[1]), [0, 150, 136, 255]);
      expect(recorder.controller.spin, 180);
    }
  });

  testWidgets('takes themes and text direction from a context', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          colorScheme: const ColorScheme.light(primary: Color(0xFF123456)),
        ),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Builder(
            builder: (c) {
              context = c;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    TextDirection? direction;
    final recorder = CardRecorder.offscreen(
      size: _size,
      context: context,
      builder: (c) => _card(
        c,
        child: Builder(
          builder: (context) {
            direction = Directionality.of(context);
            return ColoredBox(color: Theme.of(context).colorScheme.primary);
          },
        ),
      ),
    );
    final frames = await _real(
      tester,
      () => recorder.recordFrames(duration: const Duration(milliseconds: 50)),
    );
    expect(_centre(frames.first), [0x12, 0x34, 0x56, 255]);
    expect(direction, TextDirection.rtl);
  });

  testWidgets('renders sharply on a canvas', (tester) async {
    double? ratio;
    final png = await _real(
      tester,
      () =>
          CardRecorder.offscreen(
            size: const Size(100, 100),
            builder: (c) => _card(
              c,
              child: Builder(
                builder: (context) {
                  ratio = MediaQuery.devicePixelRatioOf(context);
                  return const ColoredBox(color: Colors.teal);
                },
              ),
            ),
          ).capturePng(
            canvas: const CardCanvas(500, 400, cardFraction: 0.5),
            background: const Color(0xFFFFFFFF),
          ),
    );
    final image = img.decodePng(png)!;
    expect((image.width, image.height), (500, 400));
    // Images choose their variant for the final size.
    expect(ratio, 2);
  });

  test('checks its arguments', () {
    for (final size in [Size.zero, const Size(100, double.infinity)]) {
      expect(
        () => CardRecorder.offscreen(size: size, builder: _card),
        throwsArgumentError,
      );
    }
    expect(
      () => CardRecorder.offscreen(
        size: _size,
        builder: _card,
        loadTimeout: Duration.zero,
      ),
      throwsArgumentError,
    );
  });
}
