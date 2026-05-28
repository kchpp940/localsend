import 'package:common/model/device.dart';
import 'package:common/model/dto/file_dto.dart';
import 'package:common/model/session_status.dart';
import 'package:dart_mappable/dart_mappable.dart';
import 'package:flutter/foundation.dart';

part 'receive_request_state.mapper.dart';

enum ReceiveRequestDecision {
  accepted,
  declined,
  closed,
}

@MappableClass()
class ReceiveRequestState with ReceiveRequestStateMappable {
  final String sessionId;
  final SessionStatus? status;
  final Device sender;
  final bool showSenderInfo;
  final List<FileDto> files;
  final String? message;
  final ReceiveRequestDecision? decision;
  final Map<String, String>? selectedFiles;
  final String destinationDirectory;
  final bool saveToGallery;
  final bool containsDirectories;

  const ReceiveRequestState({
    required this.sessionId,
    required this.status,
    required this.sender,
    required this.showSenderInfo,
    required this.files,
    required this.message,
    this.decision,
    this.selectedFiles,
    required this.destinationDirectory,
    required this.saveToGallery,
    required this.containsDirectories,
  });

  bool get isLink =>
      message != null &&
      !message!.trim().contains(RegExp(r'\s')) &&
      (Uri.tryParse(message!.trim())?.isAbsolute ?? false);
}
