import 'dart:io';

import 'package:collection/collection.dart';
import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/model/persistence/receive_history_entry.dart';
import 'package:localsend_app/pages/home_page.dart';
import 'package:localsend_app/provider/history/history_filter_provider.dart';
import 'package:localsend_app/provider/history/history_selection_provider.dart';
import 'package:localsend_app/provider/selection/selected_sending_files_provider.dart';
import 'package:logging/logging.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';

final _logger = Logger('HistoryResend');

class ResendFileItem {
  final String entryId;
  final String fileName;
  final String? path;
  final FileType fileType;

  const ResendFileItem({
    required this.entryId,
    required this.fileName,
    this.path,
    required this.fileType,
  });

  factory ResendFileItem.fromEntry(ReceiveHistoryEntry entry) {
    return ResendFileItem(
      entryId: entry.id,
      fileName: entry.fileName,
      path: entry.path,
      fileType: entry.fileType,
    );
  }
}

class ResendResult {
  final int totalCount;
  final int successCount;
  final int skippedCount;
  final int invalidCount;
  final int messageCount;
  final List<ResendFileItem> successFiles;
  final List<ResendFileItem> invalidFiles;
  final List<ResendFileItem> duplicateFiles;
  final List<ResendFileItem> messageFiles;

  const ResendResult({
    required this.totalCount,
    required this.successCount,
    required this.skippedCount,
    required this.invalidCount,
    required this.messageCount,
    required this.successFiles,
    required this.invalidFiles,
    required this.duplicateFiles,
    required this.messageFiles,
  });

  bool get hasErrors => invalidCount > 0;

  bool get hasWarnings => skippedCount > 0;

  bool get hasIssues => hasErrors || hasWarnings;

  bool get allSuccess => successCount == totalCount && invalidCount == 0 && skippedCount == 0;
}

final historyResendProvider = ReduxProvider<HistoryResendService, AsyncValue<ResendResult?>>((ref) {
  return HistoryResendService();
});

class HistoryResendService extends ReduxNotifier<AsyncValue<ResendResult?>> {
  @override
  AsyncValue<ResendResult?> init() => const AsyncValue.data(null);

  Future<CrossFile?> _convertEntryToCrossFile(ReceiveHistoryEntry entry) async {
    if (entry.isMessage) {
      return null;
    }

    if (entry.path == null || !entry.fileExists) {
      return null;
    }

    try {
      final file = File(entry.path!);
      final stat = await file.stat();
      return CrossFile(
        name: entry.fileName,
        fileType: entry.fileType,
        size: stat.size,
        thumbnail: null,
        asset: null,
        path: entry.path!,
        bytes: null,
        lastModified: stat.modified.toUtc(),
        lastAccessed: stat.accessed.toUtc(),
        fromHistory: true,
        historyEntryId: entry.id,
      );
    } catch (e) {
      _logger.warning('Failed to convert history entry to CrossFile: ${entry.fileName}', e);
      return null;
    }
  }

  void reset() {
    state = const AsyncValue.data(null);
  }
}

class ResendSingleEntryAction extends AsyncGlobalReduxActionWithResult<ResendResult?> {
  final ReceiveHistoryEntry entry;
  final bool navigateToSendTab;

  ResendSingleEntryAction({
    required this.entry,
    this.navigateToSendTab = true,
  });

