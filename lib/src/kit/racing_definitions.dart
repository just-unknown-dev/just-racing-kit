import 'package:flutter/material.dart' show Color, IconData, Icons;
import 'package:just_game_engine/just_game_engine.dart';

import '../components/racing_components.dart';

/// How the racing kit's components are saved and shown in the editor: 3-D
/// components in the `Racing` group.
abstract final class RacingDefinitions {
  static const String _group = 'Racing';
  static const Color _accent = Color(0xFFF5746F);

  static const _driver = EnumFieldType(RaceDriverKind.values, fallback: RaceDriverKind.ai, id: 'racing.driver');
  static const _metres = ScrubHint(step: 0.1, fractionDigits: 1, suffix: 'm');
  static const _seconds = ScrubHint(step: 0.1, fractionDigits: 1, suffix: 's');

  static ComponentHints _hints(
    String name,
    String description,
    IconData icon, {
    Map<String, FieldHint> fields = const {},
    Map<String, List<String>>? groups,
  }) => ComponentHints(
    dimensions: Dimensions.threeD,
    name: name,
    group: _group,
    description: description,
    icon: icon,
    accentColor: _accent,
    fields: fields,
    fieldGroups: groups,
  );

  static FieldDefinition _d<T extends Component>(
    String name,
    double Function(T c) read,
    void Function(T c, double v) write, {
    double? min,
    double? max,
  }) => FieldDefinition(
    name: name,
    kind: FieldTypes.decimal,
    read: (c) => read(c as T),
    write: (c, v) => write(c as T, (v as num).toDouble()),
    min: min,
    max: max,
  );

  static FieldDefinition _i<T extends Component>(
    String name,
    int Function(T c) read,
    void Function(T c, int v) write, {
    double? min,
    double? max,
  }) => FieldDefinition(
    name: name,
    kind: FieldTypes.integer,
    read: (c) => read(c as T),
    write: (c, v) => write(c as T, (v as num).toInt()),
    min: min,
    max: max,
  );

  static FieldDefinition _b<T extends Component>(
    String name,
    bool Function(T c) read,
    void Function(T c, bool v) write,
  ) => FieldDefinition(
    name: name,
    kind: FieldTypes.boolean,
    read: (c) => read(c as T),
    write: (c, v) => write(c as T, v as bool),
  );

  static FieldDefinition _s<T extends Component>(
    String name,
    String Function(T c) read,
    void Function(T c, String v) write,
  ) => FieldDefinition(
    name: name,
    kind: FieldTypes.text,
    read: (c) => read(c as T),
    write: (c, v) => write(c as T, v as String? ?? ''),
  );

  /// [RaceCar3DComponent].
  static ComponentDefinition<RaceCar3DComponent> get raceCar => ComponentDefinition<RaceCar3DComponent>(
    type: 'RaceCar3DComponent',
    id: 'race_car_3d_4d1f9a02',
    create: RaceCar3DComponent.new,
    hints: _hints(
      'Race Car',
      'A car in the race (with a Wheeled Vehicle 3D): who drives it, how fast it may go, its turbo and items.',
      Icons.sports_score,
      groups: const {
        'Driver': ['driver', 'player', 'skill', 'grid'],
        'Car': ['carId', 'displayName', 'topSpeed', 'cornerGrip', 'boostForce', 'durability', 'usesItems'],
      },
      fields: {
        'driver': const FieldHint(label: 'Driver'),
        'player': const FieldHint(label: 'Player', description: '0 is player 1.'),
        'skill': const FieldHint(label: 'AI skill', description: '0 gentle, 1 flat out.'),
        'grid': const FieldHint(label: 'Grid slot', description: '-1 starts where it stands.'),
        'carId': const FieldHint(label: 'Car'),
        'displayName': const FieldHint(label: 'Name'),
        'topSpeed': const FieldHint(label: 'Top speed', scrub: ScrubHint(step: 0.5, fractionDigits: 1, suffix: 'm/s')),
        'cornerGrip': const FieldHint(
          label: 'AI corner grip',
          description: 'How hard the computer takes corners in it.',
          scrub: ScrubHint(step: 0.1, fractionDigits: 1, suffix: 'm/s²'),
        ),
        'boostForce': const FieldHint(label: 'Turbo force', scrub: ScrubHint(step: 100, fractionDigits: 0, suffix: 'N')),
        'durability': const FieldHint(label: 'Durability', description: '1 a car, 2 a truck.'),
        'usesItems': const FieldHint(label: 'Uses items'),
      },
    ),
    fields: [
      FieldDefinition(
        name: 'driver',
        kind: _driver,
        read: (c) => (c as RaceCar3DComponent).driver,
        write: (c, v) => (c as RaceCar3DComponent).driver = v as RaceDriverKind,
      ),
      _i<RaceCar3DComponent>('player', (c) => c.player, (c, v) => c.player = v, min: 0, max: 3),
      _d<RaceCar3DComponent>('skill', (c) => c.skill, (c, v) => c.skill = v, min: 0, max: 1),
      _i<RaceCar3DComponent>('grid', (c) => c.grid, (c, v) => c.grid = v, min: -1),
      _s<RaceCar3DComponent>('carId', (c) => c.carId, (c, v) => c.carId = v),
      _s<RaceCar3DComponent>('displayName', (c) => c.displayName, (c, v) => c.displayName = v),
      _d<RaceCar3DComponent>('topSpeed', (c) => c.topSpeed, (c, v) => c.topSpeed = v, min: 1),
      _d<RaceCar3DComponent>('cornerGrip', (c) => c.cornerGrip, (c, v) => c.cornerGrip = v, min: 1),
      _d<RaceCar3DComponent>('boostForce', (c) => c.boostForce, (c, v) => c.boostForce = v, min: 0),
      _d<RaceCar3DComponent>('durability', (c) => c.durability, (c, v) => c.durability = v, min: 0.1),
      _b<RaceCar3DComponent>('usesItems', (c) => c.usesItems, (c, v) => c.usesItems = v),
    ],
  );

