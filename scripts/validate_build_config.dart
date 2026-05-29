import 'dart:convert';
import 'dart:io';

// Singleton configuration loaded from build_matrix.yaml
class BuildMatrix {
  static final BuildMatrix _instance = BuildMatrix._internal();
  factory BuildMatrix() => _instance;
  BuildMatrix._internal();

  bool _loaded = false;

  String get rootDir => Directory.current.parent.parent.path;
  String get scriptsDir => Directory.current.path;
  String get matrixPath => join(rootDir, 'scripts', 'build_matrix.yaml');

  String join(String part1, String part2, [String? part3]) {
    if (part3 != null) {
      return '$part1${Platform.pathSeparator}$part2${Platform.pathSeparator}$part3';
    }
    return '$part1${Platform.pathSeparator}$part2';
  }

  String joinRoot(String relative) {
    return '$rootDir${Platform.pathSeparator}$relative';
  }

  String joinScripts(String relative) {
    return '$scriptsDir${Platform.pathSeparator}$relative';
  }

  Future<void> load() async {
    if (_loaded) return;

    // Use the Python query tool to get structured data
    final queryPath = joinScripts('matrix_query.py');

    _yaml = <String, dynamic>{
      'targets': <String, Map<String, dynamic>>{},
      'tray_icons': <String, Map<String, dynamic>>{},
    };

    // Load targets for each platform
    for (final platform in ['windows', 'macos', 'linux']) {
      final targets = <String, dynamic>{};
      final targetResult = await _runQuery([queryPath, 'get-targets', platform]);
      for (final line in targetResult.split('\n')) {
        if (line.trim().isEmpty) continue;
        final parts = line.split('|');
        if (parts.length >= 2) {
          targets[parts[0]] = {'description': parts[1]};
        }
      }
      (_yaml['targets'] as Map<String, dynamic>)[platform] = targets;
    }

    // Load tray icons
    final trayResult = await _runQuery([queryPath, 'get-tray-icons']);
    final trayIcons = <String, Map<String, dynamic>>{};
    for (final line in trayResult.split('\n')) {
      if (line.trim().isEmpty) continue;
      final parts = line.split('|');
      if (parts.length >= 3) {
        trayIcons[parts[0]] = {'path': parts[1], 'description': parts[2]};
      }
    }
    _yaml['tray_icons'] = trayIcons;

    _loaded = true;
  }

  Future<String> _runQuery(List<String> args) async {
    final result = await Process.run('python3', args);
    if (result.exitCode != 0) {
      stderr.writeln('Query failed: ${args.join(' ')}');
      stderr.writeln(result.stderr);
      exit(1);
    }
    return (result.stdout as String).trim();
  }

  Future<String> getPubspecVersion() async {
    final queryPath = joinScripts('matrix_query.py');
    return await _runQuery([queryPath, 'get-pubspec-version']);
  }

  Future<List<Map<String, String>>> getRequiredFiles(String platform, String target) async {
    final queryPath = joinScripts('matrix_query.py');
    final result = await _runQuery([queryPath, 'get-required-files', platform, target]);
    final files = <Map<String, String>>[];
    for (final line in result.split('\n')) {
      if (line.trim().isEmpty) continue;
      final parts = line.split('|');
      if (parts.length >= 2) {
        files.add({'path': parts[0], 'description': parts[1]});
      }
    }
    return files;
  }

  Future<List<Map<String, String>>> getRequiredDirs(String platform, String target) async {
    final queryPath = joinScripts('matrix_query.py');
    final result = await _runQuery([queryPath, 'get-required-dirs', platform, target]);
    final dirs = <Map<String, String>>[];
    for (final line in result.split('\n')) {
      if (line.trim().isEmpty) continue;
      final parts = line.split('|');
      if (parts.length >= 2) {
        dirs.add({'path': parts[0], 'description': parts[1]});
      }
    }
    return dirs;
  }

