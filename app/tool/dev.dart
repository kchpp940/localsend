// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

// ============================================================================
// 简单 YAML 解析器（零依赖）
// ============================================================================

class SimpleYaml {
  static dynamic parse(String content) {
    final lines = content.split('\n');
    return _parseBlock(lines, 0, 0).value;
  }

  static _ParseResult _parseBlock(List<String> lines, int startIndex, int baseIndent) {
    final result = <String, dynamic>{};
    int i = startIndex;

    while (i < lines.length) {
      final line = lines[i];
      if (line.trim().isEmpty || line.trim().startsWith('#')) {
        i++;
        continue;
      }

      final indent = _getIndent(line);
      if (indent < baseIndent) {
        break;
      }
      if (indent > baseIndent) {
        i++;
        continue;
      }

      final trimmed = line.trim();

      if (trimmed.startsWith('- ')) {
        final listResult = _parseList(lines, i, baseIndent);
        return _ParseResult(listResult.value, listResult.index);
      }

      final colonMatch = RegExp(r'^(\S+):\s*(.*)$').firstMatch(trimmed);
      if (colonMatch == null) {
        i++;
        continue;
      }

      final key = colonMatch.group(1)!;
      final value = colonMatch.group(2)!.trim();

      if (value.isEmpty) {
        final nested = _parseBlock(lines, i + 1, baseIndent + 2);
        result[key] = nested.value;
        i = nested.index;
      } else if (value.startsWith('[')) {
        result[key] = _parseInlineList(value);
        i++;
      } else {
        result[key] = _parseValue(value);
        i++;
      }
    }

    return _ParseResult(result, i);
  }

  static _ParseResult _parseList(List<String> lines, int startIndex, int baseIndent) {
    final list = <dynamic>[];
    int i = startIndex;

    while (i < lines.length) {
      final line = lines[i];
      if (line.trim().isEmpty) {
        i++;
        continue;
      }

      final indent = _getIndent(line);
      if (indent < baseIndent) {
        break;
      }

      final trimmed = line.trim();
      if (trimmed.startsWith('- ')) {
        final value = trimmed.substring(2).trim();
        list.add(_parseValue(value));
        i++;
      } else {
        break;
      }
    }

    return _ParseResult(list, i);
  }

  static int _getIndent(String line) {
    int indent = 0;
    for (int i = 0; i < line.length; i++) {
      if (line[i] == ' ') indent++;
      else if (line[i] == '\t') indent += 2;
      else break;
    }
    return indent;
  }

  static dynamic _parseValue(String value) {
    if (value == 'true') return true;
    if (value == 'false') return false;
    if (value == 'null' || value == '~') return null;
    if (value.startsWith('"') && value.endsWith('"')) {
      return value.substring(1, value.length - 1);
    }
    if (value.startsWith("'") && value.endsWith("'")) {
      return value.substring(1, value.length - 1);
    }
    final num = num.tryParse(value);
    if (num != null) return num;
    return value;
  }

  static List<dynamic> _parseInlineList(String value) {
    final content = value.substring(1, value.length - 1);
    return content.split(',').map((e) => _parseValue(e.trim())).toList();
  }
}

class _ParseResult {
  final dynamic value;
  final int index;
  _ParseResult(this.value, this.index);
}

// ============================================================================
// 核心数据模型
// ============================================================================

class PipelineStep {
  final String name;
  final String description;
  final List<String> inputs;
  final List<String> outputs;
  final String workDir;
  final String command;
  final List<String> args;
  final String fixCommand;
  final List<String> dependsOn;
  final String? sourceConfig;

  const PipelineStep({
    required this.name,
    required this.description,
    required this.inputs,
    required this.outputs,
    required this.workDir,
    required this.command,
    required this.args,
    required this.fixCommand,
    this.dependsOn = const [],
    this.sourceConfig,
  });

  String get uniqueFixCommand => fixCommand;
}

class StepResult {
  final PipelineStep step;
  final bool success;
  final int? exitCode;
  final String? stdout;
  final String? stderr;
  final Duration duration;
  final String? error;

  StepResult({
    required this.step,
    required this.success,
    this.exitCode,
    this.stdout,
    this.stderr,
    required this.duration,
    this.error,
  });
}

class ValidationIssue {
  final String type;
  final String severity;
  final String message;
  final String? filePath;
  final String? sourcePath;
  final PipelineStep? relatedStep;

  const ValidationIssue({
    required this.type,
    required this.severity,
    required this.message,
    this.filePath,
    this.sourcePath,
    this.relatedStep,
  });

  String get fixCommand => relatedStep?.uniqueFixCommand ?? '请手动检查';
}

class FieldInfo {
  final String name;
  final String type;
  FieldInfo(this.name, this.type);
}

// ============================================================================
// 全局路径
// ============================================================================

final String scriptPath = Platform.script.toFilePath();
final String toolDir = File(scriptPath).parent.path;
final String appRoot = File(scriptPath).parent.parent.path;
final String rootDir = File(scriptPath).parent.parent.parent.path;
final String commonRoot = '$rootDir/common';

const List<String> generatedFileMarkers = [
  'GENERATED CODE - DO NOT MODIFY BY HAND',
  'This file is automatically generated',
  'Generated file. Do not edit',
  '@generated by',
  'Mocks generated by',
];

// ============================================================================
// 配置解析器
// ============================================================================

class ConfigParser {
  static Future<Map<String, dynamic>> parseFrbConfig() async {
    final configFile = File('$appRoot/flutter_rust_bridge.yaml');
    if (!configFile.existsSync()) {
      return {};
    }
    final content = await configFile.readAsString();
    try {
      return SimpleYaml.parse(content) as Map<String, dynamic>;
    } catch (e) {
      return {};
    }
  }

