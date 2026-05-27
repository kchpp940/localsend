import 'package:flutter/material.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/state/send/send_queue_state.dart';
import 'package:localsend_app/model/state/send/send_queue_task.dart';
import 'package:localsend_app/model/state/send/send_queue_task_status.dart';
import 'package:localsend_app/pages/progress_page.dart';
import 'package:localsend_app/provider/network/send_queue_provider.dart';
import 'package:localsend_app/provider/progress_provider.dart';
import 'package:localsend_app/util/file_size_helper.dart';
import 'package:localsend_app/widget/custom_basic_appbar.dart';
import 'package:localsend_app/widget/file_thumbnail.dart';
import 'package:localsend_app/widget/responsive_list_view.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';

class SendQueuePage extends StatefulWidget {
  const SendQueuePage({super.key});

  @override
  State<SendQueuePage> createState() => _SendQueuePageState();
}

class _SendQueuePageState extends State<SendQueuePage> with Refena {
  @override
  Widget build(BuildContext context) {
    final queueState = ref.watch(sendQueueProvider);

    return Scaffold(
      appBar: basicLocalSendAppbar(t.sendQueuePage.title),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: ResponsiveListView.defaultMaxWidth),
            child: Column(
              children: [
                if (queueState.tasks.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.all(15),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton.icon(
                          onPressed: () {
                            ref.notifier(sendQueueProvider).clearFinishedTasks();
                          },
                          icon: const Icon(Icons.cleaning_services),
                          label: Text(t.sendQueuePage.clearFinished),
                        ),
                        const SizedBox(width: 10),
                        TextButton.icon(
                          onPressed: () {
                            ref.notifier(sendQueueProvider).cancelAllTasks();
                          },
                          icon: const Icon(Icons.cancel),
                          label: Text(t.sendQueuePage.cancelAll),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: queueState.tasks.isEmpty
                      ? Center(
                          child: Text(
                            t.sendQueuePage.empty,
                            style: const TextStyle(color: Colors.grey),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 15),
                          itemCount: queueState.tasks.length,
                          itemBuilder: (context, index) {
                            final task = queueState.tasks[index];
                            return _QueueTaskCard(task: task);
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QueueTaskCard extends StatelessWidget with Refena {
  final SendQueueTask task;

  const _QueueTaskCard({required this.task});

  @override
  Widget build(BuildContext context) {
    final progress = _getProgress(context);
    final hasDetails = task.finalFileResults != null && task.finalFileResults!.isNotEmpty;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: task.sessionId != null && (task.status == SendQueueTaskStatus.running || task.status == SendQueueTaskStatus.paused)
            ? () async {
                await context.push(
                  () => ProgressPage(
                    showAppBar: true,
                    closeSessionOnClose: false,
                    sessionId: task.sessionId!,
                    taskId: task.taskId,
                  ),
                );
              }
            : null,
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          task.target.alias,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          '${task.files.length} ${t.sendQueuePage.files} · ${task.totalBytes.asReadableFileSize}',
                          style: const TextStyle(color: Colors.grey, fontSize: 12),
                        ),
                        if (task.finalSuccessCount != null || task.finalFailedCount != null)
                          Text(
                            _getResultSummary(),
                            style: const TextStyle(color: Colors.grey, fontSize: 12),
                          ),
                      ],
                    ),
                  ),
                  _buildStatusChip(context),
                ],
              ),
              if (progress != null) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(9999),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 6,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  _getProgressText(progress),
                  style: const TextStyle(color: Colors.grey, fontSize: 11),
                ),
              ],
              if (task.errorMessage != null && task.errorMessage!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    task.errorMessage!,
                    style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12),
                  ),
                ),
              if (hasDetails) ...[
                const SizedBox(height: 10),
                ExpansionTile(
                  title: Text(
                    t.sendQueuePage.fileDetails,
                    style: const TextStyle(fontSize: 13),
                  ),
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(top: 5, bottom: 5),
                  children: task.finalFileResults!.map((file) => _FileResultRow(file: file)).toList(),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (task.status.canPause)
                    TextButton.icon(
                      onPressed: () {
                        ref.notifier(sendQueueProvider).pauseTask(task.taskId);
                      },
                      icon: const Icon(Icons.pause),
                      label: Text(t.general.pause),
                    ),
                  if (task.status.canResume)
                    TextButton.icon(
                      onPressed: () {
                        ref.notifier(sendQueueProvider).resumeTask(task.taskId);
                      },
                      icon: const Icon(Icons.play_arrow),
                      label: Text(t.general.resume),
                    ),
                  if (task.status.canRetry)
                    TextButton.icon(
                      onPressed: () {
                        ref.notifier(sendQueueProvider).retryTask(task.taskId);
                      },
                      icon: const Icon(Icons.refresh),
                      label: Text(t.general.retry),
                    ),
                  if (task.status.canCancel)
                    TextButton.icon(
                      onPressed: () {
                        ref.notifier(sendQueueProvider).cancelTask(task.taskId);
                      },
                      icon: const Icon(Icons.cancel),
                      label: Text(t.general.cancel),
                    ),
                  if (task.status.isFinished)
                    TextButton.icon(
                      onPressed: () {
                        ref.notifier(sendQueueProvider).removeTask(task.taskId);
                      },
                      icon: const Icon(Icons.delete),
                      label: Text(t.general.remove),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  double? _getProgress(BuildContext context) {
    if (task.finalProgress != null) {
      return task.finalProgress!;
    }

    if (task.sessionId != null && (task.status == SendQueueTaskStatus.running || task.status == SendQueueTaskStatus.paused)) {
      final progressNotifier = context.ref.read(progressProvider);
      final fileIds = progressNotifier.getFileIds(task.sessionId!);
      if (fileIds.isEmpty) {
        return null;
      }

      int totalBytes = 0;
      int transferredBytes = 0;
      for (final fileId in fileIds) {
        final file = task.files.firstWhere((f) => f.id == fileId, orElse: () => task.files.first);
        totalBytes += file.size;
        transferredBytes += (progressNotifier.getProgress(sessionId: task.sessionId!, fileId: fileId) * file.size).round();
      }

      if (totalBytes == 0) {
        return null;
      }
      return transferredBytes / totalBytes;
    }

    return null;
  }

  String _getProgressText(double progress) {
    int transferred;
    if (task.finalTransferredBytes != null) {
      transferred = task.finalTransferredBytes!;
    } else {
      transferred = (progress * task.totalBytes).round();
    }
    return '${transferred.asReadableFileSize} / ${task.totalBytes.asReadableFileSize}';
  }

  String _getResultSummary() {
    final parts = <String>[];
    if (task.finalSuccessCount != null && task.finalSuccessCount! > 0) {
      parts.add('${task.finalSuccessCount} ${t.sendQueuePage.success}');
    }
    if (task.finalFailedCount != null && task.finalFailedCount! > 0) {
      parts.add('${task.finalFailedCount} ${t.sendQueuePage.failed}');
    }
    return parts.join(' · ');
  }

  Widget _buildStatusChip(BuildContext context) {
    final (label, color, icon) = switch (task.status) {
      SendQueueTaskStatus.queued => (t.sendQueuePage.status.queued, Colors.blue, Icons.schedule),
      SendQueueTaskStatus.running => (t.sendQueuePage.status.running, Colors.green, Icons.send),
      SendQueueTaskStatus.paused => (t.sendQueuePage.status.paused, Colors.orange, Icons.pause),
      SendQueueTaskStatus.completed => (t.sendQueuePage.status.completed, Colors.green, Icons.check_circle),
      SendQueueTaskStatus.failed => (t.sendQueuePage.status.failed, Theme.of(context).colorScheme.error, Icons.error),
      SendQueueTaskStatus.canceled => (t.sendQueuePage.status.canceled, Colors.grey, Icons.cancel),
    };

    return Chip(
      avatar: Icon(icon, size: 16, color: color),
      label: Text(label, style: TextStyle(fontSize: 12, color: color)),
      backgroundColor: color.withOpacity(0.1),
      side: BorderSide(color: color.withOpacity(0.3)),
    );
  }
}

class _FileResultRow extends StatelessWidget {
  final SendQueueTaskFile file;

  const _FileResultRow({required this.file});

  @override
  Widget build(BuildContext context) {
    final color = file.success ? Colors.green : Theme.of(context).colorScheme.error;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
      child: Row(
        children: [
          Icon(
            file.success ? Icons.check_circle : Icons.error,
            size: 16,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  file.fileName,
                  style: TextStyle(color: color, fontSize: 12),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (file.errorMessage != null)
                  Text(
                    file.errorMessage!,
                    style: TextStyle(color: color, fontSize: 10),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          Text(
            '${file.fileSize.asReadableFileSize}',
            style: const TextStyle(color: Colors.grey, fontSize: 11),
          ),
        ],
      ),
    );
  }
}
