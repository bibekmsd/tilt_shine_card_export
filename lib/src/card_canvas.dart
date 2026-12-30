import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// The picture a card is placed on, with an exact size in pixels, such as a
/// 1080x1920 story.
///
/// ```dart
/// controller.recordVideo(encoder: encoder, canvas: CardCanvas.story);
/// CardCanvas.square.copyWith(
///   gradient: const LinearGradient(colors: [Colors.indigo, Colors.black]),
/// );
/// const CardCanvas(1200, 1200, cardFraction: 0.6);
/// ```
///
/// The card is rendered sharply at the size it has on the canvas, centred in
/// the [safeArea], whatever its size in the app. What does not fit on the
/// canvas is cut off.
///
/// The presets use the sizes the platforms recommend. Their safe areas are
/// approximate: apps move their buttons and captions, and do not publish one
/// fixed number. Change them with [copyWith].
@immutable
class CardCanvas {
  /// Creates a canvas of [width] x [height] pixels.
  const CardCanvas(
    this.width,
    this.height, {
    this.safeArea = EdgeInsets.zero,
    this.cardFraction = 0.8,
    this.gradient,
  });

  /// 1080x1920 (9:16) for Instagram, Facebook and WhatsApp stories, keeping
  /// clear of the profile bar at the top and the reply bar at the bottom.
  static const CardCanvas story = CardCanvas(
    1080,
    1920,
    safeArea: EdgeInsets.only(top: 250, bottom: 340),
  );

  /// 1080x1920 (9:16) for Instagram Reels, TikTok and YouTube Shorts, which
  /// cover more than stories do: captions at the bottom and buttons at the
  /// side.
  static const CardCanvas reel = CardCanvas(
    1080,
    1920,
    safeArea: EdgeInsets.fromLTRB(120, 270, 120, 670),
  );

  /// 1080x1080 (1:1) for feed posts almost everywhere.
  static const CardCanvas square = CardCanvas(1080, 1080);

  /// 1080x1350 (4:5) for taller Instagram and Facebook feed posts.
  static const CardCanvas portrait = CardCanvas(1080, 1350);

  /// 1920x1080 (16:9) for YouTube, X and LinkedIn.
  static const CardCanvas landscape = CardCanvas(1920, 1080);

  /// 1200x630 (1.91:1) for the image of a link preview (Open Graph).
  static const CardCanvas linkPreview = CardCanvas(1200, 630);

  /// Width in pixels. Use an even number for video.
  final int width;

  /// Height in pixels. Use an even number for video.
  final int height;

  /// The margins, in pixels, that the app showing the picture may cover. The
  /// card is kept inside them; the background is not.
  final EdgeInsets safeArea;

  /// How much of the safe area the flat card fills, in the direction that
  /// limits it. The rest is room for its shadow and for the corners that
  /// come closer as it turns. Greater than 0, up to 1.
  final double cardFraction;

  /// Painted behind the card, over the background colour of the recording.
  final Gradient? gradient;

  /// The canvas size in pixels.
  Size get size => Size(width.toDouble(), height.toDouble());

  /// Where the centre of the card goes, in pixels.
  Offset get cardCenter => safeArea.deflateRect(Offset.zero & size).center;

  /// The pixel ratio at which a card of logical [cardSize] fits.
  double pixelRatioFor(Size cardSize) {
    final area = safeArea.deflateSize(size) * cardFraction;
    return math.min(area.width / cardSize.width, area.height / cardSize.height);
  }

  /// The same canvas with every length multiplied by [factor], rounded to
  /// even sizes.
  ///
  /// GIF and APNG files in full social sizes are large and need a lot of
  /// memory; `CardCanvas.story.scaled(0.5)` needs a quarter.
  CardCanvas scaled(double factor) => copyWith(
    width: math.max(2, (width * factor / 2).round() * 2),
    height: math.max(2, (height * factor / 2).round() * 2),
    safeArea: safeArea * factor,
  );

  /// Returns a copy with the given values replaced.
  CardCanvas copyWith({
    int? width,
    int? height,
    EdgeInsets? safeArea,
    double? cardFraction,
    Gradient? gradient,
  }) => CardCanvas(
    width ?? this.width,
    height ?? this.height,
    safeArea: safeArea ?? this.safeArea,
    cardFraction: cardFraction ?? this.cardFraction,
    gradient: gradient ?? this.gradient,
  );

  /// Throws an [ArgumentError] if a size is not positive, [cardFraction] is
  /// not in range, or [safeArea] leaves no room. Called when a recording
  /// starts.
  void validate() {
    if (width < 1 || height < 1) {
      throw ArgumentError(
        'A canvas must be at least 1x1, not ${width}x$height',
      );
    }
    if (!(cardFraction > 0 && cardFraction <= 1)) {
      throw ArgumentError.value(
        cardFraction,
        'cardFraction',
        'must be in 0..1',
      );
    }
    if (!safeArea.isNonNegative || safeArea.deflateSize(size).isEmpty) {
      throw ArgumentError.value(
        safeArea,
        'safeArea',
        'must leave room on a ${width}x$height canvas',
      );
    }
  }

  @override
  bool operator ==(Object other) =>
      other is CardCanvas &&
      other.width == width &&
      other.height == height &&
      other.safeArea == safeArea &&
      other.cardFraction == cardFraction &&
      other.gradient == gradient;

  @override
  int get hashCode =>
      Object.hash(width, height, safeArea, cardFraction, gradient);

  @override
  String toString() => 'CardCanvas(${width}x$height)';
}