  Future<List<Map<String, String>>> getVersionSync(String platform) async {
    final queryPath = joinScripts('matrix_query.py');
    final result = await _runQuery([queryPath, 'get-version-sync', platform]);
    final syncs = <Map<String, String>>[];
    for (final line in result.split('\n')) {
      if (line.trim().isEmpty) continue;
      final parts = line.split('|');
      if (parts.length >= 3) {
        syncs.add({
          'target': parts[0],
          'file': parts[1],
          'pattern': parts[2].replaceAll("'", ""),
        });
      }
    }
    return syncs;
  }

  Future<List<String>> getPlatforms() async {
    return ['windows', 'macos', 'linux', 'android', 'ios'];
  }

  Future<List<String>> getTargets(String platform) async {
    final queryPath = joinScripts('matrix_query.py');
    final result = await _runQuery([queryPath, 'get-targets', platform]);
    final targets = <String>[];
    for (final line in result.split('\n')) {
      if (line.trim().isEmpty) continue;
      final parts = line.split('|');
      if (parts.isNotEmpty) {
        targets.add(parts[0]);
      }
    }
    return targets;
  }
}

class ValidationResult {
  final errors = <String>[];
  final warnings = <String>[];

  void error(String msg) => errors.add(msg);
  void warn(String msg) => warnings.add(msg);
}

String? _platformArg;
String? _targetArg;

final matrix = BuildMatrix();
final result = ValidationResult();

void main(List<String> args) async {
  _parseArgs(args);
  await matrix.load();

  print('=== LocalSend Build Configuration Validator (Dart) ===');
  print('Platform: ${_platformArg ?? 'all'} | Target: ${_targetArg ?? 'all'}');
  print('Root: ${matrix.rootDir}\n');

  final pubspecVersion = await matrix.getPubspecVersion();
  print('pubspec version: $pubspecVersion\n');

  final platforms = _platformArg != null ? [_platformArg!] : await matrix.getPlatforms();

  for (final platform in platforms) {
    print('--- Checking $platform ---');
    final targets = _targetArg != null ? [_targetArg!] : await matrix.getTargets(platform);

    for (final target in targets) {
      print('  Target: $target');
      await _checkVersionSync(platform, pubspecVersion);
      await _checkRequiredResources(platform, target);
      await _checkContentSchemas(platform, target);
      await _checkCIEnvironment(platform, target);
      await _checkBuildScript(platform, target);
    }
    print('');
  }

  await _checkCrossPlatformTrayIcons();
  await _checkAllBuildScriptsPreflight();

  _printResults();
}

void _parseArgs(List<String> args) {
  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--platform':
        if (i + 1 < args.length) {
          _platformArg = args[++i];
          if (!['windows', 'macos', 'linux'].contains(_platformArg)) {
            stderr.writeln('Invalid platform: $_platformArg');
            exit(2);
          }
        }
        break;
      case '--target':
        if (i + 1 < args.length) {
          _targetArg = args[++i];
        }
        break;
      case '--help':
      case '-h':
        print('Usage: dart run validate_build_config.dart [--platform <windows|macos|linux>] [--target <target>]');
        print('Config source: build_matrix.yaml');
        exit(0);
      default:
        stderr.writeln('Unknown argument: ${args[i]}');
        exit(2);
    }
  }
}

Future<void> _checkVersionSync(String platform, String pubspecVersion) async {
  final syncs = await matrix.getVersionSync(platform);
  if (syncs.isEmpty) {
    print('    (no version sync checks)');
    return;
  }

  for (final sync in syncs) {
    final syncTarget = sync['target']!;
    final syncFile = sync['file']!;
    final pattern = sync['pattern']!;

    final fullPath = matrix.joinRoot(syncFile);
    if (!File(fullPath).existsSync()) {
      result.error('Version sync file not found: $syncFile');
      continue;
    }

    final content = await File(fullPath).readAsString();
    final match = RegExp(pattern).firstMatch(content);
    if (match == null) {
      result.error('Cannot extract version from $syncFile using pattern: $pattern');
      continue;
    }

    final extracted = match.group(1)!;
    if (extracted != pubspecVersion) {
      result.error('Version mismatch ($syncTarget): $extracted != pubspec $pubspecVersion');
    } else {
      print('    ✓ $syncTarget version matches: $extracted');
    }
  }
}

