import 'package:localsend_app/model/state/send/send_queue_task.dart';
import 'package:localsend_app/model/state/send/send_queue_task_status.dart';

class SendQueueState {
  final List<SendQueueTask> tasks;
  final bool autoCleanup;
  final Duration cleanupDelay;

  const SendQueueState({
    required this.tasks,
    this.autoCleanup = true,
    this.cleanupDelay = const Duration(seconds: 10),
  });

  SendQueueState copyWith({
    List<SendQueueTask>? tasks,
    bool? autoCleanup,
    Duration? cleanupDelay,
  }) {
    return SendQueueState(
      tasks: tasks ?? this.tasks,
      autoCleanup: autoCleanup ?? this.autoCleanup,
      cleanupDelay: cleanupDelay ?? this.cleanupDelay,
    );
  }

  SendQueueTask? getTaskById(String taskId) {
    try {
      return tasks.firstWhere((t) => t.taskId == taskId);
    } catch (_) {
      return null;
    }
  }

  List<SendQueueTask> getTasksByDevice(String deviceFingerprint) {
    return tasks.where((t) => t.target.fingerprint == deviceFingerprint).toList();
  }

  List<SendQueueTask> get activeTasks => tasks.where((t) => t.status.isActive).toList();
  List<SendQueueTask> get finishedTasks => tasks.where((t) => t.status.isFinished).toList();
  List<SendQueueTask> get queuedTasks => tasks.where((t) => t.status == SendQueueTaskStatus.queued).toList();
  List<SendQueueTask> get runningTasks => tasks.where((t) => t.status == SendQueueTaskStatus.running).toList();
}
