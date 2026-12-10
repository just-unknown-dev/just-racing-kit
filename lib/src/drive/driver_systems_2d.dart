import 'dart:math' as math;

import 'package:flutter/painting.dart' show Offset;
import 'package:just_game_engine/just_game_engine.dart';

import '../components/racing_components.dart';
import '../components/racing_components_2d.dart';
import '../race/race_events.dart';
import '../race/race_system.dart';
import '../track/track_line.dart';
import 'driver_systems.dart';

/// Drives every [TopDownCar2DComponent] from its controls, before each
/// physics step: the engine up to its top speed (past it on a turbo), the
/// brakes (and reverse), drag, tyres that pull the car's slide back to the
/// way it points (less with the hand brake on, or off the road), and
/// steering that turns it the faster it rolls. Writes back how fast it goes
/// and whether its tyres squeal.
///
/// The car's body is a dynamic `RigidBody2DComponent` with no gravity
/// (`gravityScale: 0`): Box2D keeps its collisions, this its handling.
class TopDownCarSystem extends System {
  /// The cars' handling.
  TopDownCarSystem() {
    priority = SystemPriorities.playerControl - 1;
  }

  @override
  List<Type> get requiredComponents => const [TransformComponent, RigidBody2DComponent, TopDownCar2DComponent];

  @override
  void update(double deltaTime) {
    if (deltaTime <= 0) return;
    forEach((e) {
      final car = e.getComponent<TopDownCar2DComponent>()!;
      final rigid = e.getComponent<RigidBody2DComponent>()!;
      final angle = e.getComponent<TransformComponent>()!.angle;
      final race = e.getComponent<RaceCar2DComponent>();
      if (race != null) {
        car.offRoad = race.offRoad;
        // A turbo the race gave (a drift's mini-turbo) drives the car.
        if (race.boostTime > car.boostTime) car.boostTime = race.boostTime;
      }
      drive(car, rigid, angle, deltaTime);
      if (race != null) {
        race
          ..boostTime = car.boostTime
          ..throttle = car.throttle
          ..steering = car.steering
          ..brake = car.brake
          ..handBrake = car.handBrake;
      }
    });
  }

  /// One step of [car]'s handling on [rigid], pointing at [angle]: its
  /// next velocity and spin.
  static void drive(TopDownCar2DComponent car, RigidBody2DComponent rigid, double angle, double dt) {
    final fx = math.cos(angle), fy = math.sin(angle);
    final rx = -fy, ry = fx; // its right, on a screen with +Y down
    final v = rigid.linearVelocity;
    var forward = v.dx * fx + v.dy * fy;
    var side = v.dx * rx + v.dy * ry;
    final off = car.offRoad;
    final boosting = car.boostTime > 0;
    if (boosting) car.boostTime = math.max(0, car.boostTime - dt);

    // The engine: strongest from a standstill, nothing at its top speed.
    final top = car.topSpeed * (off ? 0.6 : 1) * (boosting ? 1.3 : 1);
    var push = 0.0;
    final throttle = car.throttle.clamp(-1.0, 1.0);
    if (throttle > 0) {
      final room = (1 - (forward / top).clamp(-1.0, 1.0)).clamp(0.0, 1.0);
      push = car.acceleration * throttle * math.sqrt(room) * (off ? car.offRoadGrip + 0.2 : 1);
      if (boosting) push += car.acceleration * car.boostPower;
    } else if (throttle < 0) {
      if (forward > car.reverseSpeed * 0.3) {
        push = -car.braking * -throttle; // rolling on: brake first
      } else if (forward > -car.reverseSpeed) {
        push = car.acceleration * 0.55 * throttle;
      }
    }
    // Brakes and the hand brake slow it, never past a stop.
    final slowing = car.braking * car.brake.clamp(0.0, 1.0) + car.braking * 0.3 * car.handBrake.clamp(0.0, 1.0);
    if (slowing > 0 && forward.abs() > 0) {
      final cut = math.min(forward.abs(), slowing * dt);
      forward -= forward.sign * cut;
    }
    forward += push * dt;
    // Drag, more off the road.
    final dragK = math.exp(-(car.drag + (off ? 0.9 : 0)) * dt);
    forward *= dragK;
    // The tyres: the slide pulled back to the way it points.
    final grip = (car.handBrake > 0.5 ? car.driftGrip : car.grip) * (off ? car.offRoadGrip : 1);
    side *= math.exp(-grip * dt);
    rigid.setVelocity(Offset(fx * forward + rx * side, fy * forward + ry * side));

    // Steering: a car turns as fast as it rolls, up to its turn rate; the
    // hand brake swings it round harder. Backwards, it turns the other way.
    final rolling = (forward.abs() / math.max(1, car.turnSpeed)).clamp(0.0, 1.0);
    final swing = car.handBrake > 0.5 ? 1.35 : 1.0;
    final wanted = car.steering.clamp(-1.0, 1.0) * car.turnRate * rolling * swing * (forward < 0 ? -1 : 1);
    final spin = rigid.angularVelocity;
    rigid.setAngularVelocity(spin + (wanted - spin) * (1 - math.exp(-14 * dt)));

    car
      ..forwardSpeed = forward
      ..slip = side
      ..skidding = side.abs() > car.topSpeed * 0.14 || (car.brake > 0.5 && forward.abs() > car.topSpeed * 0.35);
  }
}

