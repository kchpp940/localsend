import 'package:collection/collection.dart';
import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/model/persistence/receive_history_entry.dart';
import 'package:localsend_app/provider/receive_history_provider.dart';
import 'package:localsend_app/provider/selection/selected_sending_files_provider.dart';
import 'package:refena_flutter/refena_flutter.dart';

final historyToSendingFilesProvider = ViewProvider((ref) {
  final selectedFiles = ref.watch(selectedSendingFilesProvider);
  final historyEntries = ref.watch(receiveHistoryProvider);

  final historyEntryMap = <String, ReceiveHistoryEntry>{};
  for (final entry in historyEntries) {
    historyEntryMap[entry.id] = entry;
  }

  final result = <String, List<CrossFile>>{};
  for (final file in selectedFiles) {
    if (file.historyEntryId != null) {
      result.putIfAbsent(file.historyEntryId!, () => []);
      result[file.historyEntryId]!.add(file);
    }
  }

  return HistorySendingMapping(
    mapping: result,
    historyEntryMap: historyEntryMap,
  );
});

class HistorySendingMapping {
  final Map<String, List<CrossFile>> mapping;
  final Map<String, ReceiveHistoryEntry> historyEntryMap;

  const HistorySendingMapping({
    required this.mapping,
    required this.historyEntryMap,
  });

  List<CrossFile> getFilesForHistoryEntry(String historyEntryId) {
    return mapping[historyEntryId] ?? const [];
  }

  ReceiveHistoryEntry? getHistoryEntry(String historyEntryId) {
    return historyEntryMap[historyEntryId];
  }

  bool hasHistoryFiles() => mapping.isNotEmpty;

  int get historyFileCount => mapping.values.fold(0, (sum, files) => sum + files.length);

  List<CrossFile> get allHistoryFiles => mapping.values.expand((files) => files).toList();

  Set<String> get mappedHistoryEntryIds => mapping.keys.toSet();

  bool isHistoryEntryMapped(String historyEntryId) => mapping.containsKey(historyEntryId);

  List<ReceiveHistoryEntry> get mappedHistoryEntries {
    return mappedHistoryEntryIds
        .map((id) => historyEntryMap[id])
        .whereNotNull()
        .toList();
  }
}

final historyResendStatusProvider = ViewProvider((ref) {
  final selectedFiles = ref.watch(selectedSendingFilesProvider);
  final historyEntries = ref.watch(receiveHistoryProvider);

  final historyIdsInSelection = <String>{};
  for (final file in selectedFiles) {
    if (file.historyEntryId != null) {
      historyIdsInSelection.add(file.historyEntryId!);
    }
  }

  final resendableEntries = historyEntries.where((e) => e.isMessage || (e.path != null && e.fileExists));
  final resentEntryIds = resendableEntries.where((e) => historyIdsInSelection.contains(e.id)).map((e) => e.id).toSet();
  final availableEntryIds = resendableEntries.map((e) => e.id).toSet();

  return HistoryResendStatus(
    totalEntries: historyEntries.length,
    resendableCount: availableEntryIds.length,
    resentCount: resentEntryIds.length,
    notYetSentIds: availableEntryIds.difference(resentEntryIds),
    alreadySentIds: resentEntryIds,
  );
});

class HistoryResendStatus {
  final int totalEntries;
  final int resendableCount;
  final int resentCount;
  final Set<String> notYetSentIds;
  final Set<String> alreadySentIds;

  const HistoryResendStatus({
    required this.totalEntries,
    required this.resendableCount,
    required this.resentCount,
    required this.notYetSentIds,
    required this.alreadySentIds,
  });

  bool get allSent => resendableCount > 0 && resentCount == resendableCount;

  bool get hasResentFiles => resentCount > 0;

  double get progress => resendableCount == 0 ? 0 : resentCount / resendableCount;
}
