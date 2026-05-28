import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:localsend_app/provider/persistence_provider.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:logging/logging.dart';
import 'package:common/model/stored_security_context.dart';

final _logger = Logger('CapabilityReport');

class CapabilityResult<T> {
  final bool available;
  final String? error;
  final T? data;

  const CapabilityResult({
    required this.available,
    this.error,
    this.data,
  });

  factory CapabilityResult.success([T? data]) => CapabilityResult(available: true, data: data);

  factory CapabilityResult.failure(String error) => CapabilityResult(available: false, error: error);

  static CapabilityResult<void> check(bool condition, {String failureMessage = 'Not supported'}) {
    return condition ? CapabilityResult.success() : CapabilityResult.failure(failureMessage);
  }
}

class CapabilityReport {
  final bool isDesktop;
  final bool isWindows;
  final bool isMacOS;
  final bool isLinux;
  final bool isAndroid;
  final bool isIOS;
  final bool isWeb;
  final bool isWayland;

  final CapabilityResult<void> tray;
  final CapabilityResult<void> windowManagement;
  final CapabilityResult<void> httpServer;
  final CapabilityResult<void> httpsServer;
  final CapabilityResult<void> webRTC;
  final CapabilityResult<PermissionStatus> fileSystemPermission;
  final CapabilityResult<PermissionStatus> notificationPermission;
  final CapabilityResult<void> folderSelect;
  final CapabilityResult<void> galleryAccess;
  final CapabilityResult<void> shareIntent;
  final CapabilityResult<void> paymentSupported;

  bool get trayAvailable => tray.available;
  bool get httpCapability => httpServer.available;
  bool get httpsCapability => httpsServer.available;
  bool get webrtcCapability => webRTC.available;
  bool get fileSystemAccess => fileSystemPermission.available;
  bool get notificationPermissionGranted => notificationPermission.available;
  bool get galleryAccessAvailable => galleryAccess.available;
  bool get shareIntentAvailable => shareIntent.available;
  bool get paymentSupportedAvailable => paymentSupported.available;
  bool get folderSelectAvailable => folderSelect.available;
  bool get saveWindowPlacementSupported => !isWayland;

  const CapabilityReport({
    required this.isDesktop,
    required this.isWindows,
    required this.isMacOS,
    required this.isLinux,
    required this.isAndroid,
    required this.isIOS,
    required this.isWeb,
    required this.isWayland,
    required this.tray,
    required this.windowManagement,
    required this.httpServer,
    required this.httpsServer,
    required this.webRTC,
    required this.fileSystemPermission,
    required this.notificationPermission,
    required this.folderSelect,
    required this.galleryAccess,
    required this.shareIntent,
    required this.paymentSupported,
  });

  CapabilityReport copyWith({
    bool? isDesktop,
    bool? isWindows,
    bool? isMacOS,
    bool? isLinux,
    bool? isAndroid,
    bool? isIOS,
    bool? isWeb,
    bool? isWayland,
    CapabilityResult<void>? tray,
    CapabilityResult<void>? windowManagement,
    CapabilityResult<void>? httpServer,
    CapabilityResult<void>? httpsServer,
    CapabilityResult<void>? webRTC,
    CapabilityResult<PermissionStatus>? fileSystemPermission,
    CapabilityResult<PermissionStatus>? notificationPermission,
    CapabilityResult<void>? folderSelect,
    CapabilityResult<void>? galleryAccess,
    CapabilityResult<void>? shareIntent,
    CapabilityResult<void>? paymentSupported,
  }) {
    return CapabilityReport(
      isDesktop: isDesktop ?? this.isDesktop,
      isWindows: isWindows ?? this.isWindows,
      isMacOS: isMacOS ?? this.isMacOS,
      isLinux: isLinux ?? this.isLinux,
      isAndroid: isAndroid ?? this.isAndroid,
      isIOS: isIOS ?? this.isIOS,
      isWeb: isWeb ?? this.isWeb,
      isWayland: isWayland ?? this.isWayland,
      tray: tray ?? this.tray,
      windowManagement: windowManagement ?? this.windowManagement,
      httpServer: httpServer ?? this.httpServer,
      httpsServer: httpsServer ?? this.httpsServer,
      webRTC: webRTC ?? this.webRTC,
      fileSystemPermission: fileSystemPermission ?? this.fileSystemPermission,
      notificationPermission: notificationPermission ?? this.notificationPermission,
      folderSelect: folderSelect ?? this.folderSelect,
      galleryAccess: galleryAccess ?? this.galleryAccess,
      shareIntent: shareIntent ?? this.shareIntent,
      paymentSupported: paymentSupported ?? this.paymentSupported,
    );
  }

