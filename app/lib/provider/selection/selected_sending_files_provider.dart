import 'dart:convert' show jsonDecode, utf8;
import 'dart:io';
import 'dart:typed_data';

import 'package:common/model/file_type.dart';
import 'package:file_selector/file_selector.dart';
import 'package:localsend_app/model/cross_file.dart';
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

export 'package:localsend_app/util/file_path_helper.dart' show normalizePath, normalizePathSync;

final _logger = Logger('SelectedSendingFiles');
const _uuid = Uuid();

final selectedSendingFilesProvider = ReduxProvider<SelectedSendingFilesNotifier, List<CrossFile>>((ref) {
  return SelectedSendingFilesNotifier();
});

class SelectedSendingFilesNotifier extends ReduxNotifier<List<CrossFile>> {
  @override
  List<CrossFile> init() => [];
}

bool get _isCaseInsensitiveFileSystem {
  return Platform.isWindows || Platform.isMacOS;
}

String? _getDedupeKey(CrossFile file) {
  final path = file.path;
  if (path == null) {
    return null;
  }
  final normalized = normalizePathSync(path);
  if (_isCaseInsensitiveFileSystem) {
    return normalized.toLowerCase();
  }
  return normalized;
}

List<CrossFile> _deduplicateFiles({
  required List<CrossFile> existingFiles,
  required List<CrossFile> newFiles,
}) {
  final uniqueFiles = <CrossFile>[];
  final seenKeys = <String?>{};

  for (final file in existingFiles) {
    seenKeys.add(_getDedupeKey(file));
  }

  for (final file in newFiles) {
    final key = _getDedupeKey(file);
    final isDuplicate = key != null && seenKeys.contains(key);
    if (!isDuplicate) {
      uniqueFiles.add(file);
      if (key != null) {
        seenKeys.add(key);
      }
    }
  }

  return uniqueFiles;
}

class _AddCrossFilesInternalAction extends ReduxAction<SelectedSendingFilesNotifier, List<CrossFile>> {
  final List<CrossFile> files;

  _AddCrossFilesInternalAction(this.files);

  @override
  List<CrossFile> reduce() {
    final uniqueFiles = _deduplicateFiles(
      existingFiles: state,
      newFiles: files,
    );

    if (uniqueFiles.isEmpty) {
      return state;
    }

    return List.unmodifiable([
      ...state,
      ...uniqueFiles,
    ]);
  }
}

Future<List<CrossFile>> _processFileSystemPaths({
  required List<Object> paths,
  required SendIgnore sendIgnore,
}) async {
  final results = <CrossFile>[];
  final seenDedupeKeys = <String>{};

  for (final entry in paths) {
    String? path;
    XFile? xFile;

    if (entry is String) {
      path = entry;
    } else if (entry is XFile) {
      xFile = entry;
      path = entry.path;
    } else {
      continue;
    }

    if (path == null) {
      continue;
    }

    final normalizedPath = await normalizePath(path);
    final dedupeKey = _getInputDedupeKey(normalizedPath);

    if (seenDedupeKeys.contains(dedupeKey)) {
      continue;
    }

    final file = File(normalizedPath);
    final directory = Directory(normalizedPath);

    if (await directory.exists()) {
      seenDedupeKeys.add(dedupeKey);
      _logger.info('Reading files in directory: $normalizedPath');
      final directoryName = p.basename(normalizedPath);
      await for (final entity in directory.list(recursive: true)) {
        if (entity is File) {
          final entityNormalized = await normalizePath(entity.path);
          final entityDedupeKey = _getInputDedupeKey(entityNormalized);
          if (seenDedupeKeys.contains(entityDedupeKey)) {
            continue;
          }
          seenDedupeKeys.add(entityDedupeKey);

          final innerRelative = p.relative(entity.path, from: normalizedPath).replaceAll('\\', '/');
          final relative = '$directoryName/$innerRelative';

          if (sendIgnore.isIgnoreFile(p.basename(entity.path))) {
            sendIgnore.loadIgnoreContent(
              parentPath: innerRelative.contains('/') ? p.dirname(innerRelative) : null,
              ignoreContents: await entity.readAsLines(),
            );
            _logger.info('Loaded ignore file: $innerRelative');
            continue;
          } else if (sendIgnore.isIgnored(innerRelative)) {
            _logger.info('Ignored: $innerRelative');
            continue;
          }

          _logger.info('Add file $relative');
          results.add(CrossFile(
            name: relative,
            fileType: relative.guessFileType(),
            size: entity.lengthSync(),
            thumbnail: null,
            asset: null,
            path: entity.path,
            bytes: null,
            lastModified: entity.lastModifiedSync().toUtc(),
            lastAccessed: entity.lastAccessedSync().toUtc(),
          ));
        }
      }
    } else if (await file.exists()) {
      seenDedupeKeys.add(dedupeKey);
      final crossFile = xFile != null
          ? await CrossFileConverters.convertXFile(xFile)
          : await CrossFileConverters.convertFile(file);
      results.add(crossFile);
    }
  }

  return results;
}

