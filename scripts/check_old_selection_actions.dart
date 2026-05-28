#!/usr/bin/env dart
// =============================================================================
// check_old_selection_actions.dart
//
// 检查是否有代码违规使用了已弃用的旧 Selection Action 名称。
// 跨平台版本（macOS/Linux/Windows 都可以运行）。
//
// 用法: dart scripts/check_old_selection_actions.dart
// =============================================================================

import 'dart:io';

const String allowedFile = 'app/lib/provider/selection/selected_sending_files_provider.dart';

const List<String> oldSymbols = [
  'selectedSendingFilesProvider',
  'AddMessageAction',
  'AddBinaryAction',
  'AddFilesAction',
  'AddDirectoryAction',
  'AddAndroidDirectoryAction',
  'AddSelectionInputAction',
  'RemoveSelectedFileAction',
  'UpdateMessageAction',
  'ClearSelectionAction',
  'LoadSelectionFromArgsAction',
  'SelectionInputPipeline.',
];

const String migrationGuide = '''
请使用新的 Pipeline 相关符号：
  selectedSendingFilesProvider -> selectionPipelineProvider
  AddMessageAction            -> PipelineAddAction + RawTextInput
  AddBinaryAction             -> PipelineAddAction + RawBinaryInput
  AddFilesAction<T>            -> PipelineAddAction + Raw*Input
  AddDirectoryAction          -> PipelineAddAction + RawDirectoryInput
  AddAndroidDirectoryAction  -> PipelineAddAction + RawAndroidDirectoryInput
  AddSelectionInputAction    -> PipelineAddAction
  RemoveSelectedFileAction  -> PipelineRemoveAction
  UpdateMessageAction       -> PipelineUpdateMessageAction
  ClearSelectionAction      -> PipelineClearAction
  LoadSelectionFromArgsAction -> PipelineLoadFromArgsAction
  SelectionInputPipeline.process -> processSelectionInputs (top-level fn)
''';

void main() {
  print('=============================================');
  print('Checking for deprecated Selection Action usage...');
  print('=============================================');

  final rootDir = Directory.current;
  final libDir = Directory('${rootDir.path}/app/lib');

  if (!libDir.existsSync()) {
    print('❌ 未找到 app/lib 目录，请在项目根目录运行此脚本。');
    exit(1);
  }

  final violations = <(String, int, String)>[];

  await for (final entity in libDir.list(recursive: true)) {
    if (entity is! File) continue;
    if (!entity.path.endsWith('.dart')) continue;
    if (entity.path.endsWith(allowedFile)) continue;

    final lines = entity.readAsLinesSync();
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      for (final symbol in oldSymbols) {
        if (line.contains(symbol)) {
          final relPath = entity.path.replaceFirst('${rootDir.path}/', '');
          violations.add((relPath, i + 1, line.trim()));
          break;
        }
      }
    }
  }

  if (violations.isNotEmpty) {
    print('');
    print('❌ 发现 ${violations.length} 处违规使用旧 Selection Action：');
    print('=============================================');
    for (final (file, line, content) in violations) {
      print('  $file:$line — $content');
    }
    print('=============================================');
    print('');
    print(migrationGuide);
    exit(1);
  } else {
    print('✅ 所有代码都在使用新的 Pipeline 相关符号。');
    exit(0);
  }
}
