import 'dart:math' as math;

import 'package:just_game_engine/just_game_engine.dart';

import '../camera/race_camera.dart';
import '../damage/damage_system.dart';
import '../drive/driver_systems.dart';
import '../items/item_system.dart';
import '../race/race_system.dart';
import '../replay/race_replay.dart';
import 'racing_definitions.dart';

/// The racing kit's front door.
///
/// ```dart
/// final engine = Engine(config: EngineConfig(
///   extensions: [RacingKit.extension],
///   services: [Graphics3D(), Physics3D()],
/// ));
/// await engine.initialize();
/// RacingKit.registerSystems(
///   engine.world,
///   sources: (player) => [(engine.input.actionsFor(player) ?? engine.input.actions, 'driver')],
/// );
/// ```
///
/// `Graphics3D` and `Physics3D` are in
/// `package:just_game_engine/just_game_engine_3d.dart`; the game's pubspec
/// builds Jolt (`hooks: user_defines: just_jolt: build: true`), whose
/// wheeled vehicles the cars are.
abstract final class RacingKit {
  /// Give it to the engine: the kit's components (saved, loaded, shown in
  /// the editor).
  static const ContextExtension extension = _RacingKitExtension();

  /// What [extension] does, for a context of your own.
  static void install(EngineContext context) {
    context.install(BuiltInComponents.extension);
    context.definitions.registerAll(RacingDefinitions.all, ifAbsent: true);
  }

  /// The kit's systems: players' and the computer's drivers, the arcade
  /// assists, the race, items, damage and puffs, the cameras and the
  /// recorder. Players' controls come from [sources]; [seed] makes the
  /// computer's choices repeatable.
  static List<System> systems({
    required DriverInputSources sources,
    RacingControls controls = const RacingControls(),
    RacingItemModels items = const RacingItemModels(),
    RacingDebrisModels debris = const RacingDebrisModels(),
    double countdown = 3,
    bool damage = true,
    int seed = 1,
  }) => [
    HumanDriverSystem(sources: sources, controls: controls),
    AiDriverSystem(random: math.Random(seed)),
    CarAssistSystem(),
    RaceSystem(countdownSeconds: countdown),
    ItemSystem(models: items, random: math.Random(seed + 1)),
    DamageSystem(debris: debris, random: math.Random(seed + 2), enabled: damage),
    PuffSystem(random: math.Random(seed + 3)),
    RaceRecorderSystem(),
    RaceCameraSystem(),
  ];

  /// Adds [systems] to [world].
  static void registerSystems(
    World world, {
    required DriverInputSources sources,
    RacingControls controls = const RacingControls(),
    RacingItemModels items = const RacingItemModels(),
    RacingDebrisModels debris = const RacingDebrisModels(),
    double countdown = 3,
    bool damage = true,
    int seed = 1,
  }) {
    for (final system in systems(
      sources: sources,
      controls: controls,
      items: items,
      debris: debris,
      countdown: countdown,
      damage: damage,
      seed: seed,
    )) {
      world.addSystem(system);
    }
  }
}

final class _RacingKitExtension implements RefreshableExtension {
  const _RacingKitExtension();

  @override
  String get id => 'just_racing_kit';

  @override
  void install(EngineContext context) => RacingKit.install(context);

  @override
  void refresh(EngineContext context) => context.definitions.refresh(RacingDefinitions.all);
}
