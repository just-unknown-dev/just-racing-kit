import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/widgets.dart';
import 'package:just_game_engine/just_game_engine.dart';

/// The 3-D world seen through a camera of its own: player 2's half of a
/// split screen (player 1's is the engine's `GameWidget`, through the main
/// camera).
///
/// It draws the engine's scene renderers (the 3-D image) from [camera] once
/// per display frame, into whatever space it is given — the camera takes
/// that size. Only the 3-D world is drawn here: put a HUD over it with a
/// `Stack`.
class RaceCameraView extends StatefulWidget {
  /// [engine]'s world through [camera].
  const RaceCameraView({super.key, required this.engine, required this.camera});

  /// The running engine.
  final Engine engine;

  /// The camera it is seen through (a `RaceCamera`'s output).
  final OutputCamera camera;

  @override
  State<RaceCameraView> createState() => _RaceCameraViewState();
}

class _RaceCameraViewState extends State<RaceCameraView> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _Frames _frames = _Frames();
  final FrameView _view = FrameView();

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((_) => _frames.tick())..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frames.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRect(
    child: CustomPaint(
      size: Size.infinite,
      painter: _ViewPainter(widget.engine, widget.camera, _view, _frames),
    ),
  );
}

class _Frames extends ChangeNotifier {
  void tick() => notifyListeners();
}

class _ViewPainter extends CustomPainter {
  _ViewPainter(this.engine, this.camera, this.view, Listenable repaint) : super(repaint: repaint);

  final Engine engine;
  final OutputCamera camera;
  final FrameView view;

  @override
  void paint(Canvas canvas, Size size) {
    if (!engine.isInitialized || size.isEmpty) return;
    camera.viewportSize = size;
    view.update(camera, size, interpolation: engine.rendering.interpolation);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (final renderer in engine.rendering.sceneRenderers) {
      if (renderer.enabled) renderer.render(canvas, view);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ViewPainter old) =>
      !identical(old.camera, camera) || !identical(old.engine, engine);
}