  /// [RaceTrack3DComponent].
  static ComponentDefinition<RaceTrack3DComponent> get raceTrack => ComponentDefinition<RaceTrack3DComponent>(
    type: 'RaceTrack3DComponent',
    id: 'race_track_3d_8b2e6c71',
    create: RaceTrack3DComponent.new,
    hints: _hints(
      'Race Track',
      'The track: its laps, its name, how wide the road is and how much the grass holds a car back. Its line is the Race Waypoints.',
      Icons.route,
      fields: {
        'laps': const FieldHint(label: 'Laps'),
        'trackName': const FieldHint(label: 'Name'),
        'halfWidth': const FieldHint(label: 'Road half width', scrub: _metres),
        'offRoadDrag': const FieldHint(label: 'Grass drag'),
        'killHeight': const FieldHint(label: 'Fall limit', description: 'Below this (+Y) a car is put back.', scrub: _metres),
      },
    ),
    fields: [
      _i<RaceTrack3DComponent>('laps', (c) => c.laps, (c, v) => c.laps = v, min: 1, max: 99),
      _s<RaceTrack3DComponent>('trackName', (c) => c.trackName, (c, v) => c.trackName = v),
      _d<RaceTrack3DComponent>('halfWidth', (c) => c.halfWidth, (c, v) => c.halfWidth = v, min: 1),
      _d<RaceTrack3DComponent>('offRoadDrag', (c) => c.offRoadDrag, (c, v) => c.offRoadDrag = v, min: 0, max: 3),
      _d<RaceTrack3DComponent>('killHeight', (c) => c.killHeight, (c, v) => c.killHeight = v),
    ],
  );

  /// [RaceWaypoint3DComponent].
  static ComponentDefinition<RaceWaypoint3DComponent> get raceWaypoint => ComponentDefinition<RaceWaypoint3DComponent>(
    type: 'RaceWaypoint3DComponent',
    id: 'race_waypoint_3d_19c7e5b4',
    create: RaceWaypoint3DComponent.new,
    hints: _hints(
      'Race Waypoint',
      'A point of the racing line, in the middle of the road; the line runs through them by order, the first on the start line.',
      Icons.more_horiz,
      fields: {
        'order': const FieldHint(label: 'Order'),
        'halfWidth': const FieldHint(label: 'Road half width', description: '0 takes the track\'s.', scrub: _metres),
        'speed': const FieldHint(label: 'AI speed', description: 'Below 1 brakes the AI for it.'),
      },
    ),
    fields: [
      _i<RaceWaypoint3DComponent>('order', (c) => c.order, (c, v) => c.order = v, min: 0),
      _d<RaceWaypoint3DComponent>('halfWidth', (c) => c.halfWidth, (c, v) => c.halfWidth = v, min: 0),
      _d<RaceWaypoint3DComponent>('speed', (c) => c.speed, (c, v) => c.speed = v, min: 0.1, max: 2),
    ],
  );

