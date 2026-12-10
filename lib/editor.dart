/// The design-time half of the racing kit: its pieces as prefabs in a 3-D or 2-D
/// scene's Level Designer, and scene-tree icons.
///
/// Kept out of `just_racing_kit.dart` so the runtime library carries no
/// dependency on `just_editor_core`, the editor's module contract. Import
/// this only from a debug entry point.
///
/// ```dart
/// await JustGameEditorPlugin.register(engine: engine, modules: [RacingModule()]);
/// ```
library;

export 'src/editor/racing_editor.dart';
