import 'dart:math' as math;

import 'package:flutter/painting.dart' show Color;
import 'package:just_game_engine/just_game_engine.dart';
import 'package:just_game_engine/just_game_engine_3d.dart';

import '../components/racing_components.dart';
import '../race/race_events.dart';
import '../race/race_system.dart';

/// The models items are drawn with.
final class RacingItemModels {
  /// Models at these paths.
  const RacingItemModels({
    this.cone = 'assets/models/props/cone.glb',
    this.tire = 'assets/models/props/debris-tire.glb',
    this.scale = 1.5,
  });

  /// A traffic cone standing on its origin.
  final String cone;

  /// A tyre, about its origin, its axle along X.
  final String tire;

  /// How much both are scaled.
  final double scale;
}

/// The kart cup's items: boxes that give one (spinning while they are
/// there), the roulette that picks it — leaders get defence, the back of
/// the pack speed — and using it: turbos, a triple turbo, cones dropped
/// behind, tyres bowled ahead, a shield. Hazards spin out whoever they
/// hit, unless a shield takes it. Boost pads fire a turbo.
class ItemSystem extends System {
  /// Items drawn with [models]; [random] picks them.
  ItemSystem({this.models = const RacingItemModels(), math.Random? random})
    : _random = random ?? math.Random(11) {
    priority = SystemPriorities.gameplay - 1;
  }

  /// The models.
  final RacingItemModels models;
  final math.Random _random;

  /// Seconds the roulette spins.
  static const double rouletteSeconds = 1.3;

  @override
  List<Type> get requiredComponents => const [TransformComponent, RaceCar3DComponent];

  EventSubscription? _sensors, _contacts;
  final Map<Entity, Entity> _shields = Map.identity();
  final Quaternion _q = Quaternion.identity();
  final Vector3 _fwd = Vector3.zero();

  @override
  void onAddedToWorld() {
    _sensors = world.events.on<SensorEnter3DEvent>(_onSensor);
    _contacts = world.events.on<CollisionEnter3DEvent>(_onContact);
  }

  @override
  void onRemovedFromWorld() {
    _sensors?.cancel();
    _contacts?.cancel();
    _sensors = _contacts = null;
  }

  void _onSensor(SensorEnter3DEvent event) {
    final car = event.other.getComponent<RaceCar3DComponent>();
    if (car == null) return;
    final box = event.sensor.getComponent<ItemBox3DComponent>();
    if (box != null) {
      _takeBox(event.sensor, box, event.other, car);
      return;
    }
    final pad = event.sensor.getComponent<BoostPad3DComponent>();
    if (pad != null) {
      car.boostTime = math.max(car.boostTime, pad.duration);
      world.events.fire(CarBoostEvent(event.other, pad.duration));
      return;
    }
    final hazard = event.sensor.getComponent<RaceHazard3DComponent>();
    if (hazard != null) _hit(event.sensor, hazard, event.other, car);
  }

  void _onContact(CollisionEnter3DEvent event) {
    for (final (a, b) in [(event.entityA, event.entityB), (event.entityB, event.entityA)]) {
      final hazard = a.getComponent<RaceHazard3DComponent>();
      final car = b.getComponent<RaceCar3DComponent>();
      if (hazard != null && car != null) {
        _hit(a, hazard, b, car);
        return;
      }
    }
  }

  void _takeBox(Entity boxEntity, ItemBox3DComponent box, Entity carEntity, RaceCar3DComponent car) {
    if (box.hiddenFor > 0 || !car.usesItems) return;
    box.hiddenFor = box.respawnTime;
    _show(boxEntity, false);
    if (car.item != RaceItem.none || car.roulette > 0) return;
    car.roulette = rouletteSeconds;
    world.events.fire(ItemBoxEvent(carEntity));
  }

  void _hit(Entity hazardEntity, RaceHazard3DComponent hazard, Entity carEntity, RaceCar3DComponent car) {
    if (!hazardEntity.isAlive) return;
    // Its own driver passes it for a moment after dropping it.
    if (hazard.owner == carEntity.id.hashCode && hazard.age < 1.0) return;
    if (car.ghostTime > 0) return;
    world.destroyEntity(hazardEntity);
    spinOut(carEntity);
  }

  /// Spins [carEntity] out, unless its shield takes the hit.
  void spinOut(Entity carEntity) {
    final car = carEntity.getComponent<RaceCar3DComponent>();
    if (car == null) return;
    if (car.shieldTime > 0) {
      car.shieldTime = 0;
      world.events.fire(CarSpinEvent(carEntity, blocked: true));
      return;
    }
    car
      ..spinTime = 1.2
      ..boostTime = 0
      ..driftCharge = 0
      ..driftSide = 0;
    world.events.fire(CarSpinEvent(carEntity));
  }

  void _show(Entity e, bool visible) {
    e.getComponent<ModelComponent>()?.visible = visible;
    final shape = e.getComponent<Primitive3DComponent>();
    if (shape != null) shape.visible = visible;
  }

