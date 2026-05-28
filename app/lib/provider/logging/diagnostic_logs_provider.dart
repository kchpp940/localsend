import 'dart:convert';
import 'dart:io';

import 'package:localsend_app/model/log_entry.dart';
import 'package:localsend_app/model/state/send/send_session_state.dart';
import 'package:localsend_app/model/state/server/receive_session_state.dart';
import 'package:localsend_app/provider/network/server_provider.dart';
import 'package:localsend_app/provider/network/send_provider.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:localsend_app/provider/version_provider.dart';
import 'package:localsend_app/util/native/directories.dart';
import 'package:localsend_app/util/native/file_picker.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:refena_flutter/refena_flutter.dart';
import 'package:uuid/uuid.dart';

final _logger = Logger('DiagnosticLogs');
const _uuid = Uuid();

enum TransferType {
  send,
  receive,
}

class TransferSnapshot {
  final String sessionId;
  final TransferType type;
  final DateTime startTime;
  final DateTime? endTime;
  final Map<String, dynamic> sessionMetadata;

  const TransferSnapshot({
    required this.sessionId,
    required this.type,
    required this.startTime,
    this.endTime,
    required this.sessionMetadata,
  });

  Map<String, dynamic> toJson() => {
    'sessionId': sessionId,
    'type': type.name,
    'startTime': startTime.toIso8601String(),
    'endTime': endTime?.toIso8601String(),
    'sessionMetadata': sessionMetadata,
  };
}

class DiagnosticContext {
  final String? currentSessionId;
  final String? currentRequestId;
  final Map<String, String> requestIdBySession;
  final TransferSnapshot? lastTransfer;
  final List<TransferSnapshot> transferHistory;
  final Map<String, dynamic> contextMetadata;

  const DiagnosticContext({
    this.currentSessionId,
    this.currentRequestId,
    this.requestIdBySession = const {},
    this.lastTransfer,
    this.transferHistory = const [],
    this.contextMetadata = const {},
  });

  DiagnosticContext copyWith({
    String? currentSessionId,
    String? currentRequestId,
    Map<String, String>? requestIdBySession,
    TransferSnapshot? lastTransfer,
    List<TransferSnapshot>? transferHistory,
    Map<String, dynamic>? contextMetadata,
  }) {
    return DiagnosticContext(
      currentSessionId: currentSessionId ?? this.currentSessionId,
      currentRequestId: currentRequestId ?? this.currentRequestId,
      requestIdBySession: requestIdBySession ?? this.requestIdBySession,
      lastTransfer: lastTransfer ?? this.lastTransfer,
      transferHistory: transferHistory ?? this.transferHistory,
      contextMetadata: contextMetadata ?? this.contextMetadata,
    );
  }

  Map<String, dynamic> toJson() => {
    'currentSessionId': currentSessionId,
    'currentRequestId': currentRequestId,
    'requestIdBySession': requestIdBySession,
    'lastTransfer': lastTransfer?.toJson(),
    'transferHistory': transferHistory.map((e) => e.toJson()).toList(),
    'contextMetadata': contextMetadata,
  };
}

class DiagnosticState {
  final List<LogEntry> logs;
  final DiagnosticContext context;

  const DiagnosticState({
    required this.logs,
    this.context = const DiagnosticContext(),
  });

  DiagnosticState copyWith({
    List<LogEntry>? logs,
    DiagnosticContext? context,
  }) {
    return DiagnosticState(
      logs: logs ?? this.logs,
      context: context ?? this.context,
    );
  }
}

final diagnosticLogsProvider = NotifierProvider<DiagnosticLogsService, DiagnosticState>((ref) {
  return DiagnosticLogsService();
});

class DiagnosticLogsService extends Notifier<DiagnosticState> {
  static const int _maxLogs = 2000;
  static const int _maxTransferHistory = 10;

  @override
  DiagnosticState init() {
    return const DiagnosticState(logs: []);
  }

  String? get currentSessionId => state.context.currentSessionId;
  String? get currentRequestId => state.context.currentRequestId;
  TransferSnapshot? get lastTransfer => state.context.lastTransfer;

  String newRequestId() {
    final requestId = _uuid.v4();
    state = state.copyWith(
      context: state.context.copyWith(currentRequestId: requestId),
    );
    return requestId;
  }

  String newRequestIdForSession(String sessionId) {
    final requestId = _uuid.v4();
    final newRequestIdBySession = Map<String, String>.from(state.context.requestIdBySession);
    newRequestIdBySession[sessionId] = requestId;
    state = state.copyWith(
      context: state.context.copyWith(
        currentRequestId: requestId,
        requestIdBySession: newRequestIdBySession,
      ),
    );
    return requestId;
  }