  static Future<Map<String, dynamic>> parseBuildYaml(String dir) async {
    final configFile = File('$dir/build.yaml');
    if (!configFile.existsSync()) {
      return {};
    }
    final content = await configFile.readAsString();
    try {
      return SimpleYaml.parse(content) as Map<String, dynamic>;
    } catch (e) {
      return {};
    }
  }

  static Future<List<String>> scanRustInputs() async {
    final rustApiDir = Directory('$appRoot/rust/src/api');
    final files = <String>[];

    if (rustApiDir.existsSync()) {
      await for (final entity in rustApiDir.list()) {
        if (entity is File && entity.path.endsWith('.rs')) {
          files.add(entity.path.replaceAll('$appRoot/', ''));
        }
      }
    }

    final libRs = File('$appRoot/rust/src/lib.rs');
    if (libRs.existsSync()) {
      files.add('rust/src/lib.rs');
    }

    files.add('flutter_rust_bridge.yaml');
    files.sort();
    return files;
  }

  static Future<List<String>> scanFrbOutputs(Map<String, dynamic> frbConfig) async {
    final outputs = <String>[];

    final rustOutput = frbConfig['rust_output'] ?? 'rust/src/frb_generated.rs';
    outputs.add(rustOutput.toString());

    final dartOutputDir = frbConfig['dart_output']?.toString() ?? 'lib/rust';

    outputs.add('$dartOutputDir/frb_generated.dart');
    outputs.add('$dartOutputDir/frb_generated.io.dart');
    outputs.add('$dartOutputDir/frb_generated.web.dart');

    final rustApiDir = Directory('$appRoot/rust/src/api');
    if (rustApiDir.existsSync()) {
      await for (final entity in rustApiDir.list()) {
        if (entity is File && entity.path.endsWith('.rs')) {
          final basename = _basenameWithoutExtension(entity.path);
          if (basename != 'mod') {
            outputs.add('$dartOutputDir/api/$basename.dart');
            final content = await entity.readAsString();
            if (content.contains('#[frb]') || content.contains('struct ') || content.contains('enum ')) {
              outputs.add('$dartOutputDir/api/$basename.freezed.dart');
            }
          }
        }
      }
    }

    return outputs.toSet().toList()..sort();
  }

  static Future<List<String>> scanPartFiles(String dir) async {
    final parts = <String>[];
    final libDir = Directory('$dir/lib');

    if (!libDir.existsSync()) return parts;

    await for (final entity in libDir.list(recursive: true)) {
      if (entity is File && entity.path.endsWith('.dart')) {
        final content = await entity.readAsString();
        if (content.contains("part '") || content.contains('part "')) {
          final relPath = entity.path.replaceAll('$dir/', '');
          parts.add(relPath);
        }
      }
    }

    return parts;
  }

  static Future<List<String>> scanBuildRunnerOutputs(String dir) async {
    final outputs = <String>[];
    final libDir = Directory('$dir/lib');

    if (libDir.existsSync()) {
      await for (final entity in libDir.list(recursive: true)) {
        if (entity is File && entity.path.endsWith('.dart')) {
          final content = await entity.readAsString();

          final partRegex = RegExp(r'''part\s+['"]([^'"]+\.(?:mapper|freezed)\.dart)['"]''');
          for (final match in partRegex.allMatches(content)) {
            final partFileName = match.group(1)!;
            final entityDir = entity.parent.path;
            final fullPath = '$entityDir/$partFileName';
            final relPath = fullPath.replaceAll('$dir/', '');
            outputs.add(relPath);
          }
        }
      }
    }

    if (dir == appRoot) {
      final pubspec = File('$dir/pubspec.yaml');
      if (pubspec.existsSync()) {
        final pubspecContent = await pubspec.readAsString();
        if (pubspecContent.contains('flutter_gen') || pubspecContent.contains('assets:')) {
          outputs.add('lib/gen/assets.gen.dart');
        }
      }

      final mocksFile = File('$dir/test/mocks.dart');
      if (mocksFile.existsSync()) {
        outputs.add('test/mocks.mocks.dart');
      }
    }

    return outputs.toSet().toList()..sort();
  }

  static Future<List<String>> scanI18nInputs() async {
    final i18nDir = Directory('$appRoot/assets/i18n');
    final files = <String>[];

    if (i18nDir.existsSync()) {
      await for (final entity in i18nDir.list()) {
        if (entity is File &&
            entity.path.endsWith('.json') &&
            !entity.path.contains('_missing') &&
            !entity.path.contains('_unused')) {
          files.add(entity.path.replaceAll('$appRoot/', ''));
        }
      }
    }

    files.sort();
    return files;
  }

  static Future<List<String>> scanSlangOutputs() async {
    final outputs = <String>[];
    final i18nDir = Directory('$appRoot/assets/i18n');

    outputs.add('lib/gen/strings.g.dart');

    if (i18nDir.existsSync()) {
      await for (final entity in i18nDir.list()) {
        if (entity is File &&
            entity.path.endsWith('.json') &&
            !entity.path.contains('_missing') &&
            !entity.path.contains('_unused')) {
          final localeName = _basenameWithoutExtension(entity.path);
          final dartLocale = localeName.replaceAll('-', '_');
          outputs.add('lib/gen/strings_$dartLocale.g.dart');
        }
      }
    }

    outputs.sort();
    return outputs;
  }
}

// ============================================================================
// Pipeline 构建器（从配置动态推导）
// ============================================================================

