import 'dart:io';

import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/provider/view_model/send_progress_vm.dart';
import 'package:localsend_app/util/file_size_helper.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:localsend_app/util/native/tray_helper.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:tray_manager/tray_manager.dart' as tm;

class TrayProgressWatcher extends StatefulWidget {
  final Widget child;

  const TrayProgressWatcher({required this.child, super.key});

  @override
  State<TrayProgressWatcher> createState() => _TrayProgressWatcherState();
}

class _TrayProgressWatcherState extends State<TrayProgressWatcher> with Refena, TrayListener {
  String? _lastTooltip;
  List<SendProgressData>? _lastProgressData;

  @override
  void initState() {
    super.initState();
    if (checkPlatformHasTray()) {
      trayManager.addListener(this);
    }
  }

  @override
  void dispose() {
    if (checkPlatformHasTray()) {
      trayManager.removeListener(this);
    }
    _resetTray();
    super.dispose();
  }

  Future<void> _resetTray() async {
    if (!checkPlatformHasTray()) {
      return;
    }
    try {
      if (!checkPlatform([TargetPlatform.linux])) {
        await tm.trayManager.setToolTip(t.appName);
      }
      await _setBaseMenu();
    } catch (_) {}
  }

  Future<void> _setBaseMenu() async {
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
  }

  Future<void> _updateTrayFromVm(SendProgressVm vm) async {
    if (!checkPlatformHasTray()) {
      return;
    }

    final allProgressData = vm.getAllProgressData();

    final tooltipChanged = _updateTooltip(allProgressData);
    final menuChanged = _updateMenu(allProgressData);

    if (tooltipChanged || menuChanged) {
      _lastProgressData = allProgressData;
    }
  }

  bool _updateTooltip(List<SendProgressData> allProgressData) {
    if (checkPlatform([TargetPlatform.linux])) {
      return false;
    }

    if (allProgressData.isEmpty) {
      if (_lastTooltip != t.appName) {
        _lastTooltip = t.appName;
        tm.trayManager.setToolTip(t.appName);
        return true;
      }
      return false;
    }

    final activeSessions = allProgressData.where((s) => !s.isFinished).toList();
    final totalSessions = allProgressData.length;
    final finishedSessions = allProgressData.where((s) => s.isFinished).length;
    final hasError = allProgressData.any((s) => s.hasError);

    final String tooltip;
    if (activeSessions.isNotEmpty) {
      final totalProgress = activeSessions.fold<double>(0, (sum, s) => sum + s.progress) / activeSessions.length;
      final totalCurrBytes = activeSessions.fold<int>(0, (sum, s) => sum + s.currBytes);
      final totalTotalBytes = activeSessions.fold<int>(0, (sum, s) => sum + s.totalBytes);
      final percent = (totalProgress * 100).toStringAsFixed(0);
      tooltip = '${t.appName} - $percent%'
          ' (${totalCurrBytes.asReadableFileSize}/${totalTotalBytes.asReadableFileSize})';
    } else if (hasError) {
      tooltip = '${t.appName} - $finishedSessions/$totalSessions ${t.general.error.toLowerCase()}';
    } else {
      tooltip = '${t.appName} - $finishedSessions/$totalSessions ${t.general.done.toLowerCase()}';
    }

    if (_lastTooltip != tooltip) {
      _lastTooltip = tooltip;
      tm.trayManager.setToolTip(tooltip);
      return true;
    }
    return false;
  }