  /// [RaceGridSlot3DComponent].
  static ComponentDefinition<RaceGridSlot3DComponent> get gridSlot => ComponentDefinition<RaceGridSlot3DComponent>(
    type: 'RaceGridSlot3DComponent',
    id: 'race_grid_slot_3d_a03b7f88',
    create: RaceGridSlot3DComponent.new,
    hints: _hints(
      'Grid Slot',
      'A place on the starting grid, facing the way the car should.',
      Icons.grid_on,
      fields: {'slot': const FieldHint(label: 'Slot', description: '0 is pole.')},
    ),
    fields: [_i<RaceGridSlot3DComponent>('slot', (c) => c.slot, (c, v) => c.slot = v, min: 0)],
  );

  /// [ItemBox3DComponent].
  static ComponentDefinition<ItemBox3DComponent> get itemBox => ComponentDefinition<ItemBox3DComponent>(
    type: 'ItemBox3DComponent',
    id: 'item_box_3d_5e8d2a13',
    create: ItemBox3DComponent.new,
    hints: _hints(
      'Item Box',
      'A box (with a sensor collider) that gives a kart an item and comes back.',
      Icons.card_giftcard,
      fields: {'respawnTime': const FieldHint(label: 'Back after', scrub: _seconds)},
    ),
    fields: [_d<ItemBox3DComponent>('respawnTime', (c) => c.respawnTime, (c, v) => c.respawnTime = v, min: 0)],
  );

  /// [BoostPad3DComponent].
  static ComponentDefinition<BoostPad3DComponent> get boostPad => ComponentDefinition<BoostPad3DComponent>(
    type: 'BoostPad3DComponent',
    id: 'boost_pad_3d_c91a4d56',
    create: BoostPad3DComponent.new,
    hints: _hints(
      'Boost Pad',
      'A pad (with a sensor collider) that fires a turbo.',
      Icons.fast_forward,
      fields: {'duration': const FieldHint(label: 'Turbo', scrub: _seconds)},
    ),
    fields: [_d<BoostPad3DComponent>('duration', (c) => c.duration, (c, v) => c.duration = v, min: 0)],
  );

  /// [TrackCamera3DComponent].
  static ComponentDefinition<TrackCamera3DComponent> get trackCamera => ComponentDefinition<TrackCamera3DComponent>(
    type: 'TrackCamera3DComponent',
    id: 'track_camera_3d_2f6b8e90',
    create: TrackCamera3DComponent.new,
    hints: _hints(
      'Track Camera',
      'A trackside camera replays film from.',
      Icons.videocam_outlined,
      fields: {
        'range': const FieldHint(label: 'Range', scrub: _metres),
        'fieldOfView': const FieldHint(label: 'Widest view', unit: AngleUnit.degrees),
      },
    ),
    fields: [
      _d<TrackCamera3DComponent>('range', (c) => c.range, (c, v) => c.range = v, min: 1),
      _d<TrackCamera3DComponent>('fieldOfView', (c) => c.fieldOfView, (c, v) => c.fieldOfView = v, min: 0.05, max: 3),
    ],
  );

  // What the kit makes while a race runs: known, so a scene saved during
  // a play test still loads, but never authored.
  static ComponentDefinition<T> _runtime<T extends Component>(String type, String id, T Function() create, String name) =>
      ComponentDefinition<T>(
        type: type,
        id: id,
        create: create,
        hints: _hints(name, 'Made while a race runs.', Icons.bolt),
        fields: const [],
      );

  /// Every component the kit saves.
  static List<ComponentDefinition> get all => [
    raceCar,
    raceTrack,
    raceWaypoint,
    gridSlot,
    itemBox,
    boostPad,
    trackCamera,
    _runtime('RaceHazard3DComponent', 'race_hazard_3d_6c0f3b21', RaceHazard3DComponent.new, 'Race Hazard'),
    _runtime('Debris3DComponent', 'debris_3d_7a4e1d92', Debris3DComponent.new, 'Debris'),
    _runtime('Puff3DComponent', 'puff_3d_0b9c5e37', Puff3DComponent.new, 'Puff'),
  ];
}