class PipelineBuilder {
  static Future<CodegenPipeline> build() async {
    final frbConfig = await ConfigParser.parseFrbConfig();
    final appBuildConfig = await ConfigParser.parseBuildYaml(appRoot);
    final commonBuildConfig = await ConfigParser.parseBuildYaml(commonRoot);

    final frbInputs = await ConfigParser.scanRustInputs();
    final frbOutputs = await ConfigParser.scanFrbOutputs(frbConfig);

    final appPartFiles = await ConfigParser.scanPartFiles(appRoot);
    final commonPartFiles = await ConfigParser.scanPartFiles(commonRoot);
    final appBuildOutputs = await ConfigParser.scanBuildRunnerOutputs(appRoot);
    final commonBuildOutputs = await ConfigParser.scanBuildRunnerOutputs(commonRoot);

    final i18nInputs = await ConfigParser.scanI18nInputs();
    final slangOutputs = await ConfigParser.scanSlangOutputs();

    final steps = <PipelineStep>[];

    steps.add(PipelineStep(
      name: 'flutter_rust_bridge',
      description: '生成 Flutter Rust Bridge 代码',
      inputs: frbInputs,
      outputs: frbOutputs,
      workDir: appRoot,
      command: 'flutter_rust_bridge_codegen',
      args: ['generate'],
      fixCommand: 'cd $appRoot && flutter_rust_bridge_codegen generate',
      sourceConfig: 'flutter_rust_bridge.yaml',
    ));

    final appInputs = <String>[
      'build.yaml',
      'pubspec.yaml',
      ...appPartFiles,
    ];
    steps.add(PipelineStep(
      name: 'build_runner:app',
      description: '在 app 包中运行 build_runner',
      inputs: appInputs,
      outputs: appBuildOutputs,
      workDir: appRoot,
      command: 'dart',
      args: ['run', 'build_runner', 'build', '--delete-conflicting-outputs'],
      fixCommand: 'cd $appRoot && dart run build_runner build --delete-conflicting-outputs',
      dependsOn: ['flutter_rust_bridge'],
      sourceConfig: 'build.yaml',
    ));

    final commonInputs = <String>[
      'build.yaml',
      'pubspec.yaml',
      ...commonPartFiles,
    ];
    if (Directory(commonRoot).existsSync()) {
      steps.add(PipelineStep(
        name: 'build_runner:common',
        description: '在 common 包中运行 build_runner',
        inputs: commonInputs,
        outputs: commonBuildOutputs,
        workDir: commonRoot,
        command: 'dart',
        args: ['run', 'build_runner', 'build', '--delete-conflicting-outputs'],
        fixCommand: 'cd $commonRoot && dart run build_runner build --delete-conflicting-outputs',
        sourceConfig: 'common/build.yaml',
      ));
    }

    steps.add(PipelineStep(
      name: 'slang',
      description: '生成 slang 国际化代码',
      inputs: i18nInputs,
      outputs: slangOutputs,
      workDir: appRoot,
      command: 'dart',
      args: ['run', 'slang_build_runner', 'build'],
      fixCommand: 'cd $appRoot && dart run slang_build_runner build',
      dependsOn: ['build_runner:app'],
      sourceConfig: 'assets/i18n/',
    ));

    steps.add(PipelineStep(
      name: 'format',
      description: '格式化生成的代码',
      inputs: [],
      outputs: [],
      workDir: appRoot,
      command: 'dart',
      args: ['format', '.'],
      fixCommand: 'cd $appRoot && dart format .',
      dependsOn: ['slang', 'build_runner:common'],
    ));

    return CodegenPipeline(steps);
  }
}

// ============================================================================
// Pipeline 执行器
// ============================================================================

class CodegenPipeline {
  final List<PipelineStep> steps;
  final DateTime generatedAt;

  const CodegenPipeline(this.steps, {DateTime? generatedAt})
      : generatedAt = generatedAt ?? DateTime.now;

  PipelineStep? findStep(String name) {
    try {
      return steps.firstWhere((s) => s.name == name);
    } catch (_) {
      return null;
    }
  }

  PipelineStep? findStepForFile(String filePath) {
    for (final step in steps) {
      for (final output in step.outputs) {
        if (output.contains('**')) {
          final pattern = output.replaceAll('**', '.*').replaceAll('*', '[^/]*');
          if (RegExp(pattern).hasMatch(filePath)) {
            return step;
          }
        } else if (filePath.endsWith(output) || output.endsWith(filePath)) {
          return step;
        }
      }
    }
    return null;
  }

  Future<List<StepResult>> runAll() async {
    final results = <StepResult>[];
    final completedSteps = <String>{};

    for (final step in steps) {
      print('');
      print('╔══════════════════════════════════════════════════════════════╗');
      print('║  ${step.name}');
      print('║  ${step.description}');
      print('╚══════════════════════════════════════════════════════════════╝');

      final missingDeps = step.dependsOn
          .where((d) => !completedSteps.contains(d))
          .where((d) => findStep(d) != null)
          .toList();

      if (missingDeps.isNotEmpty) {
        print('⚠️  跳过: 缺少依赖 ${missingDeps.join(', ')}');
        results.add(StepResult(
          step: step,
          success: false,
          duration: Duration.zero,
          error: 'Missing dependencies: ${missingDeps.join(', ')}',
        ));
        continue;
      }

      print('  输入: ${step.inputs.take(3).join(', ')}${step.inputs.length > 3 ? '...' : ''}');
      print('  输出: ${step.outputs.take(3).join(', ')}${step.outputs.length > 3 ? '...' : ''}');
      print('  工作目录: ${step.workDir.replaceAll(rootDir, '')}');

      final result = await _runStep(step);
      results.add(result);

      if (result.success) {
        completedSteps.add(step.name);
        print('✅ 成功 (${_formatDuration(result.duration)})');
      } else {
        print('❌ 失败');
        if (result.stdout != null && result.stdout!.isNotEmpty) {
          print('');
          print('stdout:');
          print(result.stdout);
        }
        if (result.stderr != null && result.stderr!.isNotEmpty) {
          print('');
          print('stderr:');
          print(result.stderr);
        }
        if (result.error != null) {
          print('');
          print('错误: ${result.error}');
        }
        print('');
        print('修复命令: ${step.uniqueFixCommand}');
        break;
      }
    }

    return results;
  }

