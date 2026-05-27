import 'dart:async';

import 'package:common/model/device.dart';
import 'package:common/model/session_status.dart';
import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/model/file_status.dart';
import 'package:localsend_app/model/state/send/send_queue_state.dart';
import 'package:localsend_app/model/state/send/send_queue_task.dart';
import 'package:localsend_app/model/state/send/send_queue_task_status.dart';
import 'package:localsend_app/provider/network/send_provider.dart';
import 'package:localsend_app/provider/progress_provider.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:localsend_app/util/native/tray_helper.dart';
import 'package:logging/logging.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:uuid/uuid.dart';

const _uuid = Uuid();
final _logger = Logger('SendQueue');

final sendQueueProvider = NotifierProvider<SendQueueNotifier, SendQueueState>((ref) {
  return SendQueueNotifier();
});

class SendQueueNotifier extends Notifier<SendQueueState> {
  final Map<String, Timer> _cleanupTimers = {};
  final Map<String, Completer<void>> _pauseCompleters = {};
  final Map<String, String> _sessionIdToTaskId = {};
  final Map<String, SessionStatus> _lastSessionStatus = {};
  final Set<String> _monitoredSessionIds = {};
  bool _listenerRegistered = false;

  @override
  SendQueueState init() {
    return const SendQueueState(tasks: []);
  }

  void _ensureListener() {
    if (_listenerRegistered) {
      return;
    }
    _listenerRegistered = true;

    Future.microtask(() {
      ref.stream(sendProvider).listen((sessions) {
        _syncSessionStates(sessions);
      });
    });
  }

  void _monitorSession(String sessionId, String taskId) {
    _sessionIdToTaskId[sessionId] = taskId;
    _monitoredSessionIds.add(sessionId);
  }

  void _syncSessionStates(Map<String, SendSessionState> sessions) {
    if (state.tasks.isEmpty || _monitoredSessionIds.isEmpty) {
      return;
    }

    bool changed = false;
    final updatedTasks = List<SendQueueTask>.from(state.tasks);

    for (final sessionId in _monitoredSessionIds) {
      final taskId = _sessionIdToTaskId[sessionId];
      if (taskId == null) {
        continue;
      }

      final taskIndex = updatedTasks.indexWhere((t) => t.taskId == taskId);
      if (taskIndex == -1) {
        continue;
      }

      final task = updatedTasks[taskIndex];
      final session = sessions[sessionId];
      if (session == null) {
        continue;
      }

      final lastStatus = _lastSessionStatus[taskId];
      if (lastStatus == session.status) {
        continue;
      }

      _lastSessionStatus[taskId] = session.status;

      final newStatus = _mapSessionStatusToTaskStatus(session.status);
      if (newStatus != null && task.status != newStatus) {
        if (_isFinalStatus(newStatus)) {
          final archiveData = _archiveSessionData(sessionId, session);
          updatedTasks[taskIndex] = task.copyWith(
            status: newStatus,
            endTime: DateTime.now().millisecondsSinceEpoch,
            errorMessage: session.errorMessage,
            finalTotalBytes: archiveData.totalBytes,
            finalTransferredBytes: archiveData.transferredBytes,
            finalSuccessCount: archiveData.successCount,
            finalFailedCount: archiveData.failedCount,
            finalFileResults: archiveData.fileResults,
          );
        } else {
          updatedTasks[taskIndex] = task.copyWith(
            status: newStatus,
            errorMessage: session.errorMessage,
          );
        }
        changed = true;

        if (_isFinalStatus(newStatus)) {
          _monitoredSessionIds.remove(sessionId);
          _finalizeTaskInternal(taskId);
        }
      }
    }

    if (changed) {
      state = state.copyWith(tasks: updatedTasks);
      _updateTrayMenu();
    }
  }

  _ArchiveData _archiveSessionData(String sessionId, SendSessionState session) {
    final progressNotifier = ref.read(progressProvider);
    final fileIds = progressNotifier.getFileIds(sessionId);

    int totalBytes = 0;
    int transferredBytes = 0;
    int successCount = 0;
    int failedCount = 0;
    final List<SendQueueTaskFile> fileResults = [];

    for (final file in session.files.values) {
      totalBytes += file.file.size;

      final progress = progressNotifier.getProgress(sessionId: sessionId, fileId: file.file.id);
      final fileTransferred = (progress * file.file.size).round();
      transferredBytes += fileTransferred;

      final isSuccess = file.status == FileStatus.finished;
      if (isSuccess) {
        successCount++;
      } else if (file.status == FileStatus.failed) {
        failedCount++;
      }

      fileResults.add(SendQueueTaskFile(
        fileId: file.file.id,
        fileName: file.file.fileName,
        fileSize: file.file.size,
        success: isSuccess,
        errorMessage: file.errorMessage,
        transferredBytes: fileTransferred,
      ));
    }

    return _ArchiveData(
      totalBytes: totalBytes,
      transferredBytes: transferredBytes,
      successCount: successCount,
      failedCount: failedCount,
      fileResults: fileResults,
    );
  }

