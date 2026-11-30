// The racing line's measures: lengths, places, sides, turns and wrapping.

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:just_game_engine/just_game_engine.dart';
import 'package:just_racing_kit/just_racing_kit.dart';

/// A 100 m square driven anticlockwise seen from above (+Y down): from the
/// origin along -Z, then -X... built so its first leg runs along -Z.
TrackLine _square() => TrackLine([
  Vector3(0, 0, 0),
  Vector3(0, 0, -25),
  Vector3(25, 0, -25),
  Vector3(25, 0, 0),
], halfWidth: 5);

void main() {
  test('its length is the loop\'s, and distances wrap', () {
    final line = _square();
    expect(line.length, closeTo(100, 1e-9));
    expect(line.wrap(130), closeTo(30, 1e-9));
    expect(line.wrap(-10), closeTo(90, 1e-9));
    expect(line.delta(95, 5), closeTo(10, 1e-9), reason: 'across the line');
    expect(line.delta(5, 95), closeTo(-10, 1e-9));
  });

  test('a point projects to its distance and side', () {
    final line = _square();
    // 10 m along the first leg (which runs along -Z), 2 m to its right.
    // A car facing -Z has its right at -X.
    final place = line.project(Vector3(-2, 0, -10));
    expect(place.distance, closeTo(10, 1e-9));
    expect(place.lateral, closeTo(2, 1e-9));
    expect(place.halfWidth, 5);
    final left = line.project(Vector3(3, 0, -10));
    expect(left.lateral, closeTo(-3, 1e-9));
  });

  test('points, directions, yaw and offsets agree', () {
    final line = _square();
    final p = line.pointAt(35);
    expect(p.x, closeTo(10, 1e-9));
    expect(p.z, closeTo(-25, 1e-9));
    final d = line.directionAt(10, null, 0);
    expect(d.z, closeTo(-1, 1e-9));
    expect(line.yawAt(10), closeTo(0, 1e-9), reason: 'a car faces -Z at yaw 0');
    // At yaw 0 a car facing -Z: its right is -X.
    final right = line.offsetPoint(10, 2);
    expect(right.x, closeTo(-2, 1e-9));
    // The second leg runs along +X: a yaw of -90 degrees.
    expect(line.yawAt(35), closeTo(-math.pi / 2, 1e-9));
  });

  test('the turns ahead are seen, and which way they go', () {
    final line = _square();
    expect(line.curvatureAhead(8, 10), closeTo(0, 1e-9));
    expect(line.curvatureAhead(20, 15), greaterThan(0.05));
    // From -Z to +X: with +Y down that is a turn to the right? The car's
    // right at -Z is -X, so turning to +X is a left turn.
    expect(line.turnAhead(20, 15), lessThan(0));
  });

  test('a hint keeps a car on its own side of a hairpin', () {
    // A long thin loop: its two straights 6 m apart.
    final line = TrackLine([
      Vector3(0, 0, 0),
      Vector3(0, 0, -100),
      Vector3(6, 0, -100),
      Vector3(6, 0, 0),
    ]);
    final p = Vector3(3.2, 0, -50); // a little nearer the way back
    expect(line.project(p).segment, 2);
    expect(line.project(p, null, 0, 1).segment, 0, reason: 'near where it was');
  });
}
