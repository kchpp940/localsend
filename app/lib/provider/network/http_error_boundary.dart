import 'dart:convert';

import 'package:common/model/transfer_error.dart';
import 'package:localsend_app/rust/api/http.dart' as rust_http;

/// Result of mapping an HTTP client error to a TransferError.
class HttpErrorBoundaryResult {
  final TransferError errorType;
  final String message;

  const HttpErrorBoundaryResult({
    required this.errorType,
    required this.message,
  });
}

/// HTTP client error boundary that maps Rust HTTP client errors
/// to unified [TransferError] codes.
///
/// This is the single point where low-level Rust HTTP errors are
/// classified. No other layer should parse HTTP client exception text.
extension HttpErrorBoundary on rust_http.RsHttpClientError {
  /// Maps this Rust HTTP client error to a unified [HttpErrorBoundaryResult].
  HttpErrorBoundaryResult toTransferError() {
    return when(
      statusCode: (status, message) {
        // First try to parse error code from response body
        final fromBody = parseTransferErrorFromResponseBody(message);
        if (fromBody != null) {
          return HttpErrorBoundaryResult(
            errorType: fromBody,
            message: message ?? '',
          );
        }

        // Fall back to HTTP status code mapping
        final fromStatus = status.toTransferError();
        if (fromStatus != null) {
          return HttpErrorBoundaryResult(
            errorType: fromStatus,
            message: message ?? '',
          );
        }

        return HttpErrorBoundaryResult(
          errorType: TransferError.unknown,
          message: message ?? '',
        );
      },
      reqwest: (errorMessage) {
        return HttpErrorBoundaryResult(
          errorType: _mapReqwestError(errorMessage),
          message: errorMessage,
        );
      },
      io: (errorMessage) {
        return HttpErrorBoundaryResult(
          errorType: TransferError.networkError,
          message: errorMessage,
        );
      },
      json: (errorMessage) {
        return HttpErrorBoundaryResult(
          errorType: TransferError.invalidRequest,
          message: errorMessage,
        );
      },
      other: (errorMessage) {
        return HttpErrorBoundaryResult(
          errorType: TransferError.unknown,
          message: errorMessage,
        );
      },
    );
  }
}

/// Maps a reqwest error message to a specific [TransferError].
TransferError _mapReqwestError(String errorMessage) {
  final lower = errorMessage.toLowerCase();

  // TLS/Certificate specific errors
  if (lower.contains('certificate verify failed') ||
      lower.contains('certificate validation failed')) {
    return TransferError.tlsCertificateInvalid;
  }

  if (lower.contains('unknown certificate') ||
      lower.contains('unable to get local issuer certificate') ||
      lower.contains('self signed certificate') ||
      lower.contains('self-signed certificate')) {
    return TransferError.tlsCertificateUnknown;
  }

  if (lower.contains('hostname mismatch') ||
      lower.contains('certificate not trusted for name')) {
    return TransferError.tlsHostnameMismatch;
  }

  if (lower.contains('tls handshake') ||
      lower.contains('ssl handshake') ||
      lower.contains('handshake failure') ||
      lower.contains('handshake failed')) {
    return TransferError.tlsHandshakeFailure;
  }

  // Generic TLS errors
  if (lower.contains('tls') ||
      lower.contains('certificate') ||
      lower.contains('ssl') ||
      lower.contains('x509') ||
      lower.contains('pkix')) {
    return TransferError.tlsError;
  }

  // Connection errors
  if (lower.contains('connection refused') ||
      lower.contains('connection reset') ||
      lower.contains('connection aborted') ||
      lower.contains('connection timed out') ||
      lower.contains('timed out') ||
      lower.contains('timeout') ||
      lower.contains('unreachable') ||
      lower.contains('not found') ||
      lower.contains('dns') ||
      lower.contains('could not resolve') ||
      lower.contains('failed to resolve') ||
      lower.contains('no route to host') ||
      lower.contains('destination unreachable') ||
      lower.contains('broken pipe')) {
    return TransferError.connectionFailed;
  }

  // Network errors
  if (lower.contains('network') ||
      lower.contains('econn') ||
      lower.contains('etimedout') ||
      lower.contains('ehostunreach') ||
      lower.contains('enetunreach')) {
    return TransferError.networkError;
  }

  // Default to unknown
  return TransferError.unknown;
}
