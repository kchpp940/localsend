import 'package:dart_mappable/dart_mappable.dart';
import 'package:flutter/foundation.dart';
import 'package:localsend_app/gen/strings.g.dart';

part 'transfer_error.mapper.dart';

@immutable
@MappableClass(
  discriminatorKey: 'type',
  includeSubClasses: [
    TransferErrorInvalidPin,
    TransferErrorTooManyAttempts,
    TransferErrorRequestDeclined,
    TransferErrorRecipientBusy,
    TransferErrorCanceledBySender,
    TransferErrorCanceledByReceiver,
    TransferErrorConnectionFailed,
    TransferErrorTimeout,
    TransferErrorCertificateInvalid,
    TransferErrorCertificateMismatch,
    TransferErrorFileNotFound,
    TransferErrorNoPermission,
    TransferErrorDiskFull,
    TransferErrorFileModified,
    TransferErrorInvalidResponse,
    TransferErrorHttpStatus,
    TransferErrorUnknown,
  ],
)
sealed class TransferError with TransferErrorMappable {
  const TransferError();

  String get message => switch (this) {
        TransferErrorInvalidPin() => t.dialogs.pinDialog.invalidPin,
        TransferErrorTooManyAttempts() => t.dialogs.pinDialog.tooManyAttempts,
        TransferErrorRequestDeclined() => t.sendPage.rejected,
        TransferErrorRecipientBusy() => t.sendPage.busy,
        TransferErrorCanceledBySender() => t.progressPage.total.title.canceledSender,
        TransferErrorCanceledByReceiver() => t.progressPage.total.title.canceledReceiver,
        TransferErrorConnectionFailed() => _connectionFailed,
        TransferErrorTimeout() => _timeout,
        TransferErrorCertificateInvalid() => _certificateInvalid,
        TransferErrorCertificateMismatch() => _certificateMismatch,
        TransferErrorFileNotFound() => _fileNotFound,
        TransferErrorNoPermission() => _noPermission,
        TransferErrorDiskFull() => _diskFull,
        TransferErrorFileModified() => _fileModified,
        TransferErrorInvalidResponse(message: final m) => m ?? _invalidResponse,
        TransferErrorHttpStatus(statusCode: final status, message: final m) =>
          m != null ? '[$status] $m' : '[$status] ${t.general.error}',
        TransferErrorUnknown(message: final m) => m ?? t.general.error,
      };

  static String get _connectionFailed => 'Connection failed. Please check your network connection.';
  static String get _timeout => 'Request timed out. Please try again.';
  static String get _certificateInvalid => 'Invalid security certificate.';
  static String get _certificateMismatch => 'Certificate fingerprint mismatch. The device identity cannot be verified.';
  static String get _fileNotFound => 'File not found. It may have been moved or deleted.';
  static String get _noPermission => 'Permission denied. Cannot access the file or directory.';
  static String get _diskFull => 'Disk is full. Cannot save file.';
  static String get _fileModified => 'File has been modified since selection.';
  static String get _invalidResponse => 'Invalid response from server.';
}

@MappableClass(discriminatorValue: 'invalidPin')
final class TransferErrorInvalidPin extends TransferError with TransferErrorInvalidPinMappable {
  const TransferErrorInvalidPin();
}

@MappableClass(discriminatorValue: 'tooManyAttempts')
final class TransferErrorTooManyAttempts extends TransferError with TransferErrorTooManyAttemptsMappable {
  const TransferErrorTooManyAttempts();
}

@MappableClass(discriminatorValue: 'requestDeclined')
final class TransferErrorRequestDeclined extends TransferError with TransferErrorRequestDeclinedMappable {
  const TransferErrorRequestDeclined();
}

@MappableClass(discriminatorValue: 'recipientBusy')
final class TransferErrorRecipientBusy extends TransferError with TransferErrorRecipientBusyMappable {
  const TransferErrorRecipientBusy();
}

@MappableClass(discriminatorValue: 'canceledBySender')
final class TransferErrorCanceledBySender extends TransferError with TransferErrorCanceledBySenderMappable {
  const TransferErrorCanceledBySender();
}

@MappableClass(discriminatorValue: 'canceledByReceiver')
final class TransferErrorCanceledByReceiver extends TransferError with TransferErrorCanceledByReceiverMappable {
  const TransferErrorCanceledByReceiver();
}

@MappableClass(discriminatorValue: 'connectionFailed')
final class TransferErrorConnectionFailed extends TransferError with TransferErrorConnectionFailedMappable {
  const TransferErrorConnectionFailed();
}

@MappableClass(discriminatorValue: 'timeout')
final class TransferErrorTimeout extends TransferError with TransferErrorTimeoutMappable {
  const TransferErrorTimeout();
}

@MappableClass(discriminatorValue: 'certificateInvalid')
final class TransferErrorCertificateInvalid extends TransferError with TransferErrorCertificateInvalidMappable {
  const TransferErrorCertificateInvalid();
}

@MappableClass(discriminatorValue: 'certificateMismatch')
final class TransferErrorCertificateMismatch extends TransferError with TransferErrorCertificateMismatchMappable {
  const TransferErrorCertificateMismatch();
}

@MappableClass(discriminatorValue: 'fileNotFound')
final class TransferErrorFileNotFound extends TransferError with TransferErrorFileNotFoundMappable {
  const TransferErrorFileNotFound();
}

@MappableClass(discriminatorValue: 'noPermission')
final class TransferErrorNoPermission extends TransferError with TransferErrorNoPermissionMappable {
  const TransferErrorNoPermission();
}

@MappableClass(discriminatorValue: 'diskFull')
final class TransferErrorDiskFull extends TransferError with TransferErrorDiskFullMappable {
  const TransferErrorDiskFull();
}

@MappableClass(discriminatorValue: 'fileModified')
final class TransferErrorFileModified extends TransferError with TransferErrorFileModifiedMappable {
  const TransferErrorFileModified();
}

@MappableClass(discriminatorValue: 'invalidResponse')
final class TransferErrorInvalidResponse extends TransferError with TransferErrorInvalidResponseMappable {
  final String? message;

  const TransferErrorInvalidResponse({this.message});
}

@MappableClass(discriminatorValue: 'httpStatus')
final class TransferErrorHttpStatus extends TransferError with TransferErrorHttpStatusMappable {
  final int statusCode;
  final String? message;

  const TransferErrorHttpStatus({required this.statusCode, this.message});
}

@MappableClass(discriminatorValue: 'unknown')
final class TransferErrorUnknown extends TransferError with TransferErrorUnknownMappable {
  final String? message;

  const TransferErrorUnknown({this.message});
}