class AddMessageAction extends ReduxAction<SelectedSendingFilesNotifier, List<CrossFile>> {
  final String message;
  final int? index;

  AddMessageAction({
    required this.message,
    this.index,
  });

  @override
  List<CrossFile> reduce() {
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

    return List.unmodifiable(
      [
        ...state,
      ]..insert(index ?? state.length, file),
    );
  }
}

class UpdateMessageAction extends ReduxAction<SelectedSendingFilesNotifier, List<CrossFile>> {
  final String message;
  final int index;

  UpdateMessageAction({
    required this.message,
    required this.index,
  });

  @override
  List<CrossFile> reduce() {
    dispatch(RemoveSelectedFileAction(index));
    dispatch(AddMessageAction(message: message, index: index));
    return state;
  }
}

String _getInputDedupeKey(String normalizedPath) {
  if (_isCaseInsensitiveFileSystem) {
    return normalizedPath.toLowerCase();
  }
  return normalizedPath;
}

class AddSelectionInputAction extends AsyncReduxAction<SelectedSendingFilesNotifier, List<CrossFile>> {
  final List<Object> inputs;

  AddSelectionInputAction(this.inputs);

  @override
  Future<List<CrossFile>> reduce() async {
    final sendIgnore = SendIgnore();
    final allFiles = <CrossFile>[];

    final pathInputs = <Object>[];
    final directCrossFiles = <CrossFile>[];
    final textMessages = <String>[];
    final seenDedupeKeys = <String>{};

    for (final input in inputs) {
      if (input is XFile) {
        final normalizedPath = normalizePathSync(input.path);
        final dedupeKey = _getInputDedupeKey(normalizedPath);
        if (!seenDedupeKeys.contains(dedupeKey)) {
          seenDedupeKeys.add(dedupeKey);
          pathInputs.add(input);
        }
      } else if (input is CrossFile) {
        directCrossFiles.add(input);
      } else if (input is String) {
        final normalized = await normalizePath(input);
        if (normalized.isEmpty) {
          continue;
        }
        final dedupeKey = _getInputDedupeKey(normalized);
        if (seenDedupeKeys.contains(dedupeKey)) {
          continue;
        }
        final file = File(normalized);
        final directory = Directory(normalized);
        if (await file.exists() || await directory.exists()) {
          seenDedupeKeys.add(dedupeKey);
          pathInputs.add(normalized);
        } else {
          textMessages.add(input.trim());
        }
      }
    }

    if (pathInputs.isNotEmpty) {
      allFiles.addAll(await _processFileSystemPaths(
        paths: pathInputs,
        sendIgnore: sendIgnore,
      ));
    }

    allFiles.addAll(directCrossFiles);

    for (final message in textMessages) {
      dispatch(AddMessageAction(message: message));
    }

    if (allFiles.isNotEmpty) {
      return await dispatchAsync(_AddCrossFilesInternalAction(allFiles));
    }

    return state;
  }
}

class AddPathsAction extends AsyncReduxAction<SelectedSendingFilesNotifier, List<CrossFile>> {
  final List<Object> paths;

  AddPathsAction(this.paths);

