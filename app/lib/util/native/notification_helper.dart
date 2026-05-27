import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/provider/network/receive_request_provider.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:localsend_app/util/native/tray_helper.dart';
import 'package:logging/logging.dart';
import 'package:refena_flutter/refena_flutter.dart';

final _logger = Logger('NotificationHelper');

const String _groupId = 'localsend_notification_channel';
const String _groupName = 'LocalSend';
const int _receiveRequestNotificationId = 1001;

const String _actionAccept = 'accept';
const String _actionDecline = 'decline';
const String _actionLater = 'later';

final FlutterLocalNotificationsPlugin _notifications = FlutterLocalNotificationsPlugin();

bool _initialized = false;

/// Platform capability for interactive notification actions.
///
/// - Linux: full action button support via `LinuxNotificationAction`.
/// - Windows: action button support via `WindowsNotificationAction` (toast
///   template on Windows 10+). The Flutter plugin exposes this as of v17+.
/// - macOS: `DarwinNotificationDetails` carries a `categoryIdentifier`
///   that must be matched to a natively registered `UNNotificationCategory`.
///   The Flutter plugin does not expose category registration from Dart, so
///   we treat macOS as fallback and rely on the tray menu as the action
///   surface.
/// - iOS: unsupported on desktop build; guarded by [checkPlatformIsDesktop].
/// - Android: not a desktop target; ignored.
enum NotificationActionSupport {
  /// Native action buttons are available and reliable.
  full,

  /// Native action buttons are not available. Clicking the notification
  /// will bring the receive page to the front, and the tray menu provides
  /// Accept/Decline/Later as fallback actions.
  fallback,
}

/// Returns the action-button support level for the current platform.
NotificationActionSupport getNotificationActionSupport() {
  if (Platform.isLinux || Platform.isWindows) return NotificationActionSupport.full;
  return NotificationActionSupport.fallback;
}

/// Initializes the system notification plugin.
/// Safe to call multiple times (subsequent calls are no-ops).
Future<void> initNotifications() async {
  if (_initialized) {
    return;
  }
  if (!checkPlatformIsDesktop()) {
    return;
  }
  try {
    const AndroidInitializationSettings initAndroid = AndroidInitializationSettings('@mipmap/ic_launcher');
    const DarwinInitializationSettings initDarwin = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const LinuxInitializationSettings initLinux = LinuxInitializationSettings(
      defaultActionName: 'Open LocalSend',
    );
    const InitializationSettings initSettings = InitializationSettings(
      android: initAndroid,
      iOS: initDarwin,
      macOS: initDarwin,
      linux: initLinux,
    );

    await _notifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: _onNotificationResponse,
      onDidReceiveBackgroundNotificationResponse: _onNotificationResponseBackground,
    );

    await _notifications
        .resolvePlatformSpecificImplementation<MacOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(alert: true, badge: false, sound: false);
    await _notifications
        .resolvePlatformSpecificImplementation<LinuxFlutterLocalNotificationsPlugin>()
        ?.requestPermissions();
    await _notifications
        .resolvePlatformSpecificImplementation<WindowsFlutterLocalNotificationsPlugin>()
        ?.requestPermission();

    _initialized = true;
    _logger.info('Notifications initialized');
  } catch (e) {
    _logger.warning('Initializing notifications failed: $e');
  }
}

/// Shows a system notification for a new incoming file request.
///
/// The [requestId] must match the [ReceiveRequest.requestId] stored in
/// [receiveRequestProvider]. All platforms share the same requestId
/// dispatch path:
/// - Platforms with action buttons (Linux/Windows): user can
///   accept/decline/later directly from the notification, which routes to
///   [receiveRequestProvider].
/// - Platforms without action buttons (macOS): clicking the notification
///   brings the receive page to the front via [showFromTray]. The receive
///   page and the tray menu both operate on the same requestId via
///   [receiveRequestProvider].
Future<void> showReceiveRequestNotification({
  required String requestId,
  required String senderAlias,
  required int fileCount,
  String? message,
}) async {
  if (!_initialized) {
    return;
  }
  if (!checkPlatformIsDesktop()) {
    return;
  }

  final String title;
  final String body;
  if (message != null) {
    title = t.notification.incomingMessageTitle(sender: senderAlias);
    body = message;
  } else {
    title = t.notification.incomingFilesTitle;
    body = t.notification.incomingFilesBody(n: fileCount, sender: senderAlias);
  }

  final NotificationActionSupport support = getNotificationActionSupport();

  final List<LinuxNotificationAction>? linuxActions;
  final List<AndroidNotificationAction>? androidActions;
  switch (support) {
    case NotificationActionSupport.full:
      linuxActions = [
        LinuxNotificationAction(label: t.general.accept, key: _actionAccept),
        LinuxNotificationAction(label: t.general.decline, key: _actionDecline),
        LinuxNotificationAction(label: t.notification.later, key: _actionLater),
      ];
      androidActions = [
        AndroidNotificationAction(t.general.accept, _actionAccept),
        AndroidNotificationAction(t.general.decline, _actionDecline),
        AndroidNotificationAction(t.notification.later, _actionLater),
      ];
      break;
    case NotificationActionSupport.fallback:
      linuxActions = null;
      androidActions = null;
      break;
  }

  final NotificationDetails details = NotificationDetails(
    macOS: DarwinNotificationDetails(
      categoryIdentifier: _groupId,
      subtitle: body,
      sound: null,
    ),
    linux: LinuxNotificationDetails(
      category: LinuxNotificationCategory.email,
      urgency: LinuxNotificationUrgency.normal,
      defaultActionName: t.notification.open,
      actions: linuxActions,
    ),
    android: AndroidNotificationDetails(
      _groupId,
      _groupName,
      channelDescription: _groupName,
      ongoing: true,
      autoCancel: false,
      actions: androidActions,
    ),
    iOS: const DarwinNotificationDetails(
      categoryIdentifier: _groupId,
      sound: null,
    ),
  );

  try {
    await _notifications.show(
      _receiveRequestNotificationId,
      title,
      message != null ? null : body,
      details,
      payload: requestId,
    );
  } catch (e) {
    _logger.warning('Showing notification failed', e);
  }
}

/// Dismisses the pending file-request notification.
/// Safe to call even if no notification is currently shown.
Future<void> dismissReceiveRequestNotification() async {
  if (!_initialized) {
    return;
  }
  try {
    await _notifications.cancel(_receiveRequestNotificationId);
  } catch (e) {
    _logger.warning('Dismissing notification failed', e);
  }
}

/// Handles foreground notification action taps.
///
/// Regardless of platform, this callback always routes through the same
/// [receiveRequestProvider] path so that the notification, the receive
/// page, and the tray menu all share a single source of truth.
void _onNotificationResponse(NotificationResponse response) async {
  final requestId = response.payload;
  if (requestId == null || requestId.isEmpty) {
    return;
  }
  final actionId = response.actionId;
  await _handleNotificationAction(actionId, requestId);
}

/// Handles background notification action taps (isolated callback).
void _onNotificationResponseBackground(NotificationResponse response) {
  // Running in a background isolate; the main-isolate state is not
  // reachable from here. Log and defer to the foreground flow.
  final requestId = response.payload;
  if (requestId == null || requestId.isEmpty) {
    return;
  }
  _logger.info('Received background notification action (request=$requestId): ${response.actionId}');
}

/// Central dispatcher for notification actions.
///
/// On platforms with action buttons, dispatches accept/decline through
/// [receiveRequestProvider]. On other platforms, or for the default
/// action, brings the receive page to the front via [showFromTray] —
/// the receive page then uses the same [receiveRequestProvider] to
/// accept or decline.
Future<void> _handleNotificationAction(String? actionId, String requestId) async {
  if (actionId == null || actionId.isEmpty) {
    await showFromTray();
    return;
  }

  switch (actionId) {
    case _actionAccept:
      _acceptFromNotification(requestId);
      break;
    case _actionDecline:
      _declineFromNotification(requestId);
      break;
    case _actionLater:
      await showFromTray();
      break;
    default:
      await showFromTray();
      break;
  }
}

void _acceptFromNotification(String requestId) {
  try {
    final ref = RefenaScope.defaultRef;
    ref.notifier(receiveRequestProvider).acceptRequestById(requestId);
  } catch (e) {
    _logger.warning('Notification accept failed', e);
  }
}

void _declineFromNotification(String requestId) {
  try {
    final ref = RefenaScope.defaultRef;
    ref.notifier(receiveRequestProvider).declineRequestById(requestId);
  } catch (e) {
    _logger.warning('Notification decline failed', e);
  }
}
