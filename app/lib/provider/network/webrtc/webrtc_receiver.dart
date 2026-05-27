import 'package:common/model/dto/file_dto.dart' as dart_model;
import 'package:common/model/session_status.dart';
import 'package:common/model/stored_security_context.dart';
import 'package:dart_mappable/dart_mappable.dart';
import 'package:localsend_app/model/persistence/favorite_device.dart';
import 'package:localsend_app/model/state/server/receive_request.dart';
import 'package:localsend_app/model/state/settings_state.dart';
import 'package:localsend_app/pages/progress_page.dart';
import 'package:localsend_app/pages/receive_page.dart';
import 'package:localsend_app/provider/network/receive_request_provider.dart';
import 'package:localsend_app/provider/network/webrtc/signaling_provider.dart';
import 'package:localsend_app/provider/selection/selected_receiving_files_provider.dart';
import 'package:localsend_app/rust/api/model.dart';
import 'package:localsend_app/rust/api/webrtc.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';

part 'webrtc_receiver.mapper.dart';

@MappableClass()
class WebRTCReceiveState with WebRTCReceiveStateMappable {
  final LsSignalingConnection connection;
  final WsServerSdpMessage offer;
  final RTCStatus? status;
  final RtcReceiveController? controller;
  final List<dart_model.FileDto>? files;

  const WebRTCReceiveState({
    required this.connection,
    required this.offer,
    required this.status,
    required this.controller,
    required this.files,
  });
}

class WebRTCReceiveService extends ReduxNotifier<WebRTCReceiveState> {
  final String _signalingServer;
  final List<String> _stunServers;
  final LsSignalingConnection _connection;
  final WsServerSdpMessage _offer;
  final StoredSecurityContext _key;
  final SettingsState _settings;
  final List<FavoriteDevice> _favorites;

  WebRTCReceiveService({
    required String signalingServer,
    required List<String> stunServers,
    required LsSignalingConnection connection,
    required WsServerSdpMessage offer,
    required SettingsState settings,
    required List<FavoriteDevice> favorites,
    required StoredSecurityContext key,
  })  : _signalingServer = signalingServer,
        _stunServers = stunServers,
        _connection = connection,
        _offer = offer,
        _settings = settings,
        _favorites = favorites,
        _key = key;

  @override
  WebRTCReceiveState init() {
    return WebRTCReceiveState(
      connection: _connection,
      offer: _offer,
      status: null,
      controller: null,
      files: null,
    );
  }
}

class AcceptOfferAction extends AsyncReduxAction<WebRTCReceiveService, WebRTCReceiveState> {
  @override
  Future<WebRTCReceiveState> reduce() async {
    final controller = await state.connection.acceptOffer(
      stunServers: notifier._stunServers,
      offer: state.offer,
      privateKey: notifier._key.privateKey,
    );

    controller.listenStatus().listen((status) {
      dispatch(_SetStatusAction(status));
    });

    return state.copyWith(
      controller: controller,
    );
  }

  @override
  void after() {
    // ignore: discarded_futures
    dispatchAsync(_WaitForFilesAction());
  }
}

class _WaitForFilesAction extends AsyncReduxAction<WebRTCReceiveService, WebRTCReceiveState> {
  @override
  Future<WebRTCReceiveState> reduce() async {
    final controller = state.controller;
    if (controller == null) {
      return state;
    }

    final files = await controller.listenFiles();
    final convertedFiles = files.map((e) => e.toFileDto()).toList();

    return state.copyWith(
      files: convertedFiles,
    );
  }

