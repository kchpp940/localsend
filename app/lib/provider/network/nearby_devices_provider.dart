import 'dart:async';

import 'package:collection/collection.dart';
import 'package:common/isolate.dart';
import 'package:common/model/device.dart';
import 'package:localsend_app/model/log_entry.dart';
import 'package:localsend_app/model/persistence/favorite_device.dart';
import 'package:localsend_app/model/state/nearby_devices_state.dart';
import 'package:localsend_app/provider/favorites_provider.dart';
import 'package:localsend_app/provider/logging/diagnostic_logs_provider.dart';
import 'package:localsend_app/provider/logging/discovery_logs_provider.dart';
import 'package:refena_flutter/refena_flutter.dart';

/// This provider is responsible for:
/// - Scanning the network for other LocalSend instances
/// - Keeping track of all found devices (they are only stored in RAM)
///
/// Use [scanProvider] to have a high-level API to perform discovery operations.
final nearbyDevicesProvider = ReduxProvider<NearbyDevicesService, NearbyDevicesState>((ref) {
  return NearbyDevicesService(
    isolateController: ref.notifier(parentIsolateProvider),
    favoriteService: ref.notifier(favoritesProvider),
    discoveryLogs: ref.notifier(discoveryLoggerProvider),
  );
});

class NearbyDevicesService extends ReduxNotifier<NearbyDevicesState> {
  final IsolateController _isolateController;
  final FavoritesService _favoriteService;
  final DiscoveryLogger _discoveryLogger;
  late final DiagnosticLogsService _diagnosticLogs;

  NearbyDevicesService({
    required IsolateController isolateController,
    required FavoritesService favoriteService,
    required DiscoveryLogger discoveryLogs,
  }) : _discoveryLogger = discoveryLogs,
       _isolateController = isolateController,
       _favoriteService = favoriteService;

  @override
  NearbyDevicesState init() {
    _diagnosticLogs = ref.notifier(diagnosticLogsProvider);
    return const NearbyDevicesState(
      runningFavoriteScan: false,
      runningIps: {},
      devices: {},
      signalingDevices: {},
    );
  }
}

/// Binds the UDP port and listens for incoming announcements.
/// This should run forever as long as the app is running.
class StartMulticastListener extends AsyncReduxAction<NearbyDevicesService, NearbyDevicesState> {
  @override
  Future<NearbyDevicesState> reduce() async {
    notifier._diagnosticLogs.info(
      'Starting multicast listener for device discovery',
      category: LogCategory.discovery,
    );

    await for (final device in notifier._isolateController.state.multicastDiscovery!.receiveFromIsolate) {
      await dispatchAsync(RegisterDeviceAction(device));
      final logMessage = '[DISCOVER/UDP] ${device.alias} (${device.ip}, model: ${device.deviceModel})';
      notifier._discoveryLogger.addLog(logMessage);
      notifier._diagnosticLogs.info(
        'Discovered device via UDP',
        category: LogCategory.discovery,
        tags: {
          'deviceAlias': device.alias,
          'deviceIp': device.ip,
          'deviceModel': device.deviceModel,
          'deviceFingerprint': device.fingerprint,
          'protocol': 'UDP',
        },
      );
    }
    return state;
  }
}

/// Removes all found devices from the state.
class ClearFoundDevicesAction extends ReduxAction<NearbyDevicesService, NearbyDevicesState> {
  @override
  NearbyDevicesState reduce() {
    return state.copyWith(
      devices: {},
    );
  }
}

/// Registers a device in the state.
/// It will override any existing device with the same IP.
class RegisterDeviceAction extends AsyncReduxAction<NearbyDevicesService, NearbyDevicesState> {
  final Device device;

  RegisterDeviceAction(this.device);

  @override
  bool get trackOrigin => false;

  @override
  Future<NearbyDevicesState> reduce() async {
    assert(device.ip?.isNotEmpty ?? false, 'IP must not be empty');

    final favoriteDevice = notifier._favoriteService.state.firstWhereOrNull((e) => e.fingerprint == device.fingerprint);
    if (favoriteDevice != null && !favoriteDevice.customAlias) {
      // Update existing favorite with new alias
      await external(notifier._favoriteService).dispatchAsync(UpdateFavoriteAction(favoriteDevice.copyWith(alias: device.alias)));
    } else {
      await Future.microtask(() {});
    }
    return state.copyWith(
      devices: {...state.devices}..update(device.ip!, (_) => device, ifAbsent: () => device),
    );
  }
}

/// Registers a new device found via signaling.
class RegisterSignalingDeviceAction extends ReduxAction<NearbyDevicesService, NearbyDevicesState> {
  final Device device;

  RegisterSignalingDeviceAction(this.device);

  @override
  NearbyDevicesState reduce() {
    final Set<Device> existingDevices = state.signalingDevices[device.fingerprint]?.toSet() ?? {};
    final existingDevice = existingDevices.firstWhereOrNull((e) => e.signalingId == device.signalingId);
    if (existingDevice != null) {
      existingDevices.remove(existingDevice);
    }
    existingDevices.add(device);

    return state.copyWith(
      signalingDevices: {
        ...state.signalingDevices,
        device.fingerprint: existingDevices,
      },
    );
  }
}

class UnregisterSignalingDeviceAction extends ReduxAction<NearbyDevicesService, NearbyDevicesState> {
  final String signalingId;

  UnregisterSignalingDeviceAction(this.signalingId);

  @override
  NearbyDevicesState reduce() {
    return state.copyWith(
      signalingDevices: {
        for (final entry in state.signalingDevices.entries) entry.key: entry.value.where((e) => e.signalingId != signalingId).toSet(),
      },
    );
  }
}

