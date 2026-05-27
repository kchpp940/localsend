import 'package:common/model/device.dart';
import 'package:common/model/file_type.dart';
import 'package:common/model/session_status.dart';
import 'package:flutter/material.dart';
import 'package:localsend_app/config/theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/persistence/receive_history_entry.dart';
import 'package:localsend_app/pages/receive_page.dart';
import 'package:localsend_app/provider/history/history_filter_provider.dart';
import 'package:localsend_app/provider/history/history_resend_provider.dart';
import 'package:localsend_app/provider/history/history_selection_provider.dart';
import 'package:localsend_app/provider/receive_history_provider.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:localsend_app/util/file_size_helper.dart';
import 'package:localsend_app/util/native/directories.dart';
import 'package:localsend_app/util/native/open_file.dart';
import 'package:localsend_app/util/native/open_folder.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:localsend_app/widget/custom_basic_appbar.dart';
import 'package:localsend_app/widget/dialogs/file_info_dialog.dart';
import 'package:localsend_app/widget/dialogs/history_clear_dialog.dart';
import 'package:localsend_app/widget/dialogs/history_resend_result_dialog.dart';
import 'package:localsend_app/widget/file_thumbnail.dart';
import 'package:localsend_app/widget/responsive_list_view.dart';
import 'package:path/path.dart' as path;
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';

enum _EntryOption {
  open,
  showInFolder,
  resend,
  info,
  delete;

  String get label {
    return switch (this) {
      _EntryOption.open => t.receiveHistoryPage.entryActions.open,
      _EntryOption.showInFolder => t.receiveHistoryPage.entryActions.showInFolder,
      _EntryOption.resend => t.receiveHistoryPage.entryActions.resend,
      _EntryOption.info => t.receiveHistoryPage.entryActions.info,
      _EntryOption.delete => t.receiveHistoryPage.entryActions.deleteFromHistory,
    };
  }
}

const _optionsAll = _EntryOption.values;
final _optionsWithoutOpen = [_EntryOption.info, _EntryOption.delete];
final _optionsResendOnly = [_EntryOption.resend, _EntryOption.info, _EntryOption.delete];

class ReceiveHistoryPage extends StatefulWidget {
  final String? highlightEntryId;

  const ReceiveHistoryPage({super.key, this.highlightEntryId});

  @override
  State<ReceiveHistoryPage> createState() => _ReceiveHistoryPageState();
}

class _ReceiveHistoryPageState extends State<ReceiveHistoryPage> {
  final GlobalKey _highlightKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    return ViewModelBuilder(
      provider: (ref) => _ReceiveHistoryVm(
        allEntries: ref.watch(receiveHistoryProvider),
        filteredEntries: ref.watch(filteredHistoryProvider),
        filterState: ref.watch(historyFilterProvider),
        selectionState: ref.watch(historySelectionProvider),
        resendState: ref.watch(historyResendProvider),
        allDevices: ref.watch(historyDevicesProvider),
        allDirectories: ref.watch(historyDirectoriesProvider),
        hasInvalidEntries: ref.watch(hasInvalidEntriesProvider),
        canOpenFolders: ref.watch(canOpenSelectedFoldersProvider),
        canResend: ref.watch(canResendSelectedProvider),
        highlightEntryId: widget.highlightEntryId,
        highlightKey: _highlightKey,
      ),
      builder: (context, vm) {
        return Scaffold(
          appBar: basicLocalSendAppbar(vm.selectionState.isSelectMode ? '' : t.receiveHistoryPage.title),
          body: Column(
            children: [
              if (vm.selectionState.isSelectMode)
                _SelectModeAppBar(vm: vm)
              else
                _SearchBar(vm: vm),
              if (vm.filterState.showPanel)
                _FilterPanel(vm: vm),
              Expanded(
                child: _HistoryList(vm: vm),
              ),
              if (vm.selectionState.isSelectMode && vm.selectionState.selectedCount > 0)
                _BatchActionBar(vm: vm),
              _ResendResultHandler(vm: vm),
            ],
          ),
        );
      },
    );
  }
}

