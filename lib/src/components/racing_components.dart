import 'package:just_game_engine/just_game_engine.dart';

import 'racing_components_2d.dart';

// The racing kit's components: plain data, saved in scenes and shown in the
// editor; the kit's systems act on them. Units are metres and seconds; +Y
// is down, and a car faces -Z (a glTF model facing +Z, once loaded).

/// Who drives a [RaceCar3DComponent].
enum RaceDriverKind {
  /// A player, through the controls of [RaceCar3DComponent.player].
  human,

  /// The computer, following the racing line.
  ai,

  /// Nobody: a parked car, a replay, a ghost.
  none,
}

/// What a kart can carry ([RaceCar3DComponent.item]).
enum RaceItem {
  /// Nothing.
  none,

  /// A burst of speed.
  turbo,

  /// Three bursts, one at a time.
  tripleTurbo,

  /// A traffic cone dropped behind: whoever hits it spins.
  cone,

  /// A tyre bowled ahead: whoever it hits spins.
  tire,

  /// A bubble that takes the next hit.
  shield,
}

/// What every car in a race is, in 3-D ([RaceCar3DComponent]) and in 2-D
/// (`RaceCar2DComponent`): who drives it, and how it is doing — its laps,
/// its place, its turbo. The race rules (`RaceRules`) read and write it
/// the same way in both; distances and speeds are in the world's units
/// (metres in 3-D).
abstract class RaceCarComponent extends Component {
  /// A car driven by [driver].
  RaceCarComponent({
    this.driver = RaceDriverKind.ai,
    this.player = 0,
    this.carId = '',
    this.displayName = '',
    this.skill = 0.8,
    this.topSpeed = 45,
    this.boostForce = 9000,
    this.usesItems = false,
    this.durability = 1,
    this.grid = -1,
    this.cornerGrip = 11,
  });

  /// [e]'s race car, 3-D or 2-D; null when it has none.
  static RaceCarComponent? of(Entity e) =>
      e.getComponent<RaceCar3DComponent>() ?? e.getComponent<RaceCar2DComponent>();

  /// Who drives it.
  RaceDriverKind driver;

  /// Which player drives it (0 or 1) when [driver] is human.
  int player;

  /// Which car it is: the game's catalogue id (for its look and sounds).
  String carId;

  /// The name on the leaderboard.
  String displayName;

  /// How well the computer drives it, 0 (gentle) to 1 (flat out).
  double skill;

  /// The speed it is held to, m/s (its engine and gears may allow less).
  double topSpeed;

  /// How hard a turbo pushes it, newtons.
  double boostForce;

  /// Whether it picks up and uses items (the kart cup).
  bool usesItems;

  /// How much it takes before parts come off: 1 a car, 2 a truck.
  double durability;

  /// Its place on the starting grid, or -1 to stay where it is.
  int grid;

  /// How hard the computer takes corners in it: the sideways pull it plans
  /// for, m/s², at a middling skill. A tall car that tips or slides wide
  /// takes less (`CarSetup.race` sets it from its tyres).
  double cornerGrip;

  // ── The race, written by the kit's systems; runtime only ──────────────

  /// Its controls this update (also what a HUD shows): -1..1 and 0..1.
  double throttle = 0, steering = 0, brake = 0, handBrake = 0;

  /// The lap it is on (1 = first), 0 before it crosses the line.
  int lap = 0;

  /// Metres covered since the start, laps included (below 0 behind the
  /// line at the start).
  double progress = 0;

  /// Metres round the current lap, and how far right of the racing line.
  double trackDistance = 0, lateral = 0;

  /// The racing line's segment it was last near.
  int segment = 0;

  /// Its place in the race, 1 the leader.
  int place = 0;

  /// Whether it has finished, and its race time then (s).
  bool finished = false;

  /// Its race time when it finished, s.
  double finishTime = 0;

  /// Each lap's time, s.
  final List<double> lapTimes = [];