  bool _updateMenu(List<SendProgressData> allProgressData) {
    if (allProgressData.isEmpty && _lastProgressData == null) {
      return false;
    }

    if (allProgressData.isEmpty && _lastProgressData != null) {
      _setBaseMenu();
      return true;
    }

    final items = <tm.MenuItem>[];

    final activeSessions = allProgressData.where((s) => !s.isFinished).toList();
    final finishedSessions = allProgressData.where((s) => s.isFinished && !s.hasError).toList();
    final errorSessions = allProgressData.where((s) => s.isFinished && s.hasError).toList();

    if (activeSessions.isNotEmpty) {
      final totalProgress = activeSessions.fold<double>(0, (sum, s) => sum + s.progress) / activeSessions.length;
      final totalCurrBytes = activeSessions.fold<int>(0, (sum, s) => sum + s.currBytes);
      final totalTotalBytes = activeSessions.fold<int>(0, (sum, s) => sum + s.totalBytes);
      final percent = (totalProgress * 100).toStringAsFixed(0);
      items.add(tm.MenuItem(
        key: 'sending-summary',
        label: '→ ${t.general.sending} (${activeSessions.length}) - $percent%'
            ' (${totalCurrBytes.asReadableFileSize}/${totalTotalBytes.asReadableFileSize})',
        disabled: true,
      ));
      for (final data in activeSessions) {
        final deviceName = data.targetDevice.alias;
        final percent = (data.progress * 100).toStringAsFixed(0);
        items.add(tm.MenuItem(
          key: 'session-${data.sessionId}',
          label: '  $deviceName - $percent%',
          disabled: true,
        ));
      }
    }

    if (finishedSessions.isNotEmpty) {
      if (items.isNotEmpty) {
        items.add(tm.SeparatorMenuItem());
      }
      final totalFiles = finishedSessions.fold<int>(0, (sum, s) => sum + s.finishedCount);
      items.add(tm.MenuItem(
        key: 'finished-summary',
        label: '✓ ${t.general.done} (${finishedSessions.length}) - $totalFiles ${t.general.files}',
        disabled: true,
      ));
      for (final data in finishedSessions) {
        final deviceName = data.targetDevice.alias;
        items.add(tm.MenuItem(
          key: 'session-${data.sessionId}',
          label: '  $deviceName - ${data.finishedCount}/${data.selectedFileCount}',
          disabled: true,
        ));
      }
    }

    if (errorSessions.isNotEmpty) {
      if (items.isNotEmpty) {
        items.add(tm.SeparatorMenuItem());
      }
      final totalFailed = errorSessions.fold<int>(0, (sum, s) => sum + s.failedCount);
      items.add(tm.MenuItem(
        key: 'error-summary',
        label: '✗ ${t.general.error} (${errorSessions.length}) - $totalFailed ${t.general.files}',
        disabled: true,
      ));
      for (final data in errorSessions) {
        final deviceName = data.targetDevice.alias;
        items.add(tm.MenuItem(
          key: 'session-${data.sessionId}',
          label: '  $deviceName - ${data.failedCount}/${data.selectedFileCount}',
          disabled: true,
        ));
      }
    }

    if (items.isNotEmpty) {
      items.add(tm.SeparatorMenuItem());
    }
    items.add(tm.MenuItem(
      key: TrayEntry.open.name,
      label: t.tray.open,
    ));
    items.add(tm.MenuItem(
      key: TrayEntry.close.name,
      label: defaultTargetPlatform == TargetPlatform.windows ? t.tray.closeWindows : t.tray.close,
    ));

    tm.trayManager.setContextMenu(tm.Menu(items: items));
    return true;
  }

  @override
  void onTrayIconMouseDown() async {
    if (checkPlatform([TargetPlatform.macOS])) {
      await trayManager.popUpContextMenu();
    } else {
      await showFromTray();
    }
  }

  @override
  void onTrayIconRightMouseDown() async {
    await trayManager.popUpContextMenu();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) async {
    final entry = TrayEntry.values.firstWhereOrNull((e) => e.name == menuItem.key);
    switch (entry) {
      case TrayEntry.open:
        await showFromTray();
        break;
      case TrayEntry.close:
        exit(0);
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(
      sendProgressVmProvider,
      listener: (prev, next) {
        _updateTrayFromVm(next);
      },
    );

    return widget.child;
  }
}