class _ReceiveHistoryVm {
  final List<ReceiveHistoryEntry> allEntries;
  final List<ReceiveHistoryEntry> filteredEntries;
  final HistoryFilterState filterState;
  final HistorySelectionState selectionState;
  final AsyncValue<ResendResult?> resendState;
  final List<String> allDevices;
  final List<String> allDirectories;
  final bool hasInvalidEntries;
  final bool canOpenFolders;
  final bool canResend;
  final String? highlightEntryId;
  final GlobalKey? highlightKey;

  _ReceiveHistoryVm({
    required this.allEntries,
    required this.filteredEntries,
    required this.filterState,
    required this.selectionState,
    required this.resendState,
    required this.allDevices,
    required this.allDirectories,
    required this.hasInvalidEntries,
    required this.canOpenFolders,
    required this.canResend,
    this.highlightEntryId,
    this.highlightKey,
  });
}

class _SearchBar extends StatelessWidget {
  final _ReceiveHistoryVm vm;

  const _SearchBar({required this.vm});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: TextField(
        decoration: InputDecoration(
          hintText: t.receiveHistoryPage.searchHint,
          prefixIcon: const Icon(Icons.search),
          suffixIcon: vm.filterState.hasFilters
              ? IconButton(
                  icon: const Icon(Icons.filter_alt, color: Colors.blue),
                  onPressed: () {
                    context.redux(historyFilterProvider).dispatch(ToggleFilterPanelAction());
                  },
                )
              : IconButton(
                  icon: const Icon(Icons.filter_alt_outlined),
                  onPressed: () {
                    context.redux(historyFilterProvider).dispatch(ToggleFilterPanelAction());
                  },
                ),
          border: const OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(12)),
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        ),
        onChanged: (value) {
          context.redux(historyFilterProvider).dispatch(SetSearchQueryAction(value));
        },
      ),
    );
  }
}

class _FilterPanel extends StatelessWidget {
  final _ReceiveHistoryVm vm;

  const _FilterPanel({required this.vm});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                t.receiveHistoryPage.filters.title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              TextButton(
                onPressed: () {
                  context.redux(historyFilterProvider).dispatch(ResetFiltersAction());
                },
                child: Text(t.receiveHistoryPage.filters.reset),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (vm.allDevices.isNotEmpty) ...[
            Text(t.receiveHistoryPage.filters.device, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: vm.allDevices.map((device) {
                final isSelected = vm.filterState.selectedDevices.contains(device);
                return FilterChip(
                  label: Text(device),
                  selected: isSelected,
                  onSelected: (selected) {
                    context.redux(historyFilterProvider).dispatch(ToggleDeviceFilterAction(device));
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
          ],
          Text(t.receiveHistoryPage.filters.fileType, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: FileType.values.map((type) {
              final isSelected = vm.filterState.selectedFileTypes.contains(type);
              return FilterChip(
                label: Text(type.name),
                selected: isSelected,
                onSelected: (selected) {
                  context.redux(historyFilterProvider).dispatch(ToggleFileTypeFilterAction(type));
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          Text(t.receiveHistoryPage.filters.timeRange, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.calendar_today),
                  label: Text(vm.filterState.startDate != null
                      ? _formatDate(vm.filterState.startDate!)
                      : t.receiveHistoryPage.filters.startDate),
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      firstDate: DateTime(2000),
                      lastDate: DateTime.now(),
                      initialDate: vm.filterState.startDate ?? DateTime.now(),
                    );
                    if (picked != null) {
                      if (context.mounted) {
                        context.redux(historyFilterProvider).dispatch(SetStartDateFilterAction(picked));
                      }
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              const Text('→'),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.calendar_today),
                  label: Text(vm.filterState.endDate != null
                      ? _formatDate(vm.filterState.endDate!)
                      : t.receiveHistoryPage.filters.endDate),
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      firstDate: DateTime(2000),
                      lastDate: DateTime.now(),
                      initialDate: vm.filterState.endDate ?? DateTime.now(),
                    );
                    if (picked != null) {
                      if (context.mounted) {
                        context.redux(historyFilterProvider).dispatch(SetEndDateFilterAction(picked));
                      }
                    }
                  },
                ),
              ),
            ],
          ),
          if (vm.allDirectories.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(t.receiveHistoryPage.filters.saveLocation, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: vm.allDirectories.map((dir) {
                final isSelected = vm.filterState.selectedDirectories.contains(dir);
                final displayName = path.basename(dir);
                return FilterChip(
                  label: Text(displayName),
                  selected: isSelected,
                  onSelected: (selected) {
                    context.redux(historyFilterProvider).dispatch(ToggleDirectoryFilterAction(dir));
                  },
                );
              }).toList(),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Checkbox(
                value: vm.filterState.showInvalidOnly,
                onChanged: (value) {
                  context.redux(historyFilterProvider).dispatch(ToggleShowInvalidOnlyAction(value));
                },
              ),
              Text(t.receiveHistoryPage.filters.showInvalidOnly),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            t.receiveHistoryPage.filters.results(count: vm.filteredEntries.length),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }
}

class _SelectModeAppBar extends StatelessWidget {
  final _ReceiveHistoryVm vm;

  const _SelectModeAppBar({required this.vm});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: Theme.of(context).colorScheme.primaryContainer,
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.close),
            onPressed: () {
              context.redux(historySelectionProvider).dispatch(ExitSelectModeAction());
            },
          ),
          const SizedBox(width: 8),
          Text(
            '${vm.selectionState.selectedCount}/${vm.filteredEntries.length}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const Spacer(),
          TextButton.icon(
            onPressed: () {
              context.redux(historySelectionProvider).dispatch(ToggleSelectAllAction());
            },
            icon: Icon(
              vm.selectionState.selectedCount == vm.filteredEntries.length
                  ? Icons.check_box
                  : Icons.check_box_outline_blank,
            ),
            label: Text(t.receiveHistoryPage.selectAll),
          ),
        ],
      ),
    );
  }
}

