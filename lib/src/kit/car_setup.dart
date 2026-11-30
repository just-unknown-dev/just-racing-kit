import 'dart:math' as math;

import 'package:just_game_engine/just_game_engine.dart';
import 'package:just_game_engine/just_game_engine_3d.dart';

import '../components/racing_components.dart';

/// A family of cars that handle alike.
enum CarClass {
  /// Light, twitchy, low, grippy: go-karts.
  kart,

  /// Racing cars: high grip, stiff, fast.
  race,

  /// Sports cars: quick and lively, a loose rear.
  sports,

  /// Family cars: soft and forgiving.
  sedan,

  /// Tall and heavy: SUVs and pickups.
  suv,

  /// Vans and boxy delivery trucks.
  van,

  /// Big heavy trucks: slow to stop, hard to tip.
  truck,

  /// Tractors: slow, all-wheel drive, huge grip.
  tractor,
}

/// How a car drives: numbers a game tunes per model, and turns into the
/// engine's vehicle and body with [apply].
final class CarHandling {
  /// A car of [carClass] with its numbers.
  const CarHandling({
    required this.carClass,
    this.mass = 1200,
    this.engineTorque = 520,
    this.topSpeed = 45,
    this.frontGrip = 1.1,
    this.rearGrip = 1.0,
    this.traction = 1.2,
    this.steerAngle = 0.55,
    this.drive = VehicleDrive3D.rear,
    this.suspensionFrequency = 2.0,
    this.suspensionTravel = 0.25,
    this.antiRoll = 3000,
    this.centreOfMassDrop = 0.35,
    this.rollStability = 1.3,
    this.bodyHeight,
    this.gears = const [2.9, 2.0, 1.5, 1.15, 0.92, 0.76],
    this.finalDrive = 3.6,
    this.boostForce = 9000,
    this.durability = 1,
  });

  /// Its family.
  final CarClass carClass;

  /// Mass, kg.
  final double mass;

  /// The engine's most torque, N m.
  final double engineTorque;

  /// The speed it is held to, m/s.
  final double topSpeed;

  /// Cornering grip front and rear, and grip accelerating and braking.
  final double frontGrip, rearGrip, traction;

  /// Steering lock, radians.
  final double steerAngle;

  /// Which wheels drive.
  final VehicleDrive3D drive;

  /// Suspension stiffness (Hz) and travel (m).
  final double suspensionFrequency, suspensionTravel;

  /// Anti-roll bars, N/m.
  final double antiRoll;

  /// How far below its body's middle its centre of mass sits at least, m
  /// ([rollStability] may put it lower).
  final double centreOfMassDrop;

  /// How hard it is to tip in a turn: its stability (half its track over
  /// the height of its centre of mass) as a multiple of [peakGrip]. Above 1,
  /// a steady turn slides it before it lifts a wheel; a sudden swerve or a
  /// hit can still lift it, and past its tipping point it rolls. Its centre
  /// of mass is put low enough for this (see [CarSetup.physics]); a tall,
  /// narrow body needs it lower than its middle.
  final double rollStability;

  /// How high its collider reaches above the road, m; null to its model's
  /// roof. A kart's is low, as a real kart's bodywork is: a bump from
  /// another kart then meets it near its centre of mass, and nudges it
  /// rather than rolling it.
  final double? bodyHeight;

  /// The most its tyres hold sideways, as a share of its weight, on ground
  /// of friction 1: Jolt's tyre curve peaks at 1.2 times the grip, and
  /// meets the ground's friction as the root of the two.
  double get peakGrip => math.sqrt(1.2 * math.max(frontGrip, rearGrip));

  /// Forward gear ratios, and the final drive.
  final List<double> gears;

  /// See [gears].
  final double finalDrive;

  /// How hard a turbo pushes it, N.
  final double boostForce;

  /// How much damage it shrugs off: 1 a car.
  final double durability;

