import 'dart:math' as math;

import 'package:just_game_engine/just_game_engine.dart';
import 'package:just_game_engine/just_game_engine_3d.dart';

import '../components/racing_components.dart';
import '../track/track_line.dart';
import 'race_events.dart';

/// Where a race is.
enum RacePhase {
  /// Cars on the grid, no countdown yet.
  grid,

  /// The lights: 3, 2, 1.
  countdown,

  /// Racing.
  racing,

  /// Every player is home: results.
  finished,
}

/// The race as a HUD and the other systems see it.
final class RaceState {
  /// Where the race is.
  RacePhase phase = RacePhase.grid;

  /// Seconds of countdown left (while [RacePhase.countdown]).
  double countdown = 0;

  /// Seconds since the start.
  double clock = 0;

  /// Laps in the race.
  int laps = 3;

  /// The track's name.
  String trackName = '';

  /// The racing line; null until the track's waypoints are in.
  TrackLine? line;

  /// The track's settings (null with no `RaceTrack3DComponent`).
  RaceTrack3DComponent? track;

  /// The cars in race order: the leader first.
  final List<Entity> standings = [];

  /// Whether cars may drive.
  bool get canDrive => phase == RacePhase.racing || phase == RacePhase.finished;

  /// The leader's lap.
  int get leaderLap => standings.isEmpty
      ? 0
      : standings.first.getComponent<RaceCar3DComponent>()?.lap ?? 0;
}

/// Runs the race: the grid, the countdown, every car's progress round the
/// racing line, its laps and their times, the standings, who drives the
/// wrong way or off the road, putting cars back on the road (stuck, upside
/// down, fallen off, or asked), and the finish. Fires [RaceEvent]s on the
/// world's bus.
///
/// It runs after physics ([SystemPriorities.gameplay]), on what the step
/// left. The racing line is the scene's [RaceWaypoint3DComponent]s in
/// order; the track's [RaceTrack3DComponent] says the laps.
class RaceSystem extends System implements OriginShiftListener {
  /// A race whose countdown lasts [countdownSeconds] and starts by itself
  /// once the grid is filled ([autoStart]).
  RaceSystem({this.countdownSeconds = 3, this.autoStart = true, this.finishGrace = 0})
    : super() {
    priority = SystemPriorities.gameplay;
  }

  /// How long the countdown is, s.
  final double countdownSeconds;

  /// Whether the countdown starts by itself.
  bool autoStart;

  /// Seconds after every player is home before results ([RacePhase.finished]).
  final double finishGrace;

  /// The race.
  final RaceState state = RaceState();

  @override
  List<Type> get requiredComponents => const [TransformComponent, RaceCar3DComponent];

  int _waypointsVersion = -1;
  bool _gridPlaced = false;
  int _lastCount = -1;
  double _overIn = -1;
  final TrackPlace _place = TrackPlace();
  final Vector3 _v = Vector3.zero();
  final Vector3 _dir = Vector3.zero();
  final Quaternion _q = Quaternion.identity();
  final Map<Entity, double> _wrongWayTime = {};

  /// Starts the countdown now (with [autoStart] off).
  void startCountdown() {
    if (state.phase != RacePhase.grid) return;
    state
      ..phase = RacePhase.countdown
      ..countdown = countdownSeconds;
    _lastCount = -1;
  }

  /// Ends the race now: every car not home is placed where it is.
  void callRace() {
    if (state.phase == RacePhase.finished) return;
    _finishRemaining();
    state.phase = RacePhase.finished;
    world.events.fire(RaceOverEvent());
  }

  /// Puts every car back on the grid and the race back before the
  /// countdown.
  void restart() {
    _gridPlaced = false;
    state
      ..phase = RacePhase.grid
      ..clock = 0
      ..countdown = 0;
    _overIn = -1;
    forEach((e) {
      final car = e.getComponent<RaceCar3DComponent>()!;
      car
        ..lap = 0
        ..progress = 0
        ..finished = false
        ..finishTime = 0
        ..bestLap = 0
        ..lastLap = 0
        ..lapStart = 0
        ..place = 0
        ..health = 100
        ..damageStage = 0
        ..item = RaceItem.none
        ..roulette = 0
        ..boostTime = 0
        ..spinTime = 0
        ..shieldTime = 0
        ..lapTimes.clear();
      _initialised.remove(e);
    });
  }

