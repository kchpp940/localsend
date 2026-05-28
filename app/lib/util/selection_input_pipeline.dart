import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:common/model/file_type.dart';
import 'package:device_apps/device_apps.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/util/file_path_helper.dart';
import 'package:localsend_app/util/native/channel/android_channel.dart' as android_channel;
import 'package:localsend_app/util/native/content_uri_helper.dart';
import 'package:localsend_app/util/native/cross_file_converters.dart';
import 'package:localsend_app/util/send_ignore.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:share_handler/share_handler.dart';
import 'package:uri_content/uri_content.dart';
import 'package:uuid/uuid.dart';
import 'package:wechat_assets_picker/wechat_assets_picker.dart';

final _logger = Logger('SelectionInputPipeline');
const _uuid = Uuid();
final _uriContent = UriContent();

sealed class RawSelectionInput {
  const RawSelectionInput();
}

class RawTextInput extends RawSelectionInput {
  final String text;
  const RawTextInput(this.text);
}

class RawBinaryInput extends RawSelectionInput {
  final Uint8List bytes;
  final FileType fileType;
  final String fileName;
  const RawBinaryInput({
    required this.bytes,
    required this.fileType,
    required this.fileName,
  });
}

class RawFilePathInput extends RawSelectionInput {
  final String path;
  const RawFilePathInput(this.path);
}

class RawXFileInput extends RawSelectionInput {
  final XFile file;
  const RawXFileInput(this.file);
}

class RawAssetEntityInput extends RawSelectionInput {
  final AssetEntity asset;
  const RawAssetEntityInput(this.asset);
}

class RawFileInput extends RawSelectionInput {
  final File file;
  const RawFileInput(this.file);
}

class RawSharedAttachmentInput extends RawSelectionInput {
  final SharedAttachment attachment;
  const RawSharedAttachmentInput(this.attachment);
}

class RawAndroidFileInfoInput extends RawSelectionInput {
  final android_channel.FileInfo fileInfo;
  const RawAndroidFileInfoInput(this.fileInfo);
}

class RawApplicationInput extends RawSelectionInput {
  final Application app;
  const RawApplicationInput(this.app);
}

class RawDirectoryInput extends RawSelectionInput {
  final String path;
  const RawDirectoryInput(this.path);
}

class RawAndroidDirectoryInput extends RawSelectionInput {
  final android_channel.PickDirectoryResult result;
  const RawAndroidDirectoryInput(this.result);
}

class PipelineResult {
  final List<CrossFile> files;
  final List<CrossFile> messages;
  final bool hasNewContent;

  const PipelineResult({
    required this.files,
    required this.messages,
    required this.hasNewContent,
  });

  List<CrossFile> get all => [...files, ...messages];
}

