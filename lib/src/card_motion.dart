import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// Where a card points at one moment of a recording.
@immutable
class CardPose {
  /// Creates a pose.
  const CardPose({this.tilt = Offset.zero, this.spin = 0});

  /// Tilt, each component from -1 to 1 (see `TiltShineController.setTilt`).
  final Offset tilt;

  /// Spin in degrees, added to the card's spin when recording starts.
  final double spin;

  @override
  bool operator ==(Object other) =>
      other is CardPose && other.tilt == tilt && other.spin == spin;

  @override
  int get hashCode => Object.hash(tilt, spin);

  @override
  String toString() => 'CardPose(tilt: $tilt, spin: $spin)';
}

/// A movement for a card to perform while it is recorded.
///
/// [poseAt] receives `t` from 0 (inclusive) to 1 (exclusive). Presets loop
/// seamlessly: the pose at `t = 1` equals the pose at `t = 0`.
@immutable
class CardMotion {
  /// Creates a custom motion.
  const CardMotion(this.poseAt);

  /// Rocks the card left and right.
  factory CardMotion.sway({double amplitude = 0.8}) => CardMotion(
    (t) => CardPose(tilt: Offset(math.sin(2 * math.pi * t) * amplitude, 0)),
  );

  /// Moves the light around the card in a circle, so reflections sweep
  /// across every edge.
  factory CardMotion.orbit({double radius = 0.75}) => CardMotion((t) {
    final a = 2 * math.pi * t;
    return CardPose(tilt: Offset(math.cos(a) * radius, math.sin(a) * radius));
  });

  /// Spins the card around its vertical axis, showing the back face if it
  /// has one. [turns] full rotations over the recording.
  factory CardMotion.spin({double turns = 1, double tilt = 0}) => CardMotion(
    (t) => CardPose(tilt: Offset(0, -tilt), spin: 360 * turns * t),
  );

  /// Tilts toward the viewer and back, like a gentle nod.
  factory CardMotion.nod({double amplitude = 0.7}) => CardMotion(
    (t) => CardPose(tilt: Offset(0, math.sin(2 * math.pi * t) * amplitude)),
  );

  /// Drops back and settles in [bounces] shrinking bounces, as if the card
  /// was tapped on its top edge.
  factory CardMotion.bounce({double amplitude = 0.9, int bounces = 3}) {
    if (bounces < 1) {
      throw ArgumentError.value(bounces, 'bounces', 'must be at least 1');
    }
    return CardMotion((t) {
      // Each bounce is a half sine, always to the same side; the squared
      // fade reaches 0 at the end, where the loop starts again.
      final fade = (1 - t) * (1 - t);
      final y = math.sin(math.pi * bounces * t).abs() * fade;
      return CardPose(tilt: Offset(0, -y * amplitude));
    });
  }

  /// Drifts slowly in a figure of eight, as if the card hung in the air.
  factory CardMotion.float({double amplitude = 0.45}) => CardMotion((t) {
    final a = 2 * math.pi * t;
    return CardPose(
      tilt: Offset(math.sin(a) * amplitude, math.sin(2 * a) * amplitude * 0.6),
    );
  });

  /// Swings left and right like a shop sign, up to [degrees] of spin each
  /// way, leaning into the swing.
  factory CardMotion.swing({double degrees = 40, double lean = 0.3}) =>
      CardMotion((t) {
        final a = 2 * math.pi * t;
        return CardPose(
          // The lean is largest where the swing is fastest.
          tilt: Offset(math.cos(a) * lean - lean, 0),
          spin: math.sin(a) * degrees,
        );
      });

  /// Returns the pose at `t`, from 0 to 1.
  final CardPose Function(double t) poseAt;
}
