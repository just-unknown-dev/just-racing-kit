/// Racing gameplay for just_game_engine in 3-D, on Jolt's wheeled vehicles
/// (the engine's `WheeledVehicle3DComponent`).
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
///
/// [RacingKit] installs it all. This library never reaches the editor: its
/// design-time half is `package:just_racing_kit/editor.dart`.
library;

export 'src/camera/race_camera.dart';
export 'src/components/racing_components.dart';
export 'src/damage/damage_system.dart';
export 'src/drive/driver_systems.dart';
export 'src/items/item_system.dart';
export 'src/kit/car_setup.dart';
export 'src/kit/racing_definitions.dart';
export 'src/kit/racing_kit.dart';
export 'src/race/race_events.dart';
export 'src/race/race_system.dart';
export 'src/replay/race_replay.dart';
export 'src/track/track_line.dart';
export 'src/view/race_camera_view.dart';
