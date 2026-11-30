import 'dart:convert';
import 'dart:typed_data';

import 'package:just_game_engine/just_game_engine.dart';
import 'package:just_game_engine/just_game_engine_3d.dart';

import '../components/racing_components.dart';
import '../race/race_events.dart';
import '../race/race_system.dart';

/// Floats per car per frame: the body's position and rotation (7), then
/// four wheels' (7 each).
const int carFrameFloats = 35;

/// A car's body and up to four wheel entities, found once.
final class CarRig {
  /// [body] and its [wheels] in order (0 front left .. 3 rear right).
  CarRig(this.body, this.wheels);

  /// [car]'s rig: its wheels are the entities whose `VehicleWheel3DComponent`
  /// names it (or whose parent it is), by wheel.
  factory CarRig.of(World world, Entity car) {
    final wheels = List<Entity?>.filled(4, null);
    for (final e in world.query(const [VehicleWheel3DComponent])) {
      final w = e.getComponent<VehicleWheel3DComponent>()!;
      final parent = e.getComponent<ParentComponent>()?.parentId;
      final owner = w.vehicle.isNone
          ? (parent == null ? null : world.getEntity(parent))
          : w.vehicle.resolve(world, e);
      if (identical(owner, car) && w.wheel >= 0 && w.wheel < 4) wheels[w.wheel] = e;
    }
    return CarRig(car, wheels);
  }

  /// The car.
  final Entity body;

  /// Its wheels; null where it has none.
  final List<Entity?> wheels;

  static final Quaternion _q = Quaternion.identity();

  /// Its pose now into [out] at [o] ([carFrameFloats] floats); nothing
  /// once the car is gone.
  void capture(Float32List out, int o) {
    if (!body.isAlive) return;
    _put(body, out, o);
    for (var i = 0; i < 4; i++) {
      final w = wheels[i];
      if (w == null || !w.isAlive) {
        _put(body, out, o + 7 + i * 7);
      } else {
        _put(w, out, o + 7 + i * 7);
      }
    }
  }

  static void _put(Entity e, Float32List out, int o) {
    final t = e.getComponent<TransformComponent>()!;
    out[o] = t.position.x;
    out[o + 1] = t.position.y;
    out[o + 2] = t.position.z;
    t.rotationInto(_q);
    out[o + 3] = _q.x;
    out[o + 4] = _q.y;
    out[o + 5] = _q.z;
    out[o + 6] = _q.w;
  }

  /// Poses it between frames [a] (at [ao]) and [b] (at [bo]) by [k];
  /// nothing once the car is gone.
  void apply(Float32List a, int ao, Float32List b, int bo, double k) {
    if (!body.isAlive) return;
    _set(body, a, ao, b, bo, k);
    for (var i = 0; i < 4; i++) {
      final w = wheels[i];
      if (w != null && w.isAlive) _set(w, a, ao + 7 + i * 7, b, bo + 7 + i * 7, k);
    }
  }

  static final Quaternion _qa = Quaternion.identity(), _qb = Quaternion.identity();

  static void _set(Entity e, Float32List a, int ao, Float32List b, int bo, double k) {
    final t = e.getComponent<TransformComponent>();
    if (t == null) return;
    t.capturePrevious();
    t.position.setValues(
      a[ao] + (b[bo] - a[ao]) * k,
      a[ao + 1] + (b[bo + 1] - a[ao + 1]) * k,
      a[ao + 2] + (b[bo + 2] - a[ao + 2]) * k,
    );
    _qa.setValues(a[ao + 3], a[ao + 4], a[ao + 5], a[ao + 6]);
    _qb.setValues(b[bo + 3], b[bo + 4], b[bo + 5], b[bo + 6]);
    // The short way round.
    final dot = _qa.x * _qb.x + _qa.y * _qb.y + _qa.z * _qb.z + _qa.w * _qb.w;
    final s = dot < 0 ? -1.0 : 1.0;
    _q.setValues(
      _qa.x + (_qb.x * s - _qa.x) * k,
      _qa.y + (_qb.y * s - _qa.y) * k,
      _qa.z + (_qb.z * s - _qa.z) * k,
      _qa.w + (_qb.w * s - _qa.w) * k,
    );
    final len = _q.length;
    if (len > 1e-9) _q.setValues(_q.x / len, _q.y / len, _q.z / len, _q.w / len);
    t.setRotation(_q);
  }
}

/// Frames of poses at a fixed [rate], growing as they are recorded.
final class PoseTape {
  /// An empty tape of [cars] cars at [rate] frames a second.
  PoseTape({required this.cars, this.rate = 20});

  /// Cars per frame.
  final int cars;

