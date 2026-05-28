import 'package:common/model/dto/file_dto.dart';
import 'package:common/model/file_status.dart';
import 'package:dart_mappable/dart_mappable.dart';
import 'package:localsend_app/model/transfer_error.dart';

part 'receiving_file.mapper.dart';

@MappableClass()
class ReceivingFile with ReceivingFileMappable {
  final FileDto file;
  final FileStatus status;
  final String? token;
  final String? desiredName; // not null when accepted
  final String? path; // when finished
  final bool savedToGallery; // when finished
  final TransferError? error; // when status == failed

  const ReceivingFile({
    required this.file,
    required this.status,
    required this.token,
    required this.desiredName,
    required this.path,
    required this.savedToGallery,
    required this.error,
  });
}
