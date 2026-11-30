// A whole race on Jolt: two computer drivers in family cars on an oval,
// through the countdown, a lap each, to the finish and the results; and a
// player's car held on the grid until the green light.

import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:just_game_engine/just_game_engine.dart';
import 'package:just_game_engine/just_game_engine_3d.dart';
import 'package:just_racing_kit/just_racing_kit.dart';

const _dt = 1 / 60;
final _backend = JoltPhysicsEngine();

/// A family car about 4.2 m long, its origin on the ground (+Y down).
final _shape = CarShape(
  bodyMin: Vector3(-0.9, -1.3, -2.1),
  bodyMax: Vector3(0.9, -0.15, 2.1),
  frontLeftWheel: Vector3(0.8, -0.35, -1.3),
  rearLeftWheel: Vector3(0.8, -0.35, 1.3),
  frontRadius: 0.35,
  rearRadius: 0.35,
  wheelWidth: 0.25,
);

World _world({int laps = 1}) {
  final physics = _backend.createWorld(Physics3DWorldSettings());
  final context = EngineContext(extensions: [BuiltInComponents.extension])..install(RacingKit.extension);
  final world = World(context: context)..initialize();
  world.addSystem(Physics3DSystem(physics));
  RacingKit.registerSystems(world, sources: (_) => const [], countdown: 1);
  addTearDown(() {
    world.dispose();
    physics.dispose();
    context.dispose();
  });
  world.createEntityWithComponents([
    TransformComponent(position: Vector3(0, 0.5, 0)),
    Collider3DComponent(size: Vector3(400, 1, 400)),
    RigidBody3DComponent(bodyType: Body3DType.static, friction: 1),
  ], name: 'Ground');
  world.createEntityWithComponents([
    TransformComponent(),
    RaceTrack3DComponent(laps: laps, trackName: 'Oval', halfWidth: 8),
  ], name: 'Track');
  // An oval 160 m x 100 m, run anticlockwise from the origin along -Z.
  const n = 24;
  for (var i = 0; i < n; i++) {
    final a = i / n * 2 * math.pi;
    world.createEntityWithComponents([
      TransformComponent(position: Vector3(50 - 50 * math.cos(a), 0, -80 * math.sin(a))),
      RaceWaypoint3DComponent(order: i),
    ], name: 'Line $i');
  }
  // Two slots behind the line, side by side, facing -Z.
  for (var i = 0; i < 2; i++) {
    world.createEntityWithComponents([
      TransformComponent(position: Vector3(i == 0 ? -2.5 : 2.5, -0.6, 8 + i * 6)),
      RaceGridSlot3DComponent(slot: i),
    ], name: 'Grid $i');
  }
  return world;
}