  @override
  void update(double deltaTime) {
    final race = world.getSystem<RaceSystem>()?.state;
    // Boxes: spin, bob, and come back.
    for (final e in world.query(const [TransformComponent, ItemBox3DComponent])) {
      final box = e.getComponent<ItemBox3DComponent>()!;
      final t = e.getComponent<TransformComponent>()!;
      box.spin += deltaTime * 1.6;
      _q.setEuler(0.4, box.spin, 0.3);
      t.setRotation(_q);
      if (box.hiddenFor > 0) {
        box.hiddenFor -= deltaTime;
        if (box.hiddenFor <= 0) {
          box.hiddenFor = 0;
          _show(e, true);
        }
      }
    }
    // Hazards age and go.
    for (final e in world.query(const [RaceHazard3DComponent])) {
      final h = e.getComponent<RaceHazard3DComponent>()!;
      h.age += deltaTime;
      if (h.age >= h.life) world.destroyEntity(e);
    }

    final count = entities.length;
    forEach((e) {
      final car = e.getComponent<RaceCar3DComponent>()!;
      if (car.roulette > 0) {
        car.roulette -= deltaTime;
        if (car.roulette <= 0) {
          car
            ..roulette = 0
            ..item = _pick(car.place, count);
          if (car.item == RaceItem.tripleTurbo) car.boostShots = 3;
          world.events.fire(ItemReadyEvent(e, car.item));
        }
      }
      if (car.useItemPending) {
        car.useItemPending = false;
        if ((race?.canDrive ?? true) && car.roulette <= 0 && car.item != RaceItem.none) _use(e, car);
      }
      _keepShield(e, car);
    });
    _shields.removeWhere((car, shield) {
      if (car.isAlive) return false;
      if (shield.isAlive) world.destroyEntity(shield);
      return true;
    });
  }

  RaceItem _pick(int place, int count) {
    final f = count <= 1 ? 0.5 : ((place - 1) / (count - 1)).clamp(0.0, 1.0);
    final weights = <RaceItem, double>{
      RaceItem.turbo: 0.25 + 0.15 * f,
      RaceItem.tripleTurbo: 0.04 + 0.26 * f,
      RaceItem.cone: 0.30 - 0.22 * f,
      RaceItem.tire: 0.20,
      RaceItem.shield: 0.21 - 0.12 * f,
    };
    var roll = _random.nextDouble() * weights.values.fold(0.0, (a, b) => a + b);
    for (final entry in weights.entries) {
      roll -= entry.value;
      if (roll <= 0) return entry.key;
    }
    return RaceItem.turbo;
  }

  void _use(Entity e, RaceCar3DComponent car) {
    final item = car.item;
    final t = e.getComponent<TransformComponent>()!;
    t.rotationInto(_q);
    _fwd.setValues(0, 0, -1);
    _q.rotate(_fwd);
    switch (item) {
      case RaceItem.turbo:
        car
          ..boostTime = math.max(car.boostTime, 1.4)
          ..item = RaceItem.none;
        world.events.fire(CarBoostEvent(e, 1.4));
      case RaceItem.tripleTurbo:
        car
          ..boostTime = math.max(car.boostTime, 1.2)
          ..boostShots -= 1;
        if (car.boostShots <= 0) car.item = RaceItem.none;
        world.events.fire(CarBoostEvent(e, 1.2));
      case RaceItem.cone:
        car.item = RaceItem.none;
        final at = Vector3.copy(t.position)..addScaled(_fwd, -3.2);
        at.y = t.position.y + 0.4;
        world.createEntityWithComponents([
          TransformComponent(position: at, scale: Vector3(models.scale, models.scale, models.scale)),
          ModelComponent(model: models.cone),
          Collider3DComponent(size: Vector3(0.5, 0.7, 0.5), offset: Vector3(0, -0.35, 0)),
          RigidBody3DComponent(bodyType: Body3DType.static, isSensor: true),
          RaceHazard3DComponent(kind: RaceHazardKind.cone, owner: e.id.hashCode, life: 40),
        ], name: 'Cone');
      case RaceItem.tire:
        car.item = RaceItem.none;
        final at = Vector3.copy(t.position)..addScaled(_fwd, 3.6);
        at.y = t.position.y - 0.2;
        final v = e.getComponent<RigidBody3DComponent>()?.linearVelocity ?? Vector3.zero();
        final launch = Vector3.copy(_fwd)..scale(30)..add(v);
        final spin = Vector3(0, 0, 0);
        world.createEntityWithComponents([
          TransformComponent(position: at, scale: Vector3(models.scale, models.scale, models.scale)),
          ModelComponent(model: models.tire),
          Collider3DComponent(shape: Collider3DShape.sphere, radius: 0.3),
          RigidBody3DComponent(
            mass: 30,
            friction: 0.3,
            restitution: 0.6,
            continuousCollision: true,
            canSleep: false,
            initialVelocity: launch,
            initialAngularVelocity: spin,
          ),
          RaceHazard3DComponent(kind: RaceHazardKind.tire, owner: e.id.hashCode, life: 7),
        ], name: 'Tire');
      case RaceItem.shield:
        car
          ..shieldTime = 9
          ..item = RaceItem.none;
      case RaceItem.none:
        return;
    }
    world.events.fire(ItemUsedEvent(e, item));
  }

  /// Shows a bubble round a car while its shield is up.
  void _keepShield(Entity e, RaceCar3DComponent car) {
    final shield = _shields[e];
    if (car.shieldTime > 0) {
      final t = e.getComponent<TransformComponent>()!;
      if (shield == null || !shield.isAlive) {
        _shields[e] = world.createEntityWithComponents([
          TransformComponent(position: Vector3.copy(t.position)),
          Sphere3DComponent(
            radius: 1.9,
            color: const Color(0xFF7FD8FF),
            opacity: 0.28,
            emission: const Color(0xFF3FA9FF),
            emissionStrength: 0.6,
            castShadows: false,
          ),
        ], name: 'Shield');
      } else {
        final st = shield.getComponent<TransformComponent>()!;
        st.position
          ..setFrom(t.position)
          ..y -= 0.5;
        final pulse = 1 + 0.05 * math.sin(car.shieldTime * 9);
        st.scale.setValues(pulse, pulse, pulse);
      }
    } else if (shield != null) {
      if (shield.isAlive) world.destroyEntity(shield);
      _shields.remove(e);
    }
  }
}
