import 'dart:io';
import 'dart:typed_data';

import 'package:gal/gal.dart';
import 'package:legalize/legalize.dart';
import 'package:localsend_app/util/file_path_helper.dart';
import 'package:localsend_app/util/native/channel/android_channel.dart' as android_channel;
import 'package:localsend_app/util/native/content_uri_helper.dart';
import 'package:localsend_app/util/native/directories.dart';
import 'package:logging/logging.dart';
import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;
import 'package:saf_stream/saf_stream.dart';
import 'package:saf_stream/saf_stream_platform_interface.dart';

final _logger = Logger('FileSaver');

final _saf = SafStream();

/// Saves file from [stream] to [destinationDirectory] with [fileName].
///
/// When [saveToGallery] is true:
/// - Saves to cache directory first, then transfers to OS gallery (Photos/Videos)
/// - If format is unsupported (see https://github.com/natsuk4ze/gal/wiki/Formats),
///   moves the cached file to [destinationDirectory] as fallback
///
/// [onProgress] is called every 100ms with the number of bytes saved.
///
/// [plannedFile] is optional pre-planned file information. If provided, it will be used
/// directly instead of calculating the path again, preventing race conditions.
///
/// Returns (savedToGallery, filePath):
/// - savedToGallery: true if saved to gallery, false if saved to directory
/// - filePath: absolute path to file (null when saved to gallery)
///
/// Throws [GalException] for permission or I/O errors (file will be deleted on error)
Future<(bool, String?)> saveFile({
  required String destinationDirectory,
  required String fileName,
  required bool saveToGallery,
  required bool isImage,
  required Stream<Uint8List> stream,
  required void Function(int) onProgress,
  required Set<String> createdDirectories,
  ResolvedFilePath? resolvedPath,
  int? androidSdkInt,
  DateTime? lastModified,
  DateTime? lastAccessed,
}) async {
  final parentDirectory = saveToGallery ? await getCacheDirectory() : destinationDirectory;

  final (destinationPath, documentUri, finalName) = resolvedPath != null
      ? (resolvedPath.destinationPath, resolvedPath.documentUri, resolvedPath.finalName)
      : await digestFilePathAndPrepareDirectory(
          parentDirectory: parentDirectory,
          fileName: fileName,
          createdDirectories: createdDirectories,
        );

  // When saveToGallery is enabled, cache directory is used so SAF is not needed
  if (!saveToGallery && androidSdkInt != null) {
    SafWriteStreamInfo? safInfo;

    if (documentUri != null || destinationPath.startsWith('content://')) {
      _logger.info('Using SAF to save file to ${documentUri ?? destinationPath} as $finalName');
      safInfo = await _saf.startWriteStream(
        documentUri ?? destinationPath,
        finalName,
        lookupMimeType(finalName) ?? (isImage ? 'image/*' : '*/*'),
      );
    } else {
      final sdCardPath = getSdCardPath(destinationPath);
      if (sdCardPath != null) {
        final uriString = ContentUriHelper.encodeTreeUri(sdCardPath.path.parentPath());
        _logger.info('Using SAF to save file to $uriString');
        safInfo = await _saf.startWriteStream(
          'content://com.android.externalstorage.documents/tree/${sdCardPath.sdCardId}:$uriString',
          finalName,
          lookupMimeType(finalName) ?? (isImage ? 'image/*' : '*/*'),
        );
      }
    }

    final fallbackPath = resolvedPath?.fallbackPath;
    if (safInfo != null) {
      final sessionID = safInfo.session;
      return await _saveFile(
        destinationPath: destinationPath,
        saveToGallery: saveToGallery,
        destinationDirectory: destinationDirectory,
        fileName: fileName,
        createdDirectories: createdDirectories,
        isImage: isImage,
        stream: stream,
        onProgress: onProgress,
        fallbackPath: fallbackPath,
        write: null,
        writeAsync: (data) async {
          await _saf.writeChunk(sessionID, data);
        },
        flush: null,
        close: () async {
          await _saf.endWriteStream(sessionID);
        },
      );
    }
  }

  final file = File(destinationPath);
  final sink = file.openWrite();
  return await _saveFile(
    destinationPath: destinationPath,
    saveToGallery: saveToGallery,
    destinationDirectory: destinationDirectory,
    fileName: fileName,
    createdDirectories: createdDirectories,
    isImage: isImage,
    stream: stream,
    onProgress: onProgress,
    fallbackPath: resolvedPath?.fallbackPath,
    write: sink.add,
    writeAsync: null,
    flush: sink.flush,
    close: () async {
      await sink.close();
      if (lastModified != null) {
        try {
          await file.setLastModified(lastModified);
        } catch (_) {}
      }
      if (lastAccessed != null) {
        try {
          await file.setLastAccessed(lastAccessed);
        } catch (_) {}
      }
    },
  );
}