/// It does not really "scan".
/// It just sends an announcement which will cause a response on every other LocalSend member of the network.
class StartMulticastScan extends ReduxAction<NearbyDevicesService, NearbyDevicesState> {
  @override
  NearbyDevicesState reduce() {
    external(notifier._isolateController).dispatch(IsolateSendMulticastAnnouncementAction());
    return state;
  }
}

/// Scans one particular subnet with traditional HTTP/TCP discovery.
/// This method awaits until the scan is finished.
class StartLegacyScan extends AsyncReduxAction<NearbyDevicesService, NearbyDevicesState> {
  final int port;
  final String localIp;
  final bool https;

  StartLegacyScan({
    required this.port,
    required this.localIp,
    required this.https,
  });

  @override
  Future<NearbyDevicesState> reduce() async {
    final scanRequestId = notifier._diagnosticLogs.newRequestId();

    if (state.runningIps.contains(localIp)) {
      // already running for the same localIp
      notifier._diagnosticLogs.warning(
        'Legacy scan already running for interface: $localIp',
        requestId: scanRequestId,
        category: LogCategory.discovery,
      );
      await Future.microtask(() {});
      return state;
    }

    notifier._diagnosticLogs.info(
      'Starting legacy TCP scan on interface: $localIp, port: $port, https: $https',
      requestId: scanRequestId,
      category: LogCategory.discovery,
      tags: {
        'localIp': localIp,
        'port': port,
        'https': https,
      },
    );

    dispatch(_SetRunningIpsAction({...state.runningIps, localIp}));

    final stream = external(notifier._isolateController).dispatchTakeResult(
      IsolateInterfaceHttpDiscoveryAction(
        networkInterface: localIp,
        port: port,
        https: https,
      ),
    );

    var foundCount = 0;
    await for (final device in stream) {
      foundCount++;
      final logMessage = '[DISCOVER/TCP] ${device.alias} (${device.ip}, model: ${device.deviceModel})';
      notifier._discoveryLogger.addLog(logMessage);
      notifier._diagnosticLogs.info(
        'Discovered device via TCP',
        requestId: scanRequestId,
        category: LogCategory.discovery,
        tags: {
          'deviceAlias': device.alias,
          'deviceIp': device.ip,
          'deviceModel': device.deviceModel,
          'deviceFingerprint': device.fingerprint,
          'protocol': 'TCP',
        },
      );
      await dispatchAsync(RegisterDeviceAction(device));
    }

    notifier._diagnosticLogs.info(
      'Legacy TCP scan completed, found $foundCount devices',
      requestId: scanRequestId,
      category: LogCategory.discovery,
      tags: {'foundCount': foundCount},
    );

    return state.copyWith(
      runningIps: state.runningIps.where((ip) => ip != localIp).toSet(),
    );
  }
}

class StartFavoriteScan extends AsyncReduxAction<NearbyDevicesService, NearbyDevicesState> {
  final List<FavoriteDevice> devices;
  final bool https;

  StartFavoriteScan({
    required this.devices,
    required this.https,
  });

  @override
  Future<NearbyDevicesState> reduce() async {
    final scanRequestId = notifier._diagnosticLogs.newRequestId();

    if (devices.isEmpty) {
      notifier._diagnosticLogs.warning(
        'Favorite scan called with no devices',
        requestId: scanRequestId,
        category: LogCategory.discovery,
      );
      return state;
    }

    notifier._diagnosticLogs.info(
      'Starting favorite device scan for ${devices.length} devices',
      requestId: scanRequestId,
      category: LogCategory.discovery,
      tags: {
        'deviceCount': devices.length,
        'https': https,
        'deviceAliases': devices.map((e) => e.alias).toList(),
      },
    );

    dispatch(_SetRunningFavoriteScanAction(true));

    final stream = external(notifier._isolateController).dispatchTakeResult(
      IsolateFavoriteHttpDiscoveryAction(
        favorites: devices.map((e) => (e.ip, e.port)).toList(),
        https: https,
      ),
    );

    var foundCount = 0;
    await for (final device in stream) {
      foundCount++;
      final logMessage = '[DISCOVER/TCP] ${device.alias} (${device.ip}, model: ${device.deviceModel})';
      notifier._discoveryLogger.addLog(logMessage);
      notifier._diagnosticLogs.info(
        'Discovered favorite device via TCP',
        requestId: scanRequestId,
        category: LogCategory.discovery,
        tags: {
          'deviceAlias': device.alias,
          'deviceIp': device.ip,
          'deviceModel': device.deviceModel,
          'deviceFingerprint': device.fingerprint,
          'protocol': 'TCP',
          'isFavorite': true,
        },
      );
      await dispatchAsync(RegisterDeviceAction(device));
    }

    notifier._diagnosticLogs.info(
      'Favorite device scan completed, found $foundCount of ${devices.length} devices',
      requestId: scanRequestId,
      category: LogCategory.discovery,
      tags: {
        'foundCount': foundCount,
        'totalCount': devices.length,
      },
    );

    return state.copyWith(
      runningFavoriteScan: false,
    );
  }
}

class _SetRunningIpsAction extends ReduxAction<NearbyDevicesService, NearbyDevicesState> {
  final Set<String> runningIps;

  _SetRunningIpsAction(this.runningIps);

  @override
  NearbyDevicesState reduce() {
    return state.copyWith(
      runningIps: runningIps,
    );
  }
}

class _SetRunningFavoriteScanAction extends ReduxAction<NearbyDevicesService, NearbyDevicesState> {
  final bool running;

  _SetRunningFavoriteScanAction(this.running);

  @override
  NearbyDevicesState reduce() {
    return state.copyWith(
      runningFavoriteScan: running,
    );
  }
}
