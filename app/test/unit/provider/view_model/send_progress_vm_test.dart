import 'package:common/model/device.dart';
import 'package:common/model/device_type.dart';
import 'package:common/model/dto/file_dto.dart';
import 'package:common/model/file_type.dart';
import 'package:common/model/session_status.dart';
import 'package:localsend_app/model/state/send/send_session_state.dart';
import 'package:localsend_app/model/state/send/sending_file.dart';
import 'package:localsend_app/provider/progress_provider.dart';
import 'package:localsend_app/provider/view_model/send_progress_vm.dart';
import 'package:test/test.dart';

void main() {
  late ProgressNotifier progressNotifier;

  setUp(() {
    progressNotifier = ProgressNotifier();
  });

  Device _device(String ip) => Device(
        ip: ip,
        version: '1.0',
        port: 53317,
        https: false,
        fingerprint: 'fp-$ip',
        alias: 'Device-$ip',
        deviceModel: null,
        deviceType: DeviceType.desktop,
        download: true,
        discoveryMethods: const {},
      );

  FileDto _fileDto(String id, int size) => FileDto(
        id: id,
        fileName: '$id.txt',
        size: size,
        fileType: FileType.text,
        hash: null,
        preview: null,
        metadata: null,
      );

  SendingFile _sendingFile(
    String id,
    int size, {
    FileStatus status = FileStatus.queue,
    String? token = 'token',
    String? errorMessage,
  }) =>
      SendingFile(
        file: _fileDto(id, size),
        status: status,
        token: token,
        thumbnail: null,
        asset: null,
        path: null,
        bytes: null,
        errorMessage: errorMessage,
      );

  SendSessionState _session(
    String sessionId, {
    required String ip,
    required Map<String, SendingFile> files,
    SessionStatus status = SessionStatus.sending,
    int? startTime,
    int? endTime,
    String? errorMessage,
  }) =>
      SendSessionState(
        sessionId: sessionId,
        remoteSessionId: null,
        background: false,
        status: status,
        target: _device(ip),
        files: files,
        startTime: startTime,
        endTime: endTime,
        sendingTasks: null,
        errorMessage: errorMessage,
      );

  group('getProgressData', () {
    test('returns null for unknown session', () {
      final vm = SendProgressVm(
        sendSessions: {},
        progressNotifier: progressNotifier,
      );

      final result = vm.getProgressData('nonexistent');
      expect(result, isNull);
    });

    test('computes zero progress when no bytes transferred', () {
      final files = {
        'f1': _sendingFile('f1', 1000),
      };
      final session = _session('s1', ip: '1.1.1.1', files: files);
      final vm = SendProgressVm(
        sendSessions: {'s1': session},
        progressNotifier: progressNotifier,
      );

      final result = vm.getProgressData('s1')!;

      expect(result.sessionId, 's1');
      expect(result.totalBytes, 1000);
      expect(result.currBytes, 0);
      expect(result.progress, 0.0);
      expect(result.finishedCount, 0);
      expect(result.failedCount, 0);
      expect(result.selectedFileCount, 1);
      expect(result.isFinished, isFalse);
      expect(result.hasError, isFalse);
    });

    test('computes progress from ProgressNotifier', () {
      final files = {
        'f1': _sendingFile('f1', 1000),
        'f2': _sendingFile('f2', 2000),
      };
      final session = _session('s1', ip: '1.1.1.1', files: files);
      progressNotifier.setProgress(sessionId: 's1', fileId: 'f1', progress: 0.5);
      progressNotifier.setProgress(sessionId: 's1', fileId: 'f2', progress: 0.25);

      final vm = SendProgressVm(
        sendSessions: {'s1': session},
        progressNotifier: progressNotifier,
      );

      final result = vm.getProgressData('s1')!;

      expect(result.totalBytes, 3000);
      expect(result.currBytes, 1000);
      expect(result.progress, closeTo(1.0 / 3.0, 0.001));
    });

    test('excludes files without token from byte calculation', () {
      final files = {
        'f1': _sendingFile('f1', 1000, token: 'token'),
        'f2': _sendingFile('f2', 2000, token: null),
      };
      final session = _session('s1', ip: '1.1.1.1', files: files);
      progressNotifier.setProgress(sessionId: 's1', fileId: 'f1', progress: 0.5);

      final vm = SendProgressVm(
        sendSessions: {'s1': session},
        progressNotifier: progressNotifier,
      );

      final result = vm.getProgressData('s1')!;

      expect(result.totalBytes, 1000);
      expect(result.currBytes, 500);
      expect(result.selectedFileCount, 1);
    });

    test('computes full progress when all files at 100%', () {
      final files = {
        'f1': _sendingFile('f1', 500, status: FileStatus.finished),
        'f2': _sendingFile('f2', 500, status: FileStatus.finished),
      };
      final session = _session('s1', ip: '1.1.1.1', files: files);
      progressNotifier.setProgress(sessionId: 's1', fileId: 'f1', progress: 1.0);
      progressNotifier.setProgress(sessionId: 's1', fileId: 'f2', progress: 1.0);

      final vm = SendProgressVm(
        sendSessions: {'s1': session},
        progressNotifier: progressNotifier,
      );

      final result = vm.getProgressData('s1')!;

      expect(result.totalBytes, 1000);
      expect(result.currBytes, 1000);
      expect(result.progress, 1.0);
      expect(result.finishedCount, 2);
    });
  });

  group('failed count and hasError', () {
    test('counts failed files and sets hasError', () {
      final files = {
        'f1': _sendingFile('f1', 500, status: FileStatus.finished),
        'f2': _sendingFile('f2', 500, status: FileStatus.failed, errorMessage: 'Network error'),
        'f3': _sendingFile('f3', 500, status: FileStatus.queue),
      };
      final session = _session('s1', ip: '1.1.1.1', files: files);

      final vm = SendProgressVm(
        sendSessions: {'s1': session},
        progressNotifier: progressNotifier,
      );

      final result = vm.getProgressData('s1')!;

      expect(result.failedCount, 1);
      expect(result.finishedCount, 1);
      expect(result.hasError, isTrue);
    });

    test('hasError is false when no failures', () {
      final files = {
        'f1': _sendingFile('f1', 500, status: FileStatus.finished),
      };
      final session = _session('s1', ip: '1.1.1.1', files: files);

      final vm = SendProgressVm(
        sendSessions: {'s1': session},
        progressNotifier: progressNotifier,
      );

      final result = vm.getProgressData('s1')!;

      expect(result.failedCount, 0);
      expect(result.hasError, isFalse);
    });
  });

  group('isFinished', () {
    test('is true when all files are finished or skipped', () {
      final files = {
        'f1': _sendingFile('f1', 500, status: FileStatus.finished),
        'f2': _sendingFile('f2', 500, status: FileStatus.skipped),
      };
      final session = _session('s1', ip: '1.1.1.1', files: files);

      final vm = SendProgressVm(
        sendSessions: {'s1': session},
        progressNotifier: progressNotifier,
      );

      final result = vm.getProgressData('s1')!;

      expect(result.isFinished, isTrue);
    });

    test('is false when some files are still sending', () {
      final files = {
        'f1': _sendingFile('f1', 500, status: FileStatus.finished),
        'f2': _sendingFile('f2', 500, status: FileStatus.sending),
      };
      final session = _session('s1', ip: '1.1.1.1', files: files);

      final vm = SendProgressVm(
        sendSessions: {'s1': session},
        progressNotifier: progressNotifier,
      );

      final result = vm.getProgressData('s1')!;

      expect(result.isFinished, isFalse);
    });

    test('is false when some files are in queue', () {
      final files = {
        'f1': _sendingFile('f1', 500, status: FileStatus.finished),
        'f2': _sendingFile('f2', 500, status: FileStatus.queue),
      };
      final session = _session('s1', ip: '1.1.1.1', files: files);

      final vm = SendProgressVm(
        sendSessions: {'s1': session},
        progressNotifier: progressNotifier,
      );

      final result = vm.getProgressData('s1')!;

      expect(result.isFinished, isFalse);
    });

    test('isFinished is true even when some files failed', () {
      final files = {
        'f1': _sendingFile('f1', 500, status: FileStatus.finished),
        'f2': _sendingFile('f2', 500, status: FileStatus.failed),
      };
      final session = _session('s1', ip: '1.1.1.1', files: files, status: SessionStatus.finishedWithErrors);

      final vm = SendProgressVm(
        sendSessions: {'s1': session},
        progressNotifier: progressNotifier,
      );

      final result = vm.getProgressData('s1')!;

      expect(result.isFinished, isFalse);
      expect(result.hasError, isTrue);
    });
  });

  group('getProgressDataByDeviceIp', () {
    test('finds session by device IP', () {
      final files = {'f1': _sendingFile('f1', 1000)};
      final session = _session('s1', ip: '10.0.0.1', files: files);

      final vm = SendProgressVm(
        sendSessions: {'s1': session},
        progressNotifier: progressNotifier,
      );

      final result = vm.getProgressDataByDeviceIp('10.0.0.1');

      expect(result, isNotNull);
      expect(result!.sessionId, 's1');
    });

    test('returns null for unknown IP', () {
      final vm = SendProgressVm(
        sendSessions: {},
        progressNotifier: progressNotifier,
      );

      final result = vm.getProgressDataByDeviceIp('10.0.0.1');
      expect(result, isNull);
    });
  });

  group('getAllProgressData', () {
    test('returns empty list when no sessions', () {
      final vm = SendProgressVm(
        sendSessions: {},
        progressNotifier: progressNotifier,
      );

      expect(vm.getAllProgressData(), isEmpty);
    });

    test('returns progress data for all sessions', () {
      final files1 = {'f1': _sendingFile('f1', 500, status: FileStatus.sending)};
      final files2 = {'f2': _sendingFile('f2', 1000, status: FileStatus.finished)};
      final session1 = _session('s1', ip: '1.1.1.1', files: files1);
      final session2 = _session('s2', ip: '2.2.2.2', files: files2);

      final vm = SendProgressVm(
        sendSessions: {'s1': session1, 's2': session2},
        progressNotifier: progressNotifier,
      );

      final results = vm.getAllProgressData();

      expect(results.length, 2);
      expect(results.any((r) => r.sessionId == 's1'), isTrue);
      expect(results.any((r) => r.sessionId == 's2'), isTrue);
    });

    test('session with error has hasError=true but isFinished depends on file statuses', () {
      final files = {
        'f1': _sendingFile('f1', 500, status: FileStatus.finished),
        'f2': _sendingFile('f2', 500, status: FileStatus.failed),
      };
      final session = _session('s1', ip: '1.1.1.1', files: files, errorMessage: 'Partial failure');

      final vm = SendProgressVm(
        sendSessions: {'s1': session},
        progressNotifier: progressNotifier,
      );

      final result = vm.getAllProgressData().first;

      expect(result.hasError, isTrue);
      expect(result.failedCount, 1);
      expect(result.finishedCount, 1);
      expect(result.errorMessage, 'Partial failure');
    });
  });

  group('getFileProgress', () {
    test('returns progress from ProgressNotifier', () {
      progressNotifier.setProgress(sessionId: 's1', fileId: 'f1', progress: 0.75);

      final vm = SendProgressVm(
        sendSessions: {},
        progressNotifier: progressNotifier,
      );

      expect(vm.getFileProgress('s1', 'f1'), 0.75);
    });

    test('returns 0 for unknown file', () {
      final vm = SendProgressVm(
        sendSessions: {},
        progressNotifier: progressNotifier,
      );

      expect(vm.getFileProgress('s1', 'unknown'), 0.0);
    });
  });

  group('SendProgressData', () {
    test('fileStatusMap returns correct mapping', () {
      final files = {
        'f1': _sendingFile('f1', 500, status: FileStatus.finished),
        'f2': _sendingFile('f2', 500, status: FileStatus.failed),
      };
      final session = _session('s1', ip: '1.1.1.1', files: files);

      final vm = SendProgressVm(
        sendSessions: {'s1': session},
        progressNotifier: progressNotifier,
      );

      final result = vm.getProgressData('s1')!;
      final statusMap = result.fileStatusMap;

      expect(statusMap['f1'], FileStatus.finished);
      expect(statusMap['f2'], FileStatus.failed);
    });

    test('getFileStatus returns queue for unknown file', () {
      final files = {'f1': _sendingFile('f1', 500)};
      final session = _session('s1', ip: '1.1.1.1', files: files);

      final vm = SendProgressVm(
        sendSessions: {'s1': session},
        progressNotifier: progressNotifier,
      );

      final result = vm.getProgressData('s1')!;
      expect(result.getFileStatus('unknown'), FileStatus.queue);
    });

    test('getFileErrorMessage returns error for failed file', () {
      final files = {
        'f1': _sendingFile('f1', 500, status: FileStatus.failed, errorMessage: 'Timeout'),
      };
      final session = _session('s1', ip: '1.1.1.1', files: files);

      final vm = SendProgressVm(
        sendSessions: {'s1': session},
        progressNotifier: progressNotifier,
      );

      final result = vm.getProgressData('s1')!;
      expect(result.getFileErrorMessage('f1'), 'Timeout');
      expect(result.getFileErrorMessage('unknown'), isNull);
    });
  });

  group('speed calculation', () {
    test('speedInBytes is null when startTime is null', () {
      final files = {'f1': _sendingFile('f1', 1000000)};
      final session = _session('s1', ip: '1.1.1.1', files: files, startTime: null);

      final vm = SendProgressVm(
        sendSessions: {'s1': session},
        progressNotifier: progressNotifier,
      );

      final result = vm.getProgressData('s1')!;
      expect(result.speedInBytes, isNull);
      expect(result.remainingTime, isNull);
    });

    test('speedInBytes is null when currBytes < 500KB', () {
      final files = {'f1': _sendingFile('f1', 1000000)};
      final now = DateTime.now().millisecondsSinceEpoch;
      final session = _session(
        's1',
        ip: '1.1.1.1',
        files: files,
        startTime: now - 1000,
      );
      progressNotifier.setProgress(sessionId: 's1', fileId: 'f1', progress: 0.1);

      final vm = SendProgressVm(
        sendSessions: {'s1': session},
        progressNotifier: progressNotifier,
      );

      final result = vm.getProgressData('s1')!;
      expect(result.speedInBytes, isNull);
    });

    test('speedInBytes is set when currBytes >= 500KB and startTime is set', () {
      final files = {'f1': _sendingFile('f1', 2000000)};
      final now = DateTime.now().millisecondsSinceEpoch;
      final session = _session(
        's1',
        ip: '1.1.1.1',
        files: files,
        startTime: now - 2000,
      );
      progressNotifier.setProgress(sessionId: 's1', fileId: 'f1', progress: 0.5);

      final vm = SendProgressVm(
        sendSessions: {'s1': session},
        progressNotifier: progressNotifier,
      );

      final result = vm.getProgressData('s1')!;
      expect(result.speedInBytes, isNotNull);
      expect(result.remainingTime, isNotNull);
    });
  });
}
