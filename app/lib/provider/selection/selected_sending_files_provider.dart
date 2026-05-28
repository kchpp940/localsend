// ============================================================================
// MIGRATION STUB — DO NOT USE IN NEW CODE
// ============================================================================
// This file exists to provide a clear migration path for existing code that
// may still reference the old selection provider.
//
// Old imports will get a DEPRECATED warning at compile time and a clear
// error message at runtime, instead of silently breaking.
//
// MIGRATION GUIDE:
//
// | Old Symbol                     | New Symbol                      |
// |--------------------------------|---------------------------------|
// | selectedSendingFilesProvider   | selectionPipelineProvider       |
// | AddMessageAction               | PipelineAddAction + RawTextInput|
// | AddBinaryAction                | PipelineAddAction + RawBinaryInput|
// | AddFilesAction<T>              | PipelineAddAction + appropriate Raw*Input|
// | AddDirectoryAction             | PipelineAddAction + RawDirectoryInput|
// | AddAndroidDirectoryAction      | PipelineAddAction + RawAndroidDirectoryInput|
// | AddSelectionInputAction        | PipelineAddAction               |
// | RemoveSelectedFileAction       | PipelineRemoveAction            |
// | UpdateMessageAction            | PipelineUpdateMessageAction     |
// | ClearSelectionAction           | PipelineClearAction             |
// | LoadSelectionFromArgsAction    | PipelineLoadFromArgsAction      |
// | SelectionInputPipeline.process | processSelectionInputs (top-level fn)|
// ============================================================================

import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/provider/selection/selection_pipeline_provider.dart';
import 'package:localsend_app/util/selection_input_pipeline.dart';
import 'package:refena_flutter/refena_flutter.dart';

/// Use [selectionPipelineProvider] instead.
@Deprecated('Use selectionPipelineProvider instead. See file for migration guide.')
ReduxProvider<SelectionPipelineNotifier, List<CrossFile>> get selectedSendingFilesProvider {
  throw StateError(
    'selectedSendingFilesProvider has been removed.\n'
    'MIGRATION: Use selectionPipelineProvider instead.\n'
    'See lib/provider/selection/selected_sending_files_provider.dart for the full migration guide.',
  );
}

/// Use [PipelineAddAction] with [RawTextInput] instead.
@Deprecated('Use PipelineAddAction(inputs: [RawTextInput(message)]) instead.')
dynamic AddMessageAction({required String message, int? index}) {
  throw StateError(
    'AddMessageAction has been removed.\n'
    'MIGRATION: PipelineAddAction(inputs: [RawTextInput(message)])',
  );
}

/// Use [PipelineAddAction] with [RawBinaryInput] instead.
@Deprecated('Use PipelineAddAction with RawBinaryInput instead.')
dynamic AddBinaryAction({required dynamic bytes, required dynamic fileType, required String fileName}) {
  throw StateError(
    'AddBinaryAction has been removed.\n'
    'MIGRATION: PipelineAddAction(inputs: [RawBinaryInput(bytes: bytes, fileType: fileType, fileName: fileName)])',
  );
}

/// Use [PipelineAddAction] with appropriate Raw*Input types instead.
@Deprecated('Use PipelineAddAction with specific Raw*Input types instead.')
dynamic AddFilesAction<T>({required Iterable<T> files, required dynamic converter}) {
  throw StateError(
    'AddFilesAction<T> has been removed.\n'
    'MIGRATION: Use PipelineAddAction with specific Raw*Input types (RawXFileInput, RawFileInput, etc.).\n'
    'Example: PipelineAddAction(inputs: files.map((f) => RawXFileInput(f)))',
  );
}

/// Use [PipelineAddAction] with [RawDirectoryInput] instead.
@Deprecated('Use PipelineAddAction(inputs: [RawDirectoryInput(path)]) instead.')
dynamic AddDirectoryAction(String directoryPath) {
  throw StateError(
    'AddDirectoryAction has been removed.\n'
    'MIGRATION: PipelineAddAction(inputs: [RawDirectoryInput(directoryPath)])',
  );
}

/// Use [PipelineAddAction] with [RawAndroidDirectoryInput] instead.
@Deprecated('Use PipelineAddAction(inputs: [RawAndroidDirectoryInput(result)]) instead.')
dynamic AddAndroidDirectoryAction(dynamic result) {
  throw StateError(
    'AddAndroidDirectoryAction has been removed.\n'
    'MIGRATION: PipelineAddAction(inputs: [RawAndroidDirectoryInput(result)])',
  );
}

/// Use [PipelineAddAction] instead.
@Deprecated('Use PipelineAddAction instead.')
dynamic AddSelectionInputAction({required dynamic inputs, int? index}) {
  throw StateError(
    'AddSelectionInputAction has been renamed.\n'
    'MIGRATION: PipelineAddAction(inputs: inputs, index: index)',
  );
}

/// Use [PipelineRemoveAction] instead.
@Deprecated('Use PipelineRemoveAction instead.')
dynamic RemoveSelectedFileAction(int index) {
  throw StateError(
    'RemoveSelectedFileAction has been renamed.\n'
    'MIGRATION: PipelineRemoveAction(index)',
  );
}

/// Use [PipelineUpdateMessageAction] instead.
@Deprecated('Use PipelineUpdateMessageAction instead.')
dynamic UpdateMessageAction({required String message, required int index}) {
  throw StateError(
    'UpdateMessageAction has been renamed.\n'
    'MIGRATION: PipelineUpdateMessageAction(message: message, index: index)',
  );
}

/// Use [PipelineClearAction] instead.
@Deprecated('Use PipelineClearAction instead.')
dynamic ClearSelectionAction() {
  throw StateError(
    'ClearSelectionAction has been renamed.\n'
    'MIGRATION: PipelineClearAction()',
  );
}

/// Use [PipelineLoadFromArgsAction] instead.
@Deprecated('Use PipelineLoadFromArgsAction instead.')
dynamic LoadSelectionFromArgsAction(List<String> args) {
  throw StateError(
    'LoadSelectionFromArgsAction has been renamed.\n'
    'MIGRATION: PipelineLoadFromArgsAction(args)',
  );
}

/// Use top-level [processSelectionInputs] instead.
@Deprecated('Use processSelectionInputs instead.')
dynamic get SelectionInputPipeline {
  throw StateError(
    'SelectionInputPipeline class has been removed.\n'
    'MIGRATION: Use the top-level processSelectionInputs() function instead.',
  );
}
