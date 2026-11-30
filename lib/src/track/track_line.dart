import 'dart:math' as math;

import 'package:just_game_engine/just_game_engine.dart';

/// Where a point is along a [TrackLine].
final class TrackPlace {
  /// A place at the start, on the line.
  TrackPlace();

  /// How far along the line, metres from the start (0 to the line's
  /// length).
  double distance = 0;

  /// How far to the right of the line (its direction there), metres;
  /// below 0 is to the left.
  double lateral = 0;

  /// The segment it is on: from point [segment] to the next.
  int segment = 0;

  /// The road's half width there, metres.
  double halfWidth = 0;
}

/// A closed racing line: the middle of the road, as points in order round
/// the track (the first is the start/finish line), joined by straight
/// segments. Everything a race measures with it — how far round each car
/// is, how far off the road, which way the road goes ahead, where to put a
/// car back — is answered here, in metres, on the ground plane (engine
/// axes: +Y is down, so heights are ignored and the track lies in X and Z).
final class TrackLine {
  /// A line through [points] (three or more), the road [halfWidths] wide
  /// either side at each (one per point, or one for all).
  TrackLine(List<Vector3> points, {List<double>? halfWidths, double halfWidth = 7})
    : points = [for (final p in points) Vector3.copy(p)],
      halfWidths = List<double>.generate(
        points.length,
        (i) => halfWidths == null || halfWidths.isEmpty
            ? halfWidth
            : halfWidths[i < halfWidths.length ? i : halfWidths.length - 1],
      ) {
    if (points.length < 3) {
      throw ArgumentError.value(points.length, 'points', 'needs three or more');
    }
    final n = points.length;
    _starts = List<double>.filled(n + 1, 0);
    _dirs = List<Vector3>.generate(n, (_) => Vector3.zero());
    _lengths = List<double>.filled(n, 0);
    var total = 0.0;
    for (var i = 0; i < n; i++) {
      final a = this.points[i], b = this.points[(i + 1) % n];
      final dx = b.x - a.x, dz = b.z - a.z;
      final len = math.sqrt(dx * dx + dz * dz);
      _lengths[i] = len;
      _dirs[i].setValues(len > 0 ? dx / len : 0, 0, len > 0 ? dz / len : 1);
      _starts[i] = total;
      total += len;
    }
    _starts[n] = total;
    length = total;
  }

  /// The points, in order round the track; the first is on the start line.
  final List<Vector3> points;

  /// The road's half width at each point, metres.
  final List<double> halfWidths;

  /// How long one lap is, metres.
  late final double length;

  late final List<double> _starts;
  late final List<double> _lengths;
  late final List<Vector3> _dirs;

  /// How many segments (as many as points).
  int get segmentCount => points.length;

  /// Where segment [i] starts, metres along the line.
  double segmentStart(int i) => _starts[i % points.length];

  /// [d] brought into 0 .. [length].
  double wrap(double d) {
    final r = d % length;
    return r < 0 ? r + length : r;
  }

  /// The shortest signed way from [from] to [to] along the line: below 0
  /// is backwards. Never more than half a lap either way.
  double delta(double from, double to) {
    var d = wrap(to) - wrap(from);
    if (d > length / 2) d -= length;
    if (d < -length / 2) d += length;
    return d;
  }

  int _segmentAt(double distance) {
    final d = wrap(distance);
    var lo = 0, hi = points.length - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (_starts[mid] <= d) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return lo;
  }

  /// The point on the line [distance] metres round, into [out] (heights
  /// blended along the segment).
  Vector3 pointAt(double distance, [Vector3? out]) {
    final o = out ?? Vector3.zero();
    final i = _segmentAt(distance);
    final t = _lengths[i] > 0 ? (wrap(distance) - _starts[i]) / _lengths[i] : 0.0;
    final a = points[i], b = points[(i + 1) % points.length];
    o.setValues(
      a.x + (b.x - a.x) * t,
      a.y + (b.y - a.y) * t,
      a.z + (b.z - a.z) * t,
    );
    return o;
  }

