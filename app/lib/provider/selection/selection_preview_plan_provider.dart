import 'dart:convert' show utf8;
import 'dart:io';
import 'dart:typed_data';

import 'package:common/model/file_type.dart';
import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/model/ignored_file.dart';
import 'package:localsend_app/model/selection_preview_plan.dart';
import 'package:localsend_app/util/file_path_helper.dart';
import 'package:localsend_app/util/native/cache_helper.dart';
import 'package:localsend_app/util/native/channel/android_channel.dart' as android_channel;
import 'package:localsend_app/util/native/content_uri_helper.dart';
import 'package:localsend_app/util/native/cross_file_converters.dart';
import 'package:localsend_app/util/send_ignore.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:refena_flutter/refena_flutter.dart';
import 'package:share_handler/share_handler.dart';
import 'package:uuid/uuid.dart';

final _logger = Logger('SelectionPreviewPlan');
const _uuid = Uuid();

final selectionPreviewPlanProvider = ReduxProvider<SelectionPreviewPlanNotifier, SelectionPreviewPlan>((ref) {
  return SelectionPreviewPlanNotifier();
});

class SelectionPreviewPlanNotifier extends ReduxNotifier<SelectionPreviewPlan> {
  @override
  SelectionPreviewPlan init() => SelectionPreviewPlan.empty();
}

class _PlanResult {
  final List<CrossFile> selectedFiles;
  final List<IgnoredFile> ignoredFiles;

  const _PlanResult({required this.selectedFiles, required this.ignoredFiles});
}

class AddMessagePreviewAction extends ReduxAction<SelectionPreviewPlanNotifier, SelectionPreviewPlan> {
  final String message;
  final int? index;

  AddMessagePreviewAction({
    required this.message,
    this.index,
  });

  @override
  SelectionPreviewPlan reduce() {
    final List<int> bytes = utf8.encode(message);
    final file = CrossFile(
      name: '${_uuid.v4()}.txt',
      fileType: FileType.text,
      size: bytes.length,
      thumbnail: null,
      asset: null,
      path: null,
      bytes: bytes,
      lastModified: null,
      lastAccessed: null,
    );

    final newFiles = List<CrossFile>.from(state.selectedFiles);
    newFiles.insert(index ?? newFiles.length, file);

    return state.copyWith(
      selectedFiles: List.unmodifiable(newFiles),
    );
  }
}

class UpdateMessagePreviewAction extends ReduxAction<SelectionPreviewPlanNotifier, SelectionPreviewPlan> {
  final String message;
  final int index;

  UpdateMessagePreviewAction({
    required this.message,
    required this.index,
  });

  @override
  SelectionPreviewPlan reduce() {
    dispatch(RemoveFilePreviewAction(index));
    dispatch(AddMessagePreviewAction(message: message, index: index));
    return state;
  }
}

class AddBinaryPreviewAction extends ReduxAction<SelectionPreviewPlanNotifier, SelectionPreviewPlan> {
  final Uint8List bytes;
  final FileType fileType;
  final String fileName;

  AddBinaryPreviewAction({
    required this.bytes,
    required this.fileType,
    required this.fileName,
  });

  @override
  SelectionPreviewPlan reduce() {
    final file = CrossFile(
      name: fileName,
      fileType: fileType,
      size: bytes.length,
      thumbnail: fileType == FileType.image ? bytes : null,
      asset: null,
      path: null,
      bytes: bytes,
      lastModified: null,
      lastAccessed: null,
    );

    return state.copyWith(
      selectedFiles: List.unmodifiable([...state.selectedFiles, file]),
    );
  }
}

class AddFilesPreviewAction<T> extends AsyncReduxAction<SelectionPreviewPlanNotifier, SelectionPreviewPlan> {
  final Iterable<T> files;
  final Future<CrossFile> Function(T) converter;

  AddFilesPreviewAction({
    required this.files,
    required this.converter,
  });

  @override
  Future<SelectionPreviewPlan> reduce() async {
    final newFiles = <CrossFile>[];
    for (final file in files) {
      final crossFile = await converter(file);
      final isAlreadySelected = state.selectedFiles.any((element) => element.isSameFile(otherFile: crossFile));
      if (!isAlreadySelected) {
        newFiles.add(crossFile);
      }
    }
    return state.copyWith(
      selectedFiles: List.unmodifiable([...state.selectedFiles, ...newFiles]),
    );
  }
}

class AddDirectoryPreviewAction extends AsyncReduxAction<SelectionPreviewPlanNotifier, SelectionPreviewPlan> {
  final String directoryPath;

  AddDirectoryPreviewAction(this.directoryPath);

  @override
  Future<SelectionPreviewPlan> reduce() async {
    _logger.info('Reading files in $directoryPath');
    final newFiles = <CrossFile>[];
    final newIgnored = <IgnoredFile>[];
    final directoryName = p.basename(directoryPath);
    final sendIgnore = SendIgnore();

    await for (final entity in Directory(directoryPath).list(recursive: true)) {
      if (entity is File) {
        final innerRelative = p.relative(entity.path, from: directoryPath).replaceAll('\\', '/');
        final relative = '$directoryName/$innerRelative';

        if (sendIgnore.isIgnoreFile(p.basename(entity.path))) {
          sendIgnore.loadIgnoreContent(
            parentPath: innerRelative.contains('/') ? p.dirname(innerRelative) : null,
            ignoreContents: await entity.readAsLines(),
          );
          _logger.info('Loaded ignore file: $innerRelative');
          continue;
        } else if (sendIgnore.isIgnored(innerRelative)) {
          final matched = sendIgnore.matchedRule(innerRelative) ?? '';
          _logger.info('Ignored: $innerRelative (matched: $matched)');
          newIgnored.add(IgnoredFile(
            name: relative,
            relativePath: innerRelative,
            size: entity.lengthSync(),
            matchedRule: matched,
            path: entity.path,
          ));
          continue;
        }

        _logger.info('Add file $relative');

        final file = CrossFile(
          name: relative,
          fileType: relative.guessFileType(),
          size: entity.lengthSync(),
          thumbnail: null,
          asset: null,
          path: entity.path,
          bytes: null,
          lastModified: entity.lastModifiedSync().toUtc(),
          lastAccessed: entity.lastAccessedSync().toUtc(),
        );

        final isAlreadySelected = state.selectedFiles.any((element) => element.isSameFile(otherFile: file));
        if (!isAlreadySelected) {
          newFiles.add(file);
        }
      }
    }

    return state.copyWith(
      selectedFiles: List.unmodifiable([...state.selectedFiles, ...newFiles]),
      ignoredFiles: List.unmodifiable([...state.ignoredFiles, ...newIgnored]),
    );
  }
}