  @override
  Future<List<CrossFile>> reduce() async {
    return await dispatchAsync(AddSelectionInputAction(paths));
  }
}

class AddFilesAction<T> extends AsyncReduxAction<SelectedSendingFilesNotifier, List<CrossFile>> {
  final Iterable<T> files;
  final Future<CrossFile> Function(T) converter;

  AddFilesAction({
    required this.files,
    required this.converter,
  });

  @override
  Future<List<CrossFile>> reduce() async {
    final inputs = <Object>[];

    for (final file in files) {
      if (file is String) {
        inputs.add(file);
      } else if (file is XFile) {
        inputs.add(file);
      } else if (file is File) {
        inputs.add(file.path);
      } else {
        final crossFile = await converter(file);
        inputs.add(crossFile);
      }
    }

    return await dispatchAsync(AddSelectionInputAction(inputs));
  }
}

class AddBinaryAction extends AsyncReduxAction<SelectedSendingFilesNotifier, List<CrossFile>> {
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

    return await dispatchAsync(AddSelectionInputAction([file]));
  }
}

class AddDirectoryAction extends AsyncReduxAction<SelectedSendingFilesNotifier, List<CrossFile>> {
  final String directoryPath;

  AddDirectoryAction(this.directoryPath);

  @override
  Future<List<CrossFile>> reduce() async {
    return await dispatchAsync(AddSelectionInputAction([directoryPath]));
  }
}

class AddAndroidDirectoryAction extends AsyncReduxAction<SelectedSendingFilesNotifier, List<CrossFile>> {
  final android_channel.PickDirectoryResult result;

  AddAndroidDirectoryAction(this.result);

  @override
  Future<List<CrossFile>> reduce() async {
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

      newFiles.add(CrossFile(
        name: relative,
        fileType: file.name.guessFileType(),
        size: file.size,
        thumbnail: null,
        asset: null,
        path: file.uri,
        bytes: null,
        lastModified: DateTime.fromMillisecondsSinceEpoch(file.lastModified, isUtc: true),
        lastAccessed: null,
      ));
    }

    return await dispatchAsync(AddSelectionInputAction(newFiles));
  }
}

class RemoveSelectedFileAction extends ReduxAction<SelectedSendingFilesNotifier, List<CrossFile>> with GlobalActions {
  final int index;

  RemoveSelectedFileAction(this.index);

  @override
  List<CrossFile> reduce() {
    return List<CrossFile>.unmodifiable([...state]..removeAt(index));
  }

  @override
  void after() {
    if (state.isEmpty) {
      global.dispatchAsync(ClearCacheAction());
    }
  }
}

class LoadSelectionFromArgsAction extends AsyncReduxActionWithResult<SelectedSendingFilesNotifier, List<CrossFile>, bool> {
  final List<String> args;

  LoadSelectionFromArgsAction(this.args);

  @override
  Future<(List<CrossFile>, bool)> reduce() async {
    bool filesAdded = false;
    bool nextShare = false;
    bool nextText = false;
    final rawPaths = <String>[];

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
          dispatch(AddMessageAction(message: message));
        }
        final attachments = payload.attachments?.where((a) => a != null).cast<SharedAttachment>() ?? <SharedAttachment>[];
        for (final attachment in attachments) {
          rawPaths.add(attachment.path);
        }
        filesAdded = true;
        continue;
      }
      if (nextText) {
        nextText = false;
        if (arg.trim().isNotEmpty) {
          dispatch(AddMessageAction(message: arg.trim()));
          filesAdded = true;
        }
        continue;
      }
      if (arg.startsWith('-')) {
        continue;
      }

      rawPaths.add(arg);
      filesAdded = true;
    }

    if (rawPaths.isNotEmpty) {
      await dispatchAsync(AddSelectionInputAction(rawPaths));
    }

    return (state, filesAdded);
  }
}

class ClearSelectionAction extends ReduxAction<SelectedSendingFilesNotifier, List<CrossFile>> with GlobalActions {
  @override
  List<CrossFile> reduce() {
    return const [];
  }

  @override
  void after() {
    global.dispatchAsync(ClearCacheAction());
  }
}
