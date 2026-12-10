/// Racing gameplay for just_game_engine: in 3-D on Jolt's wheeled vehicles
/// (the engine's `WheeledVehicle3DComponent`), and top-down in 2-D on Box2D.
///
/// - [RaceCar3DComponent]: a car in a race, driven by a player
///   ([HumanDriverSystem]: throttle, brakes that reverse, smoothed steering,
///   a drift that charges a mini-turbo) or the computer ([AiDriverSystem]:
///   the racing line, braking for corners, overtaking, items, a rubber
///   band); [CarAssistSystem] adds downforce, grass, turbos and spin-outs.
/// - The track: [RaceTrack3DComponent], its [RaceWaypoint3DComponent]s (the
///   racing line, a [TrackLine]) and [RaceGridSlot3DComponent]s.
///   [RaceSystem] runs the countdown, laps, standings, wrong way, respawns
///   and finish, firing [RaceEvent]s.
/// - Kart items: [ItemBox3DComponent], [BoostPad3DComponent], turbos, cones,
///   tyres and shields ([ItemSystem]).
/// - Damage and debris ([DamageSystem]) and puffs of smoke, dust and flame
///   ([PuffSystem]).
/// - Cameras: [RaceCamera] (chase, far, hood, orbit, TV from
///   [TrackCamera3DComponent]s) moved by [RaceCameraSystem];
///   [RaceCameraView] draws a second camera for split-screen.
/// - Ghost laps and replays ([RaceRecorderSystem], [GhostLap], [PoseTape]).
/// - [CarHandling] and [CarSetup]: a car's physics from its shape and class.
/// - Top-down 2-D: [RaceCar2DComponent] on a [TopDownCar2DComponent]
///   ([TopDownCarSystem]: engine, brakes, tyre grip and drifts on a
///   `RigidBody2DComponent`), driven by [HumanDriver2DSystem] or
///   [AiDriver2DSystem]; the track is a [RaceTrack2DComponent] with
///   [RaceWaypoint2DComponent]s and [RaceGridSlot2DComponent]s, raced by
///   [RaceSystem2D] under the same rules and events; [RaceCamera2D] leads the
///   car, [RaceRecorder2DSystem] keeps the ghost.
///
/// [RacingKit] installs it all ([RacingKit.systems] for 3-D,
/// [RacingKit.systems2D] for 2-D). This library never reaches the editor: its
/// design-time half is `package:just_racing_kit/editor.dart`.
library;

export 'src/camera/race_camera.dart';
export 'src/camera/race_camera_2d.dart';
export 'src/components/racing_components.dart';
export 'src/components/racing_components_2d.dart';
export 'src/damage/damage_system.dart';
export 'src/drive/driver_systems.dart';
export 'src/drive/driver_systems_2d.dart';
export 'src/items/item_system.dart';
export 'src/kit/car_setup.dart';
export 'src/kit/racing_definitions.dart';
export 'src/kit/racing_kit.dart';
export 'src/race/race_events.dart';
export 'src/race/race_system.dart';
export 'src/replay/race_replay.dart';
export 'src/track/track_line.dart';
export 'src/view/race_camera_view.dart';
