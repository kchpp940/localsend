import 'package:glob/glob.dart';

const _ignoreFileName = '.sendignore';

class SendIgnore {
  final List<_IgnoreRule> _rules = [];

  SendIgnore();

  bool isIgnoreFile(String fileName) {
    return fileName == _ignoreFileName;
  }

  void loadIgnoreContent({
    required String? parentPath,
    required List<String> ignoreContents,
  }) {
    for (final line in ignoreContents) {
      if (line.trim().isEmpty || line.trim().startsWith('#')) {
        continue;
      }
      final glob = line.startsWith('/')
          ? Glob('$parentPath$line')
          : (parentPath == null ? Glob(line) : Glob('$parentPath/**/$line'));
      _rules.add(_IgnoreRule(glob, line.trim()));
    }
  }

  bool isIgnored(String relativePath) {
    return _rules.any((rule) => rule.glob.matches('/$relativePath'));
  }

  String? matchedRule(String relativePath) {
    for (final rule in _rules) {
      if (rule.glob.matches('/$relativePath')) {
        return rule.pattern;
      }
    }
    return null;
  }
}

class _IgnoreRule {
  final Glob glob;
  final String pattern;

  const _IgnoreRule(this.glob, this.pattern);
}
