import 'package:localsend_app/model/capability_report.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:refena_flutter/refena_flutter.dart';

final capabilityReportProvider = NotifierProvider<CapabilityReportService, CapabilityReport>((ref) {
  throw Exception('capabilityReportProvider not initialized');
});

class CapabilityReportService extends Notifier<CapabilityReport> {
  final CapabilityReport? _initialState;

  CapabilityReportService([this._initialState]);

  @override
  CapabilityReport init() {
    if (_initialState == null) {
      throw Exception('CapabilityReportService not initialized');
    }
    return _initialState!;
  }

  void updateWebRTC(CapabilityResult<void> result) {
    state = state.copyWith(webRTC: result);
  }

  void updateFileSystemPermission(CapabilityResult<PermissionStatus> result) {
    state = state.copyWith(fileSystemPermission: result);
  }

  void updateNotificationPermission(CapabilityResult<PermissionStatus> result) {
    state = state.copyWith(notificationPermission: result);
  }

  void updateHttpServer(CapabilityResult<void> result) {
    state = state.copyWith(httpServer: result);
  }

  void updateHttpsServer(CapabilityResult<void> result) {
    state = state.copyWith(httpsServer: result);
  }
}
