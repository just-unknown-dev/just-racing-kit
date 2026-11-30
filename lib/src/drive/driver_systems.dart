import 'dart:math' as math;

import 'package:just_game_engine/just_game_engine.dart';
import 'package:just_game_engine/just_game_engine_3d.dart';

import '../components/racing_components.dart';
import '../race/race_events.dart';
import '../race/race_system.dart';
import '../track/track_line.dart';

/// The names of the driving actions in a game's input asset.
final class RacingControls {
  /// The kit's names; a game's asset may use others.
  const RacingControls({
    this.accelerate = 'accelerate',
    this.brake = 'brake',
    this.steer = 'steer',
    this.handBrake = 'handbrake',
    this.item = 'item',
    this.respawn = 'respawn',
    this.lookBack = 'lookBack',
  });

  /// 0..1 (an axis or a button).
  final String accelerate, brake;

  /// -1 (left) .. 1 (right).
  final String steer;

  /// Held: the hand brake, and a drift.
  final String handBrake;

  /// Pressed: use the item held.
  final String item;

  /// Pressed: back on the road.
  final String respawn;

  /// Held: look behind.
  final String lookBack;
}

/// Where player [player]'s driving actions are read: each an actions
/// reader and the map in it (`engine.input.actionsFor(0)` and `driver`, say).
/// Several are merged: the strongest push wins.
typedef DriverInputSources = List<(InputActions, String)> Function(int player);

/// Drives the human players' cars from their controls: throttle, brakes
/// (reversing once stopped), smoothed steering that tightens with speed,
/// the hand brake, and a drift that charges a mini-turbo released when the
/// drift ends. Also passes on item, respawn and look-back presses.
class HumanDriverSystem extends System {
  /// Cars driven from [sources], with [controls]' action names.
  HumanDriverSystem({required this.sources, this.controls = const RacingControls()}) {
    priority = SystemPriorities.playerControl;
  }

  /// Where each player's actions are read.
  final DriverInputSources sources;

  /// The action names.
  final RacingControls controls;

  /// Seconds of drift for the first and the second mini-turbo.
  static const double driftLevel1 = 0.7, driftLevel2 = 1.6;

  @override
  List<Type> get requiredComponents => const [RaceCar3DComponent, WheeledVehicle3DComponent];

  final Map<Entity, double> _steer = Map.identity();

  @override
  void update(double deltaTime) {
    final race = world.getSystem<RaceSystem>()?.state;
    final canDrive = race?.canDrive ?? true;
    forEach((e) {
      final car = e.getComponent<RaceCar3DComponent>()!;
      if (car.driver != RaceDriverKind.human) return;
      final vehicle = e.getComponent<WheeledVehicle3DComponent>()!;
      final inputs = sources(car.player);
      double axis(String name) {
        var best = 0.0;
        for (final (actions, map) in inputs) {
          final a = actions.map(map)?.action(name);
          if (a == null) continue;
          final v = a.readAxis();
          if (v.abs() > best.abs()) best = v;
        }
        return best;
      }

      bool held(String name) {
        for (final (actions, map) in inputs) {
          if (actions.map(map)?.action(name)?.isPressed ?? false) return true;
        }
        return false;
      }

      bool pressed(String name) {
        for (final (actions, map) in inputs) {
          if (actions.map(map)?.action(name)?.wasPressedThisFrame() ?? false) return true;
        }
        return false;
      }

      final accel = axis(controls.accelerate).abs().clamp(0.0, 1.0);
      final brake = axis(controls.brake).abs().clamp(0.0, 1.0);
      final steerIn = axis(controls.steer).clamp(-1.0, 1.0);
      final drift = held(controls.handBrake);
      car.lookBack = held(controls.lookBack);
      if (pressed(controls.item)) car.useItemPending = true;
      if (pressed(controls.respawn) && canDrive) car.respawnPending = true;

      // Steering eases towards the stick (a key is all or nothing) and
      // tightens at speed, so a tap at 150 km/h is not a swerve.
      final speed = car.speed;
      final limit = 1 - 0.55 * (speed / 45).clamp(0.0, 1.0);
      final target = steerIn * limit;
      final now = _steer[e] ?? 0;
      final rate = (target.abs() > now.abs() && target.sign == now.sign) ? 4.5 : 9.0;
      final step = rate * deltaTime;
      final steer = now + (target - now).clamp(-step, step);
      _steer[e] = steer;

      final forward = vehicle.forwardSpeed;
      var throttle = 0.0, brakes = 0.0;
      if (accel > 0.05) {
        if (forward < -1.5) {
          brakes = accel; // rolling back: brake first
        } else {
          throttle = accel;
        }
      }
      if (brake > 0.05) {
        if (forward > 1.5) {
          brakes = math.max(brakes, brake);
        } else if (accel <= 0.05) {
          throttle = -brake; // stopped: reverse
        }
      }

      // A drift: the drift button held, steering, at speed. It charges a
      // mini-turbo, fired when the drift ends.
      var hand = drift ? 1.0 : 0.0;
      if (drift && steer.abs() > 0.25 && speed > 9 && !car.airborne) {
        if (car.driftSide == 0) car.driftSide = steer > 0 ? 1 : -1;
        car.driftCharge += deltaTime;
        hand = 0.25; // a lighter touch: slide, don't stop
      } else if (car.driftSide != 0) {
        _fireDrift(e, car);
      }

      if (!canDrive) {
        throttle = 0;
        brakes = 1;
        hand = 1;
      }
      if (car.spinTime > 0) {
        throttle = 0;
        hand = 0.5;
      }
      car
        ..throttle = throttle
        ..steering = steer
        ..brake = brakes
        ..handBrake = hand;
      vehicle
        ..throttle = throttle
        ..steering = steer
        ..brake = brakes
        ..handBrake = hand;
    });
  }