  String? getRequestIdForSession(String sessionId) {
    return state.context.requestIdBySession[sessionId];
  }

  void startSession(String sessionId, {Map<String, dynamic>? metadata}) {
    final newMetadata = <String, dynamic>{...state.context.contextMetadata};
    if (metadata != null) {
      newMetadata.addAll(metadata);
    }

    state = state.copyWith(
      context: state.context.copyWith(
        currentSessionId: sessionId,
        contextMetadata: newMetadata,
      ),
    );

    info(
      'Session started',
      sessionId: sessionId,
      category: LogCategory.system,
      tags: metadata,
    );
  }

  void endSession(String sessionId, {Map<String, dynamic>? metadata}) {
    final sessionRequestId = state.context.requestIdBySession[sessionId];
    final newRequestIdBySession = Map<String, String>.from(state.context.requestIdBySession);
    newRequestIdBySession.remove(sessionId);

    state = state.copyWith(
      context: state.context.copyWith(
        currentSessionId: state.context.currentSessionId == sessionId ? null : state.context.currentSessionId,
        requestIdBySession: newRequestIdBySession,
      ),
    );

    info(
      'Session ended',
      sessionId: sessionId,
      requestId: sessionRequestId,
      category: LogCategory.system,
      tags: metadata,
    );
  }

  void recordTransfer({
    required String sessionId,
    required TransferType type,
    required DateTime startTime,
    DateTime? endTime,
    required Map<String, dynamic> sessionMetadata,
  }) {
    final transfer = TransferSnapshot(
      sessionId: sessionId,
      type: type,
      startTime: startTime,
      endTime: endTime,
      sessionMetadata: sessionMetadata,
    );

    final newHistory = [transfer, ...state.context.transferHistory].take(_maxTransferHistory).toList();

    state = state.copyWith(
      context: state.context.copyWith(
        lastTransfer: transfer,
        transferHistory: newHistory,
      ),
    );

    info(
      'Transfer snapshot recorded',
      sessionId: sessionId,
      category: LogCategory.system,
      tags: {
        'type': type.name,
        'fileCount': sessionMetadata['fileCount'],
        'totalSize': sessionMetadata['totalSize'],
      },
    );
  }

  void addLog({
    required String message,
    String? sessionId,
    String? requestId,
    LogCategory? category,
    LogLevel? level,
    Map<String, dynamic>? tags,
  }) {
    final log = LogEntry(
      timestamp: DateTime.now(),
      log: message,
      sessionId: sessionId ?? state.context.currentSessionId,
      requestId: requestId ?? state.context.currentRequestId,
      category: category,
      level: level,
      tags: tags,
    );

    _logToConsole(log);

    state = state.copyWith(
      logs: [
        ...state.logs,
        log,
      ].take(_maxLogs).toList(),
    );
  }

  void info(
    String message, {
    String? sessionId,
    String? requestId,
    LogCategory? category,
    Map<String, dynamic>? tags,
  }) {
    addLog(
      message: message,
      sessionId: sessionId,
      requestId: requestId,
      category: category,
      level: LogLevel.info,
      tags: tags,
    );
  }

  void warning(
    String message, {
    String? sessionId,
    String? requestId,
    LogCategory? category,
    Map<String, dynamic>? tags,
    Object? error,
    StackTrace? stackTrace,
  }) {
    final tagMap = <String, dynamic>{...?tags};
    if (error != null) {
      tagMap['error'] = error.toString();
    }
    if (stackTrace != null) {
      tagMap['stackTrace'] = stackTrace.toString();
    }

    addLog(
      message: message,
      sessionId: sessionId,
      requestId: requestId,
      category: category,
      level: LogLevel.warning,
      tags: tagMap.isNotEmpty ? tagMap : null,
    );
  }

  void error(
    String message, {
    String? sessionId,
    String? requestId,
    LogCategory? category,
    Map<String, dynamic>? tags,
    Object? error,
    StackTrace? stackTrace,
  }) {
    final tagMap = <String, dynamic>{...?tags};
    if (error != null) {
      tagMap['error'] = error.toString();
    }
    if (stackTrace != null) {
      tagMap['stackTrace'] = stackTrace.toString();
    }

    addLog(
      message: message,
      sessionId: sessionId,
      requestId: requestId,
      category: category,
      level: LogLevel.error,
      tags: tagMap.isNotEmpty ? tagMap : null,
    );
  }

  List<LogEntry> getLogsForSession(String sessionId) {
    return state.logs.where((log) => log.sessionId == sessionId).toList();
  }