  /// Its family's handling, at [scale] (a model drawn bigger is heavier).
  static CarHandling of(CarClass c) => switch (c) {
    CarClass.kart => const CarHandling(
      carClass: CarClass.kart,
      mass: 260,
      engineTorque: 160,
      topSpeed: 33,
      frontGrip: 1.35,
      rearGrip: 1.2,
      traction: 1.4,
      steerAngle: 0.62,
      suspensionFrequency: 3.2,
      suspensionTravel: 0.12,
      antiRoll: 1500,
      centreOfMassDrop: 0.1,
      rollStability: 2.0,
      bodyHeight: 0.6,
      gears: [2.4, 1.6, 1.15, 0.9],
      finalDrive: 3.2,
      boostForce: 2600,
    ),
    CarClass.race => const CarHandling(
      carClass: CarClass.race,
      mass: 1000,
      engineTorque: 640,
      topSpeed: 52,
      frontGrip: 1.45,
      rearGrip: 1.35,
      traction: 1.5,
      steerAngle: 0.5,
      suspensionFrequency: 3.0,
      suspensionTravel: 0.15,
      antiRoll: 6000,
      centreOfMassDrop: 0.3,
      rollStability: 1.4,
      finalDrive: 3.7,
      boostForce: 9500,
    ),
    CarClass.sports => const CarHandling(
      carClass: CarClass.sports,
      mass: 1150,
      engineTorque: 600,
      topSpeed: 48,
      frontGrip: 1.3,
      rearGrip: 1.1,
      traction: 1.35,
      steerAngle: 0.52,
      suspensionFrequency: 2.4,
      suspensionTravel: 0.2,
      antiRoll: 4500,
      rollStability: 1.35,
      boostForce: 9500,
    ),
    CarClass.sedan => const CarHandling(
      carClass: CarClass.sedan,
      mass: 1300,
      engineTorque: 470,
      topSpeed: 40,
      frontGrip: 1.15,
      rearGrip: 1.1,
      traction: 1.2,
      drive: VehicleDrive3D.front,
      suspensionFrequency: 1.8,
      suspensionTravel: 0.25,
      antiRoll: 3000,
      boostForce: 9000,
    ),
    CarClass.suv => const CarHandling(
      carClass: CarClass.suv,
      mass: 1800,
      engineTorque: 680,
      topSpeed: 38,
      frontGrip: 1.0,
      rearGrip: 0.96,
      traction: 1.25,
      drive: VehicleDrive3D.all,
      suspensionFrequency: 1.6,
      suspensionTravel: 0.32,
      antiRoll: 5000,
      centreOfMassDrop: 0.5,
      rollStability: 1.2,
      boostForce: 12000,
      durability: 1.4,
    ),
    CarClass.van => const CarHandling(
      carClass: CarClass.van,
      mass: 2000,
      engineTorque: 640,
      topSpeed: 35,
      frontGrip: 0.96,
      rearGrip: 0.92,
      traction: 1.15,
      drive: VehicleDrive3D.rear,
      suspensionFrequency: 1.6,
      suspensionTravel: 0.28,
      antiRoll: 6000,
      centreOfMassDrop: 0.6,
      rollStability: 1.2,
      boostForce: 13000,
      durability: 1.6,
    ),
    CarClass.truck => const CarHandling(
      carClass: CarClass.truck,
      mass: 3200,
      engineTorque: 1150,
      topSpeed: 32,
      frontGrip: 0.94,
      rearGrip: 0.94,
      traction: 1.15,
      steerAngle: 0.5,
      drive: VehicleDrive3D.rear,
      suspensionFrequency: 1.5,
      suspensionTravel: 0.3,
      antiRoll: 12000,
      centreOfMassDrop: 0.8,
      rollStability: 1.25,
      gears: [3.6, 2.4, 1.7, 1.25, 1.0, 0.8],
      boostForce: 20000,
      durability: 2.2,
    ),
    CarClass.tractor => const CarHandling(
      carClass: CarClass.tractor,
      mass: 2400,
      engineTorque: 900,
      topSpeed: 24,
      frontGrip: 1.2,
      rearGrip: 1.2,
      traction: 1.6,
      steerAngle: 0.6,
      drive: VehicleDrive3D.all,
      suspensionFrequency: 1.8,
      suspensionTravel: 0.3,
      antiRoll: 8000,
      centreOfMassDrop: 0.6,
      rollStability: 1.45,
      gears: [4.0, 2.8, 2.0, 1.5],
      boostForce: 15000,
      durability: 2.0,
    ),
  };

  /// These numbers with some changed.
  CarHandling copyWith({
    double? mass,
    double? engineTorque,
    double? topSpeed,
    double? frontGrip,
    double? rearGrip,
    double? traction,
    double? boostForce,
  }) => CarHandling(
    carClass: carClass,
    mass: mass ?? this.mass,
    engineTorque: engineTorque ?? this.engineTorque,
    topSpeed: topSpeed ?? this.topSpeed,
    frontGrip: frontGrip ?? this.frontGrip,
    rearGrip: rearGrip ?? this.rearGrip,
    traction: traction ?? this.traction,
    steerAngle: steerAngle,
    drive: drive,
    suspensionFrequency: suspensionFrequency,
    suspensionTravel: suspensionTravel,
    antiRoll: antiRoll,
    centreOfMassDrop: centreOfMassDrop,
    rollStability: rollStability,
    bodyHeight: bodyHeight,
    gears: gears,
    finalDrive: finalDrive,
    boostForce: boostForce ?? this.boostForce,
    durability: durability,
  );
}

/// Where a car model's wheels and body are, in the engine's axes and at the
/// scale it is drawn (the game reads them from the model).
final class CarShape {
  /// A shape.
  const CarShape({
    required this.bodyMin,
    required this.bodyMax,
    required this.frontLeftWheel,
    required this.rearLeftWheel,
    required this.frontRadius,
    required this.rearRadius,
    required this.wheelWidth,
  });

  /// The body's bounds, entity space (engine axes, scaled).
  final Vector3 bodyMin, bodyMax;

  /// The front-left and rear-left wheels' centres, entity space.
  final Vector3 frontLeftWheel, rearLeftWheel;

  /// Wheel radii and width, metres.
  final double frontRadius, rearRadius, wheelWidth;
}