  void _fireDrift(Entity e, RaceCar3DComponent car) {
    final charge = car.driftCharge;
    car
      ..driftCharge = 0
      ..driftSide = 0;
    if (charge < driftLevel1) return;
    final seconds = charge >= driftLevel2 ? 1.1 : 0.55;
    car.boostTime = math.max(car.boostTime, seconds);
    world.events.fire(CarBoostEvent(e, seconds));
  }
}

/// Drives the computer's cars round the racing line: aims at a point ahead
/// (further at speed), in a lane of its own, moving over to pass a car in
/// front; brakes for the corners it sees coming; backs out when stuck; and
/// uses its items when they help. Its pace follows [RaceCar3DComponent.skill],
/// and a little rubber band keeps the pack near the players.
class AiDriverSystem extends System {
  /// Computer drivers; [random] picks their lanes and moments.
  AiDriverSystem({math.Random? random, this.rubberBand = true}) : _random = random ?? math.Random(7) {
    priority = SystemPriorities.playerControl;
  }

  final math.Random _random;

  /// Whether cars far behind the players speed up a little and cars far
  /// ahead ease off.
  bool rubberBand;

  @override
  List<Type> get requiredComponents => const [TransformComponent, RaceCar3DComponent, WheeledVehicle3DComponent];

  final Map<Entity, _AiMind> _minds = Map.identity();
  final Vector3 _target = Vector3.zero();
  final Vector3 _local = Vector3.zero();
  final Quaternion _q = Quaternion.identity();

  @override
  void update(double deltaTime) {
    final race = world.getSystem<RaceSystem>()?.state;
    final line = race?.line;
    if (race == null || line == null) return;
    // The players' furthest progress, for the rubber band.
    var human = double.negativeInfinity;
    forEach((e) {
      final c = e.getComponent<RaceCar3DComponent>()!;
      if (c.driver == RaceDriverKind.human) human = math.max(human, c.progress);
    });
    final cars = entities.toList(growable: false);
    for (final e in cars) {
      final car = e.getComponent<RaceCar3DComponent>()!;
      if (car.driver != RaceDriverKind.ai) continue;
      final vehicle = e.getComponent<WheeledVehicle3DComponent>()!;
      final mind = _minds[e] ??= _AiMind(_random.nextDouble() * 2 - 1, _random.nextDouble());
      _drive(e, car, vehicle, mind, line, race, cars, human, deltaTime);
    }
    _minds.removeWhere((e, _) => !e.isAlive);
  }

