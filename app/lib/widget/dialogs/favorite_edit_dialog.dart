import 'package:common/model/device.dart';
import 'package:flutter/material.dart';
import 'package:localsend_app/config/theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/persistence/favorite_device.dart';
import 'package:localsend_app/provider/favorite_vm.dart';
import 'package:localsend_app/widget/dialogs/error_dialog.dart';
import 'package:localsend_app/widget/dialogs/favorite_delete_dialog.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';

class FavoriteEditDialog extends StatefulWidget {
  final FavoriteDevice? favorite;
  final Device? prefilledDevice;

  const FavoriteEditDialog({
    this.favorite,
    this.prefilledDevice,
  });

  @override
  State<FavoriteEditDialog> createState() => _FavoriteEditDialogState();
}

class _FavoriteEditDialogState extends State<FavoriteEditDialog> {
  late final TextEditingController _ipController;
  late final TextEditingController _portController;
  late final TextEditingController _aliasController;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final vm = createFavoriteEditVm(
      context.ref,
      existingFavorite: widget.favorite,
      prefilledDevice: widget.prefilledDevice,
    );
    _ipController = TextEditingController(text: vm.initialIp);
    _portController = TextEditingController(text: vm.initialPort);
    _aliasController = TextEditingController(text: vm.initialAlias);
  }

  @override
  void dispose() {
    _ipController.dispose();
    _portController.dispose();
    _aliasController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _FavoriteEditDialogContent(
      existingFavorite: widget.favorite,
      prefilledDevice: widget.prefilledDevice,
      ipController: _ipController,
      portController: _portController,
      aliasController: _aliasController,
    );
  }
}

class _FavoriteEditDialogContent extends StatelessWidget with Refena {
  final FavoriteDevice? existingFavorite;
  final Device? prefilledDevice;
  final TextEditingController ipController;
  final TextEditingController portController;
  final TextEditingController aliasController;

  const _FavoriteEditDialogContent({
    required this.existingFavorite,
    required this.prefilledDevice,
    required this.ipController,
    required this.portController,
    required this.aliasController,
  });

  @override
  Widget build(BuildContext context) {
    final vm = createFavoriteEditVm(
      ref,
      existingFavorite: existingFavorite,
      prefilledDevice: prefilledDevice,
    );
    final busy = watchFavoriteEditBusy(ref);
    final error = watchFavoriteEditError(ref);

    return AlertDialog(
      title: Text(vm.isEditing ? t.dialogs.favoriteEditDialog.titleEdit : t.dialogs.favoriteEditDialog.titleAdd),
      content: SingleChildScrollView(
        scrollDirection: Axis.vertical,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t.dialogs.favoriteEditDialog.name),
            const SizedBox(height: 5),
            TextFormField(
              controller: aliasController,
              decoration: InputDecoration(
                hintText: t.dialogs.favoriteEditDialog.auto,
              ),
              enabled: !busy,
            ),
            const SizedBox(height: 16),
            Text(t.dialogs.favoriteEditDialog.ip),
            const SizedBox(height: 5),
            TextFormField(
              controller: ipController,
              autofocus: existingFavorite == null && prefilledDevice == null,
              enabled: !busy,
            ),
            const SizedBox(height: 16),
            Text(t.dialogs.favoriteEditDialog.port),
            const SizedBox(height: 5),
            TextFormField(
              controller: portController,
              enabled: !busy,
              keyboardType: TextInputType.number,
            ),
            if (vm.isEditing) ...[
              const SizedBox(height: 16),
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.warning,
                ),
                onPressed: busy ? null : () => _onDelete(context, vm),
                icon: const Icon(Icons.delete),
                label: Text(t.general.delete),
              ),
            ],
            if (error != null)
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
                          builder: (_) => ErrorDialog(error: error!),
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
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => context.pop(),
          child: Text(t.general.cancel),
        ),
        FilledButton(
          onPressed: busy ? null : () => _onConfirm(context, vm),
          child: Text(t.general.confirm),
        ),
      ],
    );
  }

  Future<void> _onConfirm(BuildContext context, FavoriteEditVm vm) async {
    final success = await vm.onSubmit(
      ipController.text,
      portController.text,
      aliasController.text,
    );
    if (success && context.mounted) {
      context.pop();
    }
  }

  Future<void> _onDelete(BuildContext context, FavoriteEditVm vm) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (_) => FavoriteDeleteDialog(vm.existingFavorite!),
    );

    if (result == true && context.mounted) {
      await vm.onDelete();
      if (context.mounted) {
        context.pop();
      }
    }
  }
}