class _HistoryList extends StatelessWidget {
  final _ReceiveHistoryVm vm;

  const _HistoryList({required this.vm});

  @override
  Widget build(BuildContext context) {
    return ResponsiveListView(
      padding: const EdgeInsets.symmetric(vertical: 20),
      children: [
        if (!vm.selectionState.isSelectMode) _ActionButtons(vm: vm),
        const SizedBox(height: 10),
        if (vm.filteredEntries.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 100),
            child: Center(
              child: Text(
                vm.allEntries.isEmpty ? t.receiveHistoryPage.empty : t.receiveHistoryPage.noResults,
                style: Theme.of(context).textTheme.headlineMedium,
                textAlign: TextAlign.center,
              ),
            ),
          )
        else
          ...vm.filteredEntries.map((entry) {
            return _HistoryListItem(
              entry: entry,
              isSelected: vm.selectionState.isSelected(entry.id),
              isSelectMode: vm.selectionState.isSelectMode,
              isHighlighted: vm.highlightEntryId == entry.id,
              highlightKey: vm.highlightEntryId == entry.id ? vm.highlightKey : null,
            );
          }),
      ],
    );
  }
}

class _ActionButtons extends StatelessWidget {
  final _ReceiveHistoryVm vm;

  const _ActionButtons({required this.vm});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          const SizedBox(width: 15),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.secondaryContainerIfDark,
              foregroundColor: Theme.of(context).colorScheme.onSecondaryContainerIfDark,
            ),
            onPressed: checkPlatform([TargetPlatform.iOS])
                ? null
                : () async {
                    final destination = context.read(settingsProvider).destination ?? await getDefaultDestinationDirectory();
                    await openFolder(folderPath: destination);
                  },
            icon: const Icon(Icons.folder),
            label: Text(t.receiveHistoryPage.openFolder),
          ),
          const SizedBox(width: 10),
          if (vm.hasInvalidEntries)
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.secondaryContainerIfDark,
                foregroundColor: Theme.of(context).colorScheme.onSecondaryContainerIfDark,
              ),
              onPressed: () async {
                final result = await showDialog(
                  context: context,
                  builder: (_) => const HistoryClearDialog(),
                );
                if (context.mounted && result == true) {
                  await context.redux(receiveHistoryProvider).dispatchAsync(CleanupInvalidEntriesAction());
                }
              },
              icon: const Icon(Icons.cleaning_services),
              label: Text(t.receiveHistoryPage.cleanupInvalid),
            ),
          const SizedBox(width: 10),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.secondaryContainerIfDark,
              foregroundColor: Theme.of(context).colorScheme.onSecondaryContainerIfDark,
            ),
            onPressed: vm.allEntries.isEmpty
                ? null
                : () async {
                    final result = await showDialog(
                      context: context,
                      builder: (_) => const HistoryClearDialog(),
                    );
                    if (context.mounted && result == true) {
                      await context.redux(receiveHistoryProvider).dispatchAsync(RemoveAllHistoryEntriesAction());
                    }
                  },
            icon: const Icon(Icons.delete),
            label: Text(t.receiveHistoryPage.deleteHistory),
          ),
          const SizedBox(width: 10),
          if (vm.filteredEntries.isNotEmpty)
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.secondaryContainerIfDark,
                foregroundColor: Theme.of(context).colorScheme.onSecondaryContainerIfDark,
              ),
              onPressed: () {
                context.redux(historySelectionProvider).dispatch(EnterSelectModeAction());
              },
              icon: const Icon(Icons.select_all),
              label: Text(t.receiveHistoryPage.batchSelect),
            ),
          const SizedBox(width: 15),
        ],
      ),
    );
  }
}

