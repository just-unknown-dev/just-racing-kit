// Top-down 2-D racing on Box2D: the racing line on a 2-D plane (right is the
// driver's right on a screen whose +Y is down), two computer drivers racing
// a lap of an oval to the finish, a car held on its grid slot until the
// green light, and one far off the road put back on it.

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:just_game_engine/just_game_engine.dart';
import 'package:just_racing_kit/just_racing_kit.dart';

const _dt = 1 / 60;

/// An oval 2400 x 1500 units, its left side at x = 0: run from the origin up
/// the screen (-Y), so clockwise.
Vector3 _oval(double a) => Vector3(1200 - 1200 * math.cos(a), -750 * math.sin(a), 0);

World _world({int laps = 1}) {
  final physics = PhysicsEngineFactory.create2D()
    ..initialize()
    ..setGravity(0, 0);
  final context = EngineContext(extensions: [BuiltInComponents.extension])..install(RacingKit.extension);
  final world = World(context: context)..initialize();
  world.addSystem(Physics2DSystem(physics));
  RacingKit.registerSystems2D(world, sources: (_) => const [], countdown: 1);
  addTearDown(() {
    world.dispose();
    physics.dispose();
    context.dispose();
  });
  world.createEntityWithComponents([
    TransformComponent(),
    RaceTrack2DComponent(laps: laps, trackName: 'Oval', halfWidth: 120),
  ], name: 'Track');
  const n = 32;
  for (var i = 0; i < n; i++) {
    world.createEntityWithComponents([
      TransformComponent(position: _oval(i / n * 2 * math.pi)),
      RaceWaypoint2DComponent(order: i),
    ], name: 'Line $i');
  }
  // Two slots behind the line, side by side, facing up the screen.
  for (var i = 0; i < 2; i++) {
    world.createEntityWithComponents([
      TransformComponent(position: Vector3(i == 0 ? -40 : 40, 100 + i * 90, 0), angle: -math.pi / 2),
      RaceGridSlot2DComponent(slot: i),
    ], name: 'Grid $i');
  }
  return world;
}