  Future<StepResult> runStep(String stepName) async {
    final step = findStep(stepName);
    if (step == null) {
      throw ArgumentError('Unknown step: $stepName');
    }
    return _runStep(step);
  }

  Future<StepResult> _runStep(PipelineStep step) async {
    final stopwatch = Stopwatch()..start();

    try {
      if (!Directory(step.workDir).existsSync()) {
        return StepResult(
          step: step,
          success: false,
          duration: stopwatch.elapsed,
          error: '工作目录不存在: ${step.workDir}',
        );
      }

      final result = await Process.run(
        step.command,
        step.args,
        workingDirectory: step.workDir,
        runInShell: true,
      );

      stopwatch.stop();

      return StepResult(
        step: step,
        success: result.exitCode == 0,
        exitCode: result.exitCode,
        stdout: result.stdout?.toString().trim(),
        stderr: result.stderr?.toString().trim(),
        duration: stopwatch.elapsed,
      );
    } catch (e) {
      stopwatch.stop();
      return StepResult(
        step: step,
        success: false,
        duration: stopwatch.elapsed,
        error: e.toString(),
      );
    }
  }

  void printSummary(List<StepResult> results) {
    print('');
    print('╔══════════════════════════════════════════════════════════════╗');
    print('║                       Pipeline 执行总结                        ║');
    print('╚══════════════════════════════════════════════════════════════╝');
    print('');

    for (final result in results) {
      final status = result.success ? '✅' : '❌';
      final duration = _formatDuration(result.duration);
      print('  $status ${result.step.name.padRight(25)} $duration');
    }

    final successCount = results.where((r) => r.success).length;
    print('');
    print('  总计: ${results.length} 步, 成功: $successCount, 失败: ${results.length - successCount}');
  }
}

// ============================================================================
// 命令检查器
// ============================================================================

class CommandChecker {
  static final List<String> requiredCommands = [
    'flutter_rust_bridge_codegen',
    'dart',
    'rustc',
    'cargo',
  ];

  static Future<Map<String, bool>> checkAll() async {
    final results = <String, bool>{};
    for (final cmd in requiredCommands) {
      results[cmd] = await _checkCommand(cmd);
    }
    return results;
  }

  static Future<bool> _checkCommand(String command) async {
    try {
      final result = await Process.run(
        command,
        ['--version'],
        runInShell: true,
      );
      return result.exitCode == 0;
    } catch (e) {
      return false;
    }
  }

  static Future<String?> getVersion(String command) async {
    try {
      final result = await Process.run(
        command,
        ['--version'],
        runInShell: true,
      );
      if (result.exitCode == 0) {
        return result.stdout.toString().trim();
      }
      return null;
    } catch (e) {
      return null;
    }
  }
}

// ============================================================================
// 验证器（消费同一份 pipeline metadata）
// ============================================================================

class CodeVerifier {
  final CodegenPipeline pipeline;

  CodeVerifier(this.pipeline);

  Future<List<ValidationIssue>> verifyAll() async {
    final issues = <ValidationIssue>[];

    print('🔍 检查命令可用性...');
    issues.addAll(await verifyCommands());

    print('🔍 检查所有 Pipeline 输出（基于应生成清单）...');
    issues.addAll(await verifyAllPipelineOutputs());

    print('🔍 检查生成文件是否被手改...');
    issues.addAll(await verifyGeneratedNotModified());

    print('🔍 检查 mapper 字段同步...');
    issues.addAll(await verifyMapperFields());

    return issues;
  }

  Future<List<ValidationIssue>> verifyAllPipelineOutputs() async {
    final issues = <ValidationIssue>[];

    for (final step in pipeline.steps) {
      if (step.outputs.isEmpty) continue;
      if (step.name == 'format') continue;

      DateTime? latestSourceMod;
      for (final input in step.inputs) {
        final file = File('${step.workDir}/$input');
        if (file.existsSync()) {
          final modified = await file.lastModified();
          if (latestSourceMod == null || modified.isAfter(latestSourceMod)) {
            latestSourceMod = modified;
          }
        }
      }

      for (final output in step.outputs) {
        if (output.contains('**')) continue;

        final outputFile = File('${step.workDir}/$output');
        final relPath = output;

        if (!outputFile.existsSync()) {
          issues.add(ValidationIssue(
            type: '${step.name.toUpperCase()}_MISSING_OUTPUT',
            severity: 'error',
            message: '缺少生成文件: $relPath',
            filePath: outputFile.path,
            relatedStep: step,
          ));
          continue;
        }

        if (latestSourceMod != null) {
          final outputMod = await outputFile.lastModified();
          if (latestSourceMod.isAfter(outputMod)) {
            issues.add(ValidationIssue(
              type: '${step.name.toUpperCase()}_OUTPUT_STALE',
              severity: 'warning',
              message: '生成文件可能过期: $relPath',
              filePath: outputFile.path,
              relatedStep: step,
            ));
          }
        }

        final content = await outputFile.readAsString();
        final hasMarker = generatedFileMarkers.any((m) => content.contains(m));
        if (!hasMarker) {
          issues.add(ValidationIssue(
            type: '${step.name.toUpperCase()}_INVALID_MARKER',
            severity: 'error',
            message: '文件缺少生成标记，可能被手改: $relPath',
            filePath: outputFile.path,
            relatedStep: step,
          ));
        }
      }
    }

    return issues;
  }