Future<PipelineResult> processSelectionInputs({
  required Iterable<RawSelectionInput> inputs,
  required List<CrossFile> existingFiles,
}) async {
  final textMessages = <CrossFile>[];
  final binaryBlobs = <CrossFile>[];
  final fileItems = <_FilePipelineItem>[];

  for (final input in inputs) {
    switch (input) {
      case RawTextInput():
        if (input.text.trim().isNotEmpty) {
          final bytes = utf8.encode(input.text);
          textMessages.add(CrossFile(
            name: '${_uuid.v4()}.txt',
            fileType: FileType.text,
            size: bytes.length,
            thumbnail: null,
            asset: null,
            path: null,
            bytes: bytes,
            lastModified: null,
            lastAccessed: null,
          ));
        }
        break;
      case RawBinaryInput():
        binaryBlobs.add(CrossFile(
          name: input.fileName,
          fileType: input.fileType,
          size: input.bytes.length,
          thumbnail: input.fileType == FileType.image ? input.bytes : null,
          asset: null,
          path: null,
          bytes: input.bytes,
          lastModified: null,
          lastAccessed: null,
        ));
        break;
      case RawFilePathInput():
        final normalizedPath = _normalizePath(input.path);
        final file = File(normalizedPath);
        final directory = Directory(normalizedPath);
        if (file.existsSync()) {
          fileItems.add(_FilePipelineItem(
            converter: () => CrossFileConverters.convertFile(file),
            dedupKey: normalizedPath,
          ));
        } else if (directory.existsSync()) {
          final dirItems = await _expandDirectory(normalizedPath);
          fileItems.addAll(dirItems);
        }
        break;
      case RawXFileInput():
        final file = input.file;
        final path = file.path;
        String? dedupKey;
        if (!kIsWeb && path.isNotEmpty) {
          if (!path.startsWith('content://')) {
            final normalizedPath = _normalizePath(path);
            final directory = Directory(normalizedPath);
            if (directory.existsSync()) {
              final dirItems = await _expandDirectory(normalizedPath);
              fileItems.addAll(dirItems);
              continue;
            }
            dedupKey = normalizedPath;
          } else {
            dedupKey = path;
          }
        }
        fileItems.add(_FilePipelineItem(
          converter: () async {
            if (!kIsWeb && path.startsWith('content://')) {
              return CrossFile(
                name: file.name,
                fileType: file.name.guessFileType(),
                size: await _uriContent.getContentLength(Uri.parse(path)) ?? -1,
                path: path,
                thumbnail: null,
                asset: null,
                bytes: null,
                lastModified: null,
                lastAccessed: null,
              );
            }
            return CrossFileConverters.convertXFile(file);
          },
          dedupKey: dedupKey,
        ));
        break;
      case RawAssetEntityInput():
        final asset = input.asset;
        final originFile = await asset.originFile;
        final dedupKey = originFile?.path;
        fileItems.add(_FilePipelineItem(
          converter: () => CrossFileConverters.convertAssetEntity(asset),
          dedupKey: dedupKey,
        ));
        break;
      case RawFileInput():
        final file = input.file;
        final normalizedPath = _normalizePath(file.path);
        fileItems.add(_FilePipelineItem(
          converter: () => CrossFileConverters.convertFile(file),
          dedupKey: normalizedPath,
        ));
        break;
      case RawSharedAttachmentInput():
        final attachment = input.attachment;
        final normalizedPath = _normalizePath(attachment.path);
        fileItems.add(_FilePipelineItem(
          converter: () => CrossFileConverters.convertSharedAttachment(attachment),
          dedupKey: normalizedPath,
        ));
        break;
      case RawAndroidFileInfoInput():
        final fileInfo = input.fileInfo;
        fileItems.add(_FilePipelineItem(
          converter: () => CrossFileConverters.convertFileInfo(fileInfo),
          dedupKey: fileInfo.uri,
        ));
        break;
      case RawApplicationInput():
        final app = input.app;
        fileItems.add(_FilePipelineItem(
          converter: () => CrossFileConverters.convertApplication(app),
          dedupKey: app.apkFilePath,
        ));
        break;
      case RawDirectoryInput():
        final normalizedPath = _normalizePath(input.path);
        final dirItems = await _expandDirectory(normalizedPath);
        fileItems.addAll(dirItems);
        break;
      case RawAndroidDirectoryInput():
        final dirItems = await _expandAndroidDirectory(input.result);
        fileItems.addAll(dirItems);
        break;
    }
  }

  final existingKeys = existingFiles
      .map((f) => f.path)
      .where((p) => p != null && p.isNotEmpty)
      .toSet();

  final deduplicatedItems = <_FilePipelineItem>[];
  final seenKeys = <String>{};
  for (final item in fileItems) {
    final key = item.dedupKey;
    if (key != null) {
      if (existingKeys.contains(key) || seenKeys.contains(key)) {
        continue;
      }
      seenKeys.add(key);
    }
    deduplicatedItems.add(item);
  }

  final convertedFiles = <CrossFile>[];
  for (final item in deduplicatedItems) {
    try {
      final crossFile = await item.converter();
      convertedFiles.add(crossFile);
    } catch (e, stackTrace) {
      _logger.warning('Failed to convert file', e, stackTrace);
    }
  }

  final newMessages = textMessages.where((m) {
    return !existingFiles.any((e) =>
        e.fileType == FileType.text &&
        e.bytes != null &&
        listEquals(e.bytes, m.bytes));
  }).toList();

  final newBlobs = binaryBlobs.where((b) {
    return !existingFiles.any((e) =>
        e.fileType == b.fileType &&
        e.bytes != null &&
        listEquals(e.bytes, b.bytes));
  }).toList();

  return PipelineResult(
    files: convertedFiles,
    messages: [...newMessages, ...newBlobs],
    hasNewContent: convertedFiles.isNotEmpty || newMessages.isNotEmpty || newBlobs.isNotEmpty,
  );
}

String _normalizePath(String path) {
  final cleaned = path.replaceAll('\\', '/');
  return p.canonicalize(cleaned);
}

Future<List<_FilePipelineItem>> _expandDirectory(String directoryPath) async {
  _logger.info('Expanding directory: $directoryPath');
  final items = <_FilePipelineItem>[];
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
        _logger.info('Ignored: $innerRelative');
        continue;
      }

      _logger.info('Adding file from directory: $relative');

      final normalizedPath = _normalizePath(entity.path);
      items.add(_FilePipelineItem(
        converter: () async {
          return CrossFile(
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
        },
        dedupKey: normalizedPath,
      ));
    }
  }

  return items;
}

Future<List<_FilePipelineItem>> _expandAndroidDirectory(android_channel.PickDirectoryResult result) async {
  _logger.info('Expanding Android directory: ${result.directoryUri}');
  final items = <_FilePipelineItem>[];

  final basePath = ContentUriHelper.getPathFromTreeUri(result.directoryUri);
  if (basePath == null) {
    _logger.warning('Could not get base path from ${result.directoryUri}');
    return items;
  }
  final folderName = ContentUriHelper.getEntityNameFromPath(basePath);
  if (folderName == null) {
    _logger.warning('Could not get folder name from $basePath');
    return items;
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
    _logger.info('Adding file from Android directory: $relative');

    items.add(_FilePipelineItem(
      converter: () async {
        return CrossFile(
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
      },
      dedupKey: file.uri,
    ));
  }

  return items;
}

class _FilePipelineItem {
  final Future<CrossFile> Function() converter;
  final String? dedupKey;

  const _FilePipelineItem({
    required this.converter,
    required this.dedupKey,
  });
}
