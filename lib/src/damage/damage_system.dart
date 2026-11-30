import 'dart:math' as math;

import 'package:flutter/painting.dart' show Color;
import 'package:just_game_engine/just_game_engine.dart';
import 'package:just_game_engine/just_game_engine_3d.dart';

import '../components/racing_components.dart';
import '../race/race_events.dart';
import '../race/race_system.dart';

/// The loose parts a damaged car sheds, by stage.
final class RacingDebrisModels {
  /// Parts at these paths (the Car Kit's debris by default), scaled by
  /// [scale].
  const RacingDebrisModels({
    this.small = const [
      'assets/models/props/debris-bolt.glb',
      'assets/models/props/debris-nut.glb',
      'assets/models/props/debris-plate-small-a.glb',
      'assets/models/props/debris-plate-small-b.glb',
    ],
    this.medium = const [
      'assets/models/props/debris-bumper.glb',
      'assets/models/props/debris-plate-a.glb',
      'assets/models/props/debris-plate-b.glb',
      'assets/models/props/debris-door.glb',
    ],
    this.large = const [
      'assets/models/props/debris-door-window.glb',
      'assets/models/props/debris-spoiler-a.glb',
      'assets/models/props/debris-spoiler-b.glb',
      'assets/models/props/debris-tire.glb',
      'assets/models/props/debris-drivetrain.glb',
    ],
    this.scale = 1.5,
  });

  /// Bits shed by any knock past the first stage.
  final List<String> small;

  /// Panels shed at the second stage.
  final List<String> medium;

  /// Big parts shed at the third, and when wrecked.
  final List<String> large;

  /// How much every part is scaled.
  final double scale;
}

/// Damage: a car that hits something hard enough loses health — how hard
/// is the change in its speed the hit made — and sheds parts at 70, 40 and
/// 15 health (they fly off and lie where they land). At 0 it is wrecked:
/// its parts burst off and it is put back on the road, mended a little.
/// Fires [CarImpactEvent] for every hit worth a sound and
/// [CarDebrisEvent] when parts come off.
class DamageSystem extends System {
  /// Damage shedding [debris]; [random] throws the parts.
  DamageSystem({this.debris = const RacingDebrisModels(), math.Random? random, this.enabled = true})
    : _random = random ?? math.Random(5) {
    priority = SystemPriorities.gameplay - 2;
  }

  /// The parts.
  final RacingDebrisModels debris;
  final math.Random _random;

  /// Whether cars take damage (false: only impacts are reported).
  bool enabled;

  /// The smallest change of speed that hurts, m/s.
  static const double threshold = 5;

  /// Health lost per m/s past [threshold] (before durability).
  static const double perSpeed = 3.2;

  /// The most debris lying about at once.
  static const int maxDebris = 60;

  @override
  List<Type> get requiredComponents => const [TransformComponent, RaceCar3DComponent, RigidBody3DComponent];

  EventSubscription? _contacts;
  final Map<Entity, double> _wrecked = Map.identity();

  @override
  void onAddedToWorld() => _contacts = world.events.on<CollisionEnter3DEvent>(_onContact);

  @override
  void onRemovedFromWorld() {
    _contacts?.cancel();
    _contacts = null;
  }

  void _onContact(CollisionEnter3DEvent event) {
    _impact(event.entityA, event.entityB, event.point);
    _impact(event.entityB, event.entityA, event.point);
  }

  void _impact(Entity carEntity, Entity other, Vector3 point) {
    final car = carEntity.getComponent<RaceCar3DComponent>();
    final rigid = carEntity.getComponent<RigidBody3DComponent>();
    if (car == null || rigid == null) return;
    // Debris and hazards don't hurt.
    if (other.hasComponent<Debris3DComponent>() || other.hasComponent<RaceHazard3DComponent>()) return;
    final v = rigid.linearVelocity;
    final dx = v.x - car.lastVelocity.x, dy = v.y - car.lastVelocity.y, dz = v.z - car.lastVelocity.z;
    // Landing is not a crash: the up-down part counts for little.
    final strength = math.sqrt(dx * dx + dz * dz + dy * dy * 0.15);
    if (strength < 2.5) return;
    final otherCar = other.hasComponent<RaceCar3DComponent>() ? other : null;
    if (car.impactCooldown <= 0) {
      car.impactCooldown = 0.25;
      car.lastImpact = strength;
      world.events.fire(CarImpactEvent(carEntity, strength, Vector3.copy(point), other: otherCar));
    }
    if (!enabled || car.ghostTime > 0 || strength < threshold) return;
    final race = world.getSystem<RaceSystem>()?.state;
    if (race != null && !race.canDrive) return;
    car.health -= (strength - threshold) * perSpeed / math.max(0.25, car.durability);
    if (_random.nextDouble() < 0.5) _shed(carEntity, debris.small, 1);
    _stages(carEntity, car);
  }

