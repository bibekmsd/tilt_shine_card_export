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

  /// Returns the pose at `t`, from 0 to 1.
  final CardPose Function(double t) poseAt;
}
