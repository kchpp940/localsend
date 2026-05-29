import 'dart:convert';
import 'dart:io';

const _genDir = 'lib/gen';
const _buildYaml = 'build.yaml';
const _pubspecYaml = 'pubspec.yaml';

// 简易 YAML 解析器（只解析我们需要的结构）
Map<String, dynamic> _parseSimpleYaml(String content) {
  final result = <String, dynamic>{};
  final lines = content.split('\n');
  final stack = <Map<String, dynamic>>[result];
  final indentStack = <int>[-1];

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (line.trim().isEmpty || line.trim().startsWith('#')) continue;

    final indent = line.indexOf(RegExp(r'[^ ]'));
    final stripped = line.trim();

    // Pop stack until we find the correct parent
    while (indentStack.length > 1 && indent <= indentStack.last) {
      stack.removeLast();
      indentStack.removeLast();
    }

    if (stripped.startsWith('- ')) {
      // List item
      final val = stripped.substring(2).trim();
      final current = stack.last;
      final lastKey = current.keys.isNotEmpty ? current.keys.last : null;
      if (lastKey != null && current[lastKey] is List) {
        (current[lastKey] as List).add(val);
      } else if (lastKey != null) {
        current[lastKey] = [val];
      }
    } else if (stripped.contains(':')) {
      final colonIndex = stripped.indexOf(':');
      final key = stripped.substring(0, colonIndex).trim();
      var value = stripped.substring(colonIndex + 1).trim();

      if (value.isEmpty) {
        // Nested map
        final newMap = <String, dynamic>{};
        stack.last[key] = newMap;
        stack.add(newMap);
        indentStack.add(indent);
      } else {
        // Scalar value
        stack.last[key] = value;
      }
    }
  }

  return result;
}

String _join(String part1, String part2) {
  if (part1.endsWith('/')) {
    return '$part1$part2';
  }
  return '$part1/$part2';
}

String _relative(String path, String from) {
  if (path.startsWith('$from/')) {
    return path.substring(from.length + 1);
  }
  return path;
}

String _basename(String path) {
  return path.split(RegExp(r'[/\\]')).last;
}

String _withoutExtension(String path, String extension) {
  if (path.endsWith(extension)) {
    return path.substring(0, path.length - extension.length);
  }
  return path;
}

Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    _printUsage();
    exit(1);
  }

  final command = args.first;
  final rest = args.sublist(1);

  switch (command) {
    case 'verify':
      await _verify(rest);
      break;
    case 'status':
      await _status(rest);
      break;
    case 'generate':
      await _generate(rest);
      break;
    case 'clean':
      await _clean(rest);
      break;
    default:
      print('未知命令: $command');
      _printUsage();
      exit(1);
  }
}

void _printUsage() {
  print('用法: dart app/tool/dev.dart <command> [arguments]');
  print('');
  print('命令:');
  print('  verify    验证代码生成产物的完整性和一致性');
  print('  status    显示代码生成状态');
  print('  generate  运行 build_runner 生成代码');
  print('  clean     清理生成产物');
  print('');
  print('verify 参数:');
  print('  --json    输出 JSON 格式结果');
  print('  --strict  严格模式，警告也视为失败');
}

// ==================== verify ====================