  /// Frames a second.
  final double rate;

  Float32List _data = Float32List(0);
  int _frames = 0;

  /// How many frames.
  int get frames => _frames;

  /// How long it lasts, s.
  double get duration => _frames <= 1 ? 0 : (_frames - 1) / rate;

  int get _stride => cars * carFrameFloats;

  /// Room for one more frame, its offset returned.
  int _grow() {
    final need = (_frames + 1) * _stride;
    if (_data.length < need) {
      final next = Float32List(need * 2 + _stride * 64);
      next.setRange(0, _frames * _stride, _data);
      _data = next;
    }
    return _frames++ * _stride;
  }

  /// Records [rigs] as the next frame.
  void record(List<CarRig> rigs) {
    final o = _grow();
    for (var i = 0; i < cars && i < rigs.length; i++) {
      final at = o + i * carFrameFloats;
      if (rigs[i].body.isAlive) {
        rigs[i].capture(_data, at);
      } else if (o >= _stride) {
        // Deleted mid-race (an editor): it stays where it was last seen.
        _data.setRange(at, at + carFrameFloats, _data, at - _stride);
      }
    }
  }

  /// Poses [rigs] at [time] seconds in.
  void play(List<CarRig> rigs, double time) {
    if (_frames == 0) return;
    final f = (time * rate).clamp(0.0, (_frames - 1).toDouble());
    final a = f.floor();
    final b = a + 1 < _frames ? a + 1 : a;
    final k = f - a;
    for (var i = 0; i < cars && i < rigs.length; i++) {
      rigs[i].apply(_data, a * _stride + i * carFrameFloats, _data, b * _stride + i * carFrameFloats, k);
    }
  }

  /// The frames, packed.
  Float32List get data => Float32List.sublistView(_data, 0, _frames * _stride);

  /// Every recorded place moved by −[by]: the world it was recorded in
  /// moved back (its floating origin shifted), or its places brought from
  /// true coordinates into the world's.
  void shiftOrigin(Vector3 by) {
    for (var o = 0; o + 6 < _frames * _stride; o += 7) {
      _data[o] -= by.x;
      _data[o + 1] -= by.y;
      _data[o + 2] -= by.z;
    }
  }

  /// A tape of [data] ([cars] cars a frame).
  factory PoseTape.of(Float32List data, {required int cars, double rate = 20}) {
    final tape = PoseTape(cars: cars, rate: rate);
    tape._data = Float32List.fromList(data);
    tape._frames = data.length ~/ (cars * carFrameFloats);
    return tape;
  }
}

/// One lap of one car: the ghost a time trial races.
final class GhostLap {
  /// A lap of [carId] in [time] seconds, on [tape].
  GhostLap({required this.carId, required this.time, required this.tape});

  /// The car it was driven in.
  final String carId;

  /// Its lap time, s.
  final double time;

  /// Its poses, one car a frame.
  final PoseTape tape;

  /// It as text, to save — its places in true coordinates when given the
  /// world's floating [origin] (`world.floatingOrigin.offset`), so it reads
  /// right however the world has shifted since.
  String encode({Vector3? origin}) {
    var data = tape.data;
    if (origin != null) {
      final copy = PoseTape.of(data, cars: tape.cars, rate: tape.rate)..shiftOrigin(-origin);
      data = copy.data;
    }
    final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    return jsonEncode({
      'v': 1,
      'car': carId,
      'time': time,
      'rate': tape.rate,
      'data': base64Encode(bytes),
    });
  }

  /// A lap saved by [encode]; null when it can't be read. Given the
  /// world's floating [origin], its places (saved true) come into the
  /// world's.
  static GhostLap? decode(String text, {Vector3? origin}) {
    try {
      final json = jsonDecode(text) as Map<String, dynamic>;
      if (json['v'] != 1) return null;
      final bytes = base64Decode(json['data'] as String);
      final floats = Float32List.view(Uint8List.fromList(bytes).buffer);
      return GhostLap(
        carId: json['car'] as String,
        time: (json['time'] as num).toDouble(),
        tape: PoseTape.of(floats, cars: 1, rate: (json['rate'] as num).toDouble())
          ..shiftOrigin(origin ?? Vector3.zero()),
      );
    } on Object {
      return null;
    }
  }
}

/// Records races and laps, and plays ghosts.
///
/// - [startReplay] / a race in progress: every car, from the green light,
///   onto [replay] ([recordRace] on).
/// - [ghostCar]'s laps: each lap onto a tape; a lap faster than [best]
///   becomes it, and [onBest] hears.
/// - [ghost]: a rig posed from [best] at the time [ghostCar] has spent on
///   its lap, so it races the player's best.
class RaceRecorderSystem extends System implements OriginShiftListener {
  /// A recorder; [rate] frames a second.
  RaceRecorderSystem({this.rate = 20, this.recordRace = true}) {
    priority = SystemPriorities.gameplay - 5;
  }