/// Builds the physics side of a car from its [CarShape] and [CarHandling]:
/// its collider (a box round the body, its floor clear of the road), its
/// rigid body and its wheeled vehicle.
abstract final class CarSetup {
  /// The components a car's entity needs to drive (the game adds its
  /// model, its race and its name). [shape] is in metres; when the entity
  /// is drawn [scale]d (its model bigger than authored), its collider, which
  /// follows the entity's scale, is given in the model's own units.
  static List<Component> physics(CarShape shape, CarHandling h, {double scale = 1}) {
    final min = shape.bodyMin, max = shape.bodyMax;
    final travel = h.suspensionTravel;
    // The springs hang the wheels from just above their centres; at rest
    // the wheels sit where the model shows them.
    final attachLift = travel * 0.6;
    Vector3 attach(Vector3 wheel) => Vector3(wheel.x, wheel.y - attachLift, wheel.z);
    // The collider: the body from its roof down to just above the wheels'
    // centres (so it never drags on the road), and at least as wide and
    // long as the wheels, so the body meets a wall before a wheel does.
    final fl = shape.frontLeftWheel, rl = shape.rearLeftWheel;
    final floor = math.min(fl.y, rl.y) - 0.05;
    final road = (fl.y + shape.frontRadius + rl.y + shape.rearRadius) / 2;
    final reach = h.bodyHeight;
    // +Y down: min.y is the roof.
    final top = reach == null ? min.y : math.max(min.y, road - reach);
    final height = math.max(0.25, floor - top);
    final halfX = math.max((max.x - min.x) * 0.46, math.max(fl.x.abs(), rl.x.abs()) + shape.wheelWidth / 2);
    final front = math.min(min.z * 0.95, fl.z - shape.frontRadius); // -Z is ahead
    final back = math.max(max.z * 0.95, rl.z + shape.rearRadius);
    final size = Vector3(halfX * 2, height, back - front);
    final centre = Vector3((max.x + min.x) / 2, top + height / 2, (front + back) / 2);
    // Its centre of mass: low enough that a steady turn slides it before it
    // lifts a wheel (see CarHandling.rollStability), never at the road.
    final middle = road - centre.y; // how high its collider's middle is
    final halfTrack = (fl.x.abs() + rl.x.abs()) / 2;
    final stable = halfTrack / (h.rollStability * h.peakGrip);
    final drop = math.min(math.max(h.centreOfMassDrop, middle - stable), middle - 0.1);
    return [
      Collider3DComponent(size: size / scale, offset: centre / scale),
      RigidBody3DComponent(
        mass: h.mass,
        friction: 0.35,
        restitution: 0.1,
        linearDamping: 0.02,
        angularDamping: 0.3,
        canSleep: false,
        continuousCollision: true,
      ),
      WheeledVehicle3DComponent(
        frontWheel: attach(shape.frontLeftWheel),
        rearWheel: attach(shape.rearLeftWheel),
        frontWheelRadius: shape.frontRadius,
        rearWheelRadius: shape.rearRadius,
        wheelWidth: shape.wheelWidth,
        suspensionMinLength: 0.02,
        suspensionMaxLength: attachLift + travel * 0.5,
        suspensionFrequency: h.suspensionFrequency,
        // Well damped: a car rocked onto two wheels settles, not swings
        // from side to side.
        suspensionDamping: 0.75,
        maxSteerAngle: h.steerAngle,
        drive: h.drive,
        frontGrip: h.frontGrip,
        rearGrip: h.rearGrip,
        traction: h.traction,
        maxBrakeTorque: h.mass * 1.6,
        maxHandBrakeTorque: h.mass * 3.0,
        engineTorque: h.engineTorque,
        engineMinRpm: 1000,
        engineMaxRpm: 7000,
        gearRatios: List.of(h.gears),
        shiftUpRpm: 5600,
        shiftDownRpm: 2600,
        differentialRatio: h.finalDrive,
        antiRollStiffness: h.antiRoll,
        // No limit: a car on two wheels drops back onto four or, past its
        // tipping point, rolls (the race puts it back on the road). A limit
        // held it on two wheels at that angle, neither falling nor rolling.
        maxPitchRollAngle: math.pi,
        centerOfMassOffset: Vector3(0, drop, 0),
      ),
    ];
  }

  /// A [RaceCar3DComponent] for [h], driven by [driver].
  static RaceCar3DComponent race(
    CarHandling h, {
    required String carId,
    String displayName = '',
    RaceDriverKind driver = RaceDriverKind.ai,
    int player = 0,
    double skill = 0.8,
    int grid = -1,
    bool usesItems = false,
  }) => RaceCar3DComponent(
    driver: driver,
    player: player,
    carId: carId,
    displayName: displayName,
    skill: skill,
    topSpeed: h.topSpeed,
    boostForce: h.boostForce,
    usesItems: usesItems,
    durability: h.durability,
    grid: grid,
    // A little inside what its tyres hold, so the computer's line keeps it
    // on four wheels.
    cornerGrip: 9.81 * h.peakGrip * 0.85,
  );
}