  SendQueueTaskStatus? _mapSessionStatusToTaskStatus(SessionStatus status) {
    switch (status) {
      case SessionStatus.waiting:
        return SendQueueTaskStatus.running;
      case SessionStatus.sending:
        return SendQueueTaskStatus.running;
      case SessionStatus.finished:
        return SendQueueTaskStatus.completed;
      case SessionStatus.finishedWithErrors:
        return SendQueueTaskStatus.failed;
      case SessionStatus.canceledBySender:
        return SendQueueTaskStatus.canceled;
      case SessionStatus.canceledByReceiver:
        return SendQueueTaskStatus.canceled;
      case SessionStatus.declined:
        return SendQueueTaskStatus.failed;
      case SessionStatus.recipientBusy:
        return SendQueueTaskStatus.failed;
      case SessionStatus.tooManyAttempts:
        return SendQueueTaskStatus.failed;
    }
  }

  bool _isFinalStatus(SendQueueTaskStatus status) {
    return status == SendQueueTaskStatus.completed ||
        status == SendQueueTaskStatus.failed ||
        status == SendQueueTaskStatus.canceled;
  }

  void _updateTrayMenu() {
    if (checkPlatformHasTray()) {
      updateTrayMenuWithQueueStatus();
    }
  }

  String addToQueue({
    required Device target,
    required List<CrossFile> files,
  }) {
    _ensureListener();

    final taskId = _uuid.v4();
    final task = SendQueueTask(
      taskId: taskId,
      target: target,
      files: files,
      status: SendQueueTaskStatus.queued,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );

    state = state.copyWith(tasks: [...state.tasks, task]);
    _logger.info('Added task $taskId to queue for device ${target.alias}');

    _updateTrayMenu();
    _tryStartNextTask(target.fingerprint);

    return taskId;
  }

  void _tryStartNextTask(String deviceFingerprint) {
    final deviceTasks = state.getTasksByDevice(deviceFingerprint);
    final runningTasks = deviceTasks.where((t) => t.status == SendQueueTaskStatus.running);
    if (runningTasks.isNotEmpty) {
      return;
    }

    final nextTask = deviceTasks.firstWhere(
      (t) => t.status == SendQueueTaskStatus.queued,
      orElse: () => null,
    );

    if (nextTask != null) {
      _startTask(nextTask.taskId);
    }
  }

  Future<void> _startTask(String taskId) async {
    final task = state.getTaskById(taskId);
    if (task == null || task.status != SendQueueTaskStatus.queued) {
      return;
    }

    _logger.info('Starting task $taskId');

    state = state.copyWith(
      tasks: state.tasks.map((t) {
        if (t.taskId == taskId) {
          return t.copyWith(
            status: SendQueueTaskStatus.running,
            startTime: DateTime.now().millisecondsSinceEpoch,
          );
        }
        return t;
      }).toList(),
    );

    _updateTrayMenu();

    try {
      final sessionId = await ref.notifier(sendProvider).startSessionFromQueue(
        target: task.target,
        files: task.files,
        taskId: taskId,
      );

      _monitorSession(sessionId, taskId);

      state = state.copyWith(
        tasks: state.tasks.map((t) {
          if (t.taskId == taskId) {
            return t.copyWith(sessionId: sessionId);
          }
          return t;
        }).toList(),
      );
    } catch (e) {
      _logger.warning('Error starting task $taskId: $e');
      _markTaskFailedInternal(taskId, e.toString());
    }
  }

  void _markTaskCompletedInternal(String taskId) {
    state = state.copyWith(
      tasks: state.tasks.map((t) {
        if (t.taskId == taskId) {
          return t.copyWith(
            status: SendQueueTaskStatus.completed,
            endTime: DateTime.now().millisecondsSinceEpoch,
          );
        }
        return t;
      }).toList(),
    );
    _logger.info('Task $taskId completed successfully');
  }

  void _markTaskFailedInternal(String taskId, String? errorMessage) {
    state = state.copyWith(
      tasks: state.tasks.map((t) {
        if (t.taskId == taskId) {
          return t.copyWith(
            status: SendQueueTaskStatus.failed,
            endTime: DateTime.now().millisecondsSinceEpoch,
            errorMessage: errorMessage,
          );
        }
        return t;
      }).toList(),
    );
    _logger.warning('Task $taskId failed: $errorMessage');
  }

  void _finalizeTaskInternal(String taskId) {
    final task = state.getTaskById(taskId);
    if (task == null) {
      return;
    }

    _tryStartNextTask(task.target.fingerprint);

    if (state.autoCleanup) {
      _scheduleCleanup(taskId);
    }
  }

  void _scheduleCleanup(String taskId) {
    _cleanupTimers[taskId]?.cancel();
    _cleanupTimers[taskId] = Timer(state.cleanupDelay, () {
      removeTask(taskId);
    });
  }

  void pauseTask(String taskId) {
    final task = state.getTaskById(taskId);
    if (task == null || !task.status.canPause) {
      return;
    }

    _logger.info('Pausing task $taskId');

    state = state.copyWith(
      tasks: state.tasks.map((t) {
        if (t.taskId == taskId) {
          return t.copyWith(status: SendQueueTaskStatus.paused);
        }
        return t;
      }).toList(),
    );

    _updateTrayMenu();

    if (task.sessionId != null) {
      _logger.info('Pausing session ${task.sessionId} for task $taskId');
      ref.notifier(sendProvider).pauseSession(task.sessionId!);
    }

    _pauseCompleters.remove(taskId);
  }