Future<(bool, String?)> _saveFile({
  required String destinationPath,
  required bool saveToGallery,
  required String destinationDirectory,
  required String fileName,
  required Set<String> createdDirectories,
  required bool isImage,
  required Stream<Uint8List> stream,
  String? fallbackPath,
  required void Function(int) onProgress,
  required void Function(Uint8List data)? write,
  required Future<void> Function(Uint8List data)? writeAsync,
  required Future<void> Function()? flush,
  required Future<void> Function() close,
}) async {
  try {
    int savedBytes = 0;
    int lastFlushedBytes = 0;
    final stopwatch = Stopwatch()..start();
    await for (final event in stream) {
      if (writeAsync != null) {
        await writeAsync(event);
      } else {
        write!(event);
      }

      savedBytes += event.length;
      if (stopwatch.elapsedMilliseconds >= 100) {
        stopwatch.reset();
        onProgress(savedBytes);
      }

      const tenMB = 10 * 1024 * 1024;
      if (flush != null && savedBytes >= lastFlushedBytes + tenMB) {
        await flush();
        lastFlushedBytes = savedBytes;
      }
    }

    await flush?.call();
    await close();

    if (saveToGallery) {
      try {
        isImage ? await Gal.putImage(destinationPath) : await Gal.putVideo(destinationPath);
        await File(destinationPath).delete();
        onProgress(savedBytes);
        return (true, null);
      } on GalException catch (e) {
        if (e.type == GalExceptionType.notSupportedFormat) {
          _logger.info('File format not supported by gallery, moving to destination directory');

          final finalFallbackPath = fallbackPath ??
              (await digestFilePathAndPrepareDirectory(
                parentDirectory: destinationDirectory,
                fileName: fileName,
                createdDirectories: createdDirectories,
              ))
                  .$1;

          _logger.info('Moving file from $destinationPath to $finalFallbackPath');
          await File(destinationPath).rename(finalFallbackPath);
          onProgress(savedBytes);
          return (false, finalFallbackPath);
        }
        rethrow;
      }
    }

    onProgress(savedBytes); // always emit final event
    return (false, destinationPath); // Saved to destination (not gallery)
  } catch (_) {
    try {
      await close();
      await File(destinationPath).delete();
    } catch (e) {
      _logger.warning('Could not delete file', e);
    }
    rethrow;
  }
}

Future<bool> _fileExistsCaseInsensitive(String path) async {
  if (Platform.isWindows || Platform.isMacOS) {
    final file = File(path);
    if (await file.exists()) {
      return true;
    }
    final parentDir = Directory(path.parentPath());
    if (!await parentDir.exists()) {
      return false;
    }
    final targetBasename = p.basename(path).toLowerCase();
    await for (final entity in parentDir.list()) {
      if (p.basename(entity.path).toLowerCase() == targetBasename) {
        return true;
      }
    }
    return false;
  } else {
    return File(path).exists();
  }
}

