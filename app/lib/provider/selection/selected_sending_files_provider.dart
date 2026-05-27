// DEPRECATED COMPATIBILITY LAYER - DO NOT USE IN NEW CODE
// Use selectionPreviewPlanProvider and *Preview Actions directly for all new code.
// Migrate existing usages when possible.
//
// This file provides:
// - A read-only ViewProvider that derives from selectionPreviewPlanProvider
// - Deprecated Action wrappers that delegate to the new system
//
// Lint warning: This import path is deprecated. See analysis_options.yaml.

import 'dart:async';
import 'dart:typed_data';

import 'package:common/model/file_type.dart';
import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/provider/selection/selection_preview_plan_provider.dart';
import 'package:localsend_app/util/native/channel/android_channel.dart' as android_channel;
import 'package:refena_flutter/refena_flutter.dart';

/// **DEPRECATED** - Use [selectionPreviewPlanProvider] directly.
///
/// Read-only backward-compatible provider that returns just the selected files list.
/// This is a ViewProvider (derived) - you cannot dispatch Actions to it.
/// All file operations must go through selectionPreviewPlanProvider.
@Deprecated('Use selectionPreviewPlanProvider instead')
final selectedSendingFilesProvider = ViewProvider((ref) {
  return ref.watch(selectionPreviewPlanProvider).selectedFiles;
});

// ---------------------------------------------------------------------------
// Deprecated Action wrappers
// These work ONLY with dispatchAsyncTakeResult / dispatchAsync on GLOBAL ref
// and internally delegate to the new *Preview Actions.
// ---------------------------------------------------------------------------

@Deprecated('Use AddMessagePreviewAction on selectionPreviewPlanProvider instead')
class AddMessageAction extends AsyncGlobalActionWithResult<List<CrossFile>> {
  final String message;
  final int? index;

  AddMessageAction({
    required this.message,
    this.index,
  });

  @override
  Future<List<CrossFile>> reduce() async {
    await ref.global.dispatchAsync(AddMessagePreviewAction(message: message, index: index));
    return ref.global.read(selectionPreviewPlanProvider).selectedFiles;
  }
}

@Deprecated('Use UpdateMessagePreviewAction on selectionPreviewPlanProvider instead')
class UpdateMessageAction extends AsyncGlobalActionWithResult<List<CrossFile>> {
  final String message;
  final int index;

  UpdateMessageAction({
    required this.message,
    required this.index,
  });

  @override
  Future<List<CrossFile>> reduce() async {
    await ref.global.dispatchAsync(UpdateMessagePreviewAction(message: message, index: index));
    return ref.global.read(selectionPreviewPlanProvider).selectedFiles;
  }
}

@Deprecated('Use AddBinaryPreviewAction on selectionPreviewPlanProvider instead')
class AddBinaryAction extends AsyncGlobalActionWithResult<List<CrossFile>> {
  final Uint8List bytes;
  final FileType fileType;
  final String fileName;

  AddBinaryAction({
    required this.bytes,
    required this.fileType,
    required this.fileName,
  });

  @override
  Future<List<CrossFile>> reduce() async {
    await ref.global.dispatchAsync(AddBinaryPreviewAction(
      bytes: bytes,
      fileType: fileType,
      fileName: fileName,
    ));
    return ref.global.read(selectionPreviewPlanProvider).selectedFiles;
  }
}

@Deprecated('Use AddFilesPreviewAction on selectionPreviewPlanProvider instead')
class AddFilesAction<T> extends AsyncGlobalActionWithResult<List<CrossFile>> {
  final Iterable<T> files;
  final Future<CrossFile> Function(T) converter;

  AddFilesAction({
    required this.files,
    required this.converter,
  });

  @override
  Future<List<CrossFile>> reduce() async {
    await ref.global.dispatchAsync(AddFilesPreviewAction<T>(files: files, converter: converter));
    return ref.global.read(selectionPreviewPlanProvider).selectedFiles;
  }
}

@Deprecated('Use AddDirectoryPreviewAction on selectionPreviewPlanProvider instead')
class AddDirectoryAction extends AsyncGlobalActionWithResult<List<CrossFile>> {
  final String directoryPath;

  AddDirectoryAction(this.directoryPath);

  @override
  Future<List<CrossFile>> reduce() async {
    await ref.global.dispatchAsync(AddDirectoryPreviewAction(directoryPath));
    return ref.global.read(selectionPreviewPlanProvider).selectedFiles;
  }
}

@Deprecated('Use AddAndroidDirectoryPreviewAction on selectionPreviewPlanProvider instead')
class AddAndroidDirectoryAction extends AsyncGlobalActionWithResult<List<CrossFile>> {
  final android_channel.PickDirectoryResult result;

  AddAndroidDirectoryAction(this.result);

  @override
  Future<List<CrossFile>> reduce() async {
    await ref.global.dispatchAsync(AddAndroidDirectoryPreviewAction(result));
    return ref.global.read(selectionPreviewPlanProvider).selectedFiles;
  }
}

@Deprecated('Use RemoveFilePreviewAction on selectionPreviewPlanProvider instead')
class RemoveSelectedFileAction extends AsyncGlobalActionWithResult<List<CrossFile>> {
  final int index;

  RemoveSelectedFileAction(this.index);

  @override
  Future<List<CrossFile>> reduce() async {
    await ref.global.dispatchAsync(RemoveFilePreviewAction(index));
    return ref.global.read(selectionPreviewPlanProvider).selectedFiles;
  }
}

@Deprecated('Use LoadSelectionFromArgsPreviewAction on selectionPreviewPlanProvider instead')
class LoadSelectionFromArgsAction extends AsyncGlobalActionWithResult<bool> {
  final List<String> args;

  LoadSelectionFromArgsAction(this.args);

  @override
  Future<bool> reduce() async {
    return await ref.global.dispatchAsyncTakeResult<bool>(LoadSelectionFromArgsPreviewAction(args));
  }
}

@Deprecated('Use ClearSelectionPreviewAction on selectionPreviewPlanProvider instead')
class ClearSelectionAction extends AsyncGlobalActionWithResult<List<CrossFile>> {
  @override
  Future<List<CrossFile>> reduce() async {
    await ref.global.dispatchAsync(ClearSelectionPreviewAction());
    return ref.global.read(selectionPreviewPlanProvider).selectedFiles;
  }
}
