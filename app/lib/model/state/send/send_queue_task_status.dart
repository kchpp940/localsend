enum SendQueueTaskStatus {
  queued,
  running,
  paused,
  failed,
  completed,
  canceled,
}

extension SendQueueTaskStatusExtension on SendQueueTaskStatus {
  bool get isActive => this == SendQueueTaskStatus.queued || this == SendQueueTaskStatus.running || this == SendQueueTaskStatus.paused;
  bool get isFinished => this == SendQueueTaskStatus.completed || this == SendQueueTaskStatus.failed || this == SendQueueTaskStatus.canceled;
  bool get canPause => this == SendQueueTaskStatus.running;
  bool get canResume => this == SendQueueTaskStatus.paused;
  bool get canCancel => this == SendQueueTaskStatus.queued || this == SendQueueTaskStatus.running || this == SendQueueTaskStatus.paused;
  bool get canRetry => this == SendQueueTaskStatus.failed || this == SendQueueTaskStatus.canceled;
}