  void _stages(Entity e, RaceCar3DComponent car) {
    const stages = [70.0, 40.0, 15.0];
    while (car.damageStage < stages.length && car.health <= stages[car.damageStage]) {
      car.damageStage++;
      switch (car.damageStage) {
        case 1:
          _shed(e, debris.small, 3);
        case 2:
          _shed(e, debris.medium, 2);
        default:
          _shed(e, debris.large, 1);
          _shed(e, debris.medium, 1);
      }
      world.events.fire(CarDebrisEvent(e));
    }
    if (car.health <= 0 && !_wrecked.containsKey(e)) {
      car.health = 0;
      _wrecked[e] = 1.2;
      _shed(e, debris.large, 2);
      _shed(e, debris.medium, 2);
      _shed(e, debris.small, 4);
      world.events.fire(CarDebrisEvent(e, wrecked: true));
    }
  }

  void _shed(Entity carEntity, List<String> models, int count) {
    if (models.isEmpty) return;
    final have = world.query(const [Debris3DComponent]).length;
    final t = carEntity.getComponent<TransformComponent>()!;
    final v = carEntity.getComponent<RigidBody3DComponent>()!.linearVelocity;
    for (var i = 0; i < count && have + i < maxDebris; i++) {
      final model = models[_random.nextInt(models.length)];
      final out = Vector3(_random.nextDouble() * 2 - 1, 0, _random.nextDouble() * 2 - 1)..normalize();
      final at = Vector3.copy(t.position)
        ..addScaled(out, 1.1)
        ..y -= 0.8;
      final velocity = Vector3.copy(v)
        ..scale(0.55)
        ..addScaled(out, 3 + _random.nextDouble() * 4)
        ..y -= 3 + _random.nextDouble() * 4;
      world.createEntityWithComponents([
        TransformComponent(position: at, scale: Vector3(debris.scale, debris.scale, debris.scale)),
        ModelComponent(model: model),
        Collider3DComponent(size: Vector3(0.35, 0.2, 0.35)),
        RigidBody3DComponent(
          mass: 10,
          friction: 0.7,
          restitution: 0.25,
          initialVelocity: velocity,
          initialAngularVelocity: Vector3(
            _random.nextDouble() * 16 - 8,
            _random.nextDouble() * 16 - 8,
            _random.nextDouble() * 16 - 8,
          ),
        ),
        Debris3DComponent(life: 7 + _random.nextDouble() * 3),
      ], name: 'Debris');
    }
  }

  @override
  void update(double deltaTime) {
    forEach((e) {
      final car = e.getComponent<RaceCar3DComponent>()!;
      car.lastVelocity.setFrom(e.getComponent<RigidBody3DComponent>()!.linearVelocity);
    });
    // Wrecked cars go back on the road, mended a little.
    final race = world.getSystem<RaceSystem>();
    _wrecked.removeWhere((e, left) {
      if (!e.isAlive) return true;
      final now = left - deltaTime;
      if (now > 0) {
        _wrecked[e] = now;
        return false;
      }
      final car = e.getComponent<RaceCar3DComponent>()!;
      car
        ..health = 60
        ..damageStage = 1;
      if (race != null) {
        race.respawn(e);
      } else {
        car.respawnPending = true;
      }
      return true;
    });
    // Old parts go.
    for (final d in world.query(const [Debris3DComponent])) {
      final c = d.getComponent<Debris3DComponent>()!;
      c.life -= deltaTime;
      if (c.life <= 0) world.destroyEntity(d);
    }
  }
}

/// Puffs of smoke, dust and flame: tyre smoke from sliding rear wheels,
/// dust from wheels on the grass, flame behind a turbo, and dark smoke
/// from a car badly hurt. Each puff is a soft sphere that grows, rises and
/// fades.
class PuffSystem extends System implements PerFrame {
  /// Puffs, at most [maxPuffs] at once.
  PuffSystem({this.maxPuffs = 160, math.Random? random}) : _random = random ?? math.Random(3) {
    priority = SystemPriorities.effects;
  }

