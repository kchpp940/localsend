import 'dart:convert';

import 'package:common/model/file_type.dart';
import 'package:flutter/material.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/model/ignored_file.dart';
import 'package:localsend_app/provider/selection/selection_preview_plan_provider.dart';
import 'package:localsend_app/provider/send_preview_provider.dart';
import 'package:localsend_app/util/file_size_helper.dart';
import 'package:localsend_app/util/file_type_ext.dart';
import 'package:localsend_app/util/native/open_file.dart';
import 'package:localsend_app/util/ui/nav_bar_padding.dart';
import 'package:localsend_app/widget/custom_basic_appbar.dart';
import 'package:localsend_app/widget/dialogs/message_input_dialog.dart';
import 'package:localsend_app/widget/file_thumbnail.dart';
import 'package:localsend_app/widget/responsive_list_view.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';

enum _ViewMode { flat, byType, byFolder }

class SelectedFilesPage extends StatefulWidget {
  const SelectedFilesPage();

  @override
  State<SelectedFilesPage> createState() => _SelectedFilesPageState();
}

class _SelectedFilesPageState extends State<SelectedFilesPage> with Refena {
  _ViewMode _viewMode = _ViewMode.flat;
  bool _showIgnored = false;

  @override
  Widget build(BuildContext context) {
    final plan = ref.watch(selectionPreviewPlanProvider);
    final preview = ref.watch(sendPreviewProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: basicLocalSendAppbar(t.sendTab.selection.title),
      body: ResponsiveListView.single(
        padding: const EdgeInsets.symmetric(horizontal: 15),
        tabletPadding: const EdgeInsets.symmetric(horizontal: 15),
        child: CustomScrollView(
          slivers: [
            const SliverToBoxAdapter(child: SizedBox(height: 15)),
            SliverToBoxAdapter(
              child: _buildHeader(preview, theme),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 10)),
            SliverToBoxAdapter(
              child: _buildViewModeTabs(theme),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 10)),
            ..._buildFileList(selectedFiles, preview, theme),
            if (preview.hasIgnoredFiles) ...[
              const SliverToBoxAdapter(child: SizedBox(height: 10)),
              SliverToBoxAdapter(
                child: _buildIgnoredFilesSection(preview, theme),
              ),
            ],
            SliverToBoxAdapter(
              child: SizedBox(height: 15 + getNavBarPadding(context)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(SendPreview preview, ThemeData theme) {
    return Row(
      children: [
        const SizedBox(width: 5),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.sendTab.selection.files(files: preview.totalFileCount)),
              Text(t.sendTab.selection.size(size: preview.readableTotalSize)),
              if (preview.typeGroups.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 3,
                    children: preview.typeGroups.map((group) {
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(group.fileType.icon, size: 14, color: theme.colorScheme.onSurfaceVariant),
                            const SizedBox(width: 3),
                            Text(
                              '${group.count}',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
            ],
          ),
        ),
        FilledButton(
          onPressed: () {
            ref.redux(selectionPreviewPlanProvider).dispatch(ClearSelectionPreviewAction());
            context.popUntilRoot();
          },
          child: Text(t.selectedFilesPage.deleteAll),
        ),
      ],
    );
  }

  Widget _buildViewModeTabs(ThemeData theme) {
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildTabButton(
              label: t.selectedFilesPage.flatList,
              icon: Icons.list,
              selected: _viewMode == _ViewMode.flat,
              theme: theme,
              onTap: () => setState(() => _viewMode = _ViewMode.flat),
            ),
          ),
          Expanded(
            child: _buildTabButton(
              label: t.selectedFilesPage.groupByType,
              icon: Icons.category,
              selected: _viewMode == _ViewMode.byType,
              theme: theme,
              onTap: () => setState(() => _viewMode = _ViewMode.byType),
            ),
          ),
          Expanded(
            child: _buildTabButton(
              label: t.selectedFilesPage.groupByFolder,
              icon: Icons.folder,
              selected: _viewMode == _ViewMode.byFolder,
              theme: theme,
              onTap: () => setState(() => _viewMode = _ViewMode.byFolder),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabButton({
    required String label,
    required IconData icon,
    required bool selected,
    required ThemeData theme,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: selected ? theme.colorScheme.primaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: selected ? theme.colorScheme.onPrimaryContainer : theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: 6),
              Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: selected ? theme.colorScheme.onPrimaryContainer : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildFileList(List<CrossFile> selectedFiles, SendPreview preview, ThemeData theme) {
    switch (_viewMode) {
      case _ViewMode.flat:
        return _buildFlatList(selectedFiles);
      case _ViewMode.byType:
        return _buildGroupedByType(preview);
      case _ViewMode.byFolder:
        return _buildGroupedByFolder(preview);
    }
  }

  List<Widget> _buildFlatList(List<CrossFile> selectedFiles) {
    return [
      SliverList(
        delegate: SliverChildBuilderDelegate(
          childCount: selectedFiles.length,
          (context, index) {
            return _buildFileItem(selectedFiles[index], index);
          },
        ),
      ),
    ];
  }

  List<Widget> _buildGroupedByType(SendPreview preview) {
    return [
      SliverList(
        delegate: SliverChildBuilderDelegate(
          childCount: preview.typeGroups.length,
          (context, index) {
            final group = preview.typeGroups[index];
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _TypeGroupTile(group: group),
            );
          },
        ),
      ),
    ];
  }

  List<Widget> _buildGroupedByFolder(SendPreview preview) {
    return [
      SliverList(
        delegate: SliverChildBuilderDelegate(
          childCount: preview.directoryRoots.length,
          (context, index) {
            final entry = preview.directoryRoots.entries.elementAt(index);
            final node = entry.value;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _DirectoryNodeTile(node: node, depth: 0),
            );
          },
        ),
      ),
    ];
  }

  Widget _buildFileItem(CrossFile file, int index) {
    final String? message;
    if (file.fileType == FileType.text && file.bytes != null) {
      message = utf8.decode(file.bytes!);
    } else {
      message = null;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        splashColor: Colors.transparent,
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        hoverColor: Colors.transparent,
        onTap: file.path != null ? () async => openFile(context, file.fileType, file.path!) : null,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                SmartFileThumbnail.fromCrossFile(file),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        message != null ? '"${message.replaceAll('\n', ' ')}"' : file.name,
                        maxLines: 1,
                        overflow: TextOverflow.fade,
                        softWrap: false,
                      ),
                      Text(file.size.asReadableFileSize, style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
                if (file.fileType == FileType.text && file.bytes != null)
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.onSurface,
                    ),
                    onPressed: () async {
                      final result = await showDialog<String>(
                        context: context,
                        builder: (_) => MessageInputDialog(initialText: message),
                      );
                      if (result != null) {
                        ref.redux(selectionPreviewPlanProvider).dispatch(UpdateMessagePreviewAction(message: result, index: index));
                      }
                    },
                    child: const Icon(Icons.edit),
                  ),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.onSurface,
                  ),
                  onPressed: () {
                    final currCount = ref.read(selectionPreviewPlanProvider).selectedFiles.length;
                    ref.redux(selectionPreviewPlanProvider).dispatch(RemoveFilePreviewAction(index));
                    if (currCount == 1) {
                      context.popUntilRoot();
                    }
                  },
                  child: const Icon(Icons.delete),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildIgnoredFilesSection(SendPreview preview, ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(() => _showIgnored = !_showIgnored),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Icon(Icons.block, size: 20, color: theme.colorScheme.warning),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    t.selectedFilesPage.ignoredCount(n: preview.ignoredFiles.length),
                    style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.warning),
                  ),
                ),
                Icon(
                  _showIgnored ? Icons.expand_less : Icons.expand_more,
                  color: theme.colorScheme.warning,
                ),
              ],
            ),
          ),
        ),
        if (_showIgnored)
          ...preview.ignoredFiles.map((ignored) => _buildIgnoredFileItem(ignored, theme)),
      ],
    );
  }

  Widget _buildIgnoredFileItem(IgnoredFile ignored, ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, left: 28),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest.withOpacity(0.5),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(Icons.file_present, size: 20, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ignored.name,
                    maxLines: 1,
                    overflow: TextOverflow.fade,
                    softWrap: false,
                    style: theme.textTheme.bodySmall,
                  ),
                  Text(
                    t.selectedFilesPage.matchedRule(rule: ignored.matchedRule),
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            Text(
              ignored.size.asReadableFileSize,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _TypeGroupTile extends StatelessWidget {
  final FileTypeGroup group;

  const _TypeGroupTile({required this.group});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: ExpansionTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        leading: Icon(group.fileType.icon, color: theme.colorScheme.primary),
        title: Text(
          _getGroupLabel(group.fileType),
          style: theme.textTheme.titleSmall,
        ),
        subtitle: Text(
          '${group.count} · ${group.readableSize}',
          style: theme.textTheme.bodySmall,
        ),
        children: [
          ...group.files.asMap().entries.map((entry) {
            final file = entry.value;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  SmartFileThumbnail.fromCrossFile(file),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      file.name,
                      maxLines: 1,
                      overflow: TextOverflow.fade,
                      softWrap: false,
                    ),
                  ),
                  Text(
                    file.size.asReadableFileSize,
                    style: theme.textTheme.bodySmall,
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: theme.colorScheme.onSurface,
                    ),
                    onPressed: () {
                      final currRef = context.ref;
                      final plan = currRef.read(selectionPreviewPlanProvider);
                      final fileIndex = plan.selectedFiles.indexOf(file);
                      if (fileIndex >= 0) {
                        final currCount = plan.selectedFiles.length;
                        currRef.redux(selectionPreviewPlanProvider).dispatch(RemoveFilePreviewAction(fileIndex));
                        if (currCount == 1) {
                          context.popUntilRoot();
                        }
                      }
                    },
                    child: const Icon(Icons.delete, size: 20),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  String _getGroupLabel(FileType type) {
    switch (type) {
      case FileType.image:
        return 'Image';
      case FileType.video:
        return 'Video';
      case FileType.pdf:
        return 'PDF';
      case FileType.text:
        return 'Text';
      case FileType.apk:
        return 'APK';
      case FileType.other:
        return 'Other';
    }
  }
}

class _DirectoryNodeTile extends StatelessWidget {
  final DirectoryNode node;
  final int depth;

  const _DirectoryNodeTile({required this.node, required this.depth});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasChildren = node.children.isNotEmpty;
    final hasFiles = node.files.isNotEmpty;
    final indent = depth * 16.0;

    if (node.name.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasFiles)
            ...node.files.asMap().entries.map((entry) {
              final file = entry.value;
              return Padding(
                padding: EdgeInsets.only(bottom: 8, left: indent),
                child: Row(
                  children: [
                    SmartFileThumbnail.fromCrossFile(file),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        file.name,
                        maxLines: 1,
                        overflow: TextOverflow.fade,
                        softWrap: false,
                      ),
                    ),
                    Text(
                      file.size.asReadableFileSize,
                      style: theme.textTheme.bodySmall,
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: theme.colorScheme.onSurface,
                      ),
                      onPressed: () {
                        final currRef = context.ref;
                        final plan = currRef.read(selectionPreviewPlanProvider);
                        final fileIndex = plan.selectedFiles.indexOf(file);
                        if (fileIndex >= 0) {
                          final currCount = plan.selectedFiles.length;
                          currRef.redux(selectionPreviewPlanProvider).dispatch(RemoveFilePreviewAction(fileIndex));
                          if (currCount == 1) {
                            context.popUntilRoot();
                          }
                        }
                      },
                      child: const Icon(Icons.delete, size: 20),
                    ),
                  ],
                ),
              );
            }),
        ],
      );
    }

    return Card(
      child: ExpansionTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        tilePadding: EdgeInsets.only(left: indent + 8, right: 8),
        leading: Icon(Icons.folder, color: theme.colorScheme.primary),
        title: Text(
          node.name,
          style: theme.textTheme.titleSmall,
        ),
        subtitle: Text(
          '${t.selectedFilesPage.filesInFolder(n: node.files.length)} · ${node.readableSize}',
          style: theme.textTheme.bodySmall,
        ),
        children: [
          ...node.files.asMap().entries.map((entry) {
            final file = entry.value;
            return Padding(
              padding: EdgeInsets.only(left: indent + 16, right: 16, top: 4, bottom: 4),
              child: Row(
                children: [
                  SmartFileThumbnail.fromCrossFile(file),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      file.name,
                      maxLines: 1,
                      overflow: TextOverflow.fade,
                      softWrap: false,
                    ),
                  ),
                  Text(
                    file.size.asReadableFileSize,
                    style: theme.textTheme.bodySmall,
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: theme.colorScheme.onSurface,
                    ),
                    onPressed: () {
                      final currRef = context.ref;
                      final plan = currRef.read(selectionPreviewPlanProvider);
                      final fileIndex = plan.selectedFiles.indexOf(file);
                      if (fileIndex >= 0) {
                        final currCount = plan.selectedFiles.length;
                        currRef.redux(selectionPreviewPlanProvider).dispatch(RemoveFilePreviewAction(fileIndex));
                        if (currCount == 1) {
                          context.popUntilRoot();
                        }
                      }
                    },
                    child: const Icon(Icons.delete, size: 20),
                  ),
                ],
              ),
            );
          }),
          ...node.children.values.map((child) => _DirectoryNodeTile(node: child, depth: depth + 1)),
        ],
      ),
    );
  }
}