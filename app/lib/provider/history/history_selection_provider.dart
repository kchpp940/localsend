import 'dart:collection';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:localsend_app/model/persistence/receive_history_entry.dart';
import 'package:localsend_app/provider/history/history_filter_provider.dart';
import 'package:localsend_app/provider/receive_history_provider.dart';
import 'package:localsend_app/util/native/open_folder.dart';
import 'package:refena_flutter/refena_flutter.dart';

class HistorySelectionState {
  final Set<String> selectedEntryIds;
  final bool isSelectMode;

  const HistorySelectionState({
    this.selectedEntryIds = const {},
    this.isSelectMode = false,
  });

  bool isSelected(String entryId) => selectedEntryIds.contains(entryId);

  int get selectedCount => selectedEntryIds.length;

  HistorySelectionState copyWith({
    Set<String>? selectedEntryIds,
    bool? isSelectMode,
  }) {
    return HistorySelectionState(
      selectedEntryIds: selectedEntryIds ?? this.selectedEntryIds,
      isSelectMode: isSelectMode ?? this.isSelectMode,
    );
  }

  HistorySelectionState clear() {
    return const HistorySelectionState();
  }
}

final historySelectionProvider = ReduxProvider<HistorySelectionNotifier, HistorySelectionState>((ref) {
  return HistorySelectionNotifier();
});

class HistorySelectionNotifier extends ReduxNotifier<HistorySelectionState> {
  @override
  HistorySelectionState init() => const HistorySelectionState();
}

class ToggleEntrySelectionAction extends ReduxAction<HistorySelectionNotifier, HistorySelectionState> {
  final String entryId;

  ToggleEntrySelectionAction(this.entryId);

  @override
  HistorySelectionState reduce() {
    final newSet = Set<String>.from(state.selectedEntryIds);
    if (newSet.contains(entryId)) {
      newSet.remove(entryId);
    } else {
      newSet.add(entryId);
    }
    return state.copyWith(
      selectedEntryIds: newSet,
      isSelectMode: newSet.isNotEmpty,
    );
  }
}

class ToggleSelectAllAction extends ReduxAction<HistorySelectionNotifier, HistorySelectionState> {
  @override
  HistorySelectionState reduce() {
    final allEntries = ref.read(filteredHistoryProvider);
    final allIds = allEntries.map((e) => e.id).toSet();

    if (state.selectedEntryIds.length == allIds.length) {
      return state.clear();
    }

    return state.copyWith(
      selectedEntryIds: allIds,
      isSelectMode: true,
    );
  }
}

class EnterSelectModeAction extends ReduxAction<HistorySelectionNotifier, HistorySelectionState> {
  final String? initialEntryId;

  EnterSelectModeAction([this.initialEntryId]);

  @override
  HistorySelectionState reduce() {
    final initialSet = initialEntryId != null ? {initialEntryId!} : <String>{};
    return state.copyWith(
      selectedEntryIds: initialSet,
      isSelectMode: true,
    );
  }
}

class ExitSelectModeAction extends ReduxAction<HistorySelectionNotifier, HistorySelectionState> {
  @override
  HistorySelectionState reduce() {
    return state.clear();
  }
}

final selectedHistoryEntriesProvider = ViewProvider((ref) {
  final allEntries = ref.watch(receiveHistoryProvider);
  final selection = ref.watch(historySelectionProvider);
  return allEntries.where((e) => selection.isSelected(e.id)).toList();
});

final canOpenSelectedFoldersProvider = ViewProvider((ref) {
  final selected = ref.watch(selectedHistoryEntriesProvider);
  return selected.any((e) => e.path != null && e.fileExists);
});

final canResendSelectedProvider = ViewProvider((ref) {
  final selected = ref.watch(selectedHistoryEntriesProvider);
  return selected.any((e) => e.isMessage || (e.path != null && e.fileExists));
});

class BatchOpenFoldersAction extends AsyncReduxAction<HistorySelectionNotifier, HistorySelectionState> {
  @override
  Future<HistorySelectionState> reduce() async {
    final selected = ref.read(selectedHistoryEntriesProvider);
    final directories = selected
        .where((e) => e.path != null && e.fileExists)
        .map((e) => e.directoryPath)
        .whereNotNull()
        .toSet();

    for (final dir in directories) {
      await openFolder(folderPath: dir);
      await Future.delayed(const Duration(milliseconds: 200));
    }

    return state;
  }
}

class BatchDeleteSelectedAction extends AsyncReduxAction<HistorySelectionNotifier, HistorySelectionState> {
  @override
  Future<HistorySelectionState> reduce() async {
    final entryIds = state.selectedEntryIds.toList();
    if (entryIds.isNotEmpty) {
      await ref.redux(receiveHistoryProvider).dispatchAsync(RemoveMultipleHistoryEntriesAction(entryIds));
    }
    return state.clear();
  }
}