  void _drive(
    Entity e,
    RaceCar3DComponent car,
    WheeledVehicle3DComponent vehicle,
    _AiMind mind,
    TrackLine line,
    RaceState race,
    List<Entity> cars,
    double human,
    double dt,
  ) {
    final t = e.getComponent<TransformComponent>()!;
    if (!race.canDrive) {
      _apply(car, vehicle, 0, 0, 1, 1);
      return;
    }
    final speed = car.speed;
    final s = car.trackDistance;
    final half = line.halfWidthAt(s);

    // Its lane: its own, eased towards the inside of a corner ahead, and
    // moved over to pass a car close in front.
    final turn = line.turnAhead(s + speed * 0.4, 30);
    var lane = mind.lane * half * 0.45 + (turn.abs() > 0.3 ? turn.sign * half * 0.25 : 0);
    var closest = double.infinity;
    for (final other in cars) {
      if (identical(other, e)) continue;
      final o = other.getComponent<RaceCar3DComponent>()!;
      final ahead = line.delta(s, o.trackDistance);
      // No passing in a tight corner: the line is the only way round.
      if (turn.abs() < 0.6 && ahead > 0 && ahead < 14 && (o.lateral - car.lateral).abs() < 3.2) {
        if (ahead < closest) {
          closest = ahead;
          final side = o.lateral > 0 ? -1.0 : 1.0;
          lane = o.lateral + side * 3.6;
        }
      }
    }
    lane = lane.clamp(-half * 0.75, half * 0.75);
    mind.laneNow += (lane - mind.laneNow).clamp(-dt * 3, dt * 3);

    final lookAhead = 7 + speed * 0.5;
    line.offsetPoint(s + lookAhead, mind.laneNow, _target);
    _local
      ..setFrom(_target)
      ..sub(t.position);
    t.rotationInto(_q);
    _q.conjugate();
    _q.rotate(_local);
    // In the car's own space it faces -Z and its right is -X.
    final forward = -_local.z, right = -_local.x;
    final angle = math.atan2(right, math.max(forward, 0.01));
    var steer = (angle / 0.45).clamp(-1.0, 1.0);

    // The speed it can take what is coming: each short stretch ahead allows
    // the speed its curve can be taken at, plus what braking from here to it
    // can shed. The lowest wins.
    final grip = car.cornerGrip * (0.85 + 0.25 * car.skill);
    const brakeDecel = 7.0;
    var target = car.topSpeed * (0.84 + 0.16 * car.skill);
    final reach = 25 + speed * speed / (2 * brakeDecel);
    for (var d = 0.0; d < reach; d += 4) {
      final k = line.curvatureAhead(s + d, 8);
      if (k < 1e-3) continue;
      final corner = math.sqrt(grip / k);
      target = math.min(target, math.sqrt(corner * corner + 2 * brakeDecel * math.max(0, d - 3)));
    }
    final curve = line.curvatureAhead(s + speed * 0.35, 20 + speed * 0.9);
    if (rubberBand && human.isFinite && !car.finished) {
      final gap = human - car.progress; // > 0: behind the players
      if (gap > 60) target *= 1.06;
      if (gap < -90) target *= 0.92;
    }
    if (car.offRoad) target = math.min(target, 22);

    var throttle = 0.0, brake = 0.0;
    if (speed > target + 1.5) {
      brake = ((speed - target) / 7).clamp(0.0, 1.0);
    } else {
      throttle = ((target - speed) / 5 + 0.35).clamp(0.0, 1.0);
    }

    // Stuck against something: back out, steering the other way.
    if (mind.reverse > 0) {
      mind.reverse -= dt;
      throttle = -0.8;
      brake = 0;
      steer = -steer;
    } else if (speed < 1.0 && car.stuckTime > 1.2) {
      mind.reverse = 1.4;
    }
    if (car.spinTime > 0) throttle = 0;
    // Eased and tightened at speed, as a player's steering is: a flick from
    // lock to lock at speed rocks a tall car onto two wheels, and over.
    final limit = 1 - 0.55 * (speed / 45).clamp(0.0, 1.0);
    final want = steer * limit;
    final outward = want.abs() > mind.steer.abs() && want.sign == mind.steer.sign;
    final step = (outward ? 4.5 : 9.0) * dt;
    mind.steer += (want - mind.steer).clamp(-step, step);
    _apply(car, vehicle, throttle, mind.steer, brake, 0);

    // Items: after a moment's thought.
    if (car.usesItems && car.item != RaceItem.none && car.roulette <= 0) {
      mind.think -= dt;
      if (mind.think <= 0) {
        mind.think = 0.4 + _random.nextDouble() * 1.2;
        if (_wantsItem(e, car, line, cars, curve)) car.useItemPending = true;
      }
    }
  }

  bool _wantsItem(Entity e, RaceCar3DComponent car, TrackLine line, List<Entity> cars, double curve) {
    double? nearest(bool ahead) {
      double? best;
      for (final other in cars) {
        if (identical(other, e)) continue;
        final o = other.getComponent<RaceCar3DComponent>()!;
        final d = line.delta(car.trackDistance, o.trackDistance);
        if (ahead ? d > 0 : d < 0) {
          final a = d.abs();
          if (best == null || a < best) best = a;
        }
      }
      return best;
    }

    switch (car.item) {
      case RaceItem.turbo:
      case RaceItem.tripleTurbo:
        return curve < 0.01;
      case RaceItem.cone:
        final behind = nearest(false);
        return behind != null && behind < 25 || _random.nextDouble() < 0.1;
      case RaceItem.tire:
        final ahead = nearest(true);
        return ahead != null && ahead < 40 && curve < 0.02;
      case RaceItem.shield:
        return true;
      case RaceItem.none:
        return false;
    }
  }

