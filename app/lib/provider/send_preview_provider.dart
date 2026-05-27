import 'package:collection/collection.dart';
import 'package:common/model/file_type.dart';
import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/model/ignored_file.dart';
import 'package:localsend_app/model/selection_preview_plan.dart';
import 'package:localsend_app/provider/selection/selection_preview_plan_provider.dart';
import 'package:localsend_app/util/file_size_helper.dart';
import 'package:refena_flutter/refena_flutter.dart';

class FileTypeGroup {
  final FileType fileType;
  final List<CrossFile> files;

  int get count => files.length;
  int get totalSize => files.fold(0, (prev, curr) => prev + curr.size);
  String get readableSize => totalSize.asReadableFileSize;

  const FileTypeGroup({required this.fileType, required this.files});
}

class DirectoryNode {
  final String name;
  final String path;
  final List<CrossFile> files;
  final Map<String, DirectoryNode> children;

  int get totalFileCount => files.length + children.values.fold(0, (prev, child) => prev + child.totalFileCount);
  int get totalSize =>
      files.fold(0, (prev, curr) => prev + curr.size) +
      children.values.fold(0, (prev, child) => prev + child.totalSize);
  String get readableSize => totalSize.asReadableFileSize;

  const DirectoryNode({
    required this.name,
    required this.path,
    required this.files,
    required this.children,
  });
}

class SendPreview {
  final List<CrossFile> allFiles;
  final List<FileTypeGroup> typeGroups;
  final Map<String, DirectoryNode> directoryRoots;
  final List<IgnoredFile> ignoredFiles;
  final int totalSize;
  final int totalFileCount;
  final bool hasIgnoredFiles;
  final bool hasDirectories;

  const SendPreview({
    required this.allFiles,
    required this.typeGroups,
    required this.directoryRoots,
    required this.ignoredFiles,
    required this.totalSize,
    required this.totalFileCount,
    required this.hasIgnoredFiles,
    required this.hasDirectories,
  });

  String get readableTotalSize => totalSize.asReadableFileSize;
}

final sendPreviewProvider = ViewProvider((ref) {
  final plan = ref.watch(selectionPreviewPlanProvider);
  final selectedFiles = plan.selectedFiles;
  final ignoredFiles = plan.ignoredFiles;

  final typeGroups = <FileTypeGroup>[];
  final grouped = <FileType, List<CrossFile>>{};
  for (final file in selectedFiles) {
    grouped.putIfAbsent(file.fileType, () => []);
    grouped[file.fileType]!.add(file);
  }
  for (final entry in grouped.entries) {
    typeGroups.add(FileTypeGroup(fileType: entry.key, files: entry.value));
  }
  typeGroups.sort((a, b) => b.totalSize.compareTo(a.totalSize));

  final directoryRoots = <String, DirectoryNode>{};
  var hasDirectories = false;
  for (final file in selectedFiles) {
    final path = file.name;
    final parts = path.split('/');
    if (parts.length == 1) {
      final rootName = '\$root';
      final node = directoryRoots.putIfAbsent(rootName, () => DirectoryNode(name: '', path: '', files: [], children: {}));
      if (!node.files.contains(file)) {
        node.files.add(file);
      }
    } else {
      hasDirectories = true;
      _insertIntoDirectoryTree(directoryRoots, parts, file);
    }
  }

  final totalSize = selectedFiles.fold(0, (prev, curr) => prev + curr.size);

  return SendPreview(
    allFiles: selectedFiles,
    typeGroups: typeGroups,
    directoryRoots: directoryRoots,
    ignoredFiles: ignoredFiles,
    totalSize: totalSize,
    totalFileCount: selectedFiles.length,
    hasIgnoredFiles: ignoredFiles.isNotEmpty,
    hasDirectories: hasDirectories,
  );
});

void _insertIntoDirectoryTree(Map<String, DirectoryNode> roots, List<String> parts, CrossFile file) {
  if (parts.isEmpty) return;
  if (parts.length == 1) {
    return;
  }
  final dirName = parts.first;
  final remaining = parts.sublist(1);
  final node = roots.putIfAbsent(dirName, () => DirectoryNode(name: dirName, path: dirName, files: [], children: {}));
  if (remaining.length == 1) {
    if (!node.files.contains(file)) {
      node.files.add(file);
    }
  } else {
    _insertIntoDirectoryTree(node.children, remaining, file);
  }
}
