import 'package:flutter/material.dart';
import 'package:localsend_app/config/theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/persistence/favorite_device.dart';
import 'package:localsend_app/provider/favorite_vm.dart';
import 'package:localsend_app/provider/favorites_provider.dart';
import 'package:localsend_app/widget/dialogs/error_dialog.dart';
import 'package:localsend_app/widget/dialogs/favorite_edit_dialog.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';

class FavoritesDialog extends StatefulWidget {
  const FavoritesDialog();

  @override
  State<FavoritesDialog> createState() => _FavoritesDialogState();
}

class _FavoritesDialogState extends State<FavoritesDialog> {
  @override
  Widget build(BuildContext context) {
    return _FavoritesDialogContent();
  }
}

class _FavoritesDialogContent extends StatelessWidget with Refena {
  @override
  Widget build(BuildContext context) {
    final favorites = ref.watch(favoritesProvider);
    final vm = ref.watch(favoriteDialogVmProvider);
    final items = favorites.map((f) => FavoriteListItemVm(f)).toList();

    return AlertDialog(
      title: Text(t.dialogs.favoriteDialog.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (items.isEmpty)
            Text(
              t.dialogs.favoriteDialog.noFavorites,
              style: const TextStyle(color: Colors.grey),
            ),
          for (final item in items)
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.onSurface),
                    onPressed: vm.busy ? null : () async => await _onDeviceTap(context, item.device),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(item.displaySummary),
                    ),
                  ),
                ),
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.onSurface),
                  onPressed: vm.busy ? null : () async => await _showEditDialog(context, item.device),
                  child: const Icon(Icons.edit),
                ),
              ],
            ),
          if (vm.error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                children: [
                  Text(t.general.error, style: TextStyle(color: Theme.of(context).colorScheme.warning)),
                  const SizedBox(width: 5),
                  InkWell(
                    onTap: () async {
                      await showDialog(
                        context: context,
                        builder: (_) => ErrorDialog(error: vm.error!),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      child: Icon(Icons.info, color: Theme.of(context).colorScheme.warning, size: 20),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => context.pop(),
          child: Text(t.general.cancel),
        ),
        FilledButton(
          onPressed: vm.busy ? null : () async => await _showEditDialog(context),
          child: Text(t.dialogs.favoriteDialog.addFavorite),
        ),
      ],
    );
  }

  Future<void> _onDeviceTap(BuildContext context, FavoriteDevice favorite) async {
    final vm = context.ref.read(favoriteDialogVmProvider);
    final device = await vm.onDeviceTap(favorite);
    if (device != null && context.mounted) {
      context.pop(device);
    }
  }

  Future<void> _showEditDialog(BuildContext context, [FavoriteDevice? favorite]) async {
    await showDialog(
      context: context,
      builder: (_) => FavoriteEditDialog(favorite: favorite),
    );
  }
}
