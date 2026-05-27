import 'dart:io';

import 'package:bitsdojo_window/bitsdojo_window.dart';
import 'package:flutter/foundation.dart';
import 'package:localsend_app/gen/assets.gen.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/provider/animation_provider.dart';
import 'package:localsend_app/provider/network/receive_request_provider.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:logging/logging.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:tray_manager/tray_manager.dart' as tm;
import 'package:window_manager/window_manager.dart';

final _logger = Logger('TrayHelper');

enum TrayEntry {
  open,
  acceptRequest,
  declineRequest,
  laterRequest,
  close,
}

/// Whether the tray manager supports dynamic menu updates.
/// Linux and Windows do; macOS requires a native approach that we don't use.
bool _supportsDynamicMenu() {
  return checkPlatform([TargetPlatform.linux, TargetPlatform.windows]);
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

    await updateTrayMenu();
    // No Linux implementation for setToolTip available as of tray_manager 0.2.2
    // https://pub.dev/packages/tray_manager#api
    if (!checkPlatform([TargetPlatform.linux])) {
      await tm.trayManager.setToolTip(t.appName);
    }
  } catch (e) {
    _logger.warning('Failed to init tray', e);
  }
}

/// Rebuilds the tray menu.
///
/// When a [ReceiveRequest] is active (checked via [receiveRequestProvider]),
/// the menu includes Accept / Decline / Later entries that operate on the
/// same requestId as the notification. These serve as the fallback action
/// surface for platforms where notification buttons are not available
/// (e.g. macOS).
Future<void> updateTrayMenu() async {
  if (!_supportsDynamicMenu()) {
    // Build the static menu for platforms without dynamic menu support.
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
    return;
  }

  final request = RefenaScope.defaultRef.read(receiveRequestProvider);
  final hasRequest = request != null;

  final List<tm.MenuItem> items = [];

  // Open entry (always present)
  items.add(
    tm.MenuItem(
      key: TrayEntry.open.name,
      label: t.tray.open,
    ),
  );

  // Request action entries (only when a request is pending)
  if (hasRequest) {
    items.add(tm.MenuItem.separator);
    items.add(
      tm.MenuItem(
        key: TrayEntry.acceptRequest.name,
        label: '${t.general.accept} — ${request!.senderAlias}',
      ),
    );
    items.add(
      tm.MenuItem(
        key: TrayEntry.declineRequest.name,
        label: '${t.general.decline} — ${request.senderAlias}',
      ),
    );
    items.add(
      tm.MenuItem(
        key: TrayEntry.laterRequest.name,
        label: t.notification.later,
      ),
    );
  }

  // Close entry (always present)
  items.add(tm.MenuItem.separator);
  items.add(
    tm.MenuItem(
      key: TrayEntry.close.name,
      label: defaultTargetPlatform == TargetPlatform.windows ? t.tray.closeWindows : t.tray.close,
    ),
  );

  await tm.trayManager.setContextMenu(tm.Menu(items: items));
}

/// Handles a tray menu click.
///
/// Returns true if the event was handled by this helper.
Future<bool> handleTrayClick(String key) async {
  switch (key) {
    case 'open':
      await showFromTray();
      return true;
    case 'acceptRequest':
      RefenaScope.defaultRef.notifier(receiveRequestProvider).acceptRequest();
      return true;
    case 'declineRequest':
      RefenaScope.defaultRef.notifier(receiveRequestProvider).declineRequest();
      return true;
    case 'laterRequest':
      await showFromTray();
      return true;
    case 'close':
      // Handled by the app-level tray listener
      return false;
    default:
      return false;
  }
}

Future<void> hideToTray() async {
  await windowManager.hide();
  if (checkPlatform([TargetPlatform.macOS])) {
    // This will crash on Windows
    // https://github.com/localsend/localsend/issues/32
    await windowManager.setSkipTaskbar(true);
  }

  // Disable animations
  try {
    RefenaScope.defaultRef.notifier(sleepProvider).setState((_) => true);
  } catch (e) {
    _logger.warning('Failed to update sleep state (Refena not yet initialized)', e);
  }
}

Future<void> showFromTray() async {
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
  } catch (e) {
    _logger.warning('Failed to update sleep state (Refena not yet initialized)', e);
  }
}

Future<void> destroyTray() async {
  if (!checkPlatform([TargetPlatform.linux])) {
    await tm.trayManager.destroy();
  }
}
