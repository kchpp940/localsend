import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/model/ignored_file.dart';

class SelectionPreviewPlan {
  final List<CrossFile> selectedFiles;
  final List<IgnoredFile> ignoredFiles;
  final DateTime generatedAt;

  int get totalFileCount => selectedFiles.length;
  int get totalSize => selectedFiles.fold(0, (prev, curr) => prev + curr.size);
  int get ignoredCount => ignoredFiles.length;
  bool get hasIgnoredFiles => ignoredFiles.isNotEmpty;

  const SelectionPreviewPlan({
    required this.selectedFiles,
    required this.ignoredFiles,
    required this.generatedAt,
  });

  factory SelectionPreviewPlan.empty() {
    return SelectionPreviewPlan(
      selectedFiles: const [],
      ignoredFiles: const [],
      generatedAt: DateTime.now(),
    );
  }

  SelectionPreviewPlan copyWith({
    List<CrossFile>? selectedFiles,
    List<IgnoredFile>? ignoredFiles,
    DateTime? generatedAt,
  }) {
    return SelectionPreviewPlan(
      selectedFiles: selectedFiles ?? this.selectedFiles,
      ignoredFiles: ignoredFiles ?? this.ignoredFiles,
      generatedAt: generatedAt ?? DateTime.now(),
    );
  }
}