Future<void> _verify(List<String> args) async {
  final jsonOutput = args.contains('--json');
  final strict = args.contains('--strict');

  final pubspec = await _loadPubspec();
  final buildConfig = await _loadBuildYaml();

  final builders = <String>[];
  final devDeps = pubspec['dev_dependencies'] as Map<String, dynamic>? ?? {};
  if (devDeps.containsKey('slang_build_runner')) builders.add('slang');
  if (devDeps.containsKey('dart_mappable_builder')) builders.add('dart_mappable');
  if (devDeps.containsKey('flutter_gen_runner')) builders.add('flutter_gen');
  if (devDeps.containsKey('freezed')) builders.add('freezed');

  final results = <Map<String, dynamic>>[];
  var hasError = false;
  var hasWarning = false;

  if (builders.contains('slang')) {
    final r = await _verifySlang(buildConfig);
    results.add(r);
    if (r['status'] == 'error') hasError = true;
    if (r['status'] == 'warning') hasWarning = true;
  }

  if (builders.contains('flutter_gen')) {
    final r = await _verifyFlutterGen();
    results.add(r);
    if (r['status'] == 'error') hasError = true;
    if (r['status'] == 'warning') hasWarning = true;
  }

  if (builders.contains('dart_mappable')) {
    final r = await _verifyDartMappable();
    results.add(r);
    if (r['status'] == 'error') hasError = true;
    if (r['status'] == 'warning') hasWarning = true;
  }

  if (builders.contains('freezed')) {
    final r = await _verifyFreezed();
    results.add(r);
    if (r['status'] == 'error') hasError = true;
    if (r['status'] == 'warning') hasWarning = true;
  }

  final gitR = await _verifyGitStatus();
  results.add(gitR);
  if (gitR['status'] == 'error') hasError = true;
  if (gitR['status'] == 'warning') hasWarning = true;

  if (jsonOutput) {
    print(jsonEncode({
      'builders': builders,
      'results': results,
      'hasError': hasError,
      'hasWarning': hasWarning,
      'fixCommand': 'dart run build_runner build --delete-conflicting-outputs && git add lib/gen/',
    }));
  } else {
    _printPrettyResults(results, builders);
  }

  exit(hasError || (strict && hasWarning) ? 1 : 0);
}

Future<Map<String, dynamic>> _verifySlang(Map buildConfig) async {
  final issues = <String>[];
  final warnings = <String>[];

  final slangConfig = buildConfig['slang_build_runner'] as Map<String, dynamic>? ?? {};
  final baseLocale = (slangConfig['base_locale'] as String?) ?? 'en';
  final inputDir = (slangConfig['input_directory'] as String?) ?? 'assets/i18n';

  final baseFile = File(_join(inputDir, '$baseLocale.json'));
  if (!baseFile.existsSync()) {
    issues.add('基准语言文件 $inputDir/$baseLocale.json 不存在');
  }

  final genDir = Directory(_genDir);
  if (!genDir.existsSync()) {
    issues.add('$_genDir 目录不存在');
    return {'builder': 'slang', 'status': 'error', 'issues': issues, 'warnings': warnings};
  }

  if (!File(_join(_genDir, 'strings.g.dart')).existsSync()) {
    issues.add('strings.g.dart 缺失');
  }

  final i18nDir = Directory(inputDir);
  if (i18nDir.existsSync()) {
    await for (final entity in i18nDir.list()) {
      if (entity is File && entity.path.endsWith('.json')) {
        final fileName = _basename(entity.path);
        if (fileName.startsWith('_')) continue;

        final localeName = fileName.replaceAll('.json', '');
        final dartLocale = localeName.replaceAll('-', '_');
        final genFile = File(_join(_genDir, 'strings_${dartLocale}.g.dart'));

        if (!genFile.existsSync()) {
          issues.add('$fileName 有源文件但 strings_${dartLocale}.g.dart 缺失');
        }
      }
    }

    await for (final entity in genDir.list()) {
      if (entity is File && _basename(entity.path).startsWith('strings_')) {
        final gFile = _basename(entity.path);
        final localePart = gFile.replaceAll('strings_', '').replaceAll('.g.dart', '');
        final jsonLocale = localePart.replaceAll('_', '-');
        if (!File(_join(inputDir, '$jsonLocale.json')).existsSync()) {
          issues.add('$gFile 存在但 $jsonLocale.json 源文件已删除');
        }
      }
    }
  }

  return {
    'builder': 'slang',
    'status': issues.isNotEmpty ? 'error' : (warnings.isNotEmpty ? 'warning' : 'ok'),
    'issues': issues,
    'warnings': warnings,
  };
}

