# Just Racing Kit

Racing gameplay for [Just Game Engine](https://engine.justunknown.com/) in 3-D, on the engine's wheeled vehicles (Jolt Physics): player and AI drivers, races with laps, positions and respawns, kart items, damage and debris, chase and TV cameras, ghost laps and replays, and a second camera view for split-screen.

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
