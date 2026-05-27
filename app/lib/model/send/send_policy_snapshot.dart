import 'package:dart_mappable/dart_mappable.dart';
import 'package:localsend_app/model/send_mode.dart';

part 'send_policy_snapshot.mapper.dart';

/// Immutable snapshot of the device policy at the time a send session was created.
/// This ensures that the transmission behavior does not change if the user
/// modifies the favorite device's trust configuration later.
@MappableClass()
class SendPolicySnapshot with SendPolicySnapshotMappable {
  final SendMode sendMode;
  final bool skipConfirmation;
  final bool preferHttps;
  final bool fallbackToHttp;

  const SendPolicySnapshot({
    required this.sendMode,
    required this.skipConfirmation,
    required this.preferHttps,
    required this.fallbackToHttp,
  });

  /// Returns whether to use background mode for sending.
  bool get useBackgroundMode => sendMode == SendMode.multiple;

  static const fromJson = SendPolicySnapshotMapper.fromJson;
}
