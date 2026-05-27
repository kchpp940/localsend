import 'package:collection/collection.dart';
import 'package:common/model/file_type.dart';
import 'package:localsend_app/model/persistence/receive_history_entry.dart';
import 'package:localsend_app/provider/receive_history_provider.dart';
import 'package:refena_flutter/refena_flutter.dart';

class HistoryFilterState {
  final String searchQuery;
  final Set<String> selectedDevices;
  final Set<FileType> selectedFileTypes;
  final DateTime? startDate;
  final DateTime? endDate;
  final Set<String> selectedDirectories;
  final bool showInvalidOnly;
  final bool showPanel;

  const HistoryFilterState({
    this.searchQuery = '',
    this.selectedDevices = const {},
    this.selectedFileTypes = const {},
    this.startDate,
    this.endDate,
    this.selectedDirectories = const {},
    this.showInvalidOnly = false,
    this.showPanel = false,
  });

  bool get hasFilters {
    return searchQuery.isNotEmpty ||
        selectedDevices.isNotEmpty ||
        selectedFileTypes.isNotEmpty ||
        startDate != null ||
        endDate != null ||
        selectedDirectories.isNotEmpty ||
        showInvalidOnly;
  }

  HistoryFilterState copyWith({
    String? searchQuery,
    Set<String>? selectedDevices,
    Set<FileType>? selectedFileTypes,
    DateTime? startDate,
    DateTime? endDate,
    Set<String>? selectedDirectories,
    bool? showInvalidOnly,
    bool? showPanel,
  }) {
    return HistoryFilterState(
      searchQuery: searchQuery ?? this.searchQuery,
      selectedDevices: selectedDevices ?? this.selectedDevices,
      selectedFileTypes: selectedFileTypes ?? this.selectedFileTypes,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      selectedDirectories: selectedDirectories ?? this.selectedDirectories,
      showInvalidOnly: showInvalidOnly ?? this.showInvalidOnly,
      showPanel: showPanel ?? this.showPanel,
    );
  }

  HistoryFilterState reset() {
    return HistoryFilterState(
      showPanel: showPanel,
    );
  }

  bool matches(ReceiveHistoryEntry entry) {
    if (searchQuery.isNotEmpty) {
      final query = searchQuery.toLowerCase();
      if (!entry.fileName.toLowerCase().contains(query) &&
          !entry.senderAlias.toLowerCase().contains(query)) {
        return false;
      }
    }

    if (selectedDevices.isNotEmpty && !selectedDevices.contains(entry.canonicalDeviceId)) {
      return false;
    }

    if (selectedFileTypes.isNotEmpty && !selectedFileTypes.contains(entry.fileType)) {
      return false;
    }

    if (startDate != null) {
      if (entry.timestamp.isBefore(startDate!)) {
        return false;
      }
    }

    if (endDate != null) {
      final endOfDay = DateTime(endDate!.year, endDate!.month, endDate!.day, 23, 59, 59);
      if (entry.timestamp.isAfter(endOfDay)) {
        return false;
      }
    }

    if (selectedDirectories.isNotEmpty) {
      final dir = entry.directoryPath;
      if (dir == null || !selectedDirectories.contains(dir)) {
        return false;
      }
    }

    if (showInvalidOnly) {
      if (entry.isMessage || entry.fileExists) {
        return false;
      }
    }

    return true;
  }
}

final historyFilterProvider = ReduxProvider<HistoryFilterNotifier, HistoryFilterState>((ref) {
  return HistoryFilterNotifier();
});

class HistoryFilterNotifier extends ReduxNotifier<HistoryFilterState> {
  @override
  HistoryFilterState init() => const HistoryFilterState();
}

class SetSearchQueryAction extends ReduxAction<HistoryFilterNotifier, HistoryFilterState> {
  final String query;

  SetSearchQueryAction(this.query);

  @override
  HistoryFilterState reduce() {
    return state.copyWith(searchQuery: query);
  }
}

