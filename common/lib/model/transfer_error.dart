/// Unified error type for all transfer-related errors.
///
/// This enum represents all possible error types that can occur during
/// file transfer operations. It provides a single source of truth for
/// error classification across sender, receiver, UI layers, and dialogs.
///
/// Each error type contains:
/// - A unique code for programmatic handling
/// - Indicates whether the error is recoverable
enum TransferError {
  // User interaction errors
  /// User rejected the transfer request (e.g., clicked "Decline")
  userRejected(
    code: 'USER_REJECTED',
    recoverable: false,
  ),

  /// Recipient is busy with another transfer session
  recipientBusy(
    code: 'RECIPIENT_BUSY',
    recoverable: true,
  ),

  // PIN/Authentication errors
  /// Too many PIN attempts
  tooManyAttempts(
    code: 'TOO_MANY_ATTEMPTS',
    recoverable: true,
  ),

  /// Invalid PIN entered
  invalidPin(
    code: 'INVALID_PIN',
    recoverable: true,
  ),

  // Network/Connection errors
  /// Connection to the remote device failed
  connectionFailed(
    code: 'CONNECTION_FAILED',
    recoverable: true,
  ),

  /// Network error during transfer (e.g., connection dropped)
  networkError(
    code: 'NETWORK_ERROR',
    recoverable: true,
  ),

  // TLS/Certificate security errors
  /// Generic TLS/certificate error
  tlsError(
    code: 'TLS_ERROR',
    recoverable: false,
  ),

  /// Certificate validation failed (e.g., expired, revoked)
  tlsCertificateInvalid(
    code: 'TLS_CERTIFICATE_INVALID',
    recoverable: false,
  ),

  /// Unknown certificate (not trusted)
  tlsCertificateUnknown(
    code: 'TLS_CERTIFICATE_UNKNOWN',
    recoverable: false,
  ),

  /// TLS handshake failure
  tlsHandshakeFailure(
    code: 'TLS_HANDSHAKE_FAILURE',
    recoverable: false,
  ),

  /// Certificate hostname mismatch
  tlsHostnameMismatch(
    code: 'TLS_HOSTNAME_MISMATCH',
    recoverable: false,
  ),

  // Session errors
  /// Session conflict (session ID mismatch)
  sessionConflict(
    code: 'SESSION_CONFLICT',
    recoverable: false,
  ),

  /// Remote device canceled the transfer
  canceledByRemote(
    code: 'CANCELED_BY_REMOTE',
    recoverable: false,
  ),

  /// Local device canceled the transfer
  canceledByLocal(
    code: 'CANCELED_BY_LOCAL',
    recoverable: false,
  ),

  // File/IO errors
  /// File-specific error (e.g., disk full, permission denied)
  fileError(
    code: 'FILE_ERROR',
    recoverable: true,
  ),

  // Protocol errors
  /// Invalid request (e.g., malformed data)
  invalidRequest(
    code: 'INVALID_REQUEST',
    recoverable: false,
  ),

  /// Unknown/unexpected error
  unknown(
    code: 'UNKNOWN',
    recoverable: false,
  );

  /// Unique error code for programmatic handling
  final String code;

  /// Whether this error is potentially recoverable (e.g., by retrying)
  final bool recoverable;

  const TransferError({
    required this.code,
    required this.recoverable,
  });

  /// Returns true if this error represents a user action (reject/cancel)
  bool get isUserInitiated =>
      this == TransferError.userRejected ||
      this == TransferError.canceledByRemote ||
      this == TransferError.canceledByLocal;

  /// Returns true if this error is related to security/TLS
  bool get isSecurityRelated =>
      this == TransferError.tlsError ||
      this == TransferError.tlsCertificateInvalid ||
      this == TransferError.tlsCertificateUnknown ||
      this == TransferError.tlsHandshakeFailure ||
      this == TransferError.tlsHostnameMismatch;

  /// Returns true if this error is related to network/connection
  bool get isNetworkRelated =>
      this == TransferError.connectionFailed ||
      this == TransferError.networkError;

  /// Returns true if this error is related to PIN/authentication
  bool get isPinRelated =>
      this == TransferError.invalidPin ||
      this == TransferError.tooManyAttempts;
}