Future<void> _checkRequiredResources(String platform, String target) async {
  final files = await matrix.getRequiredFiles(platform, target);
  final dirs = await matrix.getRequiredDirs(platform, target);

  for (final file in files) {
    final filePath = file['path']!;
    final description = file['description']!;
    if (File(matrix.joinRoot(filePath)).existsSync()) {
      print('    ✓ ${description.split(':')[0]}');
    } else {
      result.error('$description missing: $filePath');
    }
  }

  for (final dir in dirs) {
    final dirPath = dir['path']!;
    final description = dir['description']!;
    if (Directory(matrix.joinRoot(dirPath)).existsSync()) {
      print('    ✓ $description');
    } else {
      result.error('$description missing: $dirPath');
    }
  }
}

Future<void> _checkContentSchemas(String platform, String target) async {
  final queryPath = matrix.joinScripts('matrix_query.py');
  final resultLines = <String>[];

  final process = await Process.start('python3', [queryPath, 'get-required-content', platform, target]);
  await for (final line in process.stdout.transform(utf8.decoder).transform(const LineSplitter())) {
    resultLines.add(line);
  }
  final exitCode = await process.exitCode;
  if (exitCode != 0) {
    result.error('Failed to load schema data for $platform/$target');
    return;
  }

  String? currentSchemaName;
  String? currentFile;
  final currentKeys = <String>[];
  String? iconPattern;
  final iconSizes = <String>[];
  String? msixPattern;
  final msixTypes = <String>[];
  final msixScales = <String>[];

  void validatePendingSchema() {
    if (currentSchemaName != null && currentFile != null && currentKeys.isNotEmpty) {
      _validateSchema(currentSchemaName!, currentFile!, currentKeys);
    }
    currentSchemaName = null;
    currentFile = null;
    currentKeys.clear();
  }

  Future<void> validateIconSizes() async {
    if (iconPattern != null && iconSizes.isNotEmpty) {
      var missing = 0;
      for (final size in iconSizes) {
        final iconPath = iconPattern!.replaceAll('{size}', size);
        final fullPath = matrix.joinRoot(iconPath);
        if (!File(fullPath).existsSync()) {
          result.error('macOS icon missing: ${size}px ($iconPath)');
          missing++;
        } else {
          print('    ✓ macOS icon ${size}px: $iconPath');
        }
      }
      if (missing > 0) {
        result.error('macOS icon size validation failed ($missing missing)');
      }
    }
    iconPattern = null;
    iconSizes.clear();
  }

  Future<void> validateMsixImages() async {
    if (msixPattern != null && msixTypes.isNotEmpty) {
      var missing = 0;
      for (final t in msixTypes) {
        for (final s in msixScales) {
          var imgPath = msixPattern!.replaceAll('{type}', t);
          imgPath = imgPath.replaceAll('{scale}', s);
          final fullPath = matrix.joinRoot(imgPath);
          if (!File(fullPath).existsSync()) {
            result.error('MSIX image missing: $t.$s ($imgPath)');
            missing++;
          }
        }
      }
      if (missing > 0) {
        result.error('MSIX image validation failed ($missing missing)');
      } else {
        print('    ✓ MSIX images complete (${msixTypes.length} types x ${msixScales.length} scales)');
      }
    }
    msixPattern = null;
    msixTypes.clear();
    msixScales.clear();
  }

  for (final line in resultLines) {
    if (line.startsWith('SCHEMA|')) {
      await validatePendingSchema();
      await validateIconSizes();
      final parts = line.split('|');
      currentSchemaName = parts.length >= 2 ? parts[1] : '';
      currentFile = null;
      currentKeys.clear();
    } else if (line.startsWith('  FILE|')) {
      currentFile = line.substring('  FILE|'.length);
    } else if (line.startsWith('  KEY|')) {
      currentKeys.add(line.substring('  KEY|'.length));
    } else if (line.startsWith('  FIELD|')) {
      currentKeys.add(line.substring('  FIELD|'.length));
    } else if (line.startsWith('  ANY_OF|')) {
      currentKeys.add('ANY_OF||${line.substring('  ANY_OF|'.length)}');
    } else if (line.startsWith('  SEVERITY|')) {
      // Severity marker - not used in Dart validation
    } else if (line.startsWith('  PATTERN|')) {
      final pattern = line.substring('  PATTERN|'.length);
      if (currentSchemaName?.contains('icon') ?? false) {
        iconPattern = pattern;
      } else {
        msixPattern = pattern;
      }
    } else if (line.startsWith('  SIZE|')) {
      iconSizes.add(line.substring('  SIZE|'.length));
    } else if (line.startsWith('  TYPE|')) {
      msixTypes.add(line.substring('  TYPE|'.length));
    } else if (line.startsWith('  SCALE|')) {
      msixScales.add(line.substring('  SCALE|'.length));
    } else if (line.startsWith('MSIX_IMAGES|')) {
      await validatePendingSchema();
      await validateIconSizes();
    } else if (line.startsWith('FILE|')) {
      await validatePendingSchema();
      await validateIconSizes();

      final parts = line.split('|');
      if (parts.length >= 4) {
        final filePath = parts[1];
        final desc = parts[2];
        final content = parts[3];
        final fullPath = matrix.joinRoot(filePath);
        if (!File(fullPath).existsSync()) {
          result.error('$desc file missing: $filePath');
        } else if (content.startsWith('ANY_OF||')) {
          final options = content.substring('ANY_OF||'.length).split('||');
          var found = false;
          final fileContent = await File(fullPath).readAsString();
          for (final opt in options) {
            if (fileContent.contains(opt)) {
              found = true;
              break;
            }
          }
          if (!found) {
            result.error('$desc missing at least one of: ${options.join(', ')} (in: $filePath)');
          } else {
            print('    ✓ $desc: has at least one of: ${options.join(', ')}');
          }
        } else if (content.isNotEmpty) {
          final fileContent = await File(fullPath).readAsString();
          if (!fileContent.contains(content)) {
            result.error('$desc missing required content "$content" in: $filePath');
          } else {
            print('    ✓ $desc: contains "$content"');
          }
        }
      }
    }
  }

  await validatePendingSchema();
  await validateIconSizes();
  await validateMsixImages();
}