class ToggleDeviceFilterAction extends ReduxAction<HistoryFilterNotifier, HistoryFilterState> {
  final String device;

  ToggleDeviceFilterAction(this.device);

  @override
  HistoryFilterState reduce() {
    final newSet = Set<String>.from(state.selectedDevices);
    if (newSet.contains(device)) {
      newSet.remove(device);
    } else {
      newSet.add(device);
    }
    return state.copyWith(selectedDevices: newSet);
  }
}

class ToggleFileTypeFilterAction extends ReduxAction<HistoryFilterNotifier, HistoryFilterState> {
  final FileType fileType;

  ToggleFileTypeFilterAction(this.fileType);

  @override
  HistoryFilterState reduce() {
    final newSet = Set<FileType>.from(state.selectedFileTypes);
    if (newSet.contains(fileType)) {
      newSet.remove(fileType);
    } else {
      newSet.add(fileType);
    }
    return state.copyWith(selectedFileTypes: newSet);
  }
}

class SetStartDateFilterAction extends ReduxAction<HistoryFilterNotifier, HistoryFilterState> {
  final DateTime? date;

  SetStartDateFilterAction(this.date);

  @override
  HistoryFilterState reduce() {
    return state.copyWith(startDate: date);
  }
}

class SetEndDateFilterAction extends ReduxAction<HistoryFilterNotifier, HistoryFilterState> {
  final DateTime? date;

  SetEndDateFilterAction(this.date);

  @override
  HistoryFilterState reduce() {
    return state.copyWith(endDate: date);
  }
}

class ToggleDirectoryFilterAction extends ReduxAction<HistoryFilterNotifier, HistoryFilterState> {
  final String directory;

  ToggleDirectoryFilterAction(this.directory);

  @override
  HistoryFilterState reduce() {
    final newSet = Set<String>.from(state.selectedDirectories);
    if (newSet.contains(directory)) {
      newSet.remove(directory);
    } else {
      newSet.add(directory);
    }
    return state.copyWith(selectedDirectories: newSet);
  }
}

class ToggleShowInvalidOnlyAction extends ReduxAction<HistoryFilterNotifier, HistoryFilterState> {
  final bool? value;

  ToggleShowInvalidOnlyAction([this.value]);

  @override
  HistoryFilterState reduce() {
    final newValue = value ?? !state.showInvalidOnly;
    return state.copyWith(showInvalidOnly: newValue);
  }
}

class ResetFiltersAction extends ReduxAction<HistoryFilterNotifier, HistoryFilterState> {
  @override
  HistoryFilterState reduce() {
    return state.reset();
  }
}

class ToggleFilterPanelAction extends ReduxAction<HistoryFilterNotifier, HistoryFilterState> {
  final bool? show;

  ToggleFilterPanelAction([this.show]);

  @override
  HistoryFilterState reduce() {
    return state.copyWith(showPanel: show ?? !state.showPanel);
  }
}

final filteredHistoryProvider = ViewProvider((ref) {
  final entries = ref.watch(receiveHistoryProvider);
  final filter = ref.watch(historyFilterProvider);
  return entries.where(filter.matches).toList();
});

final historyDevicesProvider = ViewProvider((ref) {
  final entries = ref.watch(receiveHistoryProvider);
  return entries.map((e) => e.canonicalDeviceId).toSet().sorted((a, b) => a.compareTo(b));
});

final historyDirectoriesProvider = ViewProvider((ref) {
  final entries = ref.watch(receiveHistoryProvider);
  return entries
      .map((e) => e.directoryPath)
      .whereNotNull()
      .toSet()
      .sorted((a, b) => a.compareTo(b));
});

final hasInvalidEntriesProvider = ViewProvider((ref) {
  final entries = ref.watch(receiveHistoryProvider);
  return entries.any((e) => !e.isMessage && !e.fileExists);
});