  @override
  Future<ResendResult?> reduce() async {
    final resendService = ref.notifier(historyResendProvider);
    resendService.state = const AsyncValue.loading();

    try {
      final successFiles = <ResendFileItem>[];
      final invalidFiles = <ResendFileItem>[];
      final duplicateFiles = <ResendFileItem>[];
      final messageFiles = <ResendFileItem>[];

      if (entry.isMessage) {
        ref.redux(selectedSendingFilesProvider).dispatch(AddMessageAction(
          message: entry.fileName,
          historyEntryId: entry.id,
        ));
        messageFiles.add(ResendFileItem.fromEntry(entry));
      } else if (entry.path != null && entry.fileExists) {
        final crossFile = await resendService._convertEntryToCrossFile(entry);
        if (crossFile != null) {
          final isAlreadySelected = ref.read(selectedSendingFilesProvider).any(
                (f) => f.path == crossFile.path || f.name == crossFile.name,
              );
          if (!isAlreadySelected) {
            ref.redux(selectedSendingFilesProvider).dispatch(AddFilesAction(
              files: [crossFile],
              converter: (f) async => f,
            ));
            successFiles.add(ResendFileItem.fromEntry(entry));
          } else {
            duplicateFiles.add(ResendFileItem.fromEntry(entry));
          }
        } else {
          invalidFiles.add(ResendFileItem.fromEntry(entry));
        }
      } else {
        invalidFiles.add(ResendFileItem.fromEntry(entry));
      }

      final result = ResendResult(
        totalCount: 1,
        successCount: successFiles.length + messageFiles.length,
        skippedCount: duplicateFiles.length,
        invalidCount: invalidFiles.length,
        messageCount: messageFiles.length,
        successFiles: successFiles,
        invalidFiles: invalidFiles,
        duplicateFiles: duplicateFiles,
        messageFiles: messageFiles,
      );

      resendService.state = AsyncValue.data(result);

      if (navigateToSendTab && (successFiles.isNotEmpty || messageFiles.isNotEmpty)) {
        _navigateToSendTab();
      }

      return result;
    } catch (e) {
      resendService.state = AsyncValue.error(e, StackTrace.current);
      return null;
    }
  }

  void _navigateToSendTab() {
    final context = Routerino.context;
    if (context.mounted) {
      context.pushRootImmediately(() => const HomePage(initialTab: HomeTab.send, appStart: false));
    }
  }
}

class ResendSelectedEntriesAction extends AsyncGlobalReduxActionWithResult<ResendResult?> {
  final bool navigateToSendTab;

  ResendSelectedEntriesAction({
    this.navigateToSendTab = true,
  });

  @override
  Future<ResendResult?> reduce() async {
    final selectedEntries = ref.read(selectedHistoryEntriesProvider);
    final resendService = ref.notifier(historyResendProvider);

    if (selectedEntries.isEmpty) {
      return null;
    }

    resendService.state = const AsyncValue.loading();

    try {
      final successFiles = <ResendFileItem>[];
      final invalidFiles = <ResendFileItem>[];
      final duplicateFiles = <ResendFileItem>[];
      final messageFiles = <ResendFileItem>[];
      final crossFilesToAdd = <CrossFile>[];

      for (final entry in selectedEntries) {
        if (entry.isMessage) {
          ref.redux(selectedSendingFilesProvider).dispatch(AddMessageAction(
            message: entry.fileName,
            historyEntryId: entry.id,
          ));
          messageFiles.add(ResendFileItem.fromEntry(entry));
        } else if (entry.path != null && entry.fileExists) {
          final crossFile = await resendService._convertEntryToCrossFile(entry);
          if (crossFile != null) {
            final isAlreadySelected = ref.read(selectedSendingFilesProvider).any(
                  (f) => f.path == crossFile.path || f.name == crossFile.name,
                );
            if (!isAlreadySelected) {
              crossFilesToAdd.add(crossFile);
              successFiles.add(ResendFileItem.fromEntry(entry));
            } else {
              duplicateFiles.add(ResendFileItem.fromEntry(entry));
            }
          } else {
            invalidFiles.add(ResendFileItem.fromEntry(entry));
          }
        } else {
          invalidFiles.add(ResendFileItem.fromEntry(entry));
        }
      }

      for (final message in messagesToAdd) {
        ref.redux(selectedSendingFilesProvider).dispatch(AddMessageAction(message: message));
      }

      if (crossFilesToAdd.isNotEmpty) {
        ref.redux(selectedSendingFilesProvider).dispatch(AddFilesAction(
          files: crossFilesToAdd,
          converter: (f) async => f,
        ));
      }

      final result = ResendResult(
        totalCount: selectedEntries.length,
        successCount: successFiles.length + messageFiles.length,
        skippedCount: duplicateFiles.length,
        invalidCount: invalidFiles.length,
        messageCount: messageFiles.length,
        successFiles: successFiles,
        invalidFiles: invalidFiles,
        duplicateFiles: duplicateFiles,
        messageFiles: messageFiles,
      );

      resendService.state = AsyncValue.data(result);

      if (navigateToSendTab && (successFiles.isNotEmpty || messageFiles.isNotEmpty)) {
        _navigateToSendTab();
      }

      return result;
    } catch (e) {
      resendService.state = AsyncValue.error(e, StackTrace.current);
      return null;
    }
  }