  /// The line's direction [distance] metres round (unit, flat), into
  /// [out]. Blended across the corners between segments over [blend]
  /// metres so it turns smoothly.
  Vector3 directionAt(double distance, [Vector3? out, double blend = 6]) {
    final o = out ?? Vector3.zero();
    final i = _segmentAt(distance);
    final into = wrap(distance) - _starts[i];
    final left = _lengths[i] - into;
    final dir = _dirs[i];
    if (blend > 0 && left < blend) {
      final next = _dirs[(i + 1) % points.length];
      final t = 0.5 * (1 - left / blend);
      o.setValues(dir.x + (next.x - dir.x) * t, 0, dir.z + (next.z - dir.z) * t);
    } else if (blend > 0 && into < blend) {
      final prev = _dirs[(i - 1 + points.length) % points.length];
      final t = 0.5 * (1 - into / blend);
      o.setValues(dir.x + (prev.x - dir.x) * t, 0, dir.z + (prev.z - dir.z) * t);
    } else {
      o.setFrom(dir);
    }
    if (o.lengthSquared < 1e-12) o.setFrom(dir);
    o.normalize();
    return o;
  }

  /// The road's half width [distance] metres round.
  double halfWidthAt(double distance) {
    final i = _segmentAt(distance);
    final t = _lengths[i] > 0 ? (wrap(distance) - _starts[i]) / _lengths[i] : 0.0;
    final a = halfWidths[i], b = halfWidths[(i + 1) % points.length];
    return a + (b - a) * t;
  }

  /// How sharply the line turns over the [range] metres after [distance]:
  /// the change of heading in radians per metre (0 on a straight).
  double curvatureAhead(double distance, double range) {
    final a = directionAt(distance, _c1);
    final b = directionAt(distance + range, _c2);
    final dot = (a.x * b.x + a.z * b.z).clamp(-1.0, 1.0);
    return math.acos(dot) / (range <= 0 ? 1 : range);
  }

  /// Which way the line turns over the [range] metres after [distance]:
  /// above 0 to the right, below 0 to the left (radians).
  double turnAhead(double distance, double range) {
    final a = directionAt(distance, _c1);
    final b = directionAt(distance + range, _c2);
    // Right of a direction (x, z) is (z, -x): forward x up, with +Y down.
    // Turning right makes this cross product negative.
    final cross = a.x * b.z - a.z * b.x;
    final dot = a.x * b.x + a.z * b.z;
    return math.atan2(-cross, dot);
  }

  final Vector3 _c1 = Vector3.zero(), _c2 = Vector3.zero();

  /// Where [p] is along the line, into [out]. With [hint] (a segment it
  /// was near last time) only the segments within [window] of it are
  /// tried, so a car on one side of a hairpin is never taken for one on
  /// the other; without, every segment is.
  TrackPlace project(Vector3 p, [TrackPlace? out, int? hint, int window = 6]) {
    final o = out ?? TrackPlace();
    final n = points.length;
    var best = double.infinity;
    var bestI = 0;
    var bestT = 0.0;
    void tryOne(int i) {
      final a = points[i];
      final d = _dirs[i];
      final len = _lengths[i];
      final px = p.x - a.x, pz = p.z - a.z;
      final t = (px * d.x + pz * d.z).clamp(0.0, len);
      final cx = a.x + d.x * t - p.x, cz = a.z + d.z * t - p.z;
      final dist = cx * cx + cz * cz;
      if (dist < best) {
        best = dist;
        bestI = i;
        bestT = t;
      }
    }

    if (hint == null || n <= window * 2 + 1) {
      for (var i = 0; i < n; i++) {
        tryOne(i);
      }
    } else {
      for (var k = -window; k <= window; k++) {
        tryOne(((hint + k) % n + n) % n);
      }
    }
    final a = points[bestI];
    final d = _dirs[bestI];
    // Right of (dx, dz) is (dz, -dx): forward x up, with +Y down.
    final rx = d.z, rz = -d.x;
    o
      ..segment = bestI
      ..distance = _starts[bestI] + bestT
      ..lateral = (p.x - a.x) * rx + (p.z - a.z) * rz
      ..halfWidth = halfWidthAt(_starts[bestI] + bestT);
    return o;
  }

  /// The yaw (about +Y) that turns a car facing -Z to face along the line
  /// [distance] metres round.
  double yawAt(double distance) {
    final d = directionAt(distance, _c1);
    return yawOf(d.x, d.z);
  }

  /// The yaw that turns -Z to face (x, z).
  static double yawOf(double x, double z) => math.atan2(-x, -z);

  /// The point [lateral] metres right of the line, [distance] round, into
  /// [out].
  Vector3 offsetPoint(double distance, double lateral, [Vector3? out]) {
    final o = pointAt(distance, out);
    final d = directionAt(distance, _c1);
    o.x += d.z * lateral;
    o.z -= d.x * lateral;
    return o;
  }
}
