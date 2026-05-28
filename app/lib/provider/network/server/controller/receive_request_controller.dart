import 'dart:async';

import 'package:common/model/device.dart';
import 'package:common/model/dto/file_dto.dart';
import 'package:common/model/session_status.dart';
import 'package:localsend_app/model/state/server/receive_request_state.dart';
import 'package:localsend_app/model/state/server/receive_session_state.dart';
import 'package:localsend_app/model/state/server/receiving_file.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:localsend_app/util/native/tray_helper.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:window_manager/window_manager.dart';

enum ReceiveRequestType {
  http,
  webrtc,
}

class ReceiveRequestController extends ReduxNotifier<ReceiveRequestState?> {
  final String sessionId;
  final ReceiveRequestType type;
  final Completer<Map<String, String>?> _responseCompleter;
  final ReceiveRequestState _initialState;

  bool get isHttp => type == ReceiveRequestType.http;
  bool get isWebRtc => type == ReceiveRequestType.webrtc;

  ReceiveRequestController({
    required this.sessionId,
    required this.type,
    required ReceiveRequestState initialState,
  })  : _responseCompleter = Completer<Map<String, String>?>(),
        _initialState = initialState;

  @override
  ReceiveRequestState? init() => _initialState;

  Future<Map<String, String>?> waitForDecision() {
    return _responseCompleter.future;
  }

  void completeWithDecision(Map<String, String>? decision) {
    if (!_responseCompleter.isCompleted) {
      _responseCompleter.complete(decision);
    }
  }
}

class InitializeReceiveRequestAction extends ReduxAction<ReceiveRequestController, ReceiveRequestState?> {
  @override
  ReceiveRequestState? reduce() {
    return state;
  }

  @override
  Future<void> after() async {
    if (checkPlatformHasTray() &&
        (await windowManager.isMinimized() || !(await windowManager.isVisible()) || !(await windowManager.isFocused())) {
      await showFromTray();
    }
  }
}

class AcceptReceiveRequestAction extends ReduxAction<ReceiveRequestController, ReceiveRequestState?> {
  final Map<String, String>? selectedFiles;

  AcceptReceiveRequestAction({this.selectedFiles});

  @override
  ReceiveRequestState? reduce() {
    if (state == null) return null;

    notifier.completeWithDecision(selectedFiles);

    return state!.copyWith(
      decision: ReceiveRequestDecision.accepted,
      selectedFiles: selectedFiles,
    );
  }
}

class DeclineReceiveRequestAction extends ReduxAction<ReceiveRequestController, ReceiveRequestState?> {
  @override
  ReceiveRequestState? reduce() {
    if (state == null) return null;

    notifier.completeWithDecision(null);

    return state!.copyWith(
      decision: ReceiveRequestDecision.declined,
    );
  }
}

class CloseReceiveRequestAction extends ReduxAction<ReceiveRequestController, ReceiveRequestState?> {
  @override
  ReceiveRequestState? reduce() {
    if (state == null) return null;

    notifier.completeWithDecision(null);

    return state!.copyWith(
      decision: ReceiveRequestDecision.closed,
    );
  }
}

class UpdateReceiveRequestStatusAction extends ReduxAction<ReceiveRequestController, ReceiveRequestState?> {
  final SessionStatus status;

  UpdateReceiveRequestStatusAction(this.status);

  @override
  ReceiveRequestState? reduce() {
    if (state == null) return null;
    return state!.copyWith(status: status);
  }
}

class SetDestinationDirectoryAction extends ReduxAction<ReceiveRequestController, ReceiveRequestState?> {
  final String directory;

  SetDestinationDirectoryAction(this.directory);

  @override
  ReceiveRequestState? reduce() {
    if (state == null) return null;
    return state!.copyWith(destinationDirectory: directory);
  }
}

class SetSaveToGalleryAction extends ReduxAction<ReceiveRequestController, ReceiveRequestState?> {
  final bool saveToGallery;

  SetSaveToGalleryAction(this.saveToGallery);

  @override
  ReceiveRequestState? reduce() {
    if (state == null) return null;
    return state!.copyWith(saveToGallery: saveToGallery);
  }
}

ReduxProvider<ReceiveRequestController, ReceiveRequestState?> createHttpReceiveRequestProvider({
  required String sessionId,
  required SessionStatus status,
  required Device sender,
  required bool showSenderInfo,
  required List<FileDto> files,
  required String? message,
  required String destinationDirectory,
  required bool saveToGallery,
  required bool containsDirectories,
}) {
  return ReduxProvider<ReceiveRequestController, ReceiveRequestState?>((ref) {
    return ReceiveRequestController(
      sessionId: sessionId,
      type: ReceiveRequestType.http,
      initialState: ReceiveRequestState(
        sessionId: sessionId,
        status: status,
        sender: sender,
        showSenderInfo: showSenderInfo,
        files: files,
        message: message,
        destinationDirectory: destinationDirectory,
        saveToGallery: saveToGallery,
        containsDirectories: containsDirectories,
      ),
    );
  });
}

ReduxProvider<ReceiveRequestController, ReceiveRequestState?> createWebRtcReceiveRequestProvider({
  required String sessionId,
  required SessionStatus status,
  required Device sender,
  required bool showSenderInfo,
  required List<FileDto> files,
  required String? message,
}) {
  return ReduxProvider<ReceiveRequestController, ReceiveRequestState?>((ref) {
    return ReceiveRequestController(
      sessionId: sessionId,
      type: ReceiveRequestType.webrtc,
      initialState: ReceiveRequestState(
        sessionId: sessionId,
        status: status,
        sender: sender,
        showSenderInfo: showSenderInfo,
        files: files,
        message: message,
        destinationDirectory: '',
        saveToGallery: false,
        containsDirectories: files.any((f) => f.fileName.contains('/')),
      ),
    );
  });
}