class AddAndroidDirectoryPreviewAction extends AsyncReduxAction<SelectionPreviewPlanNotifier, SelectionPreviewPlan> {
  final android_channel.PickDirectoryResult result;

  AddAndroidDirectoryPreviewAction(this.result);

  @override
  Future<SelectionPreviewPlan> reduce() async {
    final newFiles = <CrossFile>[];
    _logger.info('Reading files in ${result.directoryUri}');

    final basePath = ContentUriHelper.getPathFromTreeUri(result.directoryUri);
    if (basePath == null) {
      _logger.warning('Could not get base path from ${result.directoryUri}');
      return state;
    }
    final folderName = ContentUriHelper.getEntityNameFromPath(basePath);
    if (folderName == null) {
      _logger.warning('Could not get folder name from $basePath');
      return state;
    }

    for (final file in result.files) {
      final relative = ContentUriHelper.guessRelativePathFromPickedFileContentUri(
        folderContentUri: result.directoryUri,
        basePath: basePath,
        folderName: folderName,
        uri: file.uri,
      );
      if (relative == null) {
        _logger.warning('Could not get relative path from ${file.uri}');
        continue;
      }
      _logger.info('Add file $relative (${file.uri})');

      final crossFile = CrossFile(
        name: relative,
        fileType: file.name.guessFileType(),
        size: file.size,
        thumbnail: null,
        asset: null,
        path: file.uri,
        bytes: null,
        lastModified: DateTime.fromMillisecondsSinceEpoch(file.lastModified, isUtc: true),
        lastAccessed: null,
      );

      final isAlreadySelected = state.selectedFiles.any((element) => element.isSameFile(otherFile: crossFile));
      if (!isAlreadySelected) {
        newFiles.add(crossFile);
      }
    }

    return state.copyWith(
      selectedFiles: List.unmodifiable([...state.selectedFiles, ...newFiles]),
    );
  }
}

class RemoveFilePreviewAction extends ReduxAction<SelectionPreviewPlanNotifier, SelectionPreviewPlan> with GlobalActions {
  final int index;

  RemoveFilePreviewAction(this.index);

  @override
  SelectionPreviewPlan reduce() {
    final newFiles = List<CrossFile>.from(state.selectedFiles)..removeAt(index);
    return state.copyWith(
      selectedFiles: List.unmodifiable(newFiles),
    );
  }

  @override
  void after() {
    if (state.selectedFiles.isEmpty) {
      global.dispatchAsync(ClearCacheAction());
    }
  }
}

class LoadSelectionFromArgsPreviewAction extends AsyncReduxActionWithResult<SelectionPreviewPlanNotifier, SelectionPreviewPlan, bool> {
  final List<String> args;

  LoadSelectionFromArgsPreviewAction(this.args);

  @override
  Future<(SelectionPreviewPlan, bool)> reduce() async {
    bool filesAdded = false;
    bool nextShare = false;
    bool nextText = false;

    for (final arg in args) {
      if (arg == '--share') {
        nextShare = true;
        continue;
      }
      if (arg == '--text' || arg == '-t') {
        nextText = true;
        continue;
      }
      if (nextShare) {
        nextShare = false;
        final json = jsonDecode(arg);
        final SharedMedia payload = SharedMedia.decode(json);
        final message = payload.content;
        if (message != null && message.trim().isNotEmpty) {
          dispatch(AddMessagePreviewAction(message: message));
        }
        await dispatchAsync(
          AddFilesPreviewAction(
            files: payload.attachments?.where((a) => a != null).cast<SharedAttachment>() ?? <SharedAttachment>[],
            converter: CrossFileConverters.convertSharedAttachment,
          ),
        );
        filesAdded = true;
        continue;
      }
      if (nextText) {
        nextText = false;
        if (arg.trim().isNotEmpty) {
          dispatch(AddMessagePreviewAction(message: arg.trim()));
          filesAdded = true;
        }
        continue;
      }
      if (arg.startsWith('-')) {
        continue;
      }

      final file = File(arg);
      final directory = Directory(arg);

      if (file.existsSync()) {
        await dispatchAsync(
          AddFilesPreviewAction(
            files: [file],
            converter: CrossFileConverters.convertFile,
          ),
        );
        filesAdded = true;
      } else if (directory.existsSync()) {
        await dispatchAsync(AddDirectoryPreviewAction(arg));
        filesAdded = true;
      }
    }

    return (state, filesAdded);
  }
}

class ClearSelectionPreviewAction extends ReduxAction<SelectionPreviewPlanNotifier, SelectionPreviewPlan> with GlobalActions {
  @override
  SelectionPreviewPlan reduce() {
    return SelectionPreviewPlan.empty();
  }

  @override
  void after() {
    global.dispatchAsync(ClearCacheAction());
  }
}
