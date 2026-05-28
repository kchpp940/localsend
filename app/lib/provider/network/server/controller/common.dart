import 'dart:io';

import 'package:localsend_app/model/transfer_error.dart';
import 'package:localsend_app/provider/network/server/server_utils.dart';
import 'package:localsend_app/util/simple_server.dart';

/// Checks the pin and returns a TransferError if validation fails.
/// Returns null if the pin is correct or no pin is set.
Future<TransferError?> checkPin({
  required ServerUtils server,
  required String? pin,
  required Map<String, int> pinAttempts,
  required HttpRequest request,
}) async {
  if (pin != null) {
    final attempts = pinAttempts[request.ip] ?? 0;
    if (attempts >= 3) {
      return const TransferErrorTooManyAttempts();
    }

    final requestPin = request.uri.queryParameters['pin'];
    if (requestPin != pin) {
      if (requestPin?.isNotEmpty ?? false) {
        pinAttempts[request.ip] = attempts + 1;

        if (attempts == 2) {
          // it was 2 before incrementing
          return const TransferErrorTooManyAttempts();
        }
      }
      return const TransferErrorInvalidPin();
    }
  }

  return null;
}
