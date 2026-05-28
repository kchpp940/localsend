import 'dart:convert' show jsonDecode;

import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/util/native/cache_helper.dart';
import 'package:localsend_app/util/selection_input_pipeline.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:share_handler/share_handler.dart';

final selectionPipelineProvider = ReduxProvider<SelectionPipelineNotifier, List<CrossFile>>((ref) {
  return SelectionPipelineNotifier();
});

class SelectionPipelineNotifier extends ReduxNotifier<List<CrossFile>> {
  @override
  List<CrossFile> init() => [];
}

class PipelineAddAction extends AsyncReduxAction<SelectionPipelineNotifier, List<CrossFile>> {
  final Iterable<RawSelectionInput> inputs;
  final int? index;

  PipelineAddAction({
    required this.inputs,
    this.index,
  });

  @override
  Future<List<CrossFile>> reduce() async {
    final result = await processSelectionInputs(
      inputs: inputs,
      existingFiles: state,
    );

    if (!result.hasNewContent) {
      return state;
    }

    final insertIndex = index ?? state.length;
    final newList = List<CrossFile>.from(state);
    newList.insertAll(insertIndex, result.all);
    return List.unmodifiable(newList);
  }
}

class PipelineUpdateMessageAction extends AsyncReduxAction<SelectionPipelineNotifier, List<CrossFile>> {
  final String message;
  final int index;

  PipelineUpdateMessageAction({
    required this.message,
    required this.index,
  });

  @override
  Future<List<CrossFile>> reduce() async {
    dispatch(PipelineRemoveAction(index));
    return await dispatchAsync(PipelineAddAction(
      inputs: [RawTextInput(message)],
      index: index,
    ));
  }
}

class PipelineRemoveAction extends ReduxAction<SelectionPipelineNotifier, List<CrossFile>> with GlobalActions {
  final int index;

  PipelineRemoveAction(this.index);

  @override
  List<CrossFile> reduce() {
    return List<CrossFile>.unmodifiable([...state]..removeAt(index));
  }

  @override
  void after() {
    if (state.isEmpty) {
      global.dispatchAsync(ClearCacheAction()); // ignore: discarded_futures
    }
  }
}

class PipelineClearAction extends ReduxAction<SelectionPipelineNotifier, List<CrossFile>> with GlobalActions {
  @override
  List<CrossFile> reduce() {
    return const [];
  }

  @override
  void after() {
    global.dispatchAsync(ClearCacheAction()); // ignore: discarded_futures
  }
}

class PipelineLoadFromArgsAction extends AsyncReduxActionWithResult<SelectionPipelineNotifier, List<CrossFile>, bool> {
  final List<String> args;

  PipelineLoadFromArgsAction(this.args);

  @override
  Future<(List<CrossFile>, bool)> reduce() async {
    final rawInputs = <RawSelectionInput>[];
    bool nextShare = false;
    bool nextText = false;

    for (final arg in args) {
      if (arg == '--share') {
        nextShare = true;
        continue;
      }
      if (arg == '--text' || arg == '-t') {
        nextText = true;
        continue;
      }
      if (nextShare) {
        nextShare = false;
        final json = jsonDecode(arg);
        final SharedMedia payload = SharedMedia.decode(json);
        final message = payload.content;
        if (message != null && message.trim().isNotEmpty) {
          rawInputs.add(RawTextInput(message));
        }
        final attachments = payload.attachments?.where((a) => a != null).cast<SharedAttachment>() ?? <SharedAttachment>[];
        rawInputs.addAll(attachments.map((a) => RawSharedAttachmentInput(a)));
        continue;
      }
      if (nextText) {
        nextText = false;
        if (arg.trim().isNotEmpty) {
          rawInputs.add(RawTextInput(arg.trim()));
        }
        continue;
      }
      if (arg.startsWith('-')) {
        continue;
      }

      rawInputs.add(RawFilePathInput(arg));
    }

    if (rawInputs.isEmpty) {
      return (state, false);
    }

    final result = await processSelectionInputs(
      inputs: rawInputs,
      existingFiles: state,
    );

    if (!result.hasNewContent) {
      return (state, false);
    }

    final newState = List.unmodifiable([...state, ...result.all]);
    return (newState, true);
  }
}
