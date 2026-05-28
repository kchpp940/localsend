import 'package:common/model/session_status.dart';
import 'package:flutter/material.dart';
import 'package:localsend_app/provider/view_model/send_progress_vm.dart';
import 'package:localsend_app/util/native/taskbar_helper.dart';
import 'package:refena_flutter/refena_flutter.dart';

class TaskbarProgressWatcher extends StatefulWidget {
  final String? sessionId;
  final Widget child;

  const TaskbarProgressWatcher({
    required this.child,
    this.sessionId,
    super.key,
  });

  @override
  State<TaskbarProgressWatcher> createState() => _TaskbarProgressWatcherState();
}

class _TaskbarProgressWatcherState extends State<TaskbarProgressWatcher> with Refena {
  SessionStatus? _lastStatus;

  @override
  void dispose() {
    _clearProgress();
    super.dispose();
  }

  Future<void> _clearProgress() async {
    try {
      await TaskbarHelper.clearProgressBar();
    } catch (_) {}
  }

  Future<void> _updateTaskbarFromVm(SendProgressVm vm) async {
    if (widget.sessionId == null) {
      return;
    }

    final progressData = vm.getProgressData(widget.sessionId!);
    if (progressData == null) {
      return;
    }

    final status = progressData.sessionStatus;
    final currBytes = progressData.currBytes;
    final totalBytes = progressData.totalBytes;

    if (status == SessionStatus.sending) {
      try {
        await TaskbarHelper.setProgressBar(currBytes, totalBytes);
      } catch (_) {}
    } else if (status != _lastStatus) {
      _lastStatus = status;
      try {
        await TaskbarHelper.visualizeStatus(status);
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.sessionId != null) {
      ref.watch(
        sendProgressVmProvider,
        listener: (prev, next) {
          _updateTaskbarFromVm(next);
        },
      );
    }

    return widget.child;
  }
}