  final Set<Entity> _initialised = Set.identity();

  @override
  void update(double deltaTime) {
    _refreshLine();
    final line = state.line;
    if (line == null) return;
    if (!_gridPlaced) _placeGrid(line);

    switch (state.phase) {
      case RacePhase.grid:
        if (autoStart) startCountdown();
      case RacePhase.countdown:
        state.countdown -= deltaTime;
        final n = state.countdown.ceil();
        if (n != _lastCount && n > 0) {
          _lastCount = n;
          world.events.fire(RaceCountdownEvent(n));
        }
        if (state.countdown <= 0) {
          state
            ..phase = RacePhase.racing
            ..countdown = 0
            ..clock = 0;
          forEach((e) => e.getComponent<RaceCar3DComponent>()!.lapStart = 0);
          world.events.fire(RaceStartEvent());
        }
      case RacePhase.racing:
        state.clock += deltaTime;
      case RacePhase.finished:
        state.clock += deltaTime;
    }

    forEach((e) => _follow(e, line, deltaTime));
    _rank();

    if (state.phase == RacePhase.racing) {
      final humans = entities
          .where((e) => e.getComponent<RaceCar3DComponent>()!.driver == RaceDriverKind.human)
          .toList();
      final pool = humans.isEmpty ? entities.toList() : humans;
      final allHome = pool.isNotEmpty &&
          pool.every((e) => e.getComponent<RaceCar3DComponent>()!.finished);
      if (allHome) {
        if (_overIn < 0) _overIn = finishGrace;
        _overIn -= deltaTime;
        if (_overIn <= 0) callRace();
      }
    }
  }

  @override
  void onAddedToWorld() => world.floatingOrigin.addListener(this);

  @override
  void onRemovedFromWorld() => world.floatingOrigin.removeListener(this);

  /// The world moved back by [by]: the track's line with it (made again
  /// from the waypoints, which moved), the cars left where they are on it.
  @override
  void onOriginShift(Vector3 by) {
    final initialised = Set.of(_initialised);
    _waypointsVersion = -1;
    _refreshLine();
    _initialised
      ..clear()
      ..addAll(initialised);
  }

  void _refreshLine() {
    final version = world.queryVersion(const [TransformComponent, RaceWaypoint3DComponent]);
    if (version == _waypointsVersion && state.line != null) return;
    _waypointsVersion = version;
    final points = <(int, Vector3, double)>[];
    for (final e in world.query([TransformComponent, RaceWaypoint3DComponent])) {
      final w = e.getComponent<RaceWaypoint3DComponent>()!;
      points.add((w.order, Vector3.copy(e.getComponent<TransformComponent>()!.position), w.halfWidth));
    }
    RaceTrack3DComponent? track;
    for (final e in world.query([RaceTrack3DComponent])) {
      track = e.getComponent<RaceTrack3DComponent>();
      break;
    }
    state.track = track;
    state.laps = track?.laps ?? 3;
    state.trackName = track?.trackName ?? '';
    if (points.length < 3) {
      state.line = null;
      return;
    }
    points.sort((a, b) => a.$1.compareTo(b.$1));
    final half = track?.halfWidth ?? 7;
    state.line = TrackLine(
      [for (final p in points) p.$2],
      halfWidths: [for (final p in points) p.$3 > 0 ? p.$3 : half],
    );
    _initialised.clear();
  }

  /// Puts each car with a grid place on its slot.
  void _placeGrid(TrackLine line) {
    _gridPlaced = true;
    final slots = <int, TransformComponent>{};
    for (final e in world.query([TransformComponent, RaceGridSlot3DComponent])) {
      slots[e.getComponent<RaceGridSlot3DComponent>()!.slot] = e.getComponent<TransformComponent>()!;
    }
    forEach((e) {
      final car = e.getComponent<RaceCar3DComponent>()!;
      final slot = slots[car.grid];
      if (car.grid < 0 || slot == null) return;
      final t = e.getComponent<TransformComponent>()!;
      t.position.setFrom(slot.position);
      slot.rotationInto(_q);
      t.setRotation(_q);
      _stop(e);
    });
  }