  Future<List<ValidationIssue>> verifyStepOutputs(String stepName) async {
    final step = pipeline.findStep(stepName);
    if (step == null) return [];

    final issues = <ValidationIssue>[];

    DateTime? latestSourceMod;
    for (final input in step.inputs) {
      final file = File('${step.workDir}/$input');
      if (file.existsSync()) {
        final modified = await file.lastModified();
        if (latestSourceMod == null || modified.isAfter(latestSourceMod)) {
          latestSourceMod = modified;
        }
      }
    }

    for (final output in step.outputs) {
      if (output.contains('**')) continue;

      final outputFile = File('${step.workDir}/$output');
      final relPath = output;

      if (!outputFile.existsSync()) {
        issues.add(ValidationIssue(
          type: '${step.name.toUpperCase()}_MISSING_OUTPUT',
          severity: 'error',
          message: '缺少生成文件: $relPath',
          filePath: outputFile.path,
          relatedStep: step,
        ));
        continue;
      }

      if (latestSourceMod != null) {
        final outputMod = await outputFile.lastModified();
        if (latestSourceMod.isAfter(outputMod)) {
          issues.add(ValidationIssue(
            type: '${step.name.toUpperCase()}_OUTPUT_STALE',
            severity: 'warning',
            message: '生成文件可能过期: $relPath',
            filePath: outputFile.path,
            relatedStep: step,
          ));
        }
      }

      final content = await outputFile.readAsString();
      final hasMarker = generatedFileMarkers.any((m) => content.contains(m));
      if (!hasMarker) {
        issues.add(ValidationIssue(
          type: '${step.name.toUpperCase()}_INVALID_MARKER',
          severity: 'error',
          message: '文件缺少生成标记，可能被手改: $relPath',
          filePath: outputFile.path,
          relatedStep: step,
        ));
      }
    }

    return issues;
  }

  // -------------------------------------------------------------------------
  // 命令可用性检查
  // -------------------------------------------------------------------------

  Future<List<ValidationIssue>> verifyCommands() async {
    final issues = <ValidationIssue>[];
    final status = await CommandChecker.checkAll();

    for (final entry in status.entries) {
      if (!entry.value) {
        String fixCmd;
        switch (entry.key) {
          case 'flutter_rust_bridge_codegen':
            fixCmd = 'cargo install flutter_rust_bridge_codegen';
            break;
          case 'dart':
          case 'flutter':
            fixCmd = '安装 Flutter SDK: https://flutter.dev/docs/get-started/install';
            break;
          case 'rustc':
          case 'cargo':
            fixCmd = '安装 Rust: https://www.rust-lang.org/tools/install';
            break;
          default:
            fixCmd = '请安装 ${entry.key}';
        }

        final frbStep = pipeline.findStep('flutter_rust_bridge');
        issues.add(ValidationIssue(
          type: 'MISSING_COMMAND',
          severity: 'error',
          message: '命令不可用: ${entry.key}',
          relatedStep: frbStep,
        ));
      }
    }

    return issues;
  }

  // -------------------------------------------------------------------------
  // 生成文件手改检测（二次校验，补充 verifyAllPipelineOutputs）
  // -------------------------------------------------------------------------

  Future<List<ValidationIssue>> verifyGeneratedNotModified() async {
    final issues = <ValidationIssue>[];

    for (final step in pipeline.steps) {
      if (step.outputs.isEmpty) continue;
      if (step.name == 'format') continue;

      for (final output in step.outputs) {
        if (output.contains('**')) continue;

        final outputFile = File('${step.workDir}/$output');
        if (!outputFile.existsSync()) continue;

        final relPath = output;
        final content = await outputFile.readAsString();

        final hasMarker = generatedFileMarkers.any((m) => content.contains(m));
        if (!hasMarker) {
          issues.add(ValidationIssue(
            type: 'HANDWRITTEN_GEN',
            severity: 'error',
            message: '文件缺少生成标记，可能是手写的: $relPath',
            filePath: outputFile.path,
            relatedStep: step,
          ));
        }
      }
    }

    return issues;
  }

  // -------------------------------------------------------------------------
  // Mapper 字段同步检测
  // -------------------------------------------------------------------------

  Future<List<ValidationIssue>> verifyMapperFields() async {
    final issues = <ValidationIssue>[];
    final mapperFiles = await _findMapperFiles();

    for (final mapperPath in mapperFiles) {
      final mapperRel = mapperPath.replaceAll('$appRoot/', '');

      if (mapperPath.contains('file_dto.mapper.dart')) {
        final content = await File(mapperPath).readAsString();
        if (content.contains('extends SimpleMapper')) {
          continue;
        }
      }

      final modelPath = mapperPath.replaceAll('.mapper.dart', '.dart');
      final modelFile = File(modelPath);

      if (!modelFile.existsSync()) {
        final step = pipeline.findStepForFile(mapperRel);
        issues.add(ValidationIssue(
          type: 'MAPPER_MISSING_MODEL',
          severity: 'error',
          message: '找不到 mapper 对应的模型文件',
          filePath: mapperPath,
          sourcePath: modelPath,
          relatedStep: step,
        ));
        continue;
      }

      final modelContent = await modelFile.readAsString();
      if (!modelContent.contains('@MappableClass()')) {
        continue;
      }

      final mapperContent = await File(mapperPath).readAsString();
      if (!mapperContent.contains('GENERATED CODE - DO NOT MODIFY BY HAND')) {
        final step = pipeline.findStepForFile(mapperRel);
        issues.add(ValidationIssue(
          type: 'MAPPER_INVALID_MARKER',
          severity: 'error',
          message: 'mapper 文件缺少生成标记，可能被手改: $mapperRel',
          filePath: mapperPath,
          sourcePath: modelPath,
          relatedStep: step,
        ));
        continue;
      }

      final modelFields = extractModelFields(modelContent);
      final mapperFields = extractMapperFields(mapperContent);

      final modelNames = modelFields.map((f) => f.name).toSet();
      final mapperNames = mapperFields.map((f) => f.name).toSet();

      final missing = modelNames.difference(mapperNames);
      final extra = mapperNames.difference(modelNames);

      final step = pipeline.findStepForFile(mapperRel);

      if (missing.isNotEmpty) {
        issues.add(ValidationIssue(
          type: 'MAPPER_MISSING_FIELDS',
          severity: 'error',
          message: 'mapper 缺少字段: ${missing.join(', ')}',
          filePath: mapperPath,
          sourcePath: modelPath,
          relatedStep: step,
        ));
      }

      if (extra.isNotEmpty) {
        issues.add(ValidationIssue(
          type: 'MAPPER_EXTRA_FIELDS',
          severity: 'warning',
          message: 'mapper 包含多余字段: ${extra.join(', ')}',
          filePath: mapperPath,
          sourcePath: modelPath,
          relatedStep: step,
        ));
      }
    }

    return issues;
  }