Future<void> _validateSchema(String schemaName, String filePath, List<String> requiredKeys) async {
  final fullPath = matrix.joinRoot(filePath);
  if (!File(fullPath).existsSync()) {
    result.error('Schema file not found: $filePath (schema: $schemaName)');
    return;
  }

  final content = await File(fullPath).readAsString();
  var missing = 0;
  for (final key in requiredKeys) {
    if (key.startsWith('ANY_OF||')) {
      final options = key.substring('ANY_OF||'.length).split('||');
      var found = false;
      for (final opt in options) {
        if (content.contains(opt)) {
          found = true;
          break;
        }
      }
      if (!found) {
        result.error('Schema "$schemaName" missing at least one of: ${options.join(', ')} (in: $filePath)');
        missing++;
      } else {
        print('    ✓ Schema "$schemaName" has at least one of: ${options.join(', ')}');
      }
    } else {
      if (!content.contains(key)) {
        result.error('Schema "$schemaName" missing "$key" in: $filePath');
        missing++;
      }
    }
  }

  if (missing == 0) {
    print('    ✓ Schema "$schemaName" complete: ${filePath.split('/').last}');
  }
}

Future<void> _checkBuildScript(String platform, String target) async {
  final queryPath = matrix.joinScripts('matrix_query.py');
  final result = await Process.run(
    'python3',
    [queryPath, 'get-build-script', platform, target],
    workingDirectory: matrix.rootDir,
  );

  final script = (result.stdout as String).trim();
  if (script == 'null' || script.isEmpty) {
    print('    ℹ No dedicated build script (CI distributor-based)');
    return;
  }

  final scriptPath = matrix.joinRoot(script);
  if (!File(scriptPath).existsSync()) {
    result.error('Build script missing: $script');
    return;
  }

  final content = await File(scriptPath).readAsString();
  final containsPreflight = content.toLowerCase().contains('preflight');
  final containsArgs = content.contains('$platform $target');

  if (!containsPreflight) {
    result.error('Build script $script does NOT call preflight — all build scripts must invoke preflight.sh with correct platform/target');
  } else if (!containsArgs) {
    result.error('Build script $script does NOT call preflight with "$platform $target" — mismatch between matrix declaration and actual call');
  } else {
    print('    ✓ Build script calls preflight with correct args: $platform $target');
  }
}

