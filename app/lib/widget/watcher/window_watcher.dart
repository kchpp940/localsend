import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:localsend_app/model/log_entry.dart';
import 'package:localsend_app/provider/animation_provider.dart';
import 'package:localsend_app/provider/logging/diagnostic_logs_provider.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:localsend_app/provider/window_dimensions_provider.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:localsend_app/util/native/tray_helper.dart';
import 'package:logging/logging.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:window_manager/window_manager.dart';

final _logger = Logger('WindowWatcher');

class WindowWatcher extends StatefulWidget {
  final Widget child;

  const WindowWatcher({
    required this.child,
    super.key,
  });

  @override
  State<WindowWatcher> createState() => _WindowWatcherState();

  static Future<void> closeWindow(BuildContext context) async {
    final state = context.findAncestorStateOfType<_WindowWatcherState>();
    await state?.onWindowClose();
  }
}

class _WindowWatcherState extends State<WindowWatcher> with WindowListener, Refena {
  static WindowDimensionsController? _dimensionsController;
  static Stopwatch s = Stopwatch();
  late DiagnosticLogsService _diagnostic;

  WindowDimensionsController _ensureDimensionsProvider() => ref.watch(windowDimensionProvider);

  @override
  Widget build(BuildContext context) {
    _dimensionsController ??= _ensureDimensionsProvider();
    s.start();
    return widget.child;
  }

  @override
  void initState() {
    super.initState();
    _diagnostic = ref.notifier(diagnosticLogsProvider);
    windowManager.addListener(this);
    if (checkPlatformIsDesktop()) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        try {
          // always handle close actions manually
          await windowManager.setPreventClose(true);
          _diagnostic.info(
            'Window prevent close enabled',
            category: LogCategory.window,
          );
        } catch (e, st) {
          _diagnostic.error(
            'Failed to set prevent close',
            category: LogCategory.window,
            error: e,
            stackTrace: st,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
  }

  //Linux alternative for onWindowMoved and onWindowResized
  @override
  Future<void> onWindowMove() async {
    if (checkPlatform([TargetPlatform.linux]) && s.elapsedMilliseconds >= 600) {
      s.reset();
      final windowOffset = await windowManager.getPosition();
      final windowSize = await windowManager.getSize();
      _diagnostic.info(
        'Window moved (Linux)',
        category: LogCategory.window,
        tags: {
          'offset': {'dx': windowOffset.dx, 'dy': windowOffset.dy},
          'size': {'width': windowSize.width, 'height': windowSize.height},
        },
      );
      await _dimensionsController?.storeDimensions(windowOffset: windowOffset, windowSize: windowSize);
    }
  }

  @override
  Future<void> onWindowMoved() async {
    final windowOffset = await windowManager.getPosition();
    _diagnostic.info(
      'Window moved',
      category: LogCategory.window,
      tags: {'offset': {'dx': windowOffset.dx, 'dy': windowOffset.dy}},
    );
    await _dimensionsController?.storePosition(windowOffset: windowOffset);
  }

  @override
  Future<void> onWindowResized() async {
    final windowSize = await windowManager.getSize();
    _diagnostic.info(
      'Window resized',
      category: LogCategory.window,
      tags: {'size': {'width': windowSize.width, 'height': windowSize.height}},
    );
    await _dimensionsController?.storeSize(windowSize: windowSize);
  }

  @override
  Future<void> onWindowClose() async {
    final windowOffset = await windowManager.getPosition();
    final windowSize = await windowManager.getSize();

    _diagnostic.info(
      'Window close requested',
      category: LogCategory.window,
      tags: {
        'offset': {'dx': windowOffset.dx, 'dy': windowOffset.dy},
        'size': {'width': windowSize.width, 'height': windowSize.height},
        'minimizeToTray': ref.read(settingsProvider).minimizeToTray,
      },
    );

    await _dimensionsController?.storeDimensions(windowOffset: windowOffset, windowSize: windowSize);

    if (!checkPlatformIsDesktop()) {
      return;
    }

    try {
      if (ref.read(settingsProvider).minimizeToTray) {
        _diagnostic.info(
          'Minimizing to tray instead of closing',
          category: LogCategory.window,
        );
        await hideToTray();
      } else {
        _diagnostic.info(
          'Closing application and destroying tray',
          category: LogCategory.window,
        );
        await destroyTray();
        exit(0);
      }
    } catch (e, st) {
      _diagnostic.error(
        'Failed to close window',
        category: LogCategory.window,
        error: e,
        stackTrace: st,
      );
    }
  }

  @override
  void onWindowFocus() {
    // call set state according to window_manager README
    setState(() {});
  }

  @override
  void onWindowMinimize() {
    _diagnostic.info(
      'Window minimized, disabling animations',
      category: LogCategory.window,
    );
    ref.notifier(sleepProvider).setState((_) => true);
  }

  @override
  void onWindowRestore() {
    _diagnostic.info(
      'Window restored, enabling animations',
      category: LogCategory.window,
    );
    ref.notifier(sleepProvider).setState((_) => false);
  }
}