class _HistoryListItem extends StatelessWidget {
  final ReceiveHistoryEntry entry;
  final bool isSelected;
  final bool isSelectMode;
  final bool isHighlighted;
  final Key? highlightKey;

  const _HistoryListItem({
    required this.entry,
    required this.isSelected,
    required this.isSelectMode,
    this.isHighlighted = false,
    this.highlightKey,
  });

  @override
  Widget build(BuildContext context) {
    final fileMissing = !entry.isMessage && !entry.fileExists;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
      child: InkWell(
        splashColor: Colors.transparent,
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        hoverColor: Colors.transparent,
        onTap: () {
          if (isSelectMode) {
            context.redux(historySelectionProvider).dispatch(ToggleEntrySelectionAction(entry.id));
            return;
          }
          if (entry.isMessage) {
            final vm = ViewProvider((ref) {
              return ReceivePageVm(
                status: SessionStatus.waiting,
                sender: Device(
                  signalingId: null,
                  ip: '0.0.0.0',
                  version: '1.0.0',
                  port: 8080,
                  https: false,
                  fingerprint: 'fingerprint',
                  alias: entry.senderAlias,
                  deviceModel: 'deviceModel',
                  deviceType: DeviceType.web,
                  download: true,
                  discoveryMethods: const {},
                ),
                showSenderInfo: false,
                files: [],
                message: entry.fileName,
                onAccept: () {},
                onDecline: () {},
                onClose: () {},
              );
            });
            context.push(() => ReceivePage(vm));
            return;
          }
          if (entry.path != null && entry.fileExists) {
            openFile(
              context,
              entry.fileType,
              entry.path!,
              onDeleteTap: () => context.redux(receiveHistoryProvider).dispatchAsync(RemoveHistoryEntryAction(entry.id)),
            );
          }
        },
        onLongPress: () {
          if (!isSelectMode) {
            context.redux(historySelectionProvider).dispatch(EnterSelectModeAction(entry.id));
          }
        },
        child: Container(
          key: highlightKey,
          decoration: isHighlighted
              ? BoxDecoration(
                  color: Colors.orange.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange),
                )
              : isSelected
                  ? BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer.withOpacity(0.3),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Theme.of(context).colorScheme.primary),
                    )
                  : null,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isSelectMode)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Icon(
                    isSelected ? Icons.check_circle : Icons.radio_button_unchecked,
                    color: isSelected ? Theme.of(context).colorScheme.primary : Colors.grey,
                  ),
                ),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Stack(
                      children: [
                        FilePathThumbnail(
                          path: entry.path,
                          fileType: entry.fileType,
                        ),
                        if (fileMissing)
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                color: Colors.red,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Icon(
                                Icons.error,
                                size: 12,
                                color: Colors.white,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 3),
                          Text(
                            entry.fileName,
                            style: TextStyle(
                              fontSize: 16,
                              color: fileMissing ? Colors.grey : null,
                              decoration: fileMissing ? TextDecoration.lineThrough : null,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.fade,
                            softWrap: false,
                          ),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${entry.timestampString} - ${entry.fileSize.asReadableFileSize} - ${entry.senderAlias}',
                                  maxLines: 1,
                                  overflow: TextOverflow.fade,
                                  softWrap: false,
                                  style: TextStyle(
                                    color: fileMissing ? Colors.grey.shade400 : Colors.grey,
                                  ),
                                ),
                              ),
                              if (fileMissing)
                                Padding(
                                  padding: const EdgeInsets.only(left: 4),
                                  child: Text(
                                    t.receiveHistoryPage.fileMissing,
                                    style: const TextStyle(color: Colors.red, fontSize: 12),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (!isSelectMode)
                PopupMenuButton<_EntryOption>(
                  onSelected: (_EntryOption item) async {
                    switch (item) {
                      case _EntryOption.open:
                        if (entry.path != null) {
                          await openFile(
                            context,
                            entry.fileType,
                            entry.path!,
                            onDeleteTap: () =>
                                context.redux(receiveHistoryProvider).dispatchAsync(RemoveHistoryEntryAction(entry.id)),
                          );
                        }
                        break;
                      case _EntryOption.showInFolder:
                        if (entry.path != null) {
                          await openFolder(
                            folderPath: entry.directoryPath!,
                            fileName: path.basename(entry.path!),
                          );
                        }
                        break;
                      case _EntryOption.resend:
                        await context.global.dispatchAsync(ResendSingleEntryAction(entry: entry));
                        break;
                      case _EntryOption.info:
                        await showDialog(
                          context: context,
                          builder: (_) => FileInfoDialog(entry: entry),
                        );
                        break;
                      case _EntryOption.delete:
                        await context
                            .redux(receiveHistoryProvider)
                            .dispatchAsync(RemoveHistoryEntryAction(entry.id));
                        break;
                    }
                  },
                  itemBuilder: (BuildContext context) {
                    final List<_EntryOption> options;
                    if (entry.isMessage) {
                      options = _optionsResendOnly;
                    } else if (entry.path != null && entry.fileExists) {
                      options = _optionsAll;
                    } else {
                      options = _optionsWithoutOpen;
                    }
                    return options.map((e) {
                      return PopupMenuItem<_EntryOption>(
                        value: e,
                        child: Text(e.label),
                      );
                    }).toList();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BatchActionBar extends StatelessWidget {
  final _ReceiveHistoryVm vm;

  const _BatchActionBar({required this.vm});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 4,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          IconButton(
            icon: const Icon(Icons.folder_open),
            tooltip: t.receiveHistoryPage.batchActions.openFolders,
            onPressed: vm.canOpenFolders
                ? () => context.redux(historySelectionProvider).dispatchAsync(BatchOpenFoldersAction())
                : null,
          ),
          IconButton(
            icon: const Icon(Icons.send),
            tooltip: t.receiveHistoryPage.batchActions.resend,
            onPressed: vm.canResend
                ? () => context.global.dispatchAsync(ResendSelectedEntriesAction())
                : null,
          ),
          IconButton(
            icon: const Icon(Icons.delete),
            tooltip: t.receiveHistoryPage.batchActions.delete,
            onPressed: () async {
              final result = await showDialog(
                context: context,
                builder: (_) => const HistoryClearDialog(),
              );
              if (context.mounted && result == true) {
                await context.redux(historySelectionProvider).dispatchAsync(BatchDeleteSelectedAction());
              }
            },
          ),
        ],
      ),
    );
  }
}

class _ResendResultHandler extends StatelessWidget {
  final _ReceiveHistoryVm vm;

  const _ResendResultHandler({required this.vm});

  @override
  Widget build(BuildContext context) {
    return vm.resendState.when(
      data: (result) {
        if (result == null) {
          return const SizedBox.shrink();
        }
        WidgetsBinding.instance.addPostFrameCallback((_) {
          showDialog(
            context: context,
            builder: (_) => HistoryResendResultDialog(result: result),
          );
          context.redux(historyResendProvider).dispatch(ClearResendResultAction());
        });
        return const SizedBox.shrink();
      },
      loading: () => Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: Container(
          padding: const EdgeInsets.all(12),
          color: Colors.blue,
          child: Row(
            children: [
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  t.receiveHistoryPage.resendResult.loading,
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
      error: (error, stackTrace) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: Colors.red,
              content: Text('Error: $error'),
            ),
          );
          context.redux(historyResendProvider).dispatch(ClearResendResultAction());
        });
        return const SizedBox.shrink();
      },
    );
  }
}