Entity _car(World world, int grid, {RaceDriverKind driver = RaceDriverKind.ai}) {
  final h = CarHandling.of(CarClass.sedan);
  return world.createEntityWithComponents([
    TransformComponent(position: Vector3(grid * 10.0, -0.6, 40)),
    ...CarSetup.physics(_shape, h),
    CarSetup.race(h, carId: 'sedan', displayName: 'Car $grid', driver: driver, grid: grid, skill: 1),
  ], name: 'Car $grid');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('two computer drivers race a lap to the finish', () {
    final world = _world();
    final a = _car(world, 0);
    final b = _car(world, 1);
    final events = <RaceEvent>[];
    world.events.on<RaceCountdownEvent>(events.add);
    world.events.on<RaceStartEvent>(events.add);
    world.events.on<RaceLapEvent>(events.add);
    world.events.on<RaceFinishEvent>(events.add);
    world.events.on<RaceOverEvent>(events.add);
    final race = world.getSystem<RaceSystem>()!;
    var steps = 0;
    while (race.state.phase != RacePhase.finished && steps < 60 * 150) {
      world.update(_dt);
      steps++;
    }
    final ca = a.getComponent<RaceCar3DComponent>()!;
    final cb = b.getComponent<RaceCar3DComponent>()!;
    expect(race.state.phase, RacePhase.finished, reason: 'after ${steps / 60} s: ${ca.progress} / ${cb.progress}');
    expect(events.whereType<RaceCountdownEvent>().map((e) => e.number), [1]);
    expect(events.whereType<RaceStartEvent>(), hasLength(1));
    expect(events.whereType<RaceFinishEvent>(), hasLength(2));
    expect(events.whereType<RaceOverEvent>(), hasLength(1));
    expect({ca.place, cb.place}, {1, 2});
    expect(ca.finished && cb.finished, isTrue);
    for (final c in [ca, cb]) {
      expect(c.lapTimes, hasLength(1));
      expect(c.bestLap, greaterThan(10), reason: 'a 400 m lap');
      expect(c.bestLap, lessThan(90));
    }
    expect(race.state.standings.first.getComponent<RaceCar3DComponent>()!.place, 1);
  });

  test('a car deleted mid-race stays on the replay where it was last seen', () {
    final world = _world(laps: 3);
    _car(world, 0);
    final gone = _car(world, 1);
    final recorder = world.getSystem<RaceRecorderSystem>()!;
    for (var i = 0; i < 60 * 4; i++) {
      world.update(_dt);
    }
    final before = recorder.replay!.frames;
    expect(before, greaterThan(0));
    world.destroyEntity(gone);
    for (var i = 0; i < 60; i++) {
      world.update(_dt);
    }
    final tape = recorder.replay!;
    expect(tape.frames, greaterThan(before), reason: 'still recording');
    // Played back, the rigs pose without trouble, the gone one left alone.
    tape.play(recorder.replayRigs, tape.frames / tape.rate - 0.01);
  });

  test('a car is held on the grid until the green light', () {
    final world = _world();
    final car = _car(world, 0, driver: RaceDriverKind.ai);
    final t = car.getComponent<TransformComponent>()!;
    final race = world.getSystem<RaceSystem>()!;
    world.update(_dt);
    final start = Vector3.copy(t.position);
    expect(start.z, closeTo(8, 0.5), reason: 'put on its slot');
    while (race.state.phase != RacePhase.racing) {
      world.update(_dt);
      expect(t.position.z, closeTo(start.z, 0.5), reason: 'held');
    }
    for (var i = 0; i < 180; i++) {
      world.update(_dt);
    }
    expect(t.position.z, lessThan(start.z - 10), reason: 'off it goes along -Z');
    final c = car.getComponent<RaceCar3DComponent>()!;
    expect(c.lap, 1);
    expect(c.wrongWay, isFalse);
  });

  test('the world shifting mid-race: no respawn, no lap or place lost, the line and replay moved with it', () {
    final world = _world(laps: 2);
    final car = _car(world, 0);
    final race = world.getSystem<RaceSystem>()!;
    final recorder = world.getSystem<RaceRecorderSystem>()!;
    while (race.state.phase != RacePhase.racing) {
      world.update(_dt);
    }
    for (var i = 0; i < 60 * 4; i++) {
      world.update(_dt);
    }
    final c = car.getComponent<RaceCar3DComponent>()!;
    final t = car.getComponent<TransformComponent>()!;
    var respawned = false;
    world.events.on<RaceRespawnEvent>((_) => respawned = true);
    final progress = c.progress;
    final speed = c.speed;
    final tape = recorder.replay!;
    final frames = tape.frames;
    final stride = tape.data.length ~/ frames;
    final at = (frames - 1) * stride; // the last frame, the car's body first
    final taped = Vector3(tape.data[at], tape.data[at + 1], tape.data[at + 2]);

    final by = Vector3(1024, 0, -512);
    world.floatingOrigin.shift(by);
    world.update(_dt);
    expect(respawned, isFalse, reason: 'still on the road');
    expect(c.progress, closeTo(progress, 1), reason: 'the same place round the lap');
    expect(c.wrongWay, isFalse);
    expect(race.state.line!.project(t.position).lateral.abs(), lessThan(8), reason: 'the line moved too');
    final now = Vector3(tape.data[at], tape.data[at + 1], tape.data[at + 2]);
    expect(now.x, closeTo(taped.x - 1024, 1e-3), reason: 'what was taped, moved with the world');
    expect(now.z, closeTo(taped.z + 512, 1e-3));
    for (var i = 0; i < 120; i++) {
      world.update(_dt);
    }
    expect(respawned, isFalse);
    expect(c.speed, greaterThan(speed * 0.5), reason: 'driving on');
    expect(c.progress, greaterThan(progress));
    expect(c.lap, 1);
  });

  test('a car far off the track is put back on the road, facing along it', () {
    final world = _world();
    final car = _car(world, 0);
    final race = world.getSystem<RaceSystem>()!;
    while (race.state.phase != RacePhase.racing) {
      world.update(_dt);
    }
    for (var i = 0; i < 60; i++) {
      world.update(_dt);
    }
    final t = car.getComponent<TransformComponent>()!;
    t.position.setValues(-60, -1, -40);
    var respawned = false;
    world.events.on<RaceRespawnEvent>((_) => respawned = true);
    for (var i = 0; i < 10 && !respawned; i++) {
      world.update(_dt);
    }
    expect(respawned, isTrue);
    final c = car.getComponent<RaceCar3DComponent>()!;
    final line = race.state.line!;
    final place = line.project(t.position);
    expect(place.lateral.abs(), lessThan(7), reason: 'on the road');
    expect(c.ghostTime, greaterThan(0));
    for (var i = 0; i < 120; i++) {
      world.update(_dt);
    }
    expect(c.wrongWay, isFalse);
    expect(c.speed, greaterThan(3), reason: 'driving on');
  });
}