  Future<List<String>> _findMapperFiles() async {
    final files = <String>[];

    for (final step in pipeline.steps) {
      if (!step.name.startsWith('build_runner:')) continue;

      for (final output in step.outputs) {
        if (output.contains('.mapper.dart') && !output.contains('**')) {
          files.add('${step.workDir}/$output');
        }
      }
    }

    return files;
  }

  List<FieldInfo> extractModelFields(String content) {
    final fields = <FieldInfo>[];
    final classRegex = RegExp(
      r'@MappableClass\(\)\s*class\s+(\w+)[^{]*\{([^}]*)\}',
      multiLine: true,
    );

    for (final match in classRegex.allMatches(content)) {
      final classBody = match.group(2)!;
      final fieldRegex = RegExp(
        r'(?:final\s+)?([\w<>?, ]+?)\s+(\w+)\s*;',
        multiLine: true,
      );

      for (final fieldMatch in fieldRegex.allMatches(classBody)) {
        final type = fieldMatch.group(1)!.trim();
        final name = fieldMatch.group(2)!.trim();
        if (!name.startsWith('_')) {
          fields.add(FieldInfo(name, type));
        }
      }
    }

    return fields;
  }

  List<FieldInfo> extractMapperFields(String content) {
    final fields = <FieldInfo>[];
    final fieldRegex = RegExp(
      r"static\s+(?:const\s+)?Field<\w+,\s*([\w<>?, ]+?)>\s+_f\$(\w+)\s*=\s*Field\(\s*'(\w+)'",
      multiLine: true,
    );

    for (final match in fieldRegex.allMatches(content)) {
      final type = match.group(1)!.trim();
      final name = match.group(3)!.trim();
      fields.add(FieldInfo(name, type));
    }

    return fields;
  }

}

// ============================================================================
// 工具函数
// ============================================================================

String _formatDuration(Duration d) {
  if (d.inSeconds < 60) {
    return '${d.inSeconds}s ${d.inMilliseconds % 1000}ms';
  }
  return '${d.inMinutes}m ${d.inSeconds % 60}s';
}

String _basenameWithoutExtension(String path) {
  final separator = path.contains('/') ? '/' : (path.contains('\\') ? '\\' : '/');
  final basename = path.split(separator).last;
  final dotIndex = basename.lastIndexOf('.');
  if (dotIndex == -1) return basename;
  return basename.substring(0, dotIndex);
}

// ============================================================================
// CLI 入口
// ============================================================================

void main(List<String> arguments) async {
  if (arguments.isEmpty) {
    printUsage();
    exit(1);
  }

  final command = arguments[0].toLowerCase();
  final rest = arguments.sublist(1);

  print('🔧 正在构建 Pipeline（从配置文件动态推导）...');
  final pipeline = await PipelineBuilder.build();
  print('✅ 已构建包含 ${pipeline.steps.length} 个步骤的 Pipeline');
  print('');

  final verifier = CodeVerifier(pipeline);

  switch (command) {
    case 'generate':
    case 'gen':
    case 'g':
      await handleGenerate(rest, pipeline);
      break;
    case 'verify':
    case 'check':
    case 'v':
      await handleVerify(rest, verifier);
      break;
    case 'fix':
    case 'f':
      await handleFix(pipeline, verifier);
      break;
    case 'clean':
    case 'c':
      await handleClean(pipeline);
      break;
    case 'list':
    case 'l':
      handleList(pipeline);
      break;
    case 'status':
    case 's':
      await handleStatus(pipeline, verifier);
      break;
    case 'help':
    case '--help':
    case '-h':
      printUsage();
      break;
    default:
      print('未知命令: $command');
      print('');
      printUsage();
      exit(1);
  }
}

Future<void> handleGenerate(List<String> args, CodegenPipeline pipeline) async {
  printBanner();
  print('📦 代码生成');
  print('');

  print('🔍 环境检查...');
  final cmdStatus = await CommandChecker.checkAll();
  bool allOk = true;
  for (final entry in cmdStatus.entries) {
    final version = entry.value ? await CommandChecker.getVersion(entry.key) : null;
    if (entry.value) {
      print('  ✅ ${entry.key}: ${version ?? 'ok'}');
    } else {
      print('  ❌ ${entry.key}: not found');
      allOk = false;
    }
  }
  print('');

  if (!allOk) {
    print('❌ 部分命令不可用，请安装后重试');
    exit(1);
  }

  if (args.isEmpty) {
    final results = await pipeline.runAll();
    pipeline.printSummary(results);
    final hasFailure = results.any((r) => !r.success);
    exit(hasFailure ? 1 : 0);
  } else {
    final target = args[0].toLowerCase();
    try {
      final result = await pipeline.runStep(target);
      pipeline.printSummary([result]);
      exit(result.success ? 0 : 1);
    } catch (e) {
      print('❌ $e');
      print('');
      print('可用步骤:');
      for (final step in pipeline.steps) {
        print('  - ${step.name}');
      }
      exit(1);
    }
  }
}