/// Reads a player's driving actions from [DriverInputSources].
final class _Controls {
  _Controls(this.inputs);

  final List<(InputActions, String)> inputs;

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
}

/// Drives the human players' top-down cars from their controls: throttle,
/// brakes (reversing once stopped), eased steering, the hand brake, and a
/// drift — the hand brake held through a turn at speed — that charges a
/// mini-turbo fired when it ends. Also passes on respawn presses.
class HumanDriver2DSystem extends System {
  /// Cars driven from [sources], with [controls]' action names.
  HumanDriver2DSystem({required this.sources, this.controls = const RacingControls()}) {
    priority = SystemPriorities.playerControl;
  }

  /// Where each player's actions are read.
  final DriverInputSources sources;

  /// The action names.
  final RacingControls controls;

  /// Seconds of drift for the first and the second mini-turbo.
  static const double driftLevel1 = 0.6, driftLevel2 = 1.4;

  @override
  List<Type> get requiredComponents => const [RaceCar2DComponent, TopDownCar2DComponent];

  final Map<Entity, double> _steer = Map.identity();

  @override
  void update(double deltaTime) {
    final race = world.getSystem<RaceSystem2D>()?.state;
    final canDrive = race?.canDrive ?? true;
    forEach((e) {
      final car = e.getComponent<RaceCar2DComponent>()!;
      if (car.driver != RaceDriverKind.human) return;
      final drive = e.getComponent<TopDownCar2DComponent>()!;
      final c = _Controls(sources(car.player));
      final accel = c.axis(controls.accelerate).abs().clamp(0.0, 1.0);
      final brake = c.axis(controls.brake).abs().clamp(0.0, 1.0);
      final steerIn = c.axis(controls.steer).clamp(-1.0, 1.0);
      final drift = c.held(controls.handBrake);
      car.lookBack = c.held(controls.lookBack);
      if (c.pressed(controls.respawn) && canDrive) car.respawnPending = true;

      // Steering eases towards the stick (a key is all or nothing).
      final now = _steer[e] ?? 0;
      final rate = (steerIn.abs() > now.abs() && steerIn.sign == now.sign) ? 6.0 : 12.0;
      final step = rate * deltaTime;
      final steer = now + (steerIn - now).clamp(-step, step);
      _steer[e] = steer;

      final forward = drive.forwardSpeed;
      final slow = drive.reverseSpeed * 0.3;
      var throttle = 0.0, brakes = 0.0;
      if (accel > 0.05) {
        if (forward < -slow) {
          brakes = accel; // rolling back: brake first
        } else {
          throttle = accel;
        }
      }
      if (brake > 0.05) {
        if (forward > slow) {
          brakes = math.max(brakes, brake);
        } else if (accel <= 0.05) {
          throttle = -brake; // stopped: reverse
        }
      }

      var hand = drift ? 1.0 : 0.0;
      if (drift && steer.abs() > 0.25 && car.speed > drive.topSpeed * 0.3) {
        if (car.driftSide == 0) car.driftSide = steer > 0 ? 1 : -1;
        car.driftCharge += deltaTime;
      } else if (car.driftSide != 0) {
        _fireDrift(e, car);
      }

      if (!canDrive) {
        throttle = 0;
        brakes = 1;
        hand = 1;
      }
      drive
        ..throttle = throttle
        ..steering = steer
        ..brake = brakes
        ..handBrake = hand;
    });
    _steer.removeWhere((e, _) => !e.isAlive);
  }

