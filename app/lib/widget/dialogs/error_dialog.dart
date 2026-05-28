import 'package:flutter/material.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/transfer_error.dart';
import 'package:routerino/routerino.dart';

class ErrorDialog extends StatelessWidget {
  final TransferError error;

  const ErrorDialog({required this.error, super.key});

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(t.dialogs.errorDialog.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _getErrorTitle(error),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          SelectableText(error.message),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => context.pop(),
          child: Text(t.general.close),
        ),
      ],
    );
  }

  String _getErrorTitle(TransferError error) {
    return switch (error) {
      TransferErrorInvalidPin() => t.dialogs.pinDialog.invalidPin,
      TransferErrorTooManyAttempts() => t.dialogs.pinDialog.tooManyAttempts,
      TransferErrorRequestDeclined() => t.sendPage.rejected,
      TransferErrorRecipientBusy() => t.sendPage.busy,
      TransferErrorCanceledBySender() => t.progressPage.total.title.canceledSender,
      TransferErrorCanceledByReceiver() => t.progressPage.total.title.canceledReceiver,
      TransferErrorConnectionFailed() => 'Connection Failed',
      TransferErrorTimeout() => 'Request Timeout',
      TransferErrorCertificateInvalid() => 'Invalid Certificate',
      TransferErrorCertificateMismatch() => 'Certificate Mismatch',
      TransferErrorFileNotFound() => 'File Not Found',
      TransferErrorNoPermission() => 'Permission Denied',
      TransferErrorDiskFull() => 'Disk Full',
      TransferErrorFileModified() => 'File Modified',
      TransferErrorInvalidResponse() => 'Invalid Response',
      TransferErrorHttpStatus() => 'HTTP Error',
      TransferErrorUnknown() => t.general.error,
    };
  }
}
