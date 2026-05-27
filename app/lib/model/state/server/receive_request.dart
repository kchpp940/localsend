import 'package:common/model/device.dart';
import 'package:common/model/dto/file_dto.dart';

enum ReceiveRequestSource {
  http,
  webrtc,
}

/// Unified model for a pending file/message receive request.
///
/// Both HTTP and WebRTC receive paths emit a [ReceiveRequest] with a unique
/// [requestId]. The notification, receive page, and tray recovery flow all
/// operate on this [requestId] and share the exact same state.
///
/// Accepting or declining the request triggers [onAccept] or [onDecline],
/// which are provided by the original transport layer (HTTP or WebRTC).
class ReceiveRequest {
  final String requestId;
  final ReceiveRequestSource source;
  final Device sender;
  final String senderAlias;
  final List<FileDto> files;
  final String? message;

  /// Called when the user accepts the request from any surface.
  ///
  /// The parameter is a map of fileId -> desired fileName (matching the
  /// semantics of the HTTP `/prepare-upload` response).
  final Future<void> Function(Map<String, String> selection) onAccept;

  /// Called when the user declines the request from any surface.
  final Future<void> Function() onDecline;

  /// Optional: called when the session is closed externally (e.g. by sender).
  final Future<void> Function()? onClose;

  const ReceiveRequest({
    required this.requestId,
    required this.source,
    required this.sender,
    required this.senderAlias,
    required this.files,
    required this.message,
    required this.onAccept,
    required this.onDecline,
    this.onClose,
  });
}
