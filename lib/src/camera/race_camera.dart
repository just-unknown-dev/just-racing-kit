import 'dart:math' as math;

import 'package:flutter/painting.dart' show Offset;
import 'package:just_game_engine/just_game_engine.dart';
import 'package:just_game_engine/just_game_engine_3d.dart';

import '../components/racing_components.dart';
import '../race/race_events.dart';

/// How a [RaceCamera] films its car.
enum RaceCameraMode {
  /// Behind and above, swinging round after it.
  chase,

  /// Further back and higher.
  far,

  /// From the bonnet.
  hood,

  /// Circling it: after the finish, on a menu.
  orbit,

  /// From the trackside cameras ([TrackCamera3DComponent]), cutting from one
  /// to the next as the car passes: replays.
  tv,
}

/// A camera that films one car into an [OutputCamera]: the engine's main
/// camera for player 1, a camera of the game's own for player 2's half of
/// a split screen ([RaceCameraView]). [RaceCameraSystem] moves it once per
/// rendered frame, from the car's pose between its last two steps, so it is
/// smooth at any frame rate.
final class RaceCamera {
  /// A camera writing into [output], filming [target].
  RaceCamera(this.output, {this.target, this.mode = RaceCameraMode.chase});

  /// The camera it moves.
  final OutputCamera output;

  /// The car it films.
  Entity? target;

  /// How it films.
  RaceCameraMode mode;

  /// Its field of view standing still (radians, vertical), and how much
  /// wider it gets at 50 m/s.
  double fieldOfView = 1.05, speedWidening = 0.25;

  /// How far behind and how high a chase camera rides, metres.
  double distance = 6.8, height = 2.3;

  /// Seconds for a chase camera to swing round behind a turning car.
  double swing = 0.16;

  /// How hard it shakes now (decays by itself); hits add to it.
  double shake = 0;

  final Vector3 _eye = Vector3.zero();
  final Vector3 _look = Vector3.zero();
  final Vector3 _heading = Vector3(0, 0, -1);
  bool _placed = false;
  double _orbit = 0;
  double _fov = 1.05;
  Entity? _tvSpot;

  /// Where it looks from and at, after its last move.
  Vector3 get eye => _eye;

  /// See [eye].
  Vector3 get lookAt => _look;

  /// Jumps to its place next frame instead of swinging there: after a
  /// respawn, a change of car or mode.
  void cut() {
    _placed = false;
    _tvSpot = null;
  }
}

/// Moves every [RaceCamera] in [cameras] once per rendered frame, and
/// shakes a camera when its car is hit.
class RaceCameraSystem extends System implements PerFrame {
  /// Cameras; add them to [cameras].
  RaceCameraSystem() {
    priority = SystemPriorities.camera;
  }

  /// The cameras it moves.
  final List<RaceCamera> cameras = [];

  @override
  List<Type> get requiredComponents => const [TransformComponent, RaceCar3DComponent];

  EventSubscription? _impacts, _respawns;
  final Matrix4 _m = Matrix4.identity();
  final Vector3 _pos = Vector3.zero();
  final Vector3 _fwd = Vector3.zero();
  final math.Random _random = math.Random(9);

  @override
  void onAddedToWorld() {
    _impacts = world.events.on<CarImpactEvent>((e) {
      for (final c in cameras) {
        if (identical(c.target, e.car)) c.shake = math.min(1.0, c.shake + e.strength * 0.03);
      }
    });
    _respawns = world.events.on<RaceRespawnEvent>((e) {
      for (final c in cameras) {
        if (identical(c.target, e.car)) c.cut();
      }
    });
  }

  @override
  void onRemovedFromWorld() {
    _impacts?.cancel();
    _respawns?.cancel();
  }

  @override
  void frame(double deltaTime, double alpha) {
    for (final camera in cameras) {
      final target = camera.target;
      if (target == null || !target.isAlive) continue;
      final t = target.getComponent<TransformComponent>();
      if (t == null) continue;
      t.interpolatedToWorldInto(_m, alpha);
      final s = _m.storage;
      _pos.setValues(s[12], s[13], s[14]);
      // Its forward (-Z), scale taken out.
      _fwd.setValues(-s[8], -s[9], -s[10]);
      if (_fwd.lengthSquared < 1e-9) _fwd.setValues(0, 0, -1);
      _fwd.normalize();
      final car = target.getComponent<RaceCar3DComponent>();
      final rigid = target.getComponent<RigidBody3DComponent>();
      _move(camera, deltaTime, car, rigid?.linearVelocity);
    }
  }

