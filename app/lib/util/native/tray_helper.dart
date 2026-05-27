import 'dart:io';

import 'package:bitsdojo_window/bitsdojo_window.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:localsend_app/gen/assets.gen.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/provider/animation_provider.dart';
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

bool _isHiddenToTray = false;

bool get isHiddenToTray => _isHiddenToTray;

/// Guard to prevent duplicate ReceivePage pushes across HTTP and WebRTC paths.
/// Only one ReceivePage can be shown at a time.
bool _isReceivePageOpen = false;

bool get isReceivePageOpen => _isReceivePageOpen;

/// Try to acquire the ReceivePage guard. Returns true if the caller should
/// proceed to push ReceivePage, false if a ReceivePage is already open.
bool tryAcquireReceivePage() {
  if (_isReceivePageOpen) {
    _logger.info('ReceivePage guard: already open, skipping duplicate push');
    return false;
  }
  _isReceivePageOpen = true;
  return true;
}

/// Release the ReceivePage guard. Called when ReceivePage is disposed.
void releaseReceivePage() {
  _isReceivePageOpen = false;
}

Future<void> initTray() async {
  if (!checkPlatformHasTray()) {
    return;
  }
  try {
    if (checkPlatform([TargetPlatform.windows])) {
      await tm.trayManager.setIcon(Assets.img.logo);
    } else if (checkPlatform([TargetPlatform.macOS])) {
      // The menu bar icon will created in AppDelegate.swift
      return;
    } else if (checkPlatform([TargetPlatform.linux])) {
      String icon;
      if (await File('/.flatpak-info').exists()) {
        // Icon for Flatpak, which must exist in /app/share/icons/hicolor/*x*/apps.
        icon = 'org.localsend.localsend_app-tray';
      } else {
        icon = Assets.img.logo32White.path;
      }
      _logger.info('Using "$icon" as path of system tray icon');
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
  } catch (e) {
    _logger.warning('Failed to init tray', e);
  }
}

Future<void> hideToTray() async {
  _isHiddenToTray = true;

  // Disable animations BEFORE hiding to ensure sleep state is set
  try {
    RefenaScope.defaultRef.notifier(sleepProvider).setState((_) => true);
  } catch (e) {
    _logger.warning('Failed to update sleep state (Refena not yet initialized)', e);
  }

  await windowManager.hide();
  if (checkPlatform([TargetPlatform.macOS])) {
    // This will crash on Windows
    // https://github.com/localsend/localsend/issues/32
    await windowManager.setSkipTaskbar(true);
  }
}

Future<void> showFromTray() async {
  _isHiddenToTray = false;

  await windowManager.show();
  await windowManager.focus();
  if (checkPlatform([TargetPlatform.macOS])) {
    // This will crash on Windows
    // https://github.com/localsend/localsend/issues/32
    await windowManager.setSkipTaskbar(false);
    appWindow.show();
  }

  // Enable animations AFTER the window is visible
  try {
    RefenaScope.defaultRef.notifier(sleepProvider).setState((_) => false);
  } catch (e) {
    _logger.warning('Failed to update sleep state (Refena not yet initialized)', e);
  }

  // Wait for the next frame to ensure the widget tree is rebuilt and ready for navigation
  await WidgetsBinding.instance.endOfFrame;
}

/// Bring the window to front and ensure it is ready to show the receive confirmation page.
/// This is the single entry point called when a file transfer request arrives.
/// Handles all cases: hidden to tray, minimized, not focused, or already visible.
/// Returns a Future that completes when the window is visible, focused, animations are on,
/// and the widget tree has been rebuilt (at least one frame rendered).
Future<void> wakeForReceive() async {
  if (!checkPlatformIsDesktop()) {
    return;
  }

  final isHidden = _isHiddenToTray;
  final isMinimized = await windowManager.isMinimized();
  final isVisible = await windowManager.isVisible();
  final isFocused = await windowManager.isFocused();

  final needsShow = isHidden || isMinimized || !isVisible;
  final needsFocus = !isFocused;

  if (needsShow) {
    // showFromTray handles: _isHiddenToTray reset, show, focus, macOS specifics,
    // sleep state reset, and endOfFrame wait
    await showFromTray();
  } else if (needsFocus) {
    // Window is visible but not focused — bring it to front
    await windowManager.focus();

    // Ensure animations are on
    try {
      RefenaScope.defaultRef.notifier(sleepProvider).setState((_) => false);
    } catch (e) {
      _logger.warning('Failed to update sleep state (Refena not yet initialized)', e);
    }

    // Wait for the next frame so the widget tree is ready for navigation
    await WidgetsBinding.instance.endOfFrame;
  }
  // If already focused and visible, nothing to do
}

Future<void> destroyTray() async {
  if (!checkPlatform([TargetPlatform.linux])) {
    await tm.trayManager.destroy();
  }
}