  List<LogEntry> getLogsByCategory(LogCategory category) {
    return state.logs.where((log) => log.category == category).toList();
  }

  List<LogEntry> getLogsByRequestId(String requestId) {
    return state.logs.where((log) => log.requestId == requestId).toList();
  }

  void clear() {
    state = const DiagnosticState(logs: []);
  }

  Future<File?> exportDiagnosticPackage() async {
    try {
      final lastTransfer = state.context.lastTransfer;
      if (lastTransfer == null) {
        _logger.warning('No transfer available for export');
        return null;
      }

      final sessionLogs = getLogsForSession(lastTransfer.sessionId);

      final settings = ref.read(settingsProvider);
      final serverState = ref.read(serverProvider);
      final sendSessions = ref.read(sendProvider);

      SendSessionState? sendSession;
      ReceiveSessionState? receiveSession;

      if (lastTransfer.type == TransferType.send) {
        sendSession = sendSessions[lastTransfer.sessionId];
      } else {
        receiveSession = serverState.session?.sessionId == lastTransfer.sessionId
            ? serverState.session
            : null;
      }

      final exportData = {
        'exportedAt': DateTime.now().toIso8601String(),
        'version': '2.2',
        'sessionId': lastTransfer.sessionId,
        'transferType': lastTransfer.type.name,
        'transferStartTime': lastTransfer.startTime.toIso8601String(),
        'transferEndTime': lastTransfer.endTime?.toIso8601String(),
        'transferHistory': state.context.transferHistory.map((e) => e.toJson()).toList(),
        'sessionLogs': sessionLogs.map((e) => e.toJson()).toList(),
        'allLogs': state.logs.map((e) => e.toJson()).toList(),
        'systemInfo': await _getSystemInfo(),
        'settings': _serializeSettings(settings),
        'serverState': _serializeServerState(serverState),
        'sendSession': sendSession?.toDiagnosticMetadata(),
        'receiveSession': receiveSession?.toDiagnosticMetadata(),
        'capabilityReport': _getCapabilityReport(settings),
      };

      final jsonStr = const JsonEncoder.withIndent('  ').convert(exportData);
      final fileName = 'localsend_diagnostic_${lastTransfer.sessionId.substring(0, 8)}_${DateTime.now().millisecondsSinceEpoch}.json';

      final outputDir = await pickDirectoryPath();
      if (outputDir == null) {
        return null;
      }

      final file = File(p.join(outputDir, fileName));
      await file.writeAsString(jsonStr);

      info(
        'Diagnostic package exported: ${file.path}',
        sessionId: lastTransfer.sessionId,
        category: LogCategory.system,
      );

      return file;
    } catch (e, st) {
      error(
        'Failed to export diagnostic package',
        category: LogCategory.system,
        error: e,
        stackTrace: st,
      );
      return null;
    }
  }

  Map<String, dynamic> _serializeSettings(Settings settings) {
    return {
      'alias': settings.alias,
      'deviceModel': settings.deviceModel,
      'deviceType': settings.deviceType.name,
      'port': settings.port,
      'https': settings.https,
      'multicastGroup': settings.multicastGroup,
      'discoveryTimeout': settings.discoveryTimeout,
      'minimizeToTray': settings.minimizeToTray,
      'saveWindowPlacement': settings.saveWindowPlacement,
      'enableAnimations': settings.enableAnimations,
      'quickSave': settings.quickSave,
      'quickSaveFromFavorites': settings.quickSaveFromFavorites,
      'destination': settings.destination,
      'saveToGallery': settings.saveToGallery,
      'saveToHistory': settings.saveToHistory,
      'autoFinish': settings.autoFinish,
      'sendMode': settings.sendMode.name,
      'shareViaLinkAutoAccept': settings.shareViaLinkAutoAccept,
      'advancedSettings': settings.advancedSettings,
    };
  }

  Map<String, dynamic> _serializeServerState(ServerState serverState) {
    return {
      'running': serverState.running,
      'port': serverState.port,
      'https': serverState.https,
      'alias': serverState.alias,
      'fingerprint': serverState.fingerprint,
      'publicIp': serverState.publicIp,
      'hasSession': serverState.session != null,
      'sessionId': serverState.session?.sessionId,
      'sessionStatus': serverState.session?.status.name,
    };
  }

