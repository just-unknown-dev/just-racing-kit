import 'package:flutter/material.dart';
import 'package:just_editor_core/just_editor_core.dart';
import 'package:just_game_engine/just_game_engine.dart';
import 'package:just_game_engine/just_game_engine_3d.dart';

import '../components/racing_components.dart';
import '../components/racing_components_2d.dart';

/// The kit's prefabs for building a track in the Level Designer: in 3-D
/// racing line points, grid slots, item boxes, boost pads and TV cameras,
/// each placed on the surface under the pointer; in 2-D racing line points
/// and grid slots.
abstract final class RacingPrefabs {
  static const String _category = 'Racing';
  static const Color _color = Color(0xFFF5746F);

  /// Every prefab.
  static List<PrefabDefinition> get all => [
    _prefab('race_waypoint', 'Racing Line Point', Icons.more_horiz,
        'A point of the racing line: set its order after the one before.', (at) => [
      TransformComponent(position: Vector3.copy(at.position)),
      RaceWaypoint3DComponent(),
    ]),
    _prefab('race_grid', 'Grid Slot', Icons.grid_on, 'A starting place, facing -Z.', (at) => [
      TransformComponent(position: at.position + at.normal * 0.6),
      RaceGridSlot3DComponent(),
    ]),
    _prefab('race_item_box', 'Item Box', Icons.card_giftcard, 'Gives a kart an item; back after a few seconds.', (at) => [
      TransformComponent(position: at.position + at.normal * 1.0),
      Cube3DComponent(width: 1.2, height: 1.2, depth: 1.2, color: const Color(0xFFFFC23A), emission: const Color(0xFFFF8A00), emissionStrength: 0.6),
      Collider3DComponent(size: Vector3(1.6, 1.6, 1.6)),
      RigidBody3DComponent(bodyType: Body3DType.static, isSensor: true),
      ItemBox3DComponent(),
    ]),
    _prefab('race_boost_pad', 'Boost Pad', Icons.fast_forward, 'A turbo for whoever drives over it.', (at) => [
      TransformComponent(position: at.position + at.normal * 0.03),
      Plane3DComponent(width: 4, depth: 6, color: const Color(0xFF29E3FF), emission: const Color(0xFF29E3FF), emissionStrength: 0.8),
      Collider3DComponent(size: Vector3(4, 1, 6), offset: Vector3(0, -0.5, 0)),
      RigidBody3DComponent(bodyType: Body3DType.static, isSensor: true),
      BoostPad3DComponent(),
    ]),
    _prefab('race_tv_camera', 'TV Camera', Icons.videocam_outlined, 'A trackside camera for replays.', (at) => [
      TransformComponent(position: at.position + at.normal * 4),
      TrackCamera3DComponent(),
    ]),
    _prefab2D('race_waypoint_2d', 'Racing Line Point 2D', Icons.more_horiz,
        'A point of the racing line, mid-road: set its order after the one before.', const Size(24, 24), (p) => [
      TransformComponent(position: Vector3(p.dx, p.dy, 0)),
      RaceWaypoint2DComponent(),
    ]),
    _prefab2D('race_grid_2d', 'Grid Slot 2D', Icons.grid_on, 'A starting place, facing +X (turn it to face the road).',
        const Size(48, 24), (p) => [
      TransformComponent(position: Vector3(p.dx, p.dy, 0)),
      RaceGridSlot2DComponent(),
    ]),
  ];

  static PrefabDefinition _prefab2D(
    String id,
    String name,
    IconData icon,
    String description,
    Size size,
    List<Component> Function(Offset position) build,
  ) => PrefabDefinition(
    id: id,
    name: name,
    category: _category,
    icon: icon,
    color: _color,
    description: description,
    placement: PrefabPlacement.point,
    defaultSize: size,
    namePrefix: name.replaceAll(' ', ''),
    build: (position, size) => build(position),
  );

  static PrefabDefinition _prefab(
    String id,
    String name,
    IconData icon,
    String description,
    List<Component> Function(SurfacePoint at) buildAt,
  ) => PrefabDefinition(
    id: id,
    name: name,
    category: _category,
    icon: icon,
    color: _color,
    description: description,
    placement: PrefabPlacement.point,
    dimensions: Dimensions.threeD,
    namePrefix: name.replaceAll(' ', ''),
    buildAt: buildAt,
    build: (position, size) => buildAt(SurfacePoint(Vector3(position.dx, 0, position.dy), Vector3(0, -1, 0))),
  );
}

/// The racing kit in the editor: its pieces in the Level Designer ("Racing"
/// in its switch) and an icon for each of its parts in the scene tree.
///
/// Design-time only; see `package:just_racing_kit/editor.dart`.
class RacingModule extends EditorModule {
  /// The module.
  RacingModule();

  @override
  String get id => 'just_racing_kit';

  @override
  String get name => 'Racing';

  @override
  IconData? get icon => Icons.sports_score;

  @override
  Set<SceneMode> get designerModes => const {SceneMode.threeD, SceneMode.twoD};

  @override
  List<PrefabDefinition> get prefabs => RacingPrefabs.all;

  @override
  List<EntityIcon> get entityIcons => [
    EntityIcon(
      id: 'racing',
      order: 40,
      of: (e) {
        if (e.hasComponent<RaceCar3DComponent>()) return Icons.directions_car;
        if (e.hasComponent<WheeledVehicle3DComponent>()) return Icons.directions_car_outlined;
        if (e.hasComponent<VehicleWheel3DComponent>()) return Icons.tire_repair;
        if (e.hasComponent<RaceTrack3DComponent>()) return Icons.route;
        if (e.hasComponent<RaceWaypoint3DComponent>()) return Icons.more_horiz;
        if (e.hasComponent<RaceGridSlot3DComponent>()) return Icons.grid_on;
        if (e.hasComponent<ItemBox3DComponent>()) return Icons.card_giftcard;
        if (e.hasComponent<BoostPad3DComponent>()) return Icons.fast_forward;
        if (e.hasComponent<TrackCamera3DComponent>()) return Icons.videocam_outlined;
        if (e.hasComponent<RaceCar2DComponent>()) return Icons.directions_car;
        if (e.hasComponent<TopDownCar2DComponent>()) return Icons.directions_car_outlined;
        if (e.hasComponent<RaceTrack2DComponent>()) return Icons.route;
        if (e.hasComponent<RaceWaypoint2DComponent>()) return Icons.more_horiz;
        if (e.hasComponent<RaceGridSlot2DComponent>()) return Icons.grid_on;
        return null;
      },
    ),
  ];
}