  /// Its best and last lap, s (0 none yet).
  double bestLap = 0, lastLap = 0;

  /// When its current lap started (race time, s).
  double lapStart = 0;

  /// Whether it drives the wrong way round, and off the road.
  bool wrongWay = false, offRoad = false;

  /// Seconds of turbo left.
  double boostTime = 0;

  /// Turbo shots left in a triple turbo.
  int boostShots = 0;

  /// A drift charging its mini-turbo: seconds held, and the side (-1, 1).
  double driftCharge = 0;

  /// Which way a drift goes: -1 left, 1 right, 0 none.
  int driftSide = 0;

  /// The item it holds, and seconds left of the roulette choosing it.
  RaceItem item = RaceItem.none;

  /// Seconds left of the item roulette (0 when an item is ready).
  double roulette = 0;

  /// Seconds left of its shield, and of a spin-out.
  double shieldTime = 0, spinTime = 0;

  /// Health, 100 whole; parts fall off as it drops.
  double health = 100;

  /// Damage stages already shed (each sheds parts once).
  int damageStage = 0;

  /// Seconds it has been stuck, upside down or off the world; and of the
  /// grace after a respawn (nothing hits it).
  double stuckTime = 0, flippedTime = 0, ghostTime = 0;

  /// Set to ask for a respawn at the next update.
  bool respawnPending = false;

  /// Its progress when last checked for being stuck, and the race time
  /// then: a car that gains too little for too long is put back.
  double progressMark = 0, progressMarkTime = 0;

  /// Set to use the item held at the next update.
  bool useItemPending = false;

  /// Whether its driver looks behind (the camera turns round).
  bool lookBack = false;

  /// Whether its wheels are off the ground.
  bool airborne = false;

  /// Its speed, m/s.
  double speed = 0;

  /// Its velocity before the last step, for impacts.
  final Vector3 lastVelocity = Vector3.zero();

  /// The car hit hardest most recently, and how hard (m/s): for sounds.
  double lastImpact = 0;

  /// Seconds since its last impact sound.
  double impactCooldown = 0;
}

/// A car in a race: on an entity with a `WheeledVehicle3DComponent` (and
/// its body). Says who drives it; the race writes how it is doing.
class RaceCar3DComponent extends RaceCarComponent {
  /// A car driven by [driver].
  RaceCar3DComponent({
    super.driver,
    super.player,
    super.carId,
    super.displayName,
    super.skill,
    super.topSpeed,
    super.boostForce,
    super.usesItems,
    super.durability,
    super.grid,
    super.cornerGrip,
  });
}

/// What every race track is, in 3-D ([RaceTrack3DComponent]) and 2-D
/// (`RaceTrack2DComponent`): on the track's root entity.
abstract class RaceTrackComponent extends Component {
  /// A track raced over [laps].
  RaceTrackComponent({this.laps = 3, this.trackName = '', this.halfWidth = 7, this.offRoadDrag = 0.9});

  /// How many laps a race is.
  int laps;

  /// Its name, for menus and the HUD.
  String trackName;

  /// The road's half width where a waypoint says nothing, in the world's
  /// units (metres in 3-D).
  double halfWidth;

  /// How hard grass holds a car back: 0 not at all, 1 a lot.
  double offRoadDrag;
}

/// A race track: on the track's root entity. Its racing line is the
/// [RaceWaypoint3DComponent]s in the scene, in order.
class RaceTrack3DComponent extends RaceTrackComponent implements ShiftsWithOrigin {
  /// A track raced over [laps].
  RaceTrack3DComponent({
    super.laps,
    super.trackName,
    super.halfWidth,
    super.offRoadDrag,
    this.killHeight = 30,
  });

  /// A car this far below the track (+Y) has fallen off the world.
  double killHeight;

  /// The world moved back by [by]: the height a car falls to, with it.
  @override
  void shiftOrigin(Vector3 by) => killHeight -= by.y;
}

