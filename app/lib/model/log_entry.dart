import 'package:dart_mappable/dart_mappable.dart';

part 'log_entry.mapper.dart';

enum LogCategory {
  send,
  receive,
  discovery,
  tray,
  window,
  certificate,
  http,
  system,
}

enum LogLevel {
  debug,
  info,
  warning,
  error,
}

@MappableClass()
class LogEntry with LogEntryMappable {
  final DateTime timestamp;
  final String log;
  final String? sessionId;
  final String? requestId;
  final LogCategory? category;
  final LogLevel? level;
  final Map<String, dynamic>? tags;

  const LogEntry({
    required this.timestamp,
    required this.log,
    this.sessionId,
    this.requestId,
    this.category,
    this.level,
    this.tags,
  });

  @override
  String toString() {
    final buffer = StringBuffer('LogEntry(timestamp: $timestamp');
    if (level != null) buffer.write(', level: ${level!.name}');
    if (category != null) buffer.write(', category: ${category!.name}');
    if (sessionId != null) buffer.write(', sessionId: $sessionId');
    if (requestId != null) buffer.write(', requestId: $requestId');
    buffer.write(', log: $log');
    if (tags != null && tags!.isNotEmpty) buffer.write(', tags: $tags');
    buffer.write(')');
    return buffer.toString();
  }

  String toFormattedString() {
    final parts = <String>[
      timestamp.toIso8601String(),
      '[${(level ?? LogLevel.info).name.toUpperCase()}]',
      '[${(category ?? LogCategory.system).name}]',
      if (sessionId != null) '[$sessionId]',
      if (requestId != null) '[$requestId]',
      log,
    ];
    return parts.join(' ');
  }
}