Entity _car(World world, int grid, {RaceDriverKind driver = RaceDriverKind.ai}) => world.createEntityWithComponents([
  TransformComponent(position: Vector3(600 + grid * 100.0, 600, 0)),
  RigidBody2DComponent(gravityScale: 0, linearDamping: 0, angularDamping: 0, friction: 0.3),
  Collider2DComponent(size: Vector2(64, 32)),
  TopDownCar2DComponent(),
  RaceCar2DComponent(carId: 'test', displayName: 'Car $grid', driver: driver, grid: grid, skill: 1),
], name: 'Car $grid');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('a racing line on a 2-D plane', () {
    // A square run clockwise on screen: right along +X, then down +Y.
    final line = TrackLine(
      [Vector3(0, 0, 0), Vector3(1000, 0, 0), Vector3(1000, 1000, 0), Vector3(0, 1000, 0)],
      halfWidth: 100,
      plane: TrackPlane.xy,
    );

    test('measures along the line and to the driver\'s right', () {
      expect(line.length, closeTo(4000, 1e-6));
      // Driving +X with +Y down the screen, the driver's right is +Y.
      final p = line.project(Vector3(400, 30, 0));
      expect(p.distance, closeTo(400, 1e-6));
      expect(p.lateral, closeTo(30, 1e-6));
      expect(line.project(Vector3(400, -30, 0)).lateral, closeTo(-30, 1e-6));
      final o = line.offsetPoint(400, 30);
      expect(o.x, closeTo(400, 1e-6));
      expect(o.y, closeTo(30, 1e-6));
    });

    test('a clockwise corner turns right, and faces cars by their 2-D angle', () {
      expect(line.turnAhead(900, 200), greaterThan(0), reason: 'clockwise on screen is to the right');
      expect(line.yawAt(400), closeTo(0, 1e-6), reason: '+X is angle 0');
      expect(line.yawAt(1500), closeTo(math.pi / 2, 1e-6), reason: 'down the screen');
      expect(line.curvatureAhead(400, 100), closeTo(0, 1e-6));
    });
  });

  test('two computer drivers race a lap to the finish', () {
    final world = _world();
    final a = _car(world, 0);
    final b = _car(world, 1);
    final events = <RaceEvent>[];
    world.events.on<RaceStartEvent>(events.add);
    world.events.on<RaceFinishEvent>(events.add);
    world.events.on<RaceOverEvent>(events.add);
    world.events.on<RaceRespawnEvent>(events.add);
    final race = world.getSystem<RaceSystem2D>()!;
    var steps = 0;
    while (race.state.phase != RacePhase.finished && steps < 60 * 120) {
      world.update(_dt);
      steps++;
    }
    final ca = a.getComponent<RaceCar2DComponent>()!;
    final cb = b.getComponent<RaceCar2DComponent>()!;
    expect(race.state.phase, RacePhase.finished, reason: 'after ${steps / 60} s: ${ca.progress} / ${cb.progress}');
    expect(events.whereType<RaceStartEvent>(), hasLength(1));
    expect(events.whereType<RaceFinishEvent>(), hasLength(2));
    expect(events.whereType<RaceOverEvent>(), hasLength(1));
    expect({ca.place, cb.place}, {1, 2});
    expect(events.whereType<RaceRespawnEvent>(), isEmpty, reason: 'never lost');
    for (final c in [ca, cb]) {
      expect(c.lapTimes, hasLength(1));
      // About 6200 units round, at most 460 a second.
      expect(c.bestLap, greaterThan(13));
      expect(c.bestLap, lessThan(60));
    }
  });

  test('a car is held on its grid slot until the green light, then drives up the screen', () {
    final world = _world();
    final car = _car(world, 0);
    final t = car.getComponent<TransformComponent>()!;
    final race = world.getSystem<RaceSystem2D>()!;
    world.update(_dt);
    final start = Vector3.copy(t.position);
    expect(start.x, closeTo(-40, 1));
    expect(start.y, closeTo(100, 1), reason: 'put on its slot');
    expect(t.angle, closeTo(-math.pi / 2, 1e-3));
    while (race.state.phase != RacePhase.racing) {
      world.update(_dt);
      expect(t.position.y, closeTo(start.y, 1), reason: 'held');
    }
    for (var i = 0; i < 120; i++) {
      world.update(_dt);
    }
    expect(t.position.y, lessThan(start.y - 200), reason: 'off it goes');
    final c = car.getComponent<RaceCar2DComponent>()!;
    expect(c.lap, 1);
    expect(c.wrongWay, isFalse);
    expect(c.offRoad, isFalse);
  });

  test('a car far off the track is put back on the road, facing along it', () {
    final world = _world();
    final car = _car(world, 0);
    final race = world.getSystem<RaceSystem2D>()!;
    while (race.state.phase != RacePhase.racing) {
      world.update(_dt);
    }
    for (var i = 0; i < 120; i++) {
      world.update(_dt);
    }
    var respawned = false;
    world.events.on<RaceRespawnEvent>((_) => respawned = true);
    final t = car.getComponent<TransformComponent>()!;
    t.position.setValues(1200, 0, 0); // the infield, 750 units from the road
    for (var i = 0; i < 60 * 5 && !respawned; i++) {
      world.update(_dt);
    }
    expect(respawned, isTrue);
    world.update(_dt);
    final place = race.state.line!.project(t.position);
    expect(place.lateral.abs(), lessThan(120), reason: 'on the road');
    final heading = race.state.line!.yawAt(place.distance);
    final d = math.atan2(math.sin(t.angle - heading), math.cos(t.angle - heading));
    expect(d.abs(), lessThan(0.3), reason: 'facing along it');
  });
}