/// Extension to convert low-level errors to [TransferError].
///
/// Note: For Rust HTTP client errors, prefer using the HttpErrorBoundary
/// in `package:localsend_app/provider/network/http_error_boundary.dart`
/// which provides more specific TLS error type detection.
extension TransferErrorMapper on Object {
  /// Maps a low-level error to a unified [TransferError].
  TransferError toTransferError() {
    final error = this;

    const rustConnectionKeywords = [
      'connection refused',
      'connection reset',
      'connection aborted',
      'timed out',
      'timeout',
      'unreachable',
      'not found',
      'dns',
      'could not resolve',
      'failed to resolve',
      'no route to host',
      'destination unreachable',
      'broken pipe'
    ];
    const rustNetworkKeywords = ['network', 'econn', 'etimedout', 'ehostunreach', 'enetunreach'];

    // Try to extract error message for pattern matching
    final errorString = error.toString().toLowerCase();

    // Check for specific TLS errors (most specific first)
    if (errorString.contains('certificate verify failed') ||
        errorString.contains('certificate validation failed')) {
      return TransferError.tlsCertificateInvalid;
    }

    if (errorString.contains('unknown certificate') ||
        errorString.contains('unable to get local issuer certificate') ||
        errorString.contains('self signed certificate') ||
        errorString.contains('self-signed certificate')) {
      return TransferError.tlsCertificateUnknown;
    }

    if (errorString.contains('hostname mismatch') ||
        errorString.contains('certificate not trusted for name')) {
      return TransferError.tlsHostnameMismatch;
    }

    if (errorString.contains('tls handshake') ||
        errorString.contains('ssl handshake') ||
        errorString.contains('handshake failure') ||
        errorString.contains('handshake failed')) {
      return TransferError.tlsHandshakeFailure;
    }

    // Generic TLS errors
    if (errorString.contains('tls') ||
        errorString.contains('certificate') ||
        errorString.contains('ssl') ||
        errorString.contains('x509') ||
        errorString.contains('pkix')) {
      return TransferError.tlsError;
    }

    // Check for connection errors
    if (rustConnectionKeywords.any((keyword) => errorString.contains(keyword))) {
      return TransferError.connectionFailed;
    }

    // Check for network errors
    if (rustNetworkKeywords.any((keyword) => errorString.contains(keyword))) {
      return TransferError.networkError;
    }

    // Default to unknown
    return TransferError.unknown;
  }

  /// Gets the raw error message/description
  String get errorMessage => toString();
}

/// Extension on HTTP status codes to map to [TransferError].
extension HttpStatusToTransferError on int {
  /// Maps an HTTP status code to a [TransferError].
  /// Returns null if the status code does not represent an error.
  TransferError? toTransferError() {
    switch (this) {
      case 401:
        return TransferError.invalidPin;
      case 403:
        return TransferError.userRejected;
      case 409:
        return TransferError.recipientBusy;
      case 429:
        return TransferError.tooManyAttempts;
      case >= 400 && < 500:
        return TransferError.invalidRequest;
      case >= 500:
        return TransferError.unknown;
      default:
        return null;
    }
  }
}

/// Extension to parse [TransferError] from string codes.
extension TransferErrorFromString on String {
  /// Parses a string error code to a [TransferError].
  /// Returns null if the code is not recognized.
  TransferError? toTransferErrorOrNull() {
    for (final error in TransferError.values) {
      if (error.code == this) {
        return error;
      }
    }
    return null;
  }
}

/// Parses a [TransferError] from a JSON response body string.
/// The response body is expected to contain an `errorType` field with the error code.
/// Returns null if no error code is found.
TransferError? parseTransferErrorFromResponseBody(String? responseBody) {
  if (responseBody == null || responseBody.isEmpty) {
    return null;
  }

  try {
    // Try to parse as JSON
    final match = RegExp(r'"errorType"\s*:\s*"([^"]+)"').firstMatch(responseBody);
    if (match != null && match.groupCount >= 1) {
      final errorCode = match.group(1);
      if (errorCode != null) {
        return errorCode.toTransferErrorOrNull();
      }
    }
  } catch (_) {
    // Ignore parsing errors
  }

  return null;
}

/// Result of parsing an HTTP error response.
class ParsedTransferError {
  final TransferError errorType;
  final String message;

  const ParsedTransferError({required this.errorType, required this.message});
}

/// Parses a [TransferError] from HTTP status code and response body.
/// First tries to parse the error code from the response body, then falls back to HTTP status code mapping.
ParsedTransferError parseTransferError({required int statusCode, String? responseBody}) {
  // First, try to parse error code from response body
  final fromBody = parseTransferErrorFromResponseBody(responseBody);
  if (fromBody != null) {
    return ParsedTransferError(
      errorType: fromBody,
      message: responseBody ?? '',
    );
  }

  // Fall back to HTTP status code mapping
  final fromStatus = statusCode.toTransferError();
  if (fromStatus != null) {
    return ParsedTransferError(
      errorType: fromStatus,
      message: responseBody ?? '',
    );
  }

  // Default to unknown
  return ParsedTransferError(
    errorType: TransferError.unknown,
    message: responseBody ?? '',
  );
}