Future<Map<String, dynamic>> _verifyFlutterGen() async {
  final issues = <String>[];
  final warnings = <String>[];

  final assetsGen = File(_join(_genDir, 'assets.gen.dart'));
  if (!assetsGen.existsSync()) {
    issues.add('assets.gen.dart 缺失');
  }

  return {
    'builder': 'flutter_gen',
    'status': issues.isNotEmpty ? 'error' : (warnings.isNotEmpty ? 'warning' : 'ok'),
    'issues': issues,
    'warnings': warnings,
  };
}

Future<Map<String, dynamic>> _verifyDartMappable() async {
  final issues = <String>[];
  final warnings = <String>[];

  final libDir = Directory('lib');
  if (libDir.existsSync()) {
    await for (final entity in libDir.list(recursive: true)) {
      if (entity is File && entity.path.endsWith('.dart')) {
        final relPath = _relative(entity.path, Directory.current.path);
        if (relPath.startsWith('lib/gen/') || relPath.startsWith('lib/rust/')) continue;

        if (relPath.endsWith('.mapper.dart')) {
          final srcFile = File(_withoutExtension(entity.path, '.mapper.dart') + '.dart');
          if (!srcFile.existsSync()) {
            issues.add('$relPath 存在但源文件已删除');
          }
        } else {
          final content = entity.readAsStringSync();
          if (content.contains('@MappableClass') || content.contains('@MappableEnum')) {
            final mapperFile = File(_withoutExtension(entity.path, '.dart') + '.mapper.dart');
            if (!mapperFile.existsSync()) {
              issues.add('$relPath 声明了 @MappableClass 但缺少 .mapper.dart');
            }
          }
        }
      }
    }
  }

  return {
    'builder': 'dart_mappable',
    'status': issues.isNotEmpty ? 'error' : (warnings.isNotEmpty ? 'warning' : 'ok'),
    'issues': issues,
    'warnings': warnings,
  };
}

Future<Map<String, dynamic>> _verifyFreezed() async {
  final issues = <String>[];
  final warnings = <String>[];

  final libDir = Directory('lib');
  if (libDir.existsSync()) {
    await for (final entity in libDir.list(recursive: true)) {
      if (entity is File && entity.path.endsWith('.dart')) {
        final relPath = _relative(entity.path, Directory.current.path);
        if (relPath.startsWith('lib/gen/') || relPath.startsWith('lib/rust/')) continue;

        if (relPath.endsWith('.freezed.dart')) {
          final srcFile = File(_withoutExtension(entity.path, '.freezed.dart') + '.dart');
          if (!srcFile.existsSync()) {
            issues.add('$relPath 存在但源文件已删除');
          }
        } else {
          final content = entity.readAsStringSync();
          if (content.contains('@freezed')) {
            final freezedFile = File(_withoutExtension(entity.path, '.dart') + '.freezed.dart');
            if (!freezedFile.existsSync()) {
              issues.add('$relPath 声明了 @freezed 但缺少 .freezed.dart');
            }
          }
        }
      }
    }
  }

  return {
    'builder': 'freezed',
    'status': issues.isNotEmpty ? 'error' : (warnings.isNotEmpty ? 'warning' : 'ok'),
    'issues': issues,
    'warnings': warnings,
  };
}

Future<Map<String, dynamic>> _verifyGitStatus() async {
  final issues = <String>[];
  final warnings = <String>[];

  final diffResult = await Process.run('git', ['diff', '--name-only', _genDir]);
  if (diffResult.exitCode == 0 && (diffResult.stdout as String).trim().isNotEmpty) {
    for (final f in (diffResult.stdout as String).trim().split('\n')) {
      issues.add('$f 有未提交的变更');
    }
  }

  const untrackedArgs = ['ls-files', '--others', '--exclude-standard', _genDir];
  final untrackedResult = await Process.run('git', untrackedArgs);
  if (untrackedResult.exitCode == 0 && (untrackedResult.stdout as String).trim().isNotEmpty) {
    for (final f in (untrackedResult.stdout as String).trim().split('\n')) {
      issues.add('$f 未跟踪');
    }
  }

  return {
    'builder': 'git',
    'status': issues.isNotEmpty ? 'error' : (warnings.isNotEmpty ? 'warning' : 'ok'),
    'issues': issues,
    'warnings': warnings,
  };
}