  static Future<CapabilityReport> probe(PersistenceService persistence) async {
    final isDesktop = checkPlatformIsDesktop();
    final isWindows = checkPlatform([TargetPlatform.windows]);
    final isMacOS = checkPlatform([TargetPlatform.macOS]);
    final isLinux = checkPlatform([TargetPlatform.linux]);
    final isAndroid = checkPlatform([TargetPlatform.android]);
    final isIOS = checkPlatform([TargetPlatform.iOS]);
    final isWebCheck = kIsWeb;
    final isWaylandCheck = isLinux && Platform.environment['XDG_SESSION_TYPE'] == 'wayland';

    final trayResult = _probeTray(isDesktop, isWindows, isMacOS, isLinux);

    final windowManagementResult = CapabilityResult.check(
      isDesktop,
      failureMessage: 'Window management only available on desktop',
    );

    final httpResult = await _probeHttp();
    final httpsResult = await _probeHttps(persistence);
    final webRTCResult = _probeWebRTCPlatform(isWebCheck);

    final fileSystemPermissionResult = await _probeFileSystemPermission(isAndroid, isIOS);
    final notificationPermissionResult = await _probeNotificationPermission(isAndroid, isIOS);

    final folderSelectResult = CapabilityResult.check(
      checkPlatformWithFolderSelect(),
      failureMessage: 'Folder selection not supported on this platform',
    );

    final galleryAccessResult = CapabilityResult.check(
      checkPlatformWithGallery(),
      failureMessage: 'Gallery access not supported on this platform',
    );

    final shareIntentResult = CapabilityResult.check(
      checkPlatformCanReceiveShareIntent(),
      failureMessage: 'Share intent not supported on this platform',
    );

    final paymentSupportedResult = CapabilityResult.check(
      checkPlatformSupportPayment(),
      failureMessage: 'Payment not supported on this platform',
    );

    return CapabilityReport(
      isDesktop: isDesktop,
      isWindows: isWindows,
      isMacOS: isMacOS,
      isLinux: isLinux,
      isAndroid: isAndroid,
      isIOS: isIOS,
      isWeb: isWebCheck,
      isWayland: isWaylandCheck,
      tray: trayResult,
      windowManagement: windowManagementResult,
      httpServer: httpResult,
      httpsServer: httpsResult,
      webRTC: webRTCResult,
      fileSystemPermission: fileSystemPermissionResult,
      notificationPermission: notificationPermissionResult,
      folderSelect: folderSelectResult,
      galleryAccess: galleryAccessResult,
      shareIntent: shareIntentResult,
      paymentSupported: paymentSupportedResult,
    );
  }

  static CapabilityResult<void> _probeTray(bool isDesktop, bool isWindows, bool isMacOS, bool isLinux) {
    if (!isDesktop) {
      return CapabilityResult.failure('Tray not supported on non-desktop platforms');
    }
    try {
      if (isWindows || isMacOS || isLinux) {
        return CapabilityResult.success();
      }
      return CapabilityResult.failure('Tray not supported on this desktop platform');
    } catch (e) {
      _logger.warning('Tray probe failed', e);
      return CapabilityResult.failure(e.toString());
    }
  }

  static Future<CapabilityResult<void>> _probeHttp() async {
    if (kIsWeb) {
      return CapabilityResult.failure('HTTP server not supported on web');
    }
    try {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      await server.close();
      return CapabilityResult.success();
    } catch (e) {
      _logger.warning('HTTP server probe failed', e);
      return CapabilityResult.failure(e.toString());
    }
  }

  static Future<CapabilityResult<void>> _probeHttps(PersistenceService persistence) async {
    if (kIsWeb) {
      return CapabilityResult.failure('HTTPS server not supported on web');
    }
    try {
      final securityContext = persistence.getSecurityContext();
      final server = await HttpServer.bindSecure(
        InternetAddress.loopbackIPv4,
        0,
        SecurityContext()
          ..usePrivateKeyBytes(securityContext.privateKey.codeUnits)
          ..useCertificateChainBytes(securityContext.certificate.codeUnits),
      );
      await server.close();
      return CapabilityResult.success();
    } catch (e) {
      _logger.warning('HTTPS server probe failed', e);
      return CapabilityResult.failure(e.toString());
    }
  }

  static CapabilityResult<void> _probeWebRTCPlatform(bool isWeb) {
    if (isWeb) {
      return CapabilityResult.failure('WebRTC not supported on web');
    }
    return const CapabilityResult(
      available: true,
      error: null,
    );
  }

  static Future<CapabilityResult<PermissionStatus>> _probeFileSystemPermission(bool isAndroid, bool isIOS) async {
    if (!isAndroid && !isIOS) {
      return CapabilityResult.success(PermissionStatus.granted);
    }
    try {
      final status = await Permission.storage.status;
      return CapabilityResult(available: status.isGranted, data: status);
    } catch (e) {
      _logger.warning('File system permission probe failed', e);
      return CapabilityResult.failure(e.toString());
    }
  }

  static Future<CapabilityResult<PermissionStatus>> _probeNotificationPermission(bool isAndroid, bool isIOS) async {
    if (!isAndroid && !isIOS) {
      return CapabilityResult.success(PermissionStatus.granted);
    }
    try {
      final status = await Permission.notification.status;
      return CapabilityResult(available: status.isGranted, data: status);
    } catch (e) {
      _logger.warning('Notification permission probe failed', e);
      return CapabilityResult.failure(e.toString());
    }
  }
}
