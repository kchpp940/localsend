import 'package:common/model/device.dart';
import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/model/state/send/send_queue_task_status.dart';

class SendQueueTaskFile {
  final String fileId;
  final String fileName;
  final int fileSize;
  final bool success;
  final String? errorMessage;
  final int? transferredBytes;

  const SendQueueTaskFile({
    required this.fileId,
    required this.fileName,
    required this.fileSize,
    required this.success,
    this.errorMessage,
    this.transferredBytes,
  });
}

class SendQueueTask {
  final String taskId;
  final Device target;
  final List<CrossFile> files;
  final SendQueueTaskStatus status;
  final String? sessionId;
  final int? startTime;
  final int? endTime;
  final String? errorMessage;
  final int createdAt;
  final int? finalTotalBytes;
  final int? finalTransferredBytes;
  final int? finalSuccessCount;
  final int? finalFailedCount;
  final List<SendQueueTaskFile>? finalFileResults;

  SendQueueTask({
    required this.taskId,
    required this.target,
    required this.files,
    required this.status,
    this.sessionId,
    this.startTime,
    this.endTime,
    this.errorMessage,
    required this.createdAt,
    this.finalTotalBytes,
    this.finalTransferredBytes,
    this.finalSuccessCount,
    this.finalFailedCount,
    this.finalFileResults,
  });

  SendQueueTask copyWith({
    String? taskId,
    Device? target,
    List<CrossFile>? files,
    SendQueueTaskStatus? status,
    String? sessionId,
    int? startTime,
    int? endTime,
    String? errorMessage,
    int? createdAt,
    int? finalTotalBytes,
    int? finalTransferredBytes,
    int? finalSuccessCount,
    int? finalFailedCount,
    List<SendQueueTaskFile>? finalFileResults,
  }) {
    return SendQueueTask(
      taskId: taskId ?? this.taskId,
      target: target ?? this.target,
      files: files ?? this.files,
      status: status ?? this.status,
      sessionId: sessionId ?? this.sessionId,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      errorMessage: errorMessage ?? this.errorMessage,
      createdAt: createdAt ?? this.createdAt,
      finalTotalBytes: finalTotalBytes ?? this.finalTotalBytes,
      finalTransferredBytes: finalTransferredBytes ?? this.finalTransferredBytes,
      finalSuccessCount: finalSuccessCount ?? this.finalSuccessCount,
      finalFailedCount: finalFailedCount ?? this.finalFailedCount,
      finalFileResults: finalFileResults ?? this.finalFileResults,
    );
  }

  int get totalBytes => files.fold(0, (sum, file) => sum + file.size);

  double? get finalProgress {
    if (finalTotalBytes == null || finalTotalBytes == 0) {
      return null;
    }
    if (finalTransferredBytes == null) {
      return null;
    }
    return finalTransferredBytes! / finalTotalBytes!;
  }
}