  Map<String, dynamic> _getCapabilityReport(Settings settings) {
    final enabledProtocols = <String>['HTTP', 'UDP'];
    if (settings.https) {
      enabledProtocols.add('HTTPS');
    }

    return {
      'httpsSupported': settings.https,
      'multicastSupported': true,
      'traySupported': checkPlatformHasTray(),
      'windowManagementSupported': checkPlatformIsDesktop(),
      'quickSaveSupported': settings.quickSave,
      'quickSaveFromFavoritesSupported': settings.quickSaveFromFavorites,
      'saveToGallerySupported': checkPlatformWithGallery(),
      'enabledProtocols': enabledProtocols,
      'platformCapabilities': {
        'isDesktop': checkPlatformIsDesktop(),
        'isMobile': checkPlatformIsMobile(),
        'hasTray': checkPlatformHasTray(),
        'hasGallery': checkPlatformWithGallery(),
      },
    };
  }

  Future<Map<String, dynamic>> _getSystemInfo() async {
    return {
      'platform': Platform.operatingSystem,
      'platformVersion': Platform.operatingSystemVersion,
      'dartVersion': Platform.version,
      'locale': Platform.localeName,
      'workingDirectory': Directory.current.path,
      'executable': Platform.resolvedExecutable,
      'numberOfProcessors': Platform.numberOfProcessors,
      'packageVersion': ref.read(versionProvider).maybeWhen(
        data: (version) => version,
        orElse: () => null,
      ),
    };
  }

  void _logToConsole(LogEntry log) {
    final message = log.toFormattedString();
    switch (log.level ?? LogLevel.info) {
      case LogLevel.debug:
        _logger.fine(message);
      case LogLevel.info:
        _logger.info(message);
      case LogLevel.warning:
        _logger.warning(message);
      case LogLevel.error:
        _logger.severe(message);
    }
  }
}

extension SessionMetadataExt on SendSessionState {
  Map<String, dynamic> toDiagnosticMetadata() {
    return {
      'type': 'send',
      'sessionId': sessionId,
      'remoteSessionId': remoteSessionId,
      'targetDevice': target.alias,
      'targetIp': target.ip,
      'targetPort': target.port,
      'targetFingerprint': target.fingerprint,
      'targetDeviceModel': target.deviceModel,
      'targetDeviceType': target.deviceType.name,
      'fileCount': files.length,
      'totalSize': files.values.fold<int>(0, (sum, f) => sum + (f.file.size)),
      'status': status.name,
      'background': background,
      'startTime': startTime != null ? DateTime.fromMillisecondsSinceEpoch(startTime!).toIso8601String() : null,
      'endTime': endTime != null ? DateTime.fromMillisecondsSinceEpoch(endTime!).toIso8601String() : null,
      'errorMessage': errorMessage,
      'fileSummary': {
        'selectedCount': files.values.where((f) => f.selected).length,
        'skippedCount': files.values.where((f) => f.status == FileStatus.skipped).length,
        'successCount': files.values.where((f) => f.status == FileStatus.finished).length,
        'errorCount': files.values.where((f) => f.status == FileStatus.failed).length,
        'queuedCount': files.values.where((f) => f.status == FileStatus.queue).length,
        'sendingCount': files.values.where((f) => f.status == FileStatus.sending).length,
      },
    };
  }
}

extension ReceiveSessionMetadataExt on ReceiveSessionState {
  Map<String, dynamic> toDiagnosticMetadata() {
    return {
      'type': 'receive',
      'sessionId': sessionId,
      'senderDevice': sender.alias,
      'senderIp': sender.ip,
      'senderPort': sender.port,
      'senderFingerprint': sender.fingerprint,
      'senderDeviceModel': sender.deviceModel,
      'senderDeviceType': sender.deviceType.name,
      'fileCount': files.length,
      'totalSize': files.values.fold<int>(0, (sum, f) => sum + (f.file.size)),
      'status': status.name,
      'destinationDirectory': destinationDirectory,
      'saveToGallery': saveToGallery,
      'startTime': startTime != null ? DateTime.fromMillisecondsSinceEpoch(startTime!).toIso8601String() : null,
      'endTime': endTime != null ? DateTime.fromMillisecondsSinceEpoch(endTime!).toIso8601String() : null,
      'fileSummary': {
        'acceptedCount': files.values.where((f) => f.status != FileStatus.queued).length,
        'skippedCount': files.values.where((f) => f.status == FileStatus.skipped).length,
        'successCount': files.values.where((f) => f.status == FileStatus.finished).length,
        'errorCount': files.values.where((f) => f.status == FileStatus.failed).length,
        'queuedCount': files.values.where((f) => f.status == FileStatus.queued).length,
        'sendingCount': files.values.where((f) => f.status == FileStatus.sending).length,
      },
    };
  }
}