  void _apply(
    RaceCar3DComponent car,
    WheeledVehicle3DComponent vehicle,
    double throttle,
    double steer,
    double brake,
    double hand,
  ) {
    car
      ..throttle = throttle
      ..steering = steer
      ..brake = brake
      ..handBrake = hand;
    vehicle
      ..throttle = throttle
      ..steering = steer
      ..brake = brake
      ..handBrake = hand;
  }
}

final class _AiMind {
  _AiMind(this.lane, double phase) : think = phase;

  /// Its own lane, -1 .. 1 of the road's half width.
  double lane;

  /// The lateral offset it steers for now, metres.
  double laneNow = 0;

  /// Its steering now, eased towards what it wants.
  double steer = 0;

  /// Seconds left backing out.
  double reverse = 0;

  /// Seconds before it next thinks about its item.
  double think;
}

/// The arcade on top of the physics, before each step: downforce that
/// presses a fast car into the road, grass that holds it back, a speed
/// limit, turbos, spin-outs (an item hit), a drift's swing, and the drag
/// of damage.
class CarAssistSystem extends System {
  /// Assists; [downforce] scales the press at speed.
  CarAssistSystem({this.downforce = 1.0}) {
    priority = SystemPriorities.playerControl - 1;
  }

  /// How hard a fast car is pressed down: 1 is about half its weight at
  /// 150 km/h.
  double downforce;

  @override
  List<Type> get requiredComponents => const [
    TransformComponent,
    RaceCar3DComponent,
    RigidBody3DComponent,
    WheeledVehicle3DComponent,
  ];

  final Vector3 _f = Vector3.zero();
  final Vector3 _fwd = Vector3.zero();
  final Quaternion _q = Quaternion.identity();

  @override
  void update(double deltaTime) {
    final race = world.getSystem<RaceSystem>()?.state;
    final drag = race?.track?.offRoadDrag ?? 0.9;
    forEach((e) {
      final car = e.getComponent<RaceCar3DComponent>()!;
      final rigid = e.getComponent<RigidBody3DComponent>()!;
      final vehicle = e.getComponent<WheeledVehicle3DComponent>()!;
      final t = e.getComponent<TransformComponent>()!;
      final mass = rigid.mass > 0 ? rigid.mass : 1200.0;
      final v = rigid.linearVelocity;
      final speed = car.speed;
      t.rotationInto(_q);
      _fwd.setValues(0, 0, -1);
      _q.rotate(_fwd);

      final grounded = vehicle.wheelsOnGround > 0;
      // Downforce (+Y is down).
      if (grounded && downforce > 0) {
        rigid.addForce(_f..setValues(0, mass * 0.0026 * downforce * speed * speed, 0));
      }
      // Grass.
      if (car.offRoad && grounded && speed > 1) {
        final k = mass * (1.5 + 0.11 * speed) * drag;
        rigid.addForce(_f..setValues(-v.x / speed * k, 0, -v.z / speed * k));
      }
      // Damage: a little drag as parts come off.
      if (car.health < 100 && speed > 1) {
        final k = mass * (100 - car.health) / 100 * 0.04 * speed;
        rigid.addForce(_f..setValues(-v.x / speed * k, 0, -v.z / speed * k));
      }
      // The speed limit (a turbo goes past it).
      final limit = car.boostTime > 0 ? car.topSpeed * 1.25 : car.topSpeed;
      if (speed > limit) {
        final k = mass * (speed - limit) * 1.5;
        rigid.addForce(_f..setValues(-v.x / speed * k, 0, -v.z / speed * k));
      }
      // Turbo.
      if (car.boostTime > 0) {
        car.boostTime = math.max(0, car.boostTime - deltaTime);
        if (grounded) rigid.addForce(_f..setFrom(_fwd)..scale(car.boostForce));
      }
      // A spin-out: round it goes, about the world's up.
      if (car.spinTime > 0) {
        car.spinTime = math.max(0, car.spinTime - deltaTime);
        rigid.pendingAngularVelocity = Vector3(0, 9.5, 0);
        rigid.wakeUp();
      }
      // A drift swings the tail out the way it turns.
      if (car.driftSide != 0 && grounded && speed > 8) {
        rigid.addTorque(_f..setValues(0, car.driftSide * mass * 2.2, 0));
      }
      if (car.impactCooldown > 0) car.impactCooldown -= deltaTime;
      if (car.shieldTime > 0) car.shieldTime = math.max(0, car.shieldTime - deltaTime);
    });
  }
}
