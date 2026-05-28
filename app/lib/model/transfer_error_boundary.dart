import 'dart:io';

import 'package:localsend_app/model/transfer_error.dart';
import 'package:localsend_app/rust/api/http.dart';

TransferError rsHttpErrorToTransferError(RsHttpClientError error) {
  return switch (error) {
    RsHttpClientError_StatusCode(status: final status, message: final message) =>
      switch (status) {
        401 => const TransferErrorInvalidPin(),
        403 => const TransferErrorRequestDeclined(),
        409 => const TransferErrorRecipientBusy(),
        429 => const TransferErrorTooManyAttempts(),
        _ => TransferErrorHttpStatus(statusCode: status, message: message),
      },
    RsHttpClientError_Json(:final field0) =>
      TransferErrorInvalidResponse(message: field0),
    RsHttpClientError_Reqwest(:final field0) ||
    RsHttpClientError_Io(:final field0) ||
    RsHttpClientError_Other(:final field0) =>
      TransferErrorUnknown(message: field0),
  };
}

TransferError ioErrorToTransferError(FileSystemException e) {
  final message = e.message.toLowerCase();
  if (message.contains('no such file') || message.contains('not found')) {
    return const TransferErrorFileNotFound();
  }
  if (message.contains('permission denied')) {
    return const TransferErrorNoPermission();
  }
  if (message.contains('no space') || message.contains('disk full')) {
    return const TransferErrorDiskFull();
  }
  return TransferErrorUnknown(message: e.toString());
}