  void _fireDrift(Entity e, RaceCar2DComponent car) {
    final charge = car.driftCharge;
    car
      ..driftCharge = 0
      ..driftSide = 0;
    if (charge < driftLevel1) return;
    final seconds = charge >= driftLevel2 ? 1.0 : 0.5;
    car.boostTime = math.max(car.boostTime, seconds);
    world.events.fire(CarBoostEvent(e, seconds));
  }
}

/// Drives the computer's top-down cars round the racing line: aims at a
/// point ahead (further at speed), in a lane of its own, moving over to
/// pass a car in front; slows for the corners it sees coming, as fast as
/// its grip and its turning allow; backs out when stuck. Its pace follows
/// [RaceCarComponent.skill], and a little rubber band keeps the pack near
/// the players.
class AiDriver2DSystem extends System {
  /// Computer drivers; [random] picks their lanes.
  AiDriver2DSystem({math.Random? random, this.rubberBand = true}) : _random = random ?? math.Random(7) {
    priority = SystemPriorities.playerControl;
  }

  final math.Random _random;

  /// Whether cars far behind the players speed up a little and cars far
  /// ahead ease off.
  bool rubberBand;

  @override
  List<Type> get requiredComponents => const [TransformComponent, RaceCar2DComponent, TopDownCar2DComponent];

  final Map<Entity, _Mind> _minds = Map.identity();
  final Vector3 _target = Vector3.zero();

  @override
  void update(double deltaTime) {
    final race = world.getSystem<RaceSystem2D>()?.state;
    final line = race?.line;
    if (race == null || line == null) return;
    var human = double.negativeInfinity;
    forEach((e) {
      final c = e.getComponent<RaceCar2DComponent>()!;
      if (c.driver == RaceDriverKind.human) human = math.max(human, c.progress);
    });
    final cars = entities.toList(growable: false);
    for (final e in cars) {
      final car = e.getComponent<RaceCar2DComponent>()!;
      if (car.driver != RaceDriverKind.ai) continue;
      final mind = _minds[e] ??= _Mind(_random.nextDouble() * 2 - 1);
      _drive(e, car, e.getComponent<TopDownCar2DComponent>()!, mind, line, race, cars, human, deltaTime);
    }
    _minds.removeWhere((e, _) => !e.isAlive);
  }

