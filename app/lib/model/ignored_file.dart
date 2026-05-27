import 'package:localsend_app/model/cross_file.dart';

class IgnoredFile {
  final String name;
  final String relativePath;
  final int size;
  final String matchedRule;
  final String? path;

  const IgnoredFile({
    required this.name,
    required this.relativePath,
    required this.size,
    required this.matchedRule,
    required this.path,
  });

  factory IgnoredFile.fromCrossFile(CrossFile file, String matchedRule) {
    return IgnoredFile(
      name: file.name,
      relativePath: file.name,
      size: file.size,
      matchedRule: matchedRule,
      path: file.path,
    );
  }
}