  /// Frames a second.
  final double rate;

  /// Whether the whole race is recorded for its replay.
  bool recordRace;

  /// The race so far; null until the start.
  PoseTape? replay;

  /// The cars on [replay], in its order.
  List<CarRig> replayRigs = const [];

  /// The car whose laps are recorded for a ghost.
  Entity? ghostCar;

  /// The fastest lap so far (loaded or driven).
  GhostLap? best;

  /// Hears a new [best].
  void Function(GhostLap lap)? onBest;

  /// The ghost's body and wheels, posed from [best]; null for none.
  CarRig? ghost;

  /// Whether a ghost is drawn now (it hides once its lap is over).
  bool get ghostVisible => _ghostVisible;
  bool _ghostVisible = false;

  @override
  List<Type> get requiredComponents => const [TransformComponent, RaceCar3DComponent];

  double _clock = 0, _next = 0;
  int _recordingLap = 0;
  PoseTape? _lap;

  /// The world moved back by [by]: what is recorded with it.
  @override
  void onOriginShift(Vector3 by) {
    replay?.shiftOrigin(by);
    _lap?.shiftOrigin(by);
    best?.tape.shiftOrigin(by);
  }
  CarRig? _ghostRig;
  double _lapClock = 0, _lapNext = 0;
  EventSubscription? _laps, _start;

  @override
  void onAddedToWorld() {
    world.floatingOrigin.addListener(this);
    _start = world.events.on<RaceStartEvent>((_) => _begin());
    _laps = world.events.on<RaceLapEvent>(_onLap);
  }

  @override
  void onRemovedFromWorld() {
    world.floatingOrigin.removeListener(this);
    _start?.cancel();
    _laps?.cancel();
  }

  void _begin() {
    final cars = entities.toList();
    replayRigs = [for (final c in cars) CarRig.of(world, c)];
    replay = recordRace ? PoseTape(cars: cars.length, rate: rate) : null;
    _clock = 0;
    _next = 0;
    _recordingLap = 0;
    _lap = null;
  }

  void _startLap() {
    final car = ghostCar;
    if (car == null) return;
    _ghostRig = CarRig.of(world, car);
    _lap = PoseTape(cars: 1, rate: rate);
    _lapClock = 0;
    _lapNext = 0;
  }

  void _onLap(RaceLapEvent e) {
    if (!identical(e.car, ghostCar)) return;
    final lap = _lap;
    final carId = e.car.getComponent<RaceCar3DComponent>()?.carId ?? '';
    if (lap != null && lap.frames > 2 && (best == null || e.time < best!.time)) {
      best = GhostLap(carId: carId, time: e.time, tape: lap);
      onBest?.call(best!);
    }
    _lap = null; // the next starts as the car begins its next lap
  }

  @override
  void update(double deltaTime) {
    final race = world.getSystem<RaceSystem>()?.state;
    if (race == null || race.phase == RacePhase.grid || race.phase == RacePhase.countdown) return;
    _clock += deltaTime;
    final tape = replay;
    if (tape != null && _clock >= _next) {
      _next += 1 / rate;
      tape.record(replayRigs);
    }
    // A lap's tape starts as the car crosses the line into it.
    final lapNow = ghostCar?.getComponent<RaceCar3DComponent>()?.lap ?? 0;
    if (lapNow >= 1 && lapNow != _recordingLap) {
      _recordingLap = lapNow;
      _startLap();
    }
    final lap = _lap, rig = _ghostRig;
    if (lap != null && rig != null) {
      _lapClock += deltaTime;
      if (_lapClock >= _lapNext) {
        _lapNext += 1 / rate;
        lap.record([rig]);
      }
    }
    // The ghost: at the time the player has spent on this lap.
    final g = ghost, b = best, car = ghostCar?.getComponent<RaceCar3DComponent>();
    if (g != null && b != null && car != null && car.lap >= 1 && !car.finished) {
      final t = race.clock - car.lapStart;
      _ghostVisible = t <= b.tape.duration;
      b.tape.play([g], t);
    } else {
      _ghostVisible = false;
    }
    if (g != null) _showGhost(g, _ghostVisible);
  }

  void _showGhost(CarRig g, bool visible) {
    for (final e in [g.body, ...g.wheels]) {
      final m = e?.getComponent<ModelComponent>();
      if (m != null && m.visible != visible) m.visible = visible;
    }
  }
}