Future<void> _ensureDirectoryExists(String dir, String parentDirectory, Set<String> createdDirectories) async {
  if (!p.isWithin(parentDirectory, dir)) {
    throw 'Path traversal detected';
  }
  if (createdDirectories.contains(dir)) {
    return;
  }
  try {
    await Directory(dir).create(recursive: true);
    createdDirectories.add(dir);
  } catch (e) {
    _logger.warning('Could not create directory', e);
  }
}

/// If there is a file with the same name, then it appends a number to its file name
Future<(String, String?, String)> digestFilePathAndPrepareDirectory({
  required String parentDirectory,
  required String fileName,
  required Set<String> createdDirectories,
}) async {
  if (parentDirectory.startsWith('content://')) {
    final String documentUri;
    if (fileName.contains('/')) {
      try {
        await android_channel.createMissingDirectoriesAndroid(parentUri: parentDirectory, fileName: fileName, createdDirectories: createdDirectories);
      } catch (e) {
        _logger.warning('Could not create missing directories', e);
      }
      documentUri = ContentUriHelper.convertTreeUriToDocumentUri(treeUri: parentDirectory, suffix: fileName.parentPath());
    } else {
      documentUri = ContentUriHelper.convertTreeUriToDocumentUri(treeUri: parentDirectory, suffix: null);
    }

    final destinationUri = ContentUriHelper.convertTreeUriToDocumentUri(treeUri: parentDirectory, suffix: fileName);
    return (destinationUri, documentUri, p.basename(fileName));
  }

  final normalizedFileName = fileName.replaceAll('\\', '/');
  final fileNameParts = p.split(normalizedFileName);
  final actualBasename = legalizeFilename(p.basename(normalizedFileName), os: Platform.operatingSystem);
  final relativeDirParts = fileNameParts.take(fileNameParts.length - 1);
  final dir = relativeDirParts.isNotEmpty
      ? p.joinAll([parentDirectory, ...relativeDirParts])
      : parentDirectory;

  if (relativeDirParts.isNotEmpty) {
    await _ensureDirectoryExists(dir, parentDirectory, createdDirectories);
  }

  String destinationPath;
  int counter = 1;
  do {
    final finalBasename = counter == 1 ? actualBasename : actualBasename.withCount(counter);
    destinationPath = p.join(dir, finalBasename);
    counter++;
  } while (await _fileExistsCaseInsensitive(destinationPath));

  return (destinationPath, null, p.basename(destinationPath));
}

final _sdCardPathRegex = RegExp(r'^/storage/([A-Fa-f0-9]{4}-[A-Fa-f0-9]{4})/(.*)$');

class SdCardPath {
  final String sdCardId;
  final String path;

  SdCardPath(this.sdCardId, this.path);
}

/// Checks if the [path] is on the SD card and returns the SD card path.
/// Returns `null` if the [path] is not on the SD card.
/// Only works on Android.
SdCardPath? getSdCardPath(String path) {
  final match = _sdCardPathRegex.firstMatch(path);
  if (match == null) {
    return null;
  }
  return SdCardPath(match.group(1)!, match.group(2)!);
}

class ReceiveFileConfig {
  final String fileId;
  final String desiredName;
  final FileType fileType;

  const ReceiveFileConfig({
    required this.fileId,
    required this.desiredName,
    required this.fileType,
  });
}

class ReceiveOptionsSnapshot {
  final String destinationDirectory;
  final String cacheDirectory;
  final bool saveToGallery;
  final List<ReceiveFileConfig> files;
  final Set<String> createdDirectories;

  const ReceiveOptionsSnapshot({
    required this.destinationDirectory,
    required this.cacheDirectory,
    required this.saveToGallery,
    required this.files,
    required this.createdDirectories,
  });
}

class ResolvedFilePath {
  final String destinationPath;
  final String finalName;
  final String? documentUri;
  final String? fallbackPath;

  const ResolvedFilePath({
    required this.destinationPath,
    required this.finalName,
    this.documentUri,
    this.fallbackPath,
  });
}

