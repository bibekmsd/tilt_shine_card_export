import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:tilt_shine_card/tilt_shine_card.dart';

import '../card_canvas.dart';

/// Takes pictures of a card for `CardRecorder`. Not exported.
abstract interface class CardCamera {
  /// Moves the card.
  TiltShineController get controller;

  /// Gets the card ready to be captured with [pixelRatio], or on [canvas].
  /// May stop early when [cancelled] completes.
  Future<void> open({
    required double pixelRatio,
    required CardCanvas? canvas,
    required Future<void> cancelled,
  });

  /// Waits until the card is painted in its new pose.
  Future<void> settle();

  /// The card's logical size.
  Future<Size> measure();

  /// Captures the card with [padding] around it, or enough for its
  /// perspective and shadow.
  Future<ui.Image> capture({required double pixelRatio, EdgeInsets? padding});

  /// Frees what [open] made. Also called if [open] failed.
  void close();
}

/// Captures a card that is on screen.
class ScreenCamera implements CardCamera {
  /// Creates a camera for the card of [controller].
  ScreenCamera(this.controller, this._waitForFrame, this.frameTimeout);

  @override
  final TiltShineController controller;

  /// How long [settle] waits.
  final Duration frameTimeout;

  final Future<void> Function() _waitForFrame;

  @override
  Future<void> open({
    required double pixelRatio,
    required CardCanvas? canvas,
    required Future<void> cancelled,
  }) async {}

  @override
  Future<void> settle() => _waitForFrame().timeout(
    frameTimeout,
    onTimeout: () => throw TimeoutException(
      'The card was not repainted within $frameTimeout. Keep it on '
      'screen and the app in the foreground while recording.',
      frameTimeout,
    ),
  );

  @override
  Future<Size> measure() async {
    // The controller does not tell the card's size, but a picture does.
    final image = await controller.captureImage(
      pixelRatio: 1,
      padding: EdgeInsets.zero,
    );
    final size = Size(image.width.toDouble(), image.height.toDouble());
    image.dispose();
    return size;
  }

  @override
  Future<ui.Image> capture({required double pixelRatio, EdgeInsets? padding}) =>
      controller.captureImage(pixelRatio: pixelRatio, padding: padding);

  @override
  void close() {}
}

/// Draws [card] on a new image: centred on [canvas], or, without one, as
/// large as the card. [background] goes below it.
Future<ui.Image> composeCard(
  ui.Image card, {
  CardCanvas? canvas,
  Color? background,
}) async {
  final width = canvas?.width ?? card.width;
  final height = canvas?.height ?? card.height;
  final bounds = Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());
  final recorder = ui.PictureRecorder();
  final painter = Canvas(recorder, bounds);
  if (background != null) painter.drawRect(bounds, Paint()..color = background);
  final gradient = canvas?.gradient;
  if (gradient != null) {
    painter.drawRect(bounds, Paint()..shader = gradient.createShader(bounds));
  }
  final center = canvas?.cardCenter ?? bounds.center;
  // On whole pixels, so the card is copied and not resampled.
  painter.drawImage(
    card,
    Offset(
      (center.dx - card.width / 2).roundToDouble(),
      (center.dy - card.height / 2).roundToDouble(),
    ),
    Paint(),
  );
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(width, height);
  } finally {
    picture.dispose();
  }
}