  @override
  void after() {
    if (state.files == null) {
      return;
    }

    final files = state.files!;
    final sender = state.offer.peer.toDevice(notifier._signalingServer);
    final message = files.length == 1 && files[0].fileType.startsWith('text/') ? files[0].preview : null;

    // Create a unified ReceiveRequest for this WebRTC transfer.
    // The requestId is the WebRTC session id.
    final receiveRequest = ReceiveRequest(
      requestId: state.offer.sessionId,
      source: ReceiveRequestSource.webrtc,
      sender: sender,
      senderAlias: sender.alias,
      files: files,
      message: message,
      onAccept: (selection) async {
        // TODO: Implement WebRTC accept flow
        // This should trigger the file reception through the WebRTC controller.
        // For now, just log and clear.
        print('WebRTC accept with selection: $selection');
        // ignore: discarded_futures
        state.controller?.acceptFiles(
          fileIds: selection.keys.toList(),
        );

        // Close the receive page and open the progress page
        if (Routerino.context.mounted) {
          await Routerino.context.pushAndRemoveUntilImmediately(
            removeUntil: ReceivePage,
            builder: () => ProgressPage(
              showAppBar: false,
              closeSessionOnClose: true,
              sessionId: state.offer.sessionId,
            ),
          );
        }
      },
      onDecline: () async {
        // TODO: Implement WebRTC decline flow
        print('WebRTC decline');
        await state.controller?.close();
      },
      onClose: () async {
        await state.controller?.close();
      },
    );

    // Register the request so both the notification and receive page use it
    global.notifier(receiveRequestProvider).registerRequest(receiveRequest);

    final receiveProvider = ViewProvider((ref) {
      final request = ref.watch(receiveRequestProvider);
      return ReceivePageVm(
        status: switch (state.status) {
          null => SessionStatus.waiting,
          RTCStatus_SdpExchanged() => SessionStatus.waiting,
          RTCStatus_Connected() => SessionStatus.waiting,
          RTCStatus_PinRequired() => SessionStatus.waiting,
          RTCStatus_TooManyAttempts() => SessionStatus.tooManyAttempts,
          RTCStatus_Declined() => SessionStatus.declined,
          RTCStatus_Sending() => SessionStatus.sending,
          RTCStatus_Finished() => SessionStatus.finished,
          RTCStatus_Error() => SessionStatus.finishedWithErrors,
        },
        sender: request?.sender ?? sender,
        showSenderInfo: true,
        files: request?.files ?? files,
        message: request?.message,
        onAccept: () async {
          final currentRequest = ref.read(receiveRequestProvider);
          if (currentRequest == null) {
            return;
          }

          if (message != null) {
            // accept nothing (message-only transfer)
            await ref.notifier(receiveRequestProvider).acceptRequest({});
            return;
          }

          final selectedFiles = ref.read(selectedReceivingFilesProvider);
          await ref.notifier(receiveRequestProvider).acceptRequest(selectedFiles);
        },
        onDecline: () async {
          await ref.notifier(receiveRequestProvider).declineRequest();
        },
        onClose: () async {
          final currentRequest = ref.read(receiveRequestProvider);
          await currentRequest?.onClose?.call();
        },
      );
    });

    // ignore: unawaited_futures, use_build_context_synchronously
    Routerino.context.push(() => ReceivePage(receiveProvider));
  }
}

class _SetStatusAction extends ReduxAction<WebRTCReceiveService, WebRTCReceiveState> {
  final RTCStatus status;

  _SetStatusAction(this.status);

  @override
  WebRTCReceiveState reduce() {
    return state.copyWith(
      status: status,
    );
  }
}

extension on FileDto {
  dart_model.FileDto toFileDto() {
    return dart_model.FileDto(
      id: id,
      fileName: fileName,
      size: size.toInt(),
      fileType: dart_model.decodeFromMime(fileType),
      hash: null,
      preview: preview,
      metadata: metadata?.toFileMetadata(),
    );
  }
}

extension on FileMetadata {
  dart_model.FileMetadata toFileMetadata() {
    return dart_model.FileMetadata(
      lastModified: DateTime.tryParse(modified ?? ''),
      lastAccessed: DateTime.tryParse(accessed ?? ''),
    );
  }
}