  void _stop(Entity e) {
    final rigid = e.getComponent<RigidBody3DComponent>();
    if (rigid != null) {
      rigid
        ..pendingVelocity = Vector3.zero()
        ..pendingAngularVelocity = Vector3.zero()
        ..wakeUp();
    }
    e.getComponent<WheeledVehicle3DComponent>()?.reset();
  }

  void _follow(Entity e, TrackLine line, double dt) {
    final car = e.getComponent<RaceCar3DComponent>()!;
    final t = e.getComponent<TransformComponent>()!;
    final rigid = e.getComponent<RigidBody3DComponent>();
    final vehicle = e.getComponent<WheeledVehicle3DComponent>();
    final velocity = rigid?.linearVelocity ?? (_v..setZero());
    car.speed = math.sqrt(velocity.x * velocity.x + velocity.z * velocity.z);
    car.airborne = vehicle != null && vehicle.vehicle != 0 && vehicle.wheelsOnGround == 0;

    final first = !_initialised.contains(e);
    line.project(t.position, _place, first ? null : car.segment);
    final s = _place.distance;
    if (first) {
      _initialised.add(e);
      car.progress = s > line.length / 2 ? s - line.length : s;
    } else {
      final d = line.delta(car.trackDistance, s);
      // A jump of more than a few car lengths in one step is a projection
      // onto another part of the track, not driving: ignored.
      if (d.abs() < 40) car.progress += d;
    }
    car
      ..trackDistance = s
      ..lateral = _place.lateral
      ..segment = _place.segment
      ..offRoad = _place.lateral.abs() > _place.halfWidth + 0.6;

    // Laps: crossing the line forwards into a lap not yet reached.
    final lap = car.progress < 0 ? 0 : (car.progress / line.length).floor() + 1;
    if (lap > car.lap && state.phase == RacePhase.racing && !car.finished) {
      if (car.lap >= 1) {
        final time = state.clock - car.lapStart;
        car.lapTimes.add(time);
        car.lastLap = time;
        final best = car.bestLap == 0 || time < car.bestLap;
        if (best) car.bestLap = time;
        final done = car.lap >= state.laps;
        world.events.fire(RaceLapEvent(e, car.lap, time,
            best: best, finalLap: !done && lap == state.laps));
        if (done) {
          car
            ..finished = true
            ..finishTime = state.clock;
          final place = _finishedCount() ;
          car.place = place;
          world.events.fire(RaceFinishEvent(e, place, state.clock));
        }
      }
      car
        ..lap = lap
        ..lapStart = state.clock;
    } else if (lap > car.lap && state.phase != RacePhase.racing) {
      // Before the start: rolling over the line on the grid counts nothing.
      car.lap = math.max(car.lap, 0);
    }

    // The wrong way: moving against the line for a while.
    line.directionAt(s, _dir);
    final along = velocity.x * _dir.x + velocity.z * _dir.z;
    var wrongFor = _wrongWayTime[e] ?? 0;
    wrongFor = along < -2.5 ? wrongFor + dt : math.max(0, wrongFor - dt * 2);
    _wrongWayTime[e] = wrongFor;
    final wrong = wrongFor > 1.2;
    if (wrong != car.wrongWay) {
      car.wrongWay = wrong;
      world.events.fire(RaceWrongWayEvent(e, wrongWay: wrong));
    }

    // Put back on the road: asked, upside down, stuck, fallen, or lost.
    if (car.ghostTime > 0) car.ghostTime = math.max(0, car.ghostTime - dt);
    t.rotationInto(_q);
    final up = Vector3(0, -1, 0);
    _q.rotate(up);
    final upright = -up.y; // 1 upright, -1 upside down (+Y is down).
    car.flippedTime = upright < 0.35 ? car.flippedTime + dt : 0;
    final pushing = car.throttle.abs() > 0.4 && car.speed < 1.2;
    car.stuckTime = state.canDrive && pushing && !car.finished ? car.stuckTime + dt : 0;
    final fell = t.position.y > (state.track?.killHeight ?? 30);
    final lost = _place.lateral.abs() > _place.halfWidth + 30;
    final stuckLimit = car.driver == RaceDriverKind.ai ? 3.0 : 5.0;
    // Going nowhere: rocking against a wall, backing out and in again.
    var nowhere = false;
    if (state.phase == RacePhase.racing && !car.finished) {
      if (car.progress > car.progressMark + 5) {
        car
          ..progressMark = car.progress
          ..progressMarkTime = state.clock;
      } else if (state.clock - car.progressMarkTime > (car.driver == RaceDriverKind.human ? 12 : 6)) {
        nowhere = true;
      }
    } else {
      car
        ..progressMark = car.progress
        ..progressMarkTime = state.clock;
    }
    if (car.respawnPending ||
        car.flippedTime > 2.2 ||
        car.stuckTime > stuckLimit ||
        nowhere ||
        fell ||
        lost) {
      respawn(e);
    }
  }