  void _move(RaceCamera c, double dt, RaceCar3DComponent? car, Vector3? velocity) {
    final speed = car?.speed ?? 0;
    final flat = Vector3(_fwd.x, 0, _fwd.z);
    if (flat.lengthSquared < 1e-6) flat.setFrom(c._heading);
    flat.normalize();
    // Moving fast and forwards, the camera follows the way it goes as much
    // as the way it points: a slide shows.
    if (velocity != null && speed > 4) {
      final vel = Vector3(velocity.x, 0, velocity.z)..normalize();
      if (vel.dot(flat) > 0) {
        flat
          ..scale(0.6)
          ..addScaled(vel, 0.4)
          ..normalize();
      }
    }
    if (!c._placed) {
      c._heading.setFrom(flat);
      c._orbit = math.atan2(flat.x, flat.z) + math.pi;
    } else {
      final k = 1 - math.exp(-dt / math.max(0.01, c.swing));
      c._heading
        ..scale(1 - k)
        ..addScaled(flat, k);
      if (c._heading.lengthSquared < 1e-6) c._heading.setFrom(flat);
      c._heading.normalize();
    }
    final heading = Vector3.copy(c._heading);
    if (car?.lookBack ?? false) heading.negate();

    var fov = c.fieldOfView + c.speedWidening * (speed / 50).clamp(0.0, 1.2);
    if ((car?.boostTime ?? 0) > 0) fov += 0.12;
    switch (c.mode) {
      case RaceCameraMode.chase:
      case RaceCameraMode.far:
        final far = c.mode == RaceCameraMode.far;
        final back = (far ? c.distance * 1.5 : c.distance) + speed * 0.04;
        final up = far ? c.height * 1.7 : c.height;
        c._eye
          ..setFrom(_pos)
          ..addScaled(heading, -back)
          ..y -= up;
        c._look
          ..setFrom(_pos)
          ..addScaled(heading, 4)
          ..y -= 1.0;
      case RaceCameraMode.hood:
        c._eye
          ..setFrom(_pos)
          ..addScaled(_fwd, (car?.lookBack ?? false) ? -1.6 : 0.4)
          ..y -= 1.35;
        c._look
          ..setFrom(c._eye)
          ..addScaled(heading, 20)
          ..y += 0.8;
      case RaceCameraMode.orbit:
        c._orbit += dt * 0.35;
        c._eye.setValues(
          _pos.x + math.sin(c._orbit) * 8.5,
          _pos.y - 3.2,
          _pos.z + math.cos(c._orbit) * 8.5,
        );
        c._look
          ..setFrom(_pos)
          ..y -= 0.8;
      case RaceCameraMode.tv:
        _tv(c);
        final d = c._eye.distanceTo(_pos);
        fov = (2 * math.atan(7 / math.max(d, 1))).clamp(0.22, 0.9);
    }
    // Shake.
    if (c.shake > 0.001) {
      final a = c.shake * 0.35;
      c._eye.x += (_random.nextDouble() * 2 - 1) * a;
      c._eye.y += (_random.nextDouble() * 2 - 1) * a;
      c.shake *= math.exp(-dt * 6);
    }
    c._fov = c._placed ? c._fov + (fov - c._fov) * (1 - math.exp(-dt * 4)) : fov;
    c._placed = true;
    _write(c);
  }

  /// Picks the trackside camera to film from: the one filming now while
  /// the car is still in its range and in front of it, else the nearest.
  void _tv(RaceCamera c) {
    Entity? best;
    var bestD = double.infinity;
    final spot = c._tvSpot;
    if (spot != null && spot.isAlive) {
      final p = spot.getComponent<TransformComponent>()!.position;
      final range = spot.getComponent<TrackCamera3DComponent>()!.range;
      if (p.distanceTo(_pos) < range) best = spot;
    }
    if (best == null) {
      for (final e in world.query(const [TransformComponent, TrackCamera3DComponent])) {
        final p = e.getComponent<TransformComponent>()!.position;
        final d = p.distanceTo(_pos);
        if (d < bestD) {
          bestD = d;
          best = e;
        }
      }
    }
    if (best == null) {
      c.mode = RaceCameraMode.far;
      return;
    }
    c._tvSpot = best;
    c._eye.setFrom(best.getComponent<TransformComponent>()!.position);
    c._look
      ..setFrom(_pos)
      ..y -= 0.8;
  }

  void _write(RaceCamera c) {
    final o = c.output;
    final dx = c._look.x - c._eye.x, dy = c._look.y - c._eye.y, dz = c._look.z - c._eye.z;
    final flat = math.sqrt(dx * dx + dz * dz);
    o
      ..position = Offset(c._eye.x, c._eye.y)
      ..z = c._eye.z
      ..pitch = -math.atan2(dy, flat)
      ..yaw = math.atan2(dx, dz)
      ..rotation = 0
      ..lens = CameraLens.perspective(fieldOfView: c._fov, near: 0.3, far: 1500);
  }
}