  void _drive(
    Entity e,
    RaceCar2DComponent car,
    TopDownCar2DComponent drive,
    _Mind mind,
    TrackLine line,
    RaceState race,
    List<Entity> cars,
    double human,
    double dt,
  ) {
    if (!race.canDrive) {
      drive
        ..throttle = 0
        ..steering = 0
        ..brake = 1
        ..handBrake = 1;
      return;
    }
    final t = e.getComponent<TransformComponent>()!;
    final m = race.unitsPerMetre;
    final speed = car.speed;
    final s = car.trackDistance;
    final half = line.halfWidthAt(s);

    // Its lane: its own, eased towards the inside of a corner ahead, and
    // moved over to pass a car close in front.
    final turn = line.turnAhead(s + speed * 0.4, 30 * m);
    var lane = mind.lane * half * 0.45 + (turn.abs() > 0.3 ? turn.sign * half * 0.25 : 0);
    var closest = double.infinity;
    for (final other in cars) {
      if (identical(other, e)) continue;
      final o = other.getComponent<RaceCar2DComponent>()!;
      final ahead = line.delta(s, o.trackDistance);
      if (turn.abs() < 0.6 && ahead > 0 && ahead < 14 * m && (o.lateral - car.lateral).abs() < 3.2 * m) {
        if (ahead < closest) {
          closest = ahead;
          lane = o.lateral + (o.lateral > 0 ? -1.0 : 1.0) * 3.6 * m;
        }
      }
    }
    lane = lane.clamp(-half * 0.75, half * 0.75);
    final laneStep = dt * 3 * m;
    mind.laneNow += (lane - mind.laneNow).clamp(-laneStep, laneStep);

    line.offsetPoint(s + 7 * m + speed * 0.45, mind.laneNow, _target);
    final dx = _target.x - t.position.x, dy = _target.y - t.position.y;
    var diff = math.atan2(dy, dx) - t.angle;
    diff = (diff + math.pi) % (2 * math.pi) - math.pi;
    var steer = (diff / 0.5).clamp(-1.0, 1.0);

    // The speed it can take what is coming: each short stretch ahead allows
    // the speed its curve can be taken at — by its grip, and by how fast it
    // can turn — plus what braking from here to it can shed. The lowest
    // wins.
    final top = math.min(car.topSpeed, drive.topSpeed);
    final grip = car.cornerGrip * (0.85 + 0.25 * car.skill);
    final turnLimit = drive.turnRate * 0.8;
    final brakeDecel = drive.braking * 0.6;
    var target = top * (0.84 + 0.16 * car.skill);
    final reach = 25 * m + speed * speed / (2 * brakeDecel);
    for (var d = 0.0; d < reach; d += 4 * m) {
      final k = line.curvatureAhead(s + d, 8 * m);
      if (k < 1e-3 / m) continue;
      final corner = math.min(math.sqrt(grip / k), turnLimit / k);
      target = math.min(target, math.sqrt(corner * corner + 2 * brakeDecel * math.max(0, d - 3 * m)));
    }
    if (rubberBand && human.isFinite && !car.finished) {
      final gap = human - car.progress; // > 0: behind the players
      if (gap > 60 * m) target *= 1.06;
      if (gap < -90 * m) target *= 0.92;
    }
    if (car.offRoad) target = math.min(target, top * 0.5);

    var throttle = 0.0, brake = 0.0;
    if (speed > target + top * 0.03) {
      brake = ((speed - target) / (top * 0.15)).clamp(0.0, 1.0);
    } else {
      throttle = ((target - speed) / (top * 0.1) + 0.35).clamp(0.0, 1.0);
    }

    // Stuck against something: back out, steering the other way.
    if (mind.reverse > 0) {
      mind.reverse -= dt;
      throttle = -0.8;
      brake = 0;
      steer = -steer;
    } else if (speed < 1.0 * m && car.stuckTime > 1.2) {
      mind.reverse = 1.2;
    }
    final stepK = 10.0 * dt;
    mind.steer += (steer - mind.steer).clamp(-stepK, stepK);
    drive
      ..throttle = throttle
      ..steering = mind.steer
      ..brake = brake
      ..handBrake = 0;
  }
}

final class _Mind {
  _Mind(this.lane);

  /// Its own lane, -1 .. 1 of the road's half width.
  final double lane;

  /// The lateral offset it steers for now, world units.
  double laneNow = 0;

  /// Its steering now, eased towards what it wants.
  double steer = 0;

  /// Seconds left backing out.
  double reverse = 0;
}