  void _navigateToSendTab() {
    final context = Routerino.context;
    if (context.mounted) {
      context.pushRootImmediately(() => const HomePage(initialTab: HomeTab.send, appStart: false));
    }
  }
}

class ResendFilteredEntriesAction extends AsyncGlobalReduxActionWithResult<ResendResult?> {
  final bool navigateToSendTab;

  ResendFilteredEntriesAction({
    this.navigateToSendTab = true,
  });

  @override
  Future<ResendResult?> reduce() async {
    final filteredEntries = ref.read(filteredHistoryProvider);
    final resendService = ref.notifier(historyResendProvider);

    if (filteredEntries.isEmpty) {
      return null;
    }

    resendService.state = const AsyncValue.loading();

    try {
      final successFiles = <ResendFileItem>[];
      final invalidFiles = <ResendFileItem>[];
      final duplicateFiles = <ResendFileItem>[];
      final messageFiles = <ResendFileItem>[];
      final crossFilesToAdd = <CrossFile>[];

      for (final entry in filteredEntries) {
        if (entry.isMessage) {
          ref.redux(selectedSendingFilesProvider).dispatch(AddMessageAction(
            message: entry.fileName,
            historyEntryId: entry.id,
          ));
          messageFiles.add(ResendFileItem.fromEntry(entry));
        } else if (entry.path != null && entry.fileExists) {
          final crossFile = await resendService._convertEntryToCrossFile(entry);
          if (crossFile != null) {
            final isAlreadySelected = ref.read(selectedSendingFilesProvider).any(
                  (f) => f.path == crossFile.path || f.name == crossFile.name,
                );
            if (!isAlreadySelected) {
              crossFilesToAdd.add(crossFile);
              successFiles.add(ResendFileItem.fromEntry(entry));
            } else {
              duplicateFiles.add(ResendFileItem.fromEntry(entry));
            }
          } else {
            invalidFiles.add(ResendFileItem.fromEntry(entry));
          }
        } else {
          invalidFiles.add(ResendFileItem.fromEntry(entry));
        }
      }

      if (crossFilesToAdd.isNotEmpty) {
        ref.redux(selectedSendingFilesProvider).dispatch(AddFilesAction(
          files: crossFilesToAdd,
          converter: (f) async => f,
        ));
      }

      final result = ResendResult(
        totalCount: filteredEntries.length,
        successCount: successFiles.length + messageFiles.length,
        skippedCount: duplicateFiles.length,
        invalidCount: invalidFiles.length,
        messageCount: messageFiles.length,
        successFiles: successFiles,
        invalidFiles: invalidFiles,
        duplicateFiles: duplicateFiles,
        messageFiles: messageFiles,
      );

      resendService.state = AsyncValue.data(result);

      if (navigateToSendTab && (successFiles.isNotEmpty || messageFiles.isNotEmpty)) {
        _navigateToSendTab();
      }

      return result;
    } catch (e) {
      resendService.state = AsyncValue.error(e, StackTrace.current);
      return null;
    }
  }

  void _navigateToSendTab() {
    final context = Routerino.context;
    if (context.mounted) {
      context.pushRootImmediately(() => const HomePage(initialTab: HomeTab.send, appStart: false));
    }
  }
}

class ClearResendResultAction extends ReduxAction<HistoryResendService, AsyncValue<ResendResult?>> {
  @override
  AsyncValue<ResendResult?> reduce() {
    return const AsyncValue.data(null);
  }
}
