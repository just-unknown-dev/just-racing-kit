import 'dart:math' as math;

import 'package:flutter/painting.dart' show Offset;
import 'package:just_game_engine/just_game_engine.dart';

import '../components/racing_components_2d.dart';
import '../race/race_events.dart';

/// A camera above a top-down race, filming one car into an [OutputCamera]
/// (the engine's main camera, or one of a game's own): it leads the car
/// the way it is going, so more of the road ahead shows the faster it
/// goes, and pulls back at speed. [RaceCamera2DSystem] moves it once per
/// rendered frame, from the car's pose between its last two steps.
///
/// The scene should have no virtual camera of its own, or the camera's
/// brain will move the output camera instead.
final class RaceCamera2D {
  /// A camera writing into [output], filming [target].
  RaceCamera2D(this.output, {this.target});

  /// The camera it moves.
  final OutputCamera output;

  /// The car it films.
  Entity? target;

  /// Its zoom standing still, and how much of it is lost at top speed.
  double zoom = 1, zoomOut = 0.28;

  /// How far ahead it looks: seconds of the car's velocity.
  double lead = 0.45;

  /// The most it leads by, world units.
  double maxLead = 260;

  /// Seconds for it to catch up with where it wants to be.
  double lag = 0.18;

  /// Whether the view turns with the car, so the car always points up the
  /// screen; false keeps north up.
  bool rotateWithCar = false;

  /// How hard it shakes now (decays by itself); hits and respawns add to it.
  double shake = 0;

  final Vector3 _at = Vector3.zero();
  double _zoom = 1, _turn = 0;
  bool _placed = false;

  /// Where it centres the view now.
  Offset get centre => Offset(_at.x, _at.y);

  /// Jumps to its place next frame instead of sliding there: after a
  /// respawn, a change of car.
  void cut() => _placed = false;
}

/// Moves every [RaceCamera2D] in [cameras] once per rendered frame.
class RaceCamera2DSystem extends System implements PerFrame {
  /// Cameras; add them to [cameras].
  RaceCamera2DSystem() {
    priority = SystemPriorities.camera;
  }

  /// The cameras it moves.
  final List<RaceCamera2D> cameras = [];

  @override
  List<Type> get requiredComponents => const [TransformComponent, RaceCar2DComponent];

  EventSubscription? _respawns;
  final math.Random _random = math.Random(11);

  @override
  void onAddedToWorld() {
    _respawns = world.events.on<RaceRespawnEvent>((e) {
      for (final c in cameras) {
        if (identical(c.target, e.car)) c.cut();
      }
    });
  }

  @override
  void onRemovedFromWorld() => _respawns?.cancel();

  @override
  void frame(double deltaTime, double alpha) {
    for (final c in cameras) {
      final target = c.target;
      if (target == null || !target.isAlive) continue;
      final t = target.getComponent<TransformComponent>();
      if (t == null) continue;
      final x = t.prevPosition.x + (t.position.x - t.prevPosition.x) * alpha;
      final y = t.prevPosition.y + (t.position.y - t.prevPosition.y) * alpha;
      final angle = t.prevAngle + (t.angle - t.prevAngle) * alpha;
      final v = target.getComponent<RigidBody2DComponent>()?.linearVelocity ?? Offset.zero;
      final car = target.getComponent<TopDownCar2DComponent>();
      final top = car?.topSpeed ?? 400;
      final speed = v.distance;
      var lx = v.dx * c.lead, ly = v.dy * c.lead;
      final ld = math.sqrt(lx * lx + ly * ly);
      if (ld > c.maxLead) {
        lx *= c.maxLead / ld;
        ly *= c.maxLead / ld;
      }
      final want = c.zoom * (1 - c.zoomOut * (speed / top).clamp(0.0, 1.2));
      final turn = c.rotateWithCar ? -angle - math.pi / 2 : 0.0;
      if (!c._placed) {
        c._at.setValues(x + lx, y + ly, 0);
        c._zoom = want;
        c._turn = turn;
        c._placed = true;
      } else {
        final k = 1 - math.exp(-deltaTime / math.max(0.01, c.lag));
        c._at.x += (x + lx - c._at.x) * k;
        c._at.y += (y + ly - c._at.y) * k;
        c._zoom += (want - c._zoom) * (1 - math.exp(-deltaTime * 1.5));
        var dTurn = turn - c._turn;
        dTurn = (dTurn + math.pi) % (2 * math.pi) - math.pi;
        c._turn += dTurn * (1 - math.exp(-deltaTime * 5));
      }
      var ox = 0.0, oy = 0.0;
      if (c.shake > 0.001) {
        final a = c.shake * 8;
        ox = (_random.nextDouble() * 2 - 1) * a;
        oy = (_random.nextDouble() * 2 - 1) * a;
        c.shake *= math.exp(-deltaTime * 7);
      }
      c.output
        ..position = Offset(c._at.x + ox, c._at.y + oy)
        ..zoom = c._zoom
        ..rotation = c._turn;
    }
  }
}
