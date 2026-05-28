import 'package:collection/collection.dart';
import 'package:common/model/device.dart';
import 'package:common/model/file_status.dart';
import 'package:common/model/session_status.dart';
import 'package:localsend_app/model/state/send/send_session_state.dart';
import 'package:localsend_app/model/state/send/sending_file.dart';
import 'package:localsend_app/provider/network/send_provider.dart';
import 'package:localsend_app/provider/progress_provider.dart';
import 'package:localsend_app/util/file_speed_helper.dart';
import 'package:refena_flutter/refena_flutter.dart';

final sendProgressVmProvider = ViewProvider((ref) {
  final sendSessions = ref.watch(sendProvider);
  final progressNotifier = ref.watch(progressProvider);

  return SendProgressVm(
    sendSessions: sendSessions,
    progressNotifier: progressNotifier,
  );
});

class SendProgressVm {
  final Map<String, SendSessionState> sendSessions;
  final ProgressNotifier progressNotifier;

  const SendProgressVm({
    required this.sendSessions,
    required this.progressNotifier,
  });

  SendProgressData? getProgressData(String sessionId) {
    final session = sendSessions[sessionId];
    if (session == null) {
      return null;
    }
    return _computeProgressData(session);
  }

  SendProgressData? getProgressDataByDeviceIp(String deviceIp) {
    final session = sendSessions.values.firstWhereOrNull((s) => s.target.ip == deviceIp);
    if (session == null) {
      return null;
    }
    return _computeProgressData(session);
  }

  double getFileProgress(String sessionId, String fileId) {
    return progressNotifier.getProgress(sessionId: sessionId, fileId: fileId);
  }

  List<SendProgressData> getAllProgressData() {
    return sendSessions.values
        .map((session) => _computeProgressData(session))
        .toList();
  }

  SendProgressData _computeProgressData(SendSessionState session) {
    final sessionId = session.sessionId;
    final selectedFiles = session.files.values.where((f) => f.token != null);
    final totalBytes = selectedFiles.fold<int>(0, (prev, curr) => prev + curr.file.size);
    final currBytes = selectedFiles.fold<int>(
      0,
      (prev, curr) => prev + ((progressNotifier.getProgress(sessionId: sessionId, fileId: curr.file.id) * curr.file.size).round()),
    );

    final progress = totalBytes == 0 ? 0.0 : currBytes / totalBytes;
    final fileStatusMap = session.files.map((k, f) => MapEntry(k, f.status));
    final finishedCount = fileStatusMap.values.where((s) => s == FileStatus.finished).length;
    final failedCount = fileStatusMap.values.where((s) => s == FileStatus.failed).length;
    final selectedFileCount = selectedFiles.length;

    final startTime = session.startTime;
    final endTime = session.endTime;
    final int? speedInBytes;
    final String? remainingTime;

    if (startTime != null && currBytes >= 500 * 1024) {
      speedInBytes = getFileSpeed(
        start: startTime,
        end: endTime ?? DateTime.now().millisecondsSinceEpoch,
        bytes: currBytes,
      );
      remainingTime = getRemainingTime(
        bytesPerSeconds: speedInBytes,
        remainingBytes: totalBytes - currBytes,
      );
    } else {
      speedInBytes = null;
      remainingTime = null;
    }

    final isFinished = fileStatusMap.values.isFinishedOrSkipped;
    final hasError = failedCount > 0;

    return SendProgressData(
      sessionId: sessionId,
      sessionStatus: session.status,
      targetDevice: session.target,
      files: session.files,
      totalBytes: totalBytes,
      currBytes: currBytes,
      progress: progress,
      finishedCount: finishedCount,
      failedCount: failedCount,
      selectedFileCount: selectedFileCount,
      speedInBytes: speedInBytes,
      remainingTime: remainingTime,
      isFinished: isFinished,
      hasError: hasError,
      errorMessage: session.errorMessage,
      startTime: startTime,
      endTime: endTime,
    );
  }
}

class SendProgressData {
  final String sessionId;
  final SessionStatus sessionStatus;
  final Device targetDevice;
  final Map<String, SendingFile> files;
  final int totalBytes;
  final int currBytes;
  final double progress;
  final int finishedCount;
  final int failedCount;
  final int selectedFileCount;
  final int? speedInBytes;
  final String? remainingTime;
  final bool isFinished;
  final bool hasError;
  final String? errorMessage;
  final int? startTime;
  final int? endTime;

  const SendProgressData({
    required this.sessionId,
    required this.sessionStatus,
    required this.targetDevice,
    required this.files,
    required this.totalBytes,
    required this.currBytes,
    required this.progress,
    required this.finishedCount,
    required this.failedCount,
    required this.selectedFileCount,
    required this.speedInBytes,
    required this.remainingTime,
    required this.isFinished,
    required this.hasError,
    required this.errorMessage,
    required this.startTime,
    required this.endTime,
  });

  Map<String, FileStatus> get fileStatusMap {
    return files.map((k, f) => MapEntry(k, f.status));
  }

  FileStatus getFileStatus(String fileId) {
    return files[fileId]?.status ?? FileStatus.queue;
  }

  String? getFileErrorMessage(String fileId) {
    return files[fileId]?.errorMessage;
  }
}