void _printPrettyResults(List<Map> results, List<String> builders) {
  print('=== 代码生成验证 ===');
  print('Builders: ${builders.join(', ')}');
  print('');

  for (final r in results) {
    final statusIcon = r['status'] == 'ok'
        ? '✅'
        : r['status'] == 'warning'
            ? '⚠️'
            : '❌';
    print('$statusIcon ${r['builder']}: ${r['status']}');

    for (final issue in (r['issues'] as List)) {
      print('   ❌ $issue');
    }
    for (final warning in (r['warnings'] as List)) {
      print('   ⚠️  $warning');
    }
  }

  print('');
  final hasError = results.any((r) => r['status'] == 'error');
  if (hasError) {
    print('修复命令: dart run build_runner build --delete-conflicting-outputs && git add lib/gen/');
  } else {
    print('所有代码生成产物完整且一致');
  }
}

// ==================== status ====================

Future<void> _status(List<String> args) async {
  final jsonOutput = args.contains('--json');

  final pubspec = await _loadPubspec();
  final devDeps = pubspec['dev_dependencies'] as Map<String, dynamic>? ?? {};

  final status = <String, dynamic>{
    'builders': <String, dynamic>{
      'slang': devDeps.containsKey('slang_build_runner'),
      'dart_mappable': devDeps.containsKey('dart_mappable_builder'),
      'flutter_gen': devDeps.containsKey('flutter_gen_runner'),
      'freezed': devDeps.containsKey('freezed'),
    },
    'gen_dir_exists': Directory(_genDir).existsSync(),
    'files': <String, dynamic>{},
  };

  final genDir = Directory(_genDir);
  if (genDir.existsSync()) {
    await for (final entity in genDir.list()) {
      if (entity is File) {
        final name = _basename(entity.path);
        status['files'][name] = 'present';
      }
    }
  }

  if (jsonOutput) {
    print(jsonEncode(status));
  } else {
    print('=== 代码生成状态 ===');
    final builders = (status['builders'] as Map).entries;
    for (final e in builders) {
      final icon = e.value ? '✅' : '❌';
      print('$icon ${e.key}: ${e.value ? 'enabled' : 'disabled'}');
    }
    print('');
    print('Gen dir: ${status['gen_dir_exists'] ? 'exists' : 'missing'}');
    final files = (status['files'] as Map).keys;
    if (files.isNotEmpty) {
      print('Generated files: ${files.length}');
      for (final f in files.take(10)) {
        print('  - $f');
      }
      if (files.length > 10) {
        print('  ... 还有 ${files.length - 10} 个文件');
      }
    }
  }
}

// ==================== generate ====================

Future<void> _generate(List<String> args) async {
  print('运行 build_runner build...');
  final result = await Process.run(
    'dart',
    ['run', 'build_runner', 'build', '--delete-conflicting-outputs'],
    mode: ProcessStartMode.inheritStdio,
  );
  exit(result.exitCode);
}

// ==================== clean ====================

Future<void> _clean(List<String> args) async {
  final genDir = Directory(_genDir);
  if (genDir.existsSync()) {
    print('删除 $_genDir 目录...');
    await genDir.delete(recursive: true);
  }

  print('运行 build_runner clean...');
  final result = await Process.run(
    'dart',
    ['run', 'build_runner', 'clean'],
    mode: ProcessStartMode.inheritStdio,
  );
  exit(result.exitCode);
}

// ==================== helpers ====================

Future<Map<String, dynamic>> _loadPubspec() async {
  try {
    final content = await File(_pubspecYaml).readAsString();
    return _parseSimpleYaml(content);
  } catch (_) {
    return {};
  }
}

Future<Map<String, dynamic>> _loadBuildYaml() async {
  try {
    final content = await File(_buildYaml).readAsString();
    return _parseSimpleYaml(content);
  } catch (_) {
    return {};
  }
}
