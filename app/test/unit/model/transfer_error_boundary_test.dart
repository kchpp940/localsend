import 'dart:io';

import 'package:localsend_app/model/transfer_error.dart';
import 'package:localsend_app/model/transfer_error_boundary.dart';
import 'package:localsend_app/util/security_helper.dart';
import 'package:localsend_app/rust/api/http.dart';
import 'package:test/test.dart';

void main() {
  group('HTTP 边界转换 - rsHttpErrorToTransferError', () {
    test('401 状态码应转换为 TransferErrorInvalidPin', () {
      const error = RsHttpClientError_StatusCode(status: 401, message: 'Unauthorized');
      final result = rsHttpErrorToTransferError(error);
      expect(result, isA<TransferErrorInvalidPin>());
    });

    test('403 状态码应转换为 TransferErrorRequestDeclined', () {
      const error = RsHttpClientError_StatusCode(status: 403, message: 'Forbidden');
      final result = rsHttpErrorToTransferError(error);
      expect(result, isA<TransferErrorRequestDeclined>());
    });

    test('409 状态码应转换为 TransferErrorRecipientBusy', () {
      const error = RsHttpClientError_StatusCode(status: 409, message: 'Conflict');
      final result = rsHttpErrorToTransferError(error);
      expect(result, isA<TransferErrorRecipientBusy>());
    });

    test('429 状态码应转换为 TransferErrorTooManyAttempts', () {
      const error = RsHttpClientError_StatusCode(status: 429, message: 'Too Many Requests');
      final result = rsHttpErrorToTransferError(error);
      expect(result, isA<TransferErrorTooManyAttempts>());
    });

    test('其他状态码应转换为 TransferErrorHttpStatus 并保留原始信息', () {
      const error = RsHttpClientError_StatusCode(status: 500, message: 'Internal Server Error');
      final result = rsHttpErrorToTransferError(error);
      expect(result, isA<TransferErrorHttpStatus>());
      final httpError = result as TransferErrorHttpStatus;
      expect(httpError.statusCode, 500);
      expect(httpError.message, 'Internal Server Error');
    });

    test('JSON 解析错误应转换为 TransferErrorInvalidResponse', () {
      const error = RsHttpClientError_Json('Invalid JSON format');
      final result = rsHttpErrorToTransferError(error);
      expect(result, isA<TransferErrorInvalidResponse>());
      expect((result as TransferErrorInvalidResponse).message, 'Invalid JSON format');
    });

    test('Reqwest 网络错误应转换为 TransferErrorUnknown', () {
      const error = RsHttpClientError_Reqwest('Connection refused');
      final result = rsHttpErrorToTransferError(error);
      expect(result, isA<TransferErrorUnknown>());
      expect((result as TransferErrorUnknown).message, 'Connection refused');
    });

    test('Rust IO 错误应转换为 TransferErrorUnknown', () {
      const error = RsHttpClientError_Io('File read failed');
      final result = rsHttpErrorToTransferError(error);
      expect(result, isA<TransferErrorUnknown>());
    });

    test('其他 Rust 错误应转换为 TransferErrorUnknown', () {
      const error = RsHttpClientError_Other('Unexpected error');
      final result = rsHttpErrorToTransferError(error);
      expect(result, isA<TransferErrorUnknown>());
    });
  });

  group('IO 边界转换 - ioErrorToTransferError', () {
    test('文件未找到错误应转换为 TransferErrorFileNotFound', () {
      final error = FileSystemException('No such file or directory');
      final result = ioErrorToTransferError(error);
      expect(result, isA<TransferErrorFileNotFound>());
    });

    test('权限拒绝错误应转换为 TransferErrorNoPermission', () {
      final error = FileSystemException('Permission denied');
      final result = ioErrorToTransferError(error);
      expect(result, isA<TransferErrorNoPermission>());
    });

    test('磁盘已满错误应转换为 TransferErrorDiskFull', () {
      final error = FileSystemException('No space left on device');
      final result = ioErrorToTransferError(error);
      expect(result, isA<TransferErrorDiskFull>());
    });

    test('其他 IO 错误应转换为 TransferErrorUnknown 并保留原始信息', () {
      final error = FileSystemException('Unknown filesystem error');
      final result = ioErrorToTransferError(error);
      expect(result, isA<TransferErrorUnknown>());
      expect((result as TransferErrorUnknown).message, contains('Unknown filesystem error'));
    });
  });

  group('证书校验边界 - verifyCertificate', () {
    test('证书无效时应抛出 TransferErrorCertificateInvalid', () async {
      expect(
        () async => await verifyCertificate(cert: 'invalid', publicKey: 'invalid'),
        throwsA(isA<TransferErrorCertificateInvalid>()),
      );
    });
  });

  group('错误类型完整性', () {
    test('所有 TransferError 子类都应被穷尽模式匹配覆盖', () {
      const errors = [
        TransferErrorInvalidPin(),
        TransferErrorTooManyAttempts(),
        TransferErrorRequestDeclined(),
        TransferErrorRecipientBusy(),
        TransferErrorCanceledBySender(),
        TransferErrorCanceledByReceiver(),
        TransferErrorConnectionFailed(),
        TransferErrorTimeout(),
        TransferErrorCertificateInvalid(),
        TransferErrorCertificateMismatch(),
        TransferErrorFileNotFound(),
        TransferErrorNoPermission(),
        TransferErrorDiskFull(),
        TransferErrorFileModified(),
        TransferErrorInvalidResponse(),
        TransferErrorHttpStatus(statusCode: 500),
        TransferErrorUnknown(),
      ];

      for (final error in errors) {
        final matched = switch (error) {
          TransferErrorInvalidPin() => 'invalidPin',
          TransferErrorTooManyAttempts() => 'tooManyAttempts',
          TransferErrorRequestDeclined() => 'requestDeclined',
          TransferErrorRecipientBusy() => 'recipientBusy',
          TransferErrorCanceledBySender() => 'canceledBySender',
          TransferErrorCanceledByReceiver() => 'canceledByReceiver',
          TransferErrorConnectionFailed() => 'connectionFailed',
          TransferErrorTimeout() => 'timeout',
          TransferErrorCertificateInvalid() => 'certificateInvalid',
          TransferErrorCertificateMismatch() => 'certificateMismatch',
          TransferErrorFileNotFound() => 'fileNotFound',
          TransferErrorNoPermission() => 'noPermission',
          TransferErrorDiskFull() => 'diskFull',
          TransferErrorFileModified() => 'fileModified',
          TransferErrorInvalidResponse() => 'invalidResponse',
          TransferErrorHttpStatus() => 'httpStatus',
          TransferErrorUnknown() => 'unknown',
        };
        expect(matched, isNotEmpty, reason: '${error.runtimeType} should be matched');
      }
    });

    test('所有 TransferError 类型都应有非空 message', () {
      const errors = [
        TransferErrorInvalidPin(),
        TransferErrorTooManyAttempts(),
        TransferErrorRequestDeclined(),
        TransferErrorRecipientBusy(),
        TransferErrorCanceledBySender(),
        TransferErrorCanceledByReceiver(),
        TransferErrorConnectionFailed(),
        TransferErrorTimeout(),
        TransferErrorCertificateInvalid(),
        TransferErrorCertificateMismatch(),
        TransferErrorFileNotFound(),
        TransferErrorNoPermission(),
        TransferErrorDiskFull(),
        TransferErrorFileModified(),
        TransferErrorInvalidResponse(),
        TransferErrorHttpStatus(statusCode: 500),
        TransferErrorUnknown(),
      ];

      for (final error in errors) {
        expect(error.message, isNotEmpty, reason: '${error.runtimeType} message should not be empty');
      }
    });
  });

  group('边界转换函数特性', () {
    test('rsHttpErrorToTransferError 是纯函数，相同输入应返回相同输出', () {
      const error1 = RsHttpClientError_StatusCode(status: 401, message: 'test');
      const error2 = RsHttpClientError_StatusCode(status: 401, message: 'test');

      final result1 = rsHttpErrorToTransferError(error1);
      final result2 = rsHttpErrorToTransferError(error2);

      expect(result1, equals(result2));
      expect(result1.runtimeType, equals(result2.runtimeType));
    });

    test('ioErrorToTransferError 是纯函数，相同输入应返回相同输出', () {
      final error1 = FileSystemException('Permission denied');
      final error2 = FileSystemException('Permission denied');

      final result1 = ioErrorToTransferError(error1);
      final result2 = ioErrorToTransferError(error2);

      expect(result1, equals(result2));
      expect(result1.runtimeType, equals(result2.runtimeType));
    });
  });
}
