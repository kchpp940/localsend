import 'dart:io';

import 'package:common/model/file_type.dart';
import 'package:path/path.dart' as p;

/// Matches myFile (123) -> "myFile", " (123)"
final _fileNumberRegex = RegExp(r'^(.*)(?:(\s\(\d+\)))$');

Future<String> normalizePath(String path) async {
  String normalized = path.trim();

  if (normalized.isEmpty) {
    return '';
  }

  if (normalized.startsWith('"') && normalized.endsWith('"')) {
    normalized = normalized.substring(1, normalized.length - 1);
  } else if (normalized.startsWith("'") && normalized.endsWith("'")) {
    normalized = normalized.substring(1, normalized.length - 1);
  }

  if (normalized.startsWith('file://')) {
    normalized = normalized.substring(7);
    if (Platform.isWindows && normalized.startsWith('/')) {
      normalized = normalized.substring(1);
    }
  }

  try {
    normalized = Uri.decodeComponent(normalized);
  } catch (_) {}

  normalized = normalized.replaceAll('\\', '/');

  try {
    final file = File(normalized);
    if (await file.exists()) {
      final canonical = await file.resolveSymbolicLinks();
      normalized = canonical.replaceAll('\\', '/');
    } else {
      final dir = Directory(normalized);
      if (await dir.exists()) {
        final canonical = await dir.resolveSymbolicLinks();
        normalized = canonical.replaceAll('\\', '/');
      }
    }
  } catch (_) {}

  try {
    normalized = p.canonicalize(normalized).replaceAll('\\', '/');
  } catch (_) {}

  return normalized;
}

String normalizePathSync(String path) {
  String normalized = path.trim();

  if (normalized.isEmpty) {
    return '';
  }

  if (normalized.startsWith('"') && normalized.endsWith('"')) {
    normalized = normalized.substring(1, normalized.length - 1);
  } else if (normalized.startsWith("'") && normalized.endsWith("'")) {
    normalized = normalized.substring(1, normalized.length - 1);
  }

  if (normalized.startsWith('file://')) {
    normalized = normalized.substring(7);
    if (Platform.isWindows && normalized.startsWith('/')) {
      normalized = normalized.substring(1);
    }
  }

  try {
    normalized = Uri.decodeComponent(normalized);
  } catch (_) {}

  normalized = normalized.replaceAll('\\', '/');

  return normalized;
}

extension FilePathStringExt on String {
  String get extension {
    final index = lastIndexOf('.');
    if (index != -1) {
      return substring(index + 1).toLowerCase();
    } else {
      return '';
    }
  }

  String get fileName {
    return replaceAll('\\', '/').split('/').last;
  }

  String withFileNameKeepExtension(String fileNameWithoutExt) {
    return '$fileNameWithoutExt.$extension';
  }

  String withExtension(String ext) {
    if (ext == '') {
      return this;
    } else {
      return '$this.$ext';
    }
  }

  String withCount(int count) {
    final index = lastIndexOf('.');
    final String fileName;
    final String extension;
    if (index != -1) {
      fileName = substring(0, index);
      extension = substring(index + 1).toLowerCase();
    } else {
      fileName = this;
      extension = '';
    }

    final match = _fileNumberRegex.firstMatch(fileName);
    if (match != null) {
      return '${match.group(1)} ($count)'.withExtension(extension);
    } else {
      return '$fileName ($count)'.withExtension(extension);
    }
  }

  String parentPath() {
    final parts = replaceAll('\\', '/').split('/');
    return parts.take(parts.length - 1).join('/');
  }

  FileType guessFileType() {
    switch (extension) {
      case 'bmp':
      case 'jpg':
      case 'jpeg':
      case 'heic':
      case 'png':
      case 'gif':
      case 'svg':
      case 'dng':
        return FileType.image;
      case 'mp4':
      case 'mov':
        return FileType.video;
      case 'pdf':
        return FileType.pdf;
      case 'txt':
        return FileType.text;
      case 'apk':
        return FileType.apk;
      default:
        return FileType.other;
    }
  }
}
