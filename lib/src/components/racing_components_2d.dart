import 'package:just_game_engine/just_game_engine.dart';

import 'racing_components.dart';

// The racing kit's 2-D components: a top-down race on Box2D. Units are the
// world's (pixels: +X right, +Y down); a car faces +X at angle 0, and a
// positive angle turns it clockwise on screen. A track says how many world
// units make a metre ([RaceTrack2DComponent.unitsPerMetre]), so the race
// rules, written in metres, read a 2-D track as they read a 3-D one.

/// A car in a 2-D race: on an entity with a [TopDownCar2DComponent] (and
/// its `RigidBody2DComponent` and collider). Says who drives it; the race
/// writes how it is doing. Speeds and grip are in world units.
class RaceCar2DComponent extends RaceCarComponent {
  /// A car driven by [driver].
  RaceCar2DComponent({
    super.driver,
    super.player,
    super.carId,
    super.displayName,
    super.skill,
    super.topSpeed = 460,
    super.grid,
    super.cornerGrip = 300,
  });
}

/// A 2-D race track: on the track's root entity. Its racing line is the
/// [RaceWaypoint2DComponent]s in the scene, in order.
class RaceTrack2DComponent extends RaceTrackComponent {
  /// A track raced over [laps].
  RaceTrack2DComponent({
    super.laps,
    super.trackName,
    super.halfWidth = 90,
    super.offRoadDrag = 0.9,
    this.unitsPerMetre = 16,
  });

  /// How many world units make a metre: the scale the race's rules (how
  /// far back a car is put on the road, how slow is stuck) and a HUD's
  /// speed read the track at.
  double unitsPerMetre;
}

/// One point of a 2-D racing line: on an entity placed in the middle of
/// the road. The line runs through them by [order], back to the first,
/// which sits on the start/finish line.
class RaceWaypoint2DComponent extends Component {
  /// The [order]th point.
  RaceWaypoint2DComponent({this.order = 0, this.halfWidth = 0, this.speed = 1});

  /// Its place along the line.
  int order;

  /// The road's half width here; 0 takes the track's.
  double halfWidth;

  /// How fast the computer may take it, as a share of what it would: below
  /// 1 for a corner it should brake for.
  double speed;
}

/// A slot on a 2-D starting grid: where the car with that [slot] starts,
/// facing as the entity does (+X at angle 0).
class RaceGridSlot2DComponent extends Component {
  /// Slot [slot] (0 is pole position).
  RaceGridSlot2DComponent({this.slot = 0});

  /// Its place on the grid.
  int slot;
}

/// A top-down car: how it drives on its `RigidBody2DComponent` (a dynamic
/// body with no gravity), and the controls it is given. [TopDownCarSystem]
/// turns them into forces each step: the engine, the brakes, tyres that
/// hold the car to the way it points (less with the hand brake, so it
/// slides), and steering that turns it faster the faster it goes.
///
/// A driver (a player, the computer, a game's own code) writes [throttle],
/// [steering], [brake] and [handBrake]; the system writes what the car
/// does ([forwardSpeed], [slip], [skidding]).
class TopDownCar2DComponent extends Component {
  /// A car with this handling.
  TopDownCar2DComponent({
    this.acceleration = 520,
    this.topSpeed = 460,
    this.reverseSpeed = 150,
    this.braking = 900,
    this.grip = 9,
    this.driftGrip = 1.6,
    this.turnRate = 3.4,
    this.turnSpeed = 140,
    this.drag = 0.25,
    this.offRoadGrip = 0.6,
  });

  /// How fast the engine speeds it up from a standstill, units/s².
  double acceleration;

  /// The most its engine pushes it to, units/s.
  double topSpeed;

  /// The most it reverses at, units/s.
  double reverseSpeed;

  /// How hard its brakes slow it, units/s².
  double braking;

  /// How fast its tyres kill a sideways slide, per second: high grips, low
  /// slides.
  double grip;

  /// [grip] with the hand brake on: the tail steps out.
  double driftGrip;

  /// How fast it turns at full lock and at speed, radians a second.
  double turnRate;

  /// The speed (units/s) by which it turns at its full [turnRate]: below
  /// it, a car rolling slowly turns slowly.
  double turnSpeed;

  /// Rolling and air drag: the share of its speed it loses a second on
  /// its own.
  double drag;

  /// What share of [grip] and [acceleration] it has off the road.
  double offRoadGrip;

  // ── The controls, written by a driver; runtime only ───────────────────

  /// -1 (reverse) .. 1 (full); 0 coasts.
  double throttle = 0;

  /// -1 (left) .. 1 (right).
  double steering = 0;

  /// 0..1.
  double brake = 0;

  /// 0..1: the hand brake, for a slide.
  double handBrake = 0;

  /// Whether it is off the road now (set by the race, or a game).
  bool offRoad = false;

  /// Seconds of turbo left; a turbo pushes it past [topSpeed].
  double boostTime = 0;

  /// How much harder a turbo pushes, as a share of [acceleration].
  double boostPower = 1.2;

  // ── What it does, written by [TopDownCarSystem]; runtime only ─────────

  /// Its speed the way it points (units/s); below 0 backwards.
  double forwardSpeed = 0;

  /// Its speed sideways (units/s): how much it slides.
  double slip = 0;

  /// Whether its tyres squeal: sliding hard, or braking hard at speed.
  bool skidding = false;
}
