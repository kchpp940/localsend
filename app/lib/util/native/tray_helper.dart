import 'dart:io';

import 'package:bitsdojo_window/bitsdojo_window.dart';
import 'package:flutter/foundation.dart';
import 'package:localsend_app/gen/assets.gen.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/log_entry.dart';
import 'package:localsend_app/provider/animation_provider.dart';
import 'package:localsend_app/provider/logging/diagnostic_logs_provider.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:logging/logging.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:tray_manager/tray_manager.dart' as tm;
import 'package:window_manager/window_manager.dart';

final _logger = Logger('TrayHelper');

enum TrayEntry {
  open,
  close,
}

Future<void> initTray() async {
  if (!checkPlatformHasTray()) {
    return;
  }
  final diagnostic = RefenaScope.defaultRef.notifier(diagnosticLogsProvider);
  try {
    diagnostic.info(
      'Initializing system tray',
      category: LogCategory.tray,
      tags: {'platform': defaultTargetPlatform.name},
    );

    if (checkPlatform([TargetPlatform.windows])) {
      await tm.trayManager.setIcon(Assets.img.logo);
    } else if (checkPlatform([TargetPlatform.macOS])) {
      // The menu bar icon will created in AppDelegate.swift
      diagnostic.info(
        'macOS tray icon handled in AppDelegate.swift',
        category: LogCategory.tray,
      );
      return;
    } else if (checkPlatform([TargetPlatform.linux])) {
      String icon;
      if (await File('/.flatpak-info').exists()) {
        // Icon for Flatpak, which must exist in /app/share/icons/hicolor/*x*/apps.
        icon = 'org.localsend.localsend_app-tray';
      } else {
        icon = Assets.img.logo32White.path;
      }
      diagnostic.info(
        'Using "$icon" as path of system tray icon',
        category: LogCategory.tray,
        tags: {'iconPath': icon, 'isFlatpak': await File('/.flatpak-info').exists()},
      );
      await tm.trayManager.setIcon(icon);
    } else {
      await tm.trayManager.setIcon(Assets.img.logo32.path);
    }

    final items = [
      tm.MenuItem(
        key: TrayEntry.open.name,
        label: t.tray.open,
      ),
      tm.MenuItem(
        key: TrayEntry.close.name,
        label: defaultTargetPlatform == TargetPlatform.windows ? t.tray.closeWindows : t.tray.close,
      ),
    ];
    await tm.trayManager.setContextMenu(tm.Menu(items: items));
    // No Linux implementation for setToolTip available as of tray_manager 0.2.2
    // https://pub.dev/packages/tray_manager#api
    if (!checkPlatform([TargetPlatform.linux])) {
      await tm.trayManager.setToolTip(t.appName);
    }

    diagnostic.info(
      'System tray initialized successfully',
      category: LogCategory.tray,
    );
  } catch (e, st) {
    diagnostic.error(
      'Failed to init tray',
      category: LogCategory.tray,
      error: e,
      stackTrace: st,
    );
  }
}

Future<void> hideToTray() async {
  final diagnostic = RefenaScope.defaultRef.notifier(diagnosticLogsProvider);
  diagnostic.info(
    'Hiding window to system tray',
    category: LogCategory.tray,
    tags: {'platform': defaultTargetPlatform.name},
  );

  await windowManager.hide();
  if (checkPlatform([TargetPlatform.macOS])) {
    // This will crash on Windows
    // https://github.com/localsend/localsend/issues/32
    await windowManager.setSkipTaskbar(true);
  }

  // Disable animations
  try {
    RefenaScope.defaultRef.notifier(sleepProvider).setState((_) => true);
  } catch (e, st) {
    diagnostic.warning(
      'Failed to update sleep state (Refena not yet initialized)',
      category: LogCategory.tray,
      error: e,
      stackTrace: st,
    );
  }
}

Future<void> showFromTray() async {
  final diagnostic = RefenaScope.defaultRef.notifier(diagnosticLogsProvider);
  diagnostic.info(
    'Showing window from system tray',
    category: LogCategory.tray,
    tags: {'platform': defaultTargetPlatform.name},
  );

  await windowManager.show();
  await windowManager.focus();
  if (checkPlatform([TargetPlatform.macOS])) {
    // This will crash on Windows
    // https://github.com/localsend/localsend/issues/32
    await windowManager.setSkipTaskbar(false);
    appWindow.show();
  }

  // Enable animations
  try {
    RefenaScope.defaultRef.notifier(sleepProvider).setState((_) => false);
  } catch (e, st) {
    diagnostic.warning(
      'Failed to update sleep state (Refena not yet initialized)',
      category: LogCategory.tray,
      error: e,
      stackTrace: st,
    );
  }
}

Future<void> destroyTray() async {
  final diagnostic = RefenaScope.defaultRef.notifier(diagnosticLogsProvider);
  diagnostic.info(
    'Destroying system tray',
    category: LogCategory.tray,
    tags: {'platform': defaultTargetPlatform.name},
  );

  if (!checkPlatform([TargetPlatform.linux])) {
    try {
      await tm.trayManager.destroy();
    } catch (e, st) {
      diagnostic.error(
        'Failed to destroy tray',
        category: LogCategory.tray,
        error: e,
        stackTrace: st,
      );
    }
  } else {
    diagnostic.info(
      'Skipping tray destroy on Linux',
      category: LogCategory.tray,
    );
  }
}
