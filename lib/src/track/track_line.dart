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

/// The plane a [TrackLine] lies in.
enum TrackPlane {
  /// The ground of a 3-D world: X and Z (+Y is down, so heights are
  /// ignored). A car faces -Z at yaw 0.
  xz,

  /// A 2-D world seen from above: X and Y (+Y down the screen). A car faces
  /// +X at angle 0, and a positive angle turns it clockwise on screen.
  xy,
}

/// A closed racing line: the middle of the road, as points in order round
/// the track (the first is the start/finish line), joined by straight
/// segments. Everything a race measures with it — how far round each car
/// is, how far off the road, which way the road goes ahead, where to put a
/// car back — is answered here, in the world's units (metres in 3-D), on
/// its [plane]: the ground of a 3-D world ([TrackPlane.xz], heights
/// ignored) or a 2-D world ([TrackPlane.xy]). Right is the driver's right
/// in both.
final class TrackLine {
  /// A line through [points] (three or more), the road [halfWidths] wide
  /// either side at each (one per point, or one for all), on [plane].
  TrackLine(
    List<Vector3> points, {
    List<double>? halfWidths,
    double halfWidth = 7,
    this.plane = TrackPlane.xz,
  }) : points = [for (final p in points) Vector3.copy(p)],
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
      final du = b.x - a.x, dv = _v(b) - _v(a);
      final len = math.sqrt(du * du + dv * dv);
      _lengths[i] = len;
      if (len > 0) {
        _setUV(_dirs[i], du / len, dv / len);
      } else {
        _setUV(_dirs[i], 0, _xy ? 0 : 1);
        if (_xy) _dirs[i].x = 1;
      }
      _starts[i] = total;
      total += len;
    }
    _starts[n] = total;
    length = total;
  }

  /// The plane it lies in.
  final TrackPlane plane;

  bool get _xy => plane == TrackPlane.xy;

  // The point's second coordinate on the plane: z on the ground of a 3-D
  // world, y in a 2-D one.
  double _v(Vector3 p) => _xy ? p.y : p.z;

  void _setUV(Vector3 o, double u, double v) => _xy ? o.setValues(u, v, 0) : o.setValues(u, 0, v);

  // Right of a direction (u, v) is side × (v, −u): in 3-D (+Y down, looking
  // along -Z) that is (z, −x); in 2-D (+Y down the screen) (−y, x).
  double get _side => _xy ? -1 : 1;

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

  /// The line's direction [distance] metres round (unit, on its plane),
  /// into [out]. Blended across the corners between segments over [blend]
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
      o.setValues(dir.x + (next.x - dir.x) * t, dir.y + (next.y - dir.y) * t, dir.z + (next.z - dir.z) * t);
    } else if (blend > 0 && into < blend) {
      final prev = _dirs[(i - 1 + points.length) % points.length];
      final t = 0.5 * (1 - into / blend);
      o.setValues(dir.x + (prev.x - dir.x) * t, dir.y + (prev.y - dir.y) * t, dir.z + (prev.z - dir.z) * t);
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
    final dot = a.dot(b).clamp(-1.0, 1.0);
    return math.acos(dot) / (range <= 0 ? 1 : range);
  }

  /// Which way the line turns over the [range] metres after [distance]:
  /// above 0 to the right, below 0 to the left (radians).
  double turnAhead(double distance, double range) {
    final a = directionAt(distance, _c1);
    final b = directionAt(distance + range, _c2);
    // On the ground of a 3-D world (+Y down) turning right makes the cross
    // product of (x, z) negative; on a 2-D screen (+Y down) turning right
    // (clockwise) makes that of (x, y) positive.
    final cross = a.x * _v(b) - _v(a) * b.x;
    final dot = a.dot(b);
    return math.atan2(-_side * cross, dot);
  }

  final Vector3 _c1 = Vector3.zero(), _c2 = Vector3.zero();

  /// Where [p] is along the line, into [out]. With [hint] (a segment it
  /// was near last time) only the segments within [window] of it are
  /// tried, so a car on one side of a hairpin is never taken for one on
  /// the other; without, every segment is.
  TrackPlace project(Vector3 p, [TrackPlace? out, int? hint, int window = 6]) {
    final o = out ?? TrackPlace();
    final n = points.length;
    final pu = p.x, pv = _v(p);
    var best = double.infinity;
    var bestI = 0;
    var bestT = 0.0;
    void tryOne(int i) {
      final a = points[i];
      final d = _dirs[i];
      final len = _lengths[i];
      final du = pu - a.x, dv = pv - _v(a);
      final t = (du * d.x + dv * _v(d)).clamp(0.0, len);
      final cu = a.x + d.x * t - pu, cv = _v(a) + _v(d) * t - pv;
      final dist = cu * cu + cv * cv;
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
    final ru = _side * _v(d), rv = -_side * d.x;
    o
      ..segment = bestI
      ..distance = _starts[bestI] + bestT
      ..lateral = (pu - a.x) * ru + (pv - _v(a)) * rv
      ..halfWidth = halfWidthAt(_starts[bestI] + bestT);
    return o;
  }

  /// The turn that faces a car along the line [distance] metres round: on
  /// [TrackPlane.xz] the yaw (about +Y) that turns a car facing -Z
  /// ([yawOf]); on [TrackPlane.xy] the 2-D angle of a car facing +X
  /// ([angleOf]).
  double yawAt(double distance) {
    final d = directionAt(distance, _c1);
    return _xy ? angleOf(d.x, d.y) : yawOf(d.x, d.z);
  }

  /// The yaw that turns -Z to face (x, z).
  static double yawOf(double x, double z) => math.atan2(-x, -z);

  /// The 2-D angle that turns +X to face (x, y).
  static double angleOf(double x, double y) => math.atan2(y, x);

  /// The point [lateral] metres right of the line, [distance] round, into
  /// [out].
  Vector3 offsetPoint(double distance, double lateral, [Vector3? out]) {
    final o = pointAt(distance, out);
    final d = directionAt(distance, _c1);
    o.x += _side * _v(d) * lateral;
    if (_xy) {
      o.y -= _side * d.x * lateral;
    } else {
      o.z -= _side * d.x * lateral;
    }
    return o;
  }
}