  int _finishedCount() {
    var n = 0;
    forEach((e) {
      if (e.getComponent<RaceCar3DComponent>()!.finished) n++;
    });
    return n;
  }

  /// Puts [car] back on the road a little behind where it is, in the
  /// middle (or beside a car already there), facing the right way, still.
  void respawn(Entity car) {
    final line = state.line;
    final c = car.getComponent<RaceCar3DComponent>();
    final t = car.getComponent<TransformComponent>();
    if (line == null || c == null || t == null) return;
    final s = line.wrap(c.trackDistance - 4);
    final place = Vector3.zero();
    var lateral = 0.0;
    for (final offset in const [0.0, -3.5, 3.5, -6.0, 6.0]) {
      lateral = offset;
      line.offsetPoint(s, lateral, place);
      var clear = true;
      forEach((other) {
        if (identical(other, car)) return;
        final p = other.getComponent<TransformComponent>()!.position;
        final dx = p.x - place.x, dz = p.z - place.z;
        if (dx * dx + dz * dz < 9) clear = false;
      });
      if (clear) break;
    }
    t.position.setValues(place.x, place.y - 0.6, place.z);
    _q.setAxisAngle(0, 1, 0, line.yawAt(s));
    t.setRotation(_q);
    _stop(car);
    c
      ..respawnPending = false
      ..flippedTime = 0
      ..stuckTime = 0
      ..spinTime = 0
      ..ghostTime = 2
      ..trackDistance = s
      ..progress = c.progress + line.delta(c.trackDistance, s);
    c
      ..progressMark = c.progress
      ..progressMarkTime = state.clock;
    world.events.fire(RaceRespawnEvent(car));
  }

  final List<int> _oldPlaces = [];

  void _rank() {
    final list = state.standings
      ..clear()
      ..addAll(entities);
    list.sort((a, b) {
      final ca = a.getComponent<RaceCar3DComponent>()!;
      final cb = b.getComponent<RaceCar3DComponent>()!;
      if (ca.finished != cb.finished) return ca.finished ? -1 : 1;
      if (ca.finished) return ca.finishTime.compareTo(cb.finishTime);
      return cb.progress.compareTo(ca.progress);
    });
    _oldPlaces.clear();
    for (var i = 0; i < list.length; i++) {
      final car = list[i].getComponent<RaceCar3DComponent>()!;
      final old = car.place;
      final now = i + 1;
      if (car.finished) continue;
      car.place = now;
      if (old != 0 && old != now && state.phase == RacePhase.racing) {
        world.events.fire(RacePlaceEvent(list[i], old, now));
      }
    }
  }

  /// Gives every car not home a finish time from how far it has left at
  /// the pace it has kept, and a place after those home.
  void _finishRemaining() {
    final line = state.line;
    if (line == null) return;
    final total = line.length * state.laps;
    final left = <(Entity, double)>[];
    forEach((e) {
      final car = e.getComponent<RaceCar3DComponent>()!;
      if (car.finished) return;
      final remaining = math.max(0.0, total - car.progress);
      final pace = state.clock > 1 && car.progress > 0
          ? math.max(8.0, car.progress / state.clock)
          : 20.0;
      left.add((e, state.clock + remaining / pace));
    });
    left.sort((a, b) => a.$2.compareTo(b.$2));
    var place = _finishedCount();
    for (final (e, time) in left) {
      final car = e.getComponent<RaceCar3DComponent>()!;
      car
        ..finished = true
        ..finishTime = time
        ..place = ++place;
    }
    _rank();
  }
}
