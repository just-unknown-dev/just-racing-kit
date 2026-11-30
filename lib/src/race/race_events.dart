import 'package:just_game_engine/just_game_engine.dart';

import '../components/racing_components.dart';

/// Something that happened in a race, fired on the world's event bus
/// (`world.events.on<RaceLapEvent>(...)`): for the HUD, sounds and camera.
sealed class RaceEvent extends GameEvent {}

/// A countdown number shows: 3, 2, 1 — then [RaceStartEvent].
final class RaceCountdownEvent extends RaceEvent {
  /// [number] seconds to go.
  RaceCountdownEvent(this.number);

  /// The number shown.
  final int number;
}

/// The lights went green: cars may drive.
final class RaceStartEvent extends RaceEvent {}

/// [car] finished a lap: its [lap]th, in [time] seconds.
final class RaceLapEvent extends RaceEvent {
  /// A lap done.
  RaceLapEvent(this.car, this.lap, this.time, {this.best = false, this.finalLap = false});

  /// Who.
  final Entity car;

  /// Which lap it finished (1 the first).
  final int lap;

  /// How long it took, s.
  final double time;

  /// Whether it was the car's best yet.
  final bool best;

  /// Whether the lap it now starts is its last.
  final bool finalLap;
}

/// [car] finished the race in [place], [time] seconds after the start.
final class RaceFinishEvent extends RaceEvent {
  /// A car home.
  RaceFinishEvent(this.car, this.place, this.time);

  /// Who.
  final Entity car;

  /// Where it finished, 1 the winner.
  final int place;

  /// Its race time, s.
  final double time;
}

/// Every player has finished (or the race was called): results are in.
final class RaceOverEvent extends RaceEvent {}

/// [car] moved from [from] to [to] in the standings.
final class RacePlaceEvent extends RaceEvent {
  /// A change of place.
  RacePlaceEvent(this.car, this.from, this.to);

  /// Who.
  final Entity car;

  /// Its place before and after.
  final int from, to;
}

/// [car] started or stopped going the wrong way.
final class RaceWrongWayEvent extends RaceEvent {
  /// A change.
  RaceWrongWayEvent(this.car, {required this.wrongWay});

  /// Who.
  final Entity car;

  /// Whether it goes the wrong way now.
  final bool wrongWay;
}

/// [car] was put back on the road.
final class RaceRespawnEvent extends RaceEvent {
  /// A respawn.
  RaceRespawnEvent(this.car);

  /// Who.
  final Entity car;
}

/// [car] hit something [strength] m/s hard at [point].
final class CarImpactEvent extends RaceEvent {
  /// An impact.
  CarImpactEvent(this.car, this.strength, this.point, {this.other});

  /// Who.
  final Entity car;

  /// How hard: the change of speed it made, m/s.
  final double strength;

  /// Where.
  final Vector3 point;

  /// What it hit, when it was another car.
  final Entity? other;
}

/// Parts came off [car].
final class CarDebrisEvent extends RaceEvent {
  /// Debris.
  CarDebrisEvent(this.car, {this.wrecked = false});

  /// Who.
  final Entity car;

  /// Whether it was wrecked outright.
  final bool wrecked;
}

/// [car] took an item box; its roulette spins.
final class ItemBoxEvent extends RaceEvent {
  /// A box taken.
  ItemBoxEvent(this.car);

  /// Who.
  final Entity car;
}

/// [car]'s roulette stopped on [item].
final class ItemReadyEvent extends RaceEvent {
  /// An item ready.
  ItemReadyEvent(this.car, this.item);

  /// Who.
  final Entity car;

  /// What it holds.
  final RaceItem item;
}

/// [car] used [item].
final class ItemUsedEvent extends RaceEvent {
  /// An item used.
  ItemUsedEvent(this.car, this.item);

  /// Who.
  final Entity car;

  /// What.
  final RaceItem item;
}

/// [car] was spun out (a cone, a tyre); [blocked] when its shield took it.
final class CarSpinEvent extends RaceEvent {
  /// A hit.
  CarSpinEvent(this.car, {this.blocked = false});

  /// Who.
  final Entity car;

  /// Whether a shield took the hit instead.
  final bool blocked;
}

/// [car] fired a turbo (an item, a pad, a drift).
final class CarBoostEvent extends RaceEvent {
  /// A turbo.
  CarBoostEvent(this.car, this.seconds);

  /// Who.
  final Entity car;

  /// How long it lasts.
  final double seconds;
}
