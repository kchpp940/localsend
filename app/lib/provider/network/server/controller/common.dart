import 'dart:io';

import 'package:common/model/transfer_error.dart';
import 'package:localsend_app/provider/network/server/server_utils.dart';
import 'package:localsend_app/util/simple_server.dart';

/// Validates the PIN and returns a [TransferError] if validation fails.
/// Returns null if the pin is correct or if no pin is set.
Future<TransferError?> checkPin({
  required ServerUtils server,
  required String? pin,
  required Map<String, int> pinAttempts,
  required HttpRequest request,
}) async {
  if (pin != null) {
    final attempts = pinAttempts[request.ip] ?? 0;
    if (attempts >= 3) {
      await request.respondJson(429, errorType: TransferError.tooManyAttempts, message: 'Too many attempts.');
      return TransferError.tooManyAttempts;
    }

    final requestPin = request.uri.queryParameters['pin'];
    if (requestPin != pin) {
      if (requestPin?.isNotEmpty ?? false) {
        pinAttempts[request.ip] = attempts + 1;

        if (attempts == 2) {
          // it was 2 before incrementing
          await request.respondJson(429, errorType: TransferError.tooManyAttempts, message: 'Too many attempts.');
          return TransferError.tooManyAttempts;
        }
      }
      await request.respondJson(401, errorType: TransferError.invalidPin, message: 'Invalid pin.');
      return TransferError.invalidPin;
    }
  }

  return null;
}