/// One point of the racing line: on an entity placed in the middle of the
/// road. The line runs through them by [order], back to the first, which
/// sits on the start/finish line.
class RaceWaypoint3DComponent extends Component {
  /// The [order]th point.
  RaceWaypoint3DComponent({
    this.order = 0,
    this.halfWidth = 0,
    this.speed = 1,
  });

  /// Its place along the line.
  int order;

  /// The road's half width here; 0 takes the track's.
  double halfWidth;

  /// How fast the computer may take it, as a share of what it would: below
  /// 1 for a corner it should brake for.
  double speed;
}

/// A slot on the starting grid: where the car with that [slot] starts,
/// facing as the entity does.
class RaceGridSlot3DComponent extends Component {
  /// Slot [slot] (0 is pole position).
  RaceGridSlot3DComponent({this.slot = 0});

  /// Its place on the grid.
  int slot;
}

/// A box that gives a kart an item: on an entity with a sensor collider.
class ItemBox3DComponent extends Component {
  /// A box back [respawnTime] seconds after it is taken.
  ItemBox3DComponent({this.respawnTime = 3});

  /// Seconds before it is back.
  double respawnTime;

  /// Seconds until it is back; 0 while it is there. Runtime only.
  double hiddenFor = 0;

  /// Its turn about its axis, radians. Runtime only.
  double spin = 0;
}

/// A pad on the road that fires a turbo: on an entity with a sensor
/// collider.
class BoostPad3DComponent extends Component {
  /// A pad giving [duration] seconds of turbo.
  BoostPad3DComponent({this.duration = 1.2});

  /// Seconds of turbo.
  double duration;
}

/// What a [RaceHazard3DComponent] is.
enum RaceHazardKind {
  /// A cone lying on the road.
  cone,

  /// A tyre rolling ahead.
  tire,
}

/// Something an item left on the track that spins whoever hits it. Made
/// by the item system; never saved in a level.
class RaceHazard3DComponent extends Component {
  /// A hazard of [kind] dropped by [owner] (an entity id), gone after
  /// [life] seconds.
  RaceHazard3DComponent({
    this.kind = RaceHazardKind.cone,
    this.owner = -1,
    this.life = 30,
  });

  /// What it is.
  RaceHazardKind kind;

  /// Who dropped it (its entity id); it can't hit them for a moment.
  int owner;

  /// Seconds until it goes.
  double life;

  /// Seconds it has been out.
  double age = 0;
}

/// A place a TV camera films the race from, in replays: on an entity
/// standing beside the track.
class TrackCamera3DComponent extends Component {
  /// A camera seeing cars within [range] metres.
  TrackCamera3DComponent({this.range = 70, this.fieldOfView = 0.6});

  /// How far it films, metres.
  double range;

  /// Its widest field of view, radians (it zooms on far cars).
  double fieldOfView;
}

/// A loose part (a door, a bumper, a tyre) that came off a car: it lies
/// where it lands and goes after [life] seconds. Made by the damage
/// system.
class Debris3DComponent extends Component {
  /// A part gone after [life] seconds.
  Debris3DComponent({this.life = 8});

  /// Seconds until it goes.
  double life;
}

/// A puff of smoke, dust or flame: grows, rises and fades. Made by the
/// kit's effects.
class Puff3DComponent extends Component {
  /// A puff lasting [life] seconds, growing to [grow] times its size,
  /// rising [rise] m/s.
  Puff3DComponent({this.life = 1, this.grow = 3, this.rise = 0.6});

  /// How long it lasts, s.
  double life;

  /// How much it grows by the end.
  double grow;

  /// How fast it rises, m/s.
  double rise;

  /// Seconds it has lived, and its first size and opacity.
  double age = 0, size0 = 0, opacity0 = 0;

  /// How it drifts, m/s.
  final Vector3 velocity = Vector3.zero();
}