Future<void> handleVerify(List<String> args, CodeVerifier verifier) async {
  printBanner();
  print('🔍 代码验证');
  print('');

  List<ValidationIssue> issues;
  String checkType = 'all';

  if (args.isNotEmpty) {
    checkType = args[0].toLowerCase();
  }

  switch (checkType) {
    case 'all':
      issues = await verifier.verifyAll();
      break;
    case 'commands':
    case 'deps':
      print('🔍 检查命令可用性...');
      issues = await verifier.verifyCommands();
      break;
    case 'frb':
    case 'flutter_rust_bridge':
      print('🔍 检查 FRB 输出...');
      issues = await verifier.verifyStepOutputs('flutter_rust_bridge');
      break;
    case 'build_runner':
    case 'builder':
      print('🔍 检查 build_runner 输出...');
      issues = [
        ...await verifier.verifyStepOutputs('build_runner:app'),
        ...await verifier.verifyStepOutputs('build_runner:common'),
      ];
      break;
    case 'slang':
    case 'i18n':
      print('🔍 检查 slang 输出...');
      issues = await verifier.verifyStepOutputs('slang');
      break;
    case 'handwritten':
    case 'gen':
      print('🔍 检查生成文件...');
      issues = await verifier.verifyGeneratedNotModified();
      break;
    case 'mapper':
    case 'fields':
      print('🔍 检查 mapper 字段...');
      issues = await verifier.verifyMapperFields();
      break;
    case 'outputs':
    case 'all-outputs':
      print('🔍 检查所有 Pipeline 输出...');
      issues = await verifier.verifyAllPipelineOutputs();
      break;
    default:
      print('未知的验证类型: $checkType');
      printVerifyUsage();
      exit(1);
  }

  print('');
  _printValidationReport(issues);

  if (issues.isEmpty) {
    print('✅ 所有验证通过');
    exit(0);
  } else {
    print('❌ 发现 ${issues.length} 个问题');
    print('');

    final stepsToFix = <PipelineStep>{};
    for (final issue in issues) {
      if (issue.relatedStep != null) {
        stepsToFix.add(issue.relatedStep!);
      }
    }

    if (stepsToFix.isNotEmpty) {
      print('需要重新运行的步骤:');
      for (final step in stepsToFix) {
        print('  • ${step.name}');
        print('    ${step.uniqueFixCommand}');
      }
    }

    print('');
    print('一键修复:');
    print('  cd app && dart tool/dev.dart fix');
    exit(1);
  }
}

void _printValidationReport(List<ValidationIssue> issues) {
  if (issues.isEmpty) return;

  final grouped = <String, List<ValidationIssue>>{};
  for (final issue in issues) {
    grouped.putIfAbsent('${issue.severity}:${issue.type}', () => []).add(issue);
  }

  final sortedKeys = grouped.keys.toList()
    ..sort((a, b) {
      final order = {'error': 0, 'warning': 1, 'info': 2};
      final aSeverity = a.split(':')[0];
      final bSeverity = b.split(':')[0];
      return order[aSeverity]!.compareTo(order[bSeverity]!);
    });

  for (final key in sortedKeys) {
    final groupIssues = grouped[key]!;
    final severity = groupIssues.first.severity.toUpperCase();
    final type = groupIssues.first.type;

    print('┌─ [$severity] $type (${groupIssues.length})');
    for (final issue in groupIssues) {
      print('│');
      print('├─ ${issue.message}');
      if (issue.sourcePath != null) {
        final srcRel = issue.sourcePath!.replaceAll('$appRoot/', '');
        print('│   源文件: $srcRel');
      }
      if (issue.filePath != null) {
        final fileRel = issue.filePath!.replaceAll('$appRoot/', '');
        print('│   文件: $fileRel');
      }
      if (issue.relatedStep != null) {
        print('│   相关步骤: ${issue.relatedStep!.name}');
      }
      print('│   修复: ${issue.fixCommand}');
    }
    print('└─────────────────────────────────────────────────────────────');
    print('');
  }

  final errors = issues.where((i) => i.severity == 'error').length;
  final warnings = issues.where((i) => i.severity == 'warning').length;
  print('══════════════════════════════════════════════════════════════');
  print('  错误: $errors, 警告: $warnings');
  print('══════════════════════════════════════════════════════════════');
  print('');
}

Future<void> handleFix(CodegenPipeline pipeline, CodeVerifier verifier) async {
  printBanner();
  print('🔧 自动修复');
  print('');

  print('🔍 初步检查...');
  final issues = await verifier.verifyAll();

  if (issues.isEmpty) {
    print('✅ 所有检查通过，无需修复');
    exit(0);
  }

  print('发现 ${issues.length} 个问题，开始执行完整 Pipeline...');
  print('');

  final results = await pipeline.runAll();
  pipeline.printSummary(results);

  final hasFailure = results.any((r) => !r.success);
  if (hasFailure) {
    print('');
    print('❌ Pipeline 执行失败，请检查错误信息');
    exit(1);
  }

  print('');
  print('🔍 重新验证...');
  final newIssues = await verifier.verifyAll();

  if (newIssues.isEmpty) {
    print('✅ 所有问题已修复');
    exit(0);
  } else {
    print('❌ 仍有 ${newIssues.length} 个问题无法自动修复:');
    _printValidationReport(newIssues);
    exit(1);
  }
}