  /// The most puffs at once.
  final int maxPuffs;
  final math.Random _random;

  @override
  List<Type> get requiredComponents => const [TransformComponent, RaceCar3DComponent, WheeledVehicle3DComponent];

  final Map<Entity, double> _due = Map.identity();
  final Quaternion _q = Quaternion.identity();
  final Vector3 _back = Vector3.zero();
  int _count = 0;

  static const _smoke = Color(0xFFE8E8E8);
  static const _dust = Color(0xFFB89668);
  static const _flame = Color(0xFFFFA43A);
  static const _soot = Color(0xFF3A3A3A);

  @override
  void update(double deltaTime) {
    _count = world.query(const [Puff3DComponent]).length;
    forEach((e) {
      final car = e.getComponent<RaceCar3DComponent>()!;
      final vehicle = e.getComponent<WheeledVehicle3DComponent>()!;
      final due = (_due[e] ?? 0) - deltaTime;
      if (due > 0) {
        _due[e] = due;
        return;
      }
      _due[e] = 0.045;
      final wheels = vehicle.state.wheels;
      final speed = car.speed;
      for (var i = 0; i < wheels.length; i++) {
        final w = wheels[i];
        if (!w.hasContact) continue;
        final sliding = i >= 2 && (w.lateralSlip.abs() > 0.28 || car.driftSide != 0) && speed > 6;
        if (sliding) _puff(w.contactPoint, _smoke, 0.25, 0.9, 5.0, 0.32);
        if (car.offRoad && speed > 5 && _random.nextDouble() < 0.6) {
          _puff(w.contactPoint, _dust, 0.3, 0.9, 4.0, 0.3);
        }
      }
      final t = e.getComponent<TransformComponent>()!;
      if (car.boostTime > 0) {
        t.rotationInto(_q);
        _back.setValues(0, 0, 1);
        _q.rotate(_back);
        final at = Vector3.copy(t.position)
          ..addScaled(_back, 2.0)
          ..y -= 0.4;
        _puff(at, _flame, 0.25, 0.3, 2.0, 0.8, glow: true);
      }
      if (car.health < 35 && _random.nextDouble() < 0.5) {
        final at = Vector3.copy(t.position)..y -= 0.9;
        _puff(at, _soot, 0.3, 1.4, 5.0, 0.4);
      }
    });
  }

  void _puff(Vector3 at, Color color, double size, double life, double grow, double opacity, {bool glow = false}) {
    if (_count >= maxPuffs) return;
    _count++;
    final p = Puff3DComponent(life: life * (0.8 + _random.nextDouble() * 0.4), grow: grow, rise: 0.8)
      ..size0 = size
      ..opacity0 = opacity;
    p.velocity.setValues(_random.nextDouble() - 0.5, -0.4, _random.nextDouble() - 0.5);
    world.createEntityWithComponents([
      TransformComponent(position: Vector3.copy(at)..y -= size * 0.5, scale: Vector3(size, size, size)),
      Sphere3DComponent(
        radius: 1,
        segments: 8,
        rings: 6,
        color: color,
        opacity: opacity,
        unlit: glow,
        emission: glow ? color : const Color(0xFF000000),
        emissionStrength: glow ? 1.5 : 0,
        castShadows: false,
        smooth: false,
      ),
      p,
    ], name: 'Puff');
  }

  @override
  void frame(double deltaTime, double alpha) {
    for (final e in world.query(const [TransformComponent, Puff3DComponent, Sphere3DComponent])) {
      final p = e.getComponent<Puff3DComponent>()!;
      p.age += deltaTime;
      if (p.age >= p.life) {
        world.destroyEntity(e);
        continue;
      }
      final k = p.age / p.life;
      final t = e.getComponent<TransformComponent>()!;
      final s = p.size0 * (1 + (p.grow - 1) * k);
      t.scale.setValues(s, s, s);
      t.position
        ..addScaled(p.velocity, deltaTime)
        ..y -= p.rise * deltaTime;
      // In tenths: puffs that look alike share one material.
      final opacity = (p.opacity0 * (1 - k) * (1 - k) * 10).round() / 10;
      final sphere = e.getComponent<Sphere3DComponent>()!;
      if (sphere.opacity != opacity) sphere.opacity = opacity;
    }
  }
}
