# Just Racing Kit

Racing gameplay for [Just Game Engine](https://engine.justunknown.com/) in 3-D, on the engine's wheeled vehicles (Jolt Physics): player and AI drivers, races with laps, positions and respawns, kart items, damage and debris, chase and TV cameras, ghost laps and replays, and a second camera view for split-screen. And top-down in 2-D, on Box2D, under the same race rules.

```dart
final engine = Engine(config: EngineConfig(
  extensions: [RacingKit.extension],
  services: [Graphics3D(), Physics3D()],
));
await engine.initialize();
RacingKit.registerSystems(
  engine.world,
  sources: (player) => [(engine.input.actionsFor(player) ?? engine.input.actions, 'driver')],
);
```

A car is an entity with a model, `CarSetup.physics(shape, handling)` (its collider, rigid body and `WheeledVehicle3DComponent`), a `RaceCar3DComponent` and four wheel entities with `VehicleWheel3DComponent`. A track is a `RaceTrack3DComponent`, its racing line of `RaceWaypoint3DComponent`s and its `RaceGridSlot3DComponent`s. The game's pubspec builds Jolt:

```yaml
hooks:
  user_defines:
    just_jolt:
      build: true
```

Driving actions (map of your choice): `accelerate`, `brake`, `steer`, `handbrake`, `item`, `respawn`, `lookBack` (`RacingControls` renames them).

The design-time half, `package:just_racing_kit/editor.dart`, adds `RacingModule` to the editor.

## Top-down 2-D

A 2-D race needs no 3-D services:

```dart
final engine = Engine(config: EngineConfig(extensions: [RacingKit.extension]));
await engine.initialize();
RacingKit.registerSystems2D(
  engine.world,
  sources: (player) => [(engine.input.actionsFor(player) ?? engine.input.actions, 'driver')],
);
```

A car is an entity with a sprite, a dynamic `RigidBody2DComponent` with `gravityScale: 0` (Box2D keeps its collisions), a `Collider2DComponent`, a `TopDownCar2DComponent` (engine, brakes, tyre grip, drifts: `TopDownCarSystem` drives it) and a `RaceCar2DComponent`. At angle 0 a car faces +X. A track is a `RaceTrack2DComponent` (its `unitsPerMetre` says how the rules read distances), `RaceWaypoint2DComponent`s and `RaceGridSlot2DComponent`s; walls are static colliders. `RaceSystem2D` runs the same countdown, laps, standings, wrong way and respawns as `RaceSystem`, with the same `RaceEvent`s. `RaceCamera2D` (in `RaceCamera2DSystem.cameras`) films a car from above, leading it the way it goes; `RaceRecorder2DSystem` keeps the best lap as a ghost (`GhostLap`, `CarRig2D`).
