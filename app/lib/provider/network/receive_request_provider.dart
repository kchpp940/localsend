import 'package:localsend_app/model/state/server/receive_request.dart';
import 'package:localsend_app/provider/network/server/server_provider.dart';
import 'package:localsend_app/provider/selection/selected_receiving_files_provider.dart';
import 'package:localsend_app/util/native/notification_helper.dart';
import 'package:localsend_app/util/native/tray_helper.dart';
import 'package:refena_flutter/refena_flutter.dart';

/// Holds the currently active receive request (or null if none).
///
/// Both HTTP and WebRTC receive flows register a [ReceiveRequest] here
/// when a new request arrives. The notification, receive page, and tray
/// recovery flow all operate on this single source of truth.
///
/// Only one request can be active at a time; registering a new request
/// while another is active will be rejected by the transport layer.
final receiveRequestProvider = NotifierProvider<ReceiveRequestService, ReceiveRequest?>((ref) {
  return ReceiveRequestService();
});

class ReceiveRequestService extends Notifier<ReceiveRequest?> {
  @override
  ReceiveRequest? init() {
    return null;
  }

  /// Registers a new incoming request.
  ///
  /// Displays a system notification on desktop (if initialized) so the user
  /// can accept/decline without switching to the app. Also refreshes the
  /// tray menu to include Accept/Decline/Later entries.
  void registerRequest(ReceiveRequest request) {
    state = request;

    // Show a system notification on desktop.
    // ignore: discarded_futures
    showReceiveRequestNotification(
      requestId: request.requestId,
      senderAlias: request.senderAlias,
      fileCount: request.files.length,
      message: request.message,
    );

    // Refresh the tray menu to show request action entries.
    // ignore: discarded_futures
    updateTrayMenu();
  }

  /// Accepts the currently active request.
  ///
  /// If [selection] is null, all files are accepted with their original
  /// file names (matching the receive page's default behaviour).
  Future<void> acceptRequest([Map<String, String>? selection]) async {
    final request = state;
    if (request == null) {
      return;
    }

    final effectiveSelection = selection ??
        {
          for (final f in request.files) f.id: f.fileName,
        };

    // Clear the request state first so the notification is dismissed,
    // the tray menu is refreshed, and no further actions can be dispatched
    // against this request.
    state = null;
    await dismissReceiveRequestNotification();
    await updateTrayMenu();

    await request.onAccept(effectiveSelection);
  }

  /// Declines the currently active request.
  Future<void> declineRequest() async {
    final request = state;
    if (request == null) {
      return;
    }

    state = null;
    await dismissReceiveRequestNotification();
    await updateTrayMenu();
    await request.onDecline();
  }

  /// Clears the active request without invoking accept/decline callbacks.
  ///
  /// Use this when the session is closed externally (e.g. by the sender,
  /// or after the file transfer has started).
  void clearRequest() {
    if (state == null) {
      return;
    }
    state = null;
    // ignore: discarded_futures
    dismissReceiveRequestNotification();
    // ignore: discarded_futures
    updateTrayMenu();
  }

  /// Shortcut: accepts the request identified by [requestId] if it matches
  /// the currently active request.
  Future<void> acceptRequestById(String requestId) async {
    if (state?.requestId != requestId) {
      return;
    }
    await acceptRequest();
  }

  /// Shortcut: declines the request identified by [requestId] if it matches
  /// the currently active request.
  Future<void> declineRequestById(String requestId) async {
    if (state?.requestId != requestId) {
      return;
    }
    await declineRequest();
  }
}