Future<Map<String, ResolvedFilePath>> planFilePaths(ReceiveOptionsSnapshot options) async {
  final destinationDirectory = options.destinationDirectory;
  final cacheDirectory = options.cacheDirectory;
  final saveToGallery = options.saveToGallery;
  final files = options.files;
  final createdDirectories = options.createdDirectories;
  final planned = <String, ResolvedFilePath>{};
  final reservedPaths = <String>{};

  if (destinationDirectory.startsWith('content://')) {
    for (final file in files) {
      final fileId = file.fileId;
      final desiredName = file.desiredName;
      final normalizedName = desiredName.replaceAll('\\', '/');
      final destinationUri = ContentUriHelper.convertTreeUriToDocumentUri(
        treeUri: destinationDirectory,
        suffix: normalizedName,
      );
      final dirSuffix = normalizedName.contains('/') ? normalizedName.parentPath() : null;
      final documentUri = ContentUriHelper.convertTreeUriToDocumentUri(
        treeUri: destinationDirectory,
        suffix: dirSuffix,
      );
      if (normalizedName.contains('/')) {
        try {
          await android_channel.createMissingDirectoriesAndroid(
            parentUri: destinationDirectory,
            fileName: normalizedName,
            createdDirectories: createdDirectories,
          );
        } catch (e) {
          _logger.warning('Could not create missing directories', e);
        }
      }
      planned[fileId] = ResolvedFilePath(
        destinationPath: destinationUri,
        finalName: p.basename(normalizedName),
        documentUri: documentUri,
      );
    }
    return planned;
  }

  for (final file in files) {
    final fileId = file.fileId;
    final desiredName = file.desiredName;
    final fileType = file.fileType;
    final shouldSaveToGallery = saveToGallery && (fileType == FileType.image || fileType == FileType.video);
    final effectiveParent = shouldSaveToGallery ? cacheDirectory : destinationDirectory;

    final normalizedFileName = desiredName.replaceAll('\\', '/');
    final fileNameParts = p.split(normalizedFileName);
    final actualBasename = legalizeFilename(p.basename(normalizedFileName), os: Platform.operatingSystem);
    final relativeDirParts = fileNameParts.take(fileNameParts.length - 1);

    String? fallbackPath;
    if (shouldSaveToGallery) {
      final fallbackDir = relativeDirParts.isNotEmpty
          ? p.joinAll([destinationDirectory, ...relativeDirParts])
          : destinationDirectory;
      if (relativeDirParts.isNotEmpty) {
        await _ensureDirectoryExists(fallbackDir, destinationDirectory, createdDirectories);
      }

      int fallbackCounter = 1;
      do {
        final fallbackBasename = fallbackCounter == 1 ? actualBasename : actualBasename.withCount(fallbackCounter);
        fallbackPath = p.join(fallbackDir, fallbackBasename);
        fallbackCounter++;
      } while (reservedPaths.contains(fallbackPath.toLowerCase()) || await _fileExistsCaseInsensitive(fallbackPath));
      reservedPaths.add(fallbackPath.toLowerCase());
    }

    final dir = relativeDirParts.isNotEmpty
        ? p.joinAll([effectiveParent, ...relativeDirParts])
        : effectiveParent;
    if (relativeDirParts.isNotEmpty && !shouldSaveToGallery) {
      await _ensureDirectoryExists(dir, effectiveParent, createdDirectories);
    }

    String destinationPath;
    int counter = 1;
    do {
      final finalBasename = counter == 1 ? actualBasename : actualBasename.withCount(counter);
      destinationPath = p.join(dir, finalBasename);
      counter++;
    } while (reservedPaths.contains(destinationPath.toLowerCase()) || await _fileExistsCaseInsensitive(destinationPath));

    reservedPaths.add(destinationPath.toLowerCase());
    planned[fileId] = ResolvedFilePath(
      destinationPath: destinationPath,
      finalName: p.basename(destinationPath),
      fallbackPath: fallbackPath,
    );
  }

  return planned;
}