Future<void> handleClean(CodegenPipeline pipeline) async {
  printBanner();
  print('🧹 清理生成产物');
  print('');

  final toDelete = <String>[];

  for (final step in pipeline.steps) {
    if (step.name == 'format') continue;

    for (final output in step.outputs) {
      if (output.contains('**')) continue;

      final file = File('${step.workDir}/$output');
      if (file.existsSync()) {
        toDelete.add(file.path);
      }
    }
  }

  toDelete = toDelete.toSet().toList()..sort();

  print('将要删除 ${toDelete.length} 个文件:');
  for (final path in toDelete.take(20)) {
    final rel = path.replaceAll('$appRoot/', '');
    print('  - $rel');
  }
  if (toDelete.length > 20) {
    print('  ... 还有 ${toDelete.length - 20} 个文件');
  }
  print('');

  print('确认删除? (y/N): ');
  final input = stdin.readLineSync();
  if (input?.toLowerCase() != 'y') {
    print('已取消');
    exit(0);
  }

  int deleted = 0;
  for (final path in toDelete) {
    try {
      await File(path).delete();
      deleted++;
    } catch (e) {
      print('⚠️  删除失败: $path');
    }
  }

  print('');
  print('✅ 已删除 $deleted 个文件');
  print('');
  print('重新生成: cd app && dart tool/dev.dart generate');
}

void handleList(CodegenPipeline pipeline) {
  printBanner();
  print('📋 Pipeline 步骤列表');
  print('');

  for (int i = 0; i < pipeline.steps.length; i++) {
    final step = pipeline.steps[i];
    print('${i + 1}. ${step.name}');
    print('   ${step.description}');
    if (step.sourceConfig != null) {
      print('   配置来源: ${step.sourceConfig}');
    }
    if (step.inputs.isNotEmpty) {
      print('   输入 (${step.inputs.length}): ${step.inputs.take(3).join(', ')}${step.inputs.length > 3 ? '...' : ''}');
    }
    if (step.outputs.isNotEmpty) {
      print('   输出 (${step.outputs.length}): ${step.outputs.take(3).join(', ')}${step.outputs.length > 3 ? '...' : ''}');
    }
    print('   命令: ${step.command} ${step.args.join(' ')}');
    if (step.dependsOn.isNotEmpty) {
      print('   依赖: ${step.dependsOn.join(', ')}');
    }
    print('');
  }

  print('单独运行某个步骤:');
  print('  dart tool/dev.dart generate <step-name>');
}

Future<void> handleStatus(CodegenPipeline pipeline, CodeVerifier verifier) async {
  printBanner();
  print('📊 当前状态');
  print('');

  print('🔍 命令可用性:');
  final cmdStatus = await CommandChecker.checkAll();
  for (final entry in cmdStatus.entries) {
    final icon = entry.value ? '✅' : '❌';
    final version = entry.value ? await CommandChecker.getVersion(entry.key) : null;
    print('  $icon ${entry.key.padRight(30)} ${version ?? 'not found'}');
  }
  print('');

  print('📁 Pipeline 元数据:');
  print('  步骤数量: ${pipeline.steps.length}');
  print('  生成时间: ${pipeline.generatedAt}');
  print('');

  for (final step in pipeline.steps) {
    final icon = step.outputs.any((o) => File('${step.workDir}/$o').existsSync()) ? '✅' : '⚠️';
    final outputCount = step.outputs
        .where((o) => !o.contains('**'))
        .where((o) => File('${step.workDir}/$o').existsSync())
        .length;
    final totalOutputs = step.outputs.where((o) => !o.contains('**')).length;
    print('  $icon ${step.name.padRight(25)} $outputCount/$totalOutputs 个输出文件');
  }
  print('');

  print('📁 生成文件状态:');
  final issues = await verifier.verifyAll();

  if (issues.isEmpty) {
    print('  ✅ 所有生成文件状态良好');
  } else {
    final errors = issues.where((i) => i.severity == 'error').length;
    final warnings = issues.where((i) => i.severity == 'warning').length;
    print('  ❌ 发现 $errors 个错误, $warnings 个警告');
    print('  运行详细检查: dart tool/dev.dart verify');
  }
}

void printBanner() {
  print('');
  print('╔══════════════════════════════════════════════════════════════╗');
  print('║              LocalSend 代码生成管理工具                       ║');
  print('╚══════════════════════════════════════════════════════════════╝');
  print('');
}

void printUsage() {
  print('LocalSend 代码生成管理工具');
  print('');
  print('用法:');
  print('  dart tool/dev.dart <command> [arguments]');
  print('');
  print('可用命令:');
  print('  generate (gen, g)    运行代码生成');
  print('  verify (check, v)    验证代码状态');
  print('  fix (f)              自动检查并修复');
  print('  clean (c)            清理生成产物');
  print('  list (l)             列出 Pipeline 步骤');
  print('  status (s)           查看当前状态');
  print('  help                 显示帮助');
  print('');
  print('示例:');
  print('  dart tool/dev.dart generate');
  print('  dart tool/dev.dart generate frb');
  print('  dart tool/dev.dart verify');
  print('  dart tool/dev.dart verify mapper');
  print('  dart tool/dev.dart fix');
  print('');
  printGenerateUsage(showHeader: false);
  print('');
  printVerifyUsage(showHeader: false);
}

void printGenerateUsage({bool showHeader = true}) {
  if (showHeader) {
    print('generate 用法:');
    print('  dart tool/dev.dart generate [step-name]');
    print('');
  }
  print('可用步骤 (从配置动态推导):');
  print('  (空)                       完整 Pipeline');
  print('  flutter_rust_bridge        FRB 代码生成');
  print('  build_runner:app           app 包 build_runner');
  print('  build_runner:common        common 包 build_runner');
  print('  slang                      国际化代码生成');
  print('  format                     代码格式化');
}

void printVerifyUsage({bool showHeader = true}) {
  if (showHeader) {
    print('verify 用法:');
    print('  dart tool/dev.dart verify [type]');
    print('');
  }
  print('验证类型:');
  print('  all              全部验证 (默认)');
  print('  commands         命令可用性');
  print('  frb              FRB 输出检查');
  print('  build_runner     build_runner 输出检查');
  print('  slang            slang 输出检查');
  print('  outputs          所有 Pipeline 输出检查');
  print('  handwritten      生成文件手改检测');
  print('  mapper           mapper 字段同步检测');
}
