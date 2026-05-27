import 'dart:io';

import 'package:common/model/file_type.dart';
import 'package:dart_mappable/dart_mappable.dart';
import 'package:intl/intl.dart';
import 'package:localsend_app/gen/strings.g.dart';

part 'receive_history_entry.mapper.dart';

@MappableClass()
class ReceiveHistoryEntry with ReceiveHistoryEntryMappable {
  final String id;

  /// The name of the file.
  /// If [isMessage] is true, this is the message content.
  final String fileName;

  final FileType fileType;
  final String? path;

  /// Canonical directory path where the file was saved.
  /// Set at write time, not derived from path at runtime.
  final String? directoryPath;

  final bool savedToGallery;

  @MappableField(hook: IsMessageHook())
  final bool isMessage;

  final int fileSize;

  /// Sender alias (display name).
  final String senderAlias;

  /// Sender fingerprint (unique device identifier).
  /// Canonical identifier for device filtering.
  final String? senderFingerprint;

  /// Sender IP address.
  final String? senderIp;

  final DateTime timestamp;

  const ReceiveHistoryEntry({
    required this.id,
    required this.fileName,
    required this.fileType,
    required this.path,
    this.directoryPath,
    required this.savedToGallery,
    required this.isMessage,
    required this.fileSize,
    required this.senderAlias,
    this.senderFingerprint,
    this.senderIp,
    required this.timestamp,
  });

  /// Format string using the intl package.
  /// Because the raw timestamp is saved in UTC, we need to transform it to local time zone first.
  String get timestampString {
    final localTimestamp = timestamp.toLocal();
    final languageTag = LocaleSettings.currentLocale.languageTag;
    return '${DateFormat.yMd(languageTag).format(localTimestamp)} ${DateFormat.jm(languageTag).format(localTimestamp)}';
  }

  /// Check if the file exists at the stored path.
  bool get fileExists {
    if (path == null || isMessage) {
      return false;
    }
    return File(path!).existsSync();
  }

  /// Canonical device identifier for filtering.
  /// Prefer senderFingerprint, fall back to senderAlias.
  String get canonicalDeviceId => senderFingerprint ?? senderAlias;

  static const fromJson = ReceiveHistoryEntryMapper.fromJson;
}

class IsMessageHook extends MappingHook {
  const IsMessageHook();

  @override
  Object? beforeDecode(Object? value) {
    return value == true;
  }
}