Future<void> _checkCIEnvironment(String platform, String target) async {
  final ciEnv = Platform.environment['CI'] == 'true';
  if (!ciEnv) return;

  final queryPath = matrix.joinScripts('matrix_query.py');
  final resultLines = <String>[];

  final process = await Process.start('python3', [queryPath, 'get-required-envs', platform, target, '--ci']);
  await for (final line in process.stdout.transform(utf8.decoder).transform(const LineSplitter())) {
    resultLines.add(line);
  }

  for (final line in resultLines) {
    if (line.trim().isEmpty) continue;
    final parts = line.split('|');
    if (parts.length >= 2) {
      final varName = parts[0];
      final desc = parts[1];
      if (Platform.environment[varName] == null) {
        result.warn('CI environment variable not set: $varName ($desc)');
      } else {
        print('    ✓ CI env: $varName');
      }
    }
  }
}

Future<void> _checkCrossPlatformTrayIcons() async {
  if (_platformArg != null && _targetArg != null) return;

  print('--- Checking cross-platform tray icons ---');
  final queryPath = matrix.joinScripts('matrix_query.py');
  final resultLines = <String>[];

  final process = await Process.start('python3', [queryPath, 'get-tray-icons']);
  await for (final line in process.stdout.transform(utf8.decoder).transform(const LineSplitter())) {
    resultLines.add(line);
  }

  for (final line in resultLines) {
    if (line.trim().isEmpty) continue;
    final parts = line.split('|');
    if (parts.length >= 3) {
      final name = parts[0];
      final filePath = parts[1];
      final desc = parts[2];
      final fullPath = matrix.joinRoot(filePath);
      if (File(fullPath).existsSync()) {
        print('  ✓ ${desc.split('(')[0].trim()}');
      } else {
        result.error('Tray icon missing for $name: $filePath');
      }
    }
  }
  print('');
}

Future<void> _checkAllBuildScriptsPreflight() async {
  if (_platformArg != null && _targetArg != null) return;

  print('--- Checking all build scripts preflight coverage ---');
  final queryPath = matrix.joinScripts('matrix_query.py');
  final result = await Process.run(
    'python3',
    [queryPath, 'check-preflight-in-scripts'],
    workingDirectory: matrix.rootDir,
  );

  final output = (result.stdout as String).trim();
  if (result.exitCode != 0) {
    for (final line in output.split('\n')) {
      if (line.trim().isEmpty) continue;
      if (line.startsWith('MISSING|')) {
        final parts = line.split('|');
        result.error('Build script missing: ${parts[3]} (${parts[1]}/${parts[2]})');
      } else if (line.startsWith('NO_CALL|')) {
        final parts = line.split('|');
        result.error('Build script ${parts[3]} does NOT call preflight with "${parts[1]} ${parts[2]}"');
      }
    }
    print('  ✖ Some build scripts failed verification');
  } else {
    print('  ✓ $output');
  }
}

void _printResults() {
  print('=== Results ===');

  if (result.warnings.isNotEmpty) {
    print('\nWarnings (${result.warnings.length}):');
    for (final w in result.warnings) {
      print('  ⚠  $w');
    }
  }
  if (result.errors.isNotEmpty) {
    print('\nErrors (${result.errors.length}):');
    for (final e in result.errors) {
      print('  ✖  $e');
    }
    print('\n✖ VALIDATION FAILED — fix the errors above before building.');
    print('  Config source: build_matrix.yaml');
    exit(1);
  }
  if (result.warnings.isEmpty) {
    print('\n✓ ALL CHECKS PASSED');
  } else {
    print('\n✓ Passed with ${result.warnings.length} warning(s)');
  }
  print('  Config source: build_matrix.yaml');
}