  void resumeTask(String taskId) {
    final task = state.getTaskById(taskId);
    if (task == null || !task.status.canResume) {
      return;
    }

    _logger.info('Resuming task $taskId');

    state = state.copyWith(
      tasks: state.tasks.map((t) {
        if (t.taskId == taskId) {
          return t.copyWith(status: SendQueueTaskStatus.running);
        }
        return t;
      }).toList(),
    );

    _updateTrayMenu();

    if (task.sessionId != null) {
      _logger.info('Resuming session ${task.sessionId} for task $taskId');
      ref.notifier(sendProvider).resumeSession(task.sessionId!);
    }

    _pauseCompleters.remove(taskId)?.complete();
  }

  void cancelTask(String taskId) {
    final task = state.getTaskById(taskId);
    if (task == null || !task.status.canCancel) {
      return;
    }

    _logger.info('Canceling task $taskId');

    if (task.sessionId != null) {
      _logger.info('Canceling session ${task.sessionId} for task $taskId');
      ref.notifier(sendProvider).cancelSession(task.sessionId!);
    }

    state = state.copyWith(
      tasks: state.tasks.map((t) {
        if (t.taskId == taskId) {
          return t.copyWith(
            status: SendQueueTaskStatus.canceled,
            endTime: DateTime.now().millisecondsSinceEpoch,
          );
        }
        return t;
      }).toList(),
    );

    _updateTrayMenu();
    _pauseCompleters.remove(taskId)?.complete();
    _tryStartNextTask(task.target.fingerprint);
  }

  void retryTask(String taskId) {
    final task = state.getTaskById(taskId);
    if (task == null || !task.status.canRetry) {
      return;
    }

    _logger.info('Retrying task $taskId');

    _cleanupTimers.remove(taskId)?.cancel();

    if (task.sessionId != null) {
      _monitoredSessionIds.remove(task.sessionId);
      _sessionIdToTaskId.remove(task.sessionId);
      ref.notifier(sendProvider).closeSession(task.sessionId!);
    }

    state = state.copyWith(
      tasks: state.tasks.map((t) {
        if (t.taskId == taskId) {
          return t.copyWith(
            status: SendQueueTaskStatus.queued,
            sessionId: null,
            startTime: null,
            endTime: null,
            errorMessage: null,
            finalTotalBytes: null,
            finalTransferredBytes: null,
            finalSuccessCount: null,
            finalFailedCount: null,
            finalFileResults: null,
          );
        }
        return t;
      }).toList(),
    );

    _lastSessionStatus.remove(taskId);
    _updateTrayMenu();
    _tryStartNextTask(task.target.fingerprint);
  }

  void removeTask(String taskId) {
    _logger.info('Removing task $taskId from queue');

    _cleanupTimers.remove(taskId)?.cancel();
    _pauseCompleters.remove(taskId)?.complete();

    final task = state.getTaskById(taskId);
    if (task?.sessionId != null) {
      _monitoredSessionIds.remove(task!.sessionId);
      _sessionIdToTaskId.remove(task.sessionId);
      ref.notifier(sendProvider).closeSession(task.sessionId!);
    }

    _lastSessionStatus.remove(taskId);

    state = state.copyWith(
      tasks: state.tasks.where((t) => t.taskId != taskId).toList(),
    );

    _updateTrayMenu();
  }

  void clearFinishedTasks() {
    _logger.info('Clearing all finished tasks');

    for (final task in state.finishedTasks) {
      _cleanupTimers.remove(task.taskId)?.cancel();
      if (task.sessionId != null) {
        _monitoredSessionIds.remove(task.sessionId);
        _sessionIdToTaskId.remove(task.sessionId);
        ref.notifier(sendProvider).closeSession(task.sessionId!);
      }
      _lastSessionStatus.remove(task.taskId);
    }

    state = state.copyWith(
      tasks: state.tasks.where((t) => t.status.isActive).toList(),
    );

    _updateTrayMenu();
  }

  void pauseAllTasks() {
    for (final task in state.runningTasks) {
      pauseTask(task.taskId);
    }
  }

  void resumeAllTasks() {
    for (final task in state.tasks.where((t) => t.status == SendQueueTaskStatus.paused)) {
      resumeTask(task.taskId);
    }
  }

  void cancelAllTasks() {
    for (final task in state.activeTasks) {
      cancelTask(task.taskId);
    }
  }

  void setAutoCleanup(bool enabled) {
    state = state.copyWith(autoCleanup: enabled);
  }
}

class _ArchiveData {
  final int totalBytes;
  final int transferredBytes;
  final int successCount;
  final int failedCount;
  final List<SendQueueTaskFile> fileResults;

  _ArchiveData({
    required this.totalBytes,
    required this.transferredBytes,
    required this.successCount,
    required this.failedCount,
    required this.fileResults,
  });
}
