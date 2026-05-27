import 'package:common/model/device.dart';
import 'package:flutter/material.dart';
import 'package:localsend_app/config/theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/persistence/device_trust_config.dart';
import 'package:localsend_app/model/persistence/favorite_device.dart';
import 'package:localsend_app/model/send_mode.dart';
import 'package:localsend_app/provider/device_info_provider.dart';
import 'package:localsend_app/provider/favorites_provider.dart';
import 'package:localsend_app/provider/http_provider.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:localsend_app/rust/api/model.dart';
import 'package:localsend_app/util/rust.dart';
import 'package:localsend_app/widget/dialogs/error_dialog.dart';
import 'package:localsend_app/widget/dialogs/favorite_delete_dialog.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';

/// A dialog to add or edit a favorite device.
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

class _FavoriteEditDialogState extends State<FavoriteEditDialog> with Refena {
  final _ipController = TextEditingController();
  final _portController = TextEditingController();
  final _aliasController = TextEditingController();
  bool _fetching = false;
  String? _error;

  // Trust config fields
  SendMode? _sendMode;
  bool _skipConfirmation = false;
  bool _preferHttps = true;
  bool _fallbackToHttp = true;

  @override
  void initState() {
    super.initState();

    _ipController.text = widget.prefilledDevice?.ip ?? widget.favorite?.ip ?? '';
    _aliasController.text = widget.prefilledDevice?.alias ?? widget.favorite?.alias ?? '';

    final trustConfig = widget.favorite?.trustConfig;
    _sendMode = trustConfig?.sendMode;
    _skipConfirmation = trustConfig?.skipConfirmation ?? false;
    _preferHttps = trustConfig?.preferHttps ?? true;
    _fallbackToHttp = trustConfig?.fallbackToHttp ?? true;

    ensureRef((ref) {
      _portController.text =
          widget.prefilledDevice?.port.toString() ?? widget.favorite?.port.toString() ?? ref.read(settingsProvider).port.toString();
    });
  }

  @override
  void dispose() {
    _ipController.dispose();
    _portController.dispose();
    _aliasController.dispose();
    super.dispose();
  }

  String _sendModeLabel(SendMode mode) {
    switch (mode) {
      case SendMode.single:
        return '单设备发送';
      case SendMode.multiple:
        return '多设备发送';
      case SendMode.link:
        return '链接分享';
    }
  }

  DeviceTrustConfig _buildTrustConfig() {
    return DeviceTrustConfig(
      sendMode: _sendMode,
      skipConfirmation: _skipConfirmation,
      preferHttps: _preferHttps,
      fallbackToHttp: _fallbackToHttp,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.favorite != null ? t.dialogs.favoriteEditDialog.titleEdit : t.dialogs.favoriteEditDialog.titleAdd),
      content: SingleChildScrollView(
        scrollDirection: Axis.vertical,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t.dialogs.favoriteEditDialog.name),
            const SizedBox(height: 5),
            TextFormField(
              controller: _aliasController,
              decoration: InputDecoration(
                hintText: t.dialogs.favoriteEditDialog.auto,
              ),
              enabled: !_fetching,
            ),
            const SizedBox(height: 16),
            Text(t.dialogs.favoriteEditDialog.ip),
            const SizedBox(height: 5),
            TextFormField(
              controller: _ipController,
              autofocus: widget.favorite == null && widget.prefilledDevice == null,
              enabled: !_fetching,
            ),
            const SizedBox(height: 16),
            Text(t.dialogs.favoriteEditDialog.port),
            const SizedBox(height: 5),
            TextFormField(
              controller: _portController,
              enabled: !_fetching,
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 16),
            const Text(
              '信任配置',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text('默认发送方式'),
            const SizedBox(height: 5),
            DropdownButtonFormField<SendMode>(
              value: _sendMode,
              hint: const Text('跟随全局设置'),
              items: [
                const DropdownMenuItem(
                  value: null,
                  child: Text('跟随全局设置'),
                ),
                DropdownMenuItem(
                  value: SendMode.single,
                  child: Text(_sendModeLabel(SendMode.single)),
                ),
                DropdownMenuItem(
                  value: SendMode.multiple,
                  child: Text(_sendModeLabel(SendMode.multiple)),
                ),
                DropdownMenuItem(
                  value: SendMode.link,
                  child: Text(_sendModeLabel(SendMode.link)),
                ),
              ],
              onChanged: _fetching
                  ? null
                  : (value) {
                      setState(() {
                        _sendMode = value;
                      });
                    },
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              title: const Text('跳过确认'),
              subtitle: const Text('发送时无需确认，直接开始传输'),
              value: _skipConfirmation,
              onChanged: _fetching
                  ? null
                  : (value) {
                      setState(() {
                        _skipConfirmation = value;
                      });
                    },
              contentPadding: EdgeInsets.zero,
            ),
            SwitchListTile(
              title: const Text('优先使用 HTTPS'),
              subtitle: const Text('优先尝试安全连接'),
              value: _preferHttps,
              onChanged: _fetching
                  ? null
                  : (value) {
                      setState(() {
                        _preferHttps = value;
                      });
                    },
              contentPadding: EdgeInsets.zero,
            ),
            SwitchListTile(
              title: const Text('失败回退 HTTP'),
              subtitle: const Text('HTTPS 失败时尝试普通连接'),
              value: _fallbackToHttp,
              onChanged: _fetching
                  ? null
                  : (value) {
                      setState(() {
                        _fallbackToHttp = value;
                      });
                    },
              contentPadding: EdgeInsets.zero,
            ),
            if (widget.favorite != null) ...[
              const SizedBox(height: 16),
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.warning,
                ),
                onPressed: () async {
                  final result = await showDialog<bool>(
                    context: context,
                    builder: (_) => FavoriteDeleteDialog(widget.favorite!),
                  );

                  if (context.mounted && result == true) {
                    await context.ref.redux(favoritesProvider).dispatchAsync(RemoveFavoriteAction(deviceFingerprint: widget.favorite!.fingerprint));
                    if (context.mounted) {
                      context.pop();
                    }
                  }
                },
                icon: const Icon(Icons.delete),
                label: Text(t.general.delete),
              ),
            ],
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  children: [
                    Text(t.general.error, style: TextStyle(color: Theme.of(context).colorScheme.warning)),
                    if (_error != null) ...[
                      const SizedBox(width: 5),
                      InkWell(
                        onTap: () async {
                          await showDialog(
                            context: context,
                            builder: (_) => ErrorDialog(error: _error!),
                          );
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          child: Icon(Icons.info, color: Theme.of(context).colorScheme.warning, size: 20),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => context.pop(),
          child: Text(t.general.cancel),
        ),
        FilledButton(
          onPressed: _fetching
              ? null
              : () async {
                  if (_ipController.text.isEmpty) {
                    return;
                  }

                  if (_portController.text.isEmpty) {
                    return;
                  }

                  if (widget.favorite != null) {
                    // Update existing favorite
                    final existingFavorite = widget.favorite!;
                    final trimmedNewAlias = _aliasController.text.trim();
                    if (trimmedNewAlias.isEmpty) {
                      return;
                    }

                    await ref
                        .redux(favoritesProvider)
                        .dispatchAsync(
                          UpdateFavoriteAction(
                            existingFavorite.copyWith(
                              ip: _ipController.text,
                              port: int.parse(_portController.text),
                              alias: trimmedNewAlias,
                              customAlias: existingFavorite.customAlias || trimmedNewAlias != existingFavorite.alias,
                              trustConfig: _buildTrustConfig(),
                            ),
                          ),
                        );
                  } else {
                    // Add new favorite
                    final ip = _ipController.text;
                    final port = int.parse(_portController.text);
                    final https = ref.read(settingsProvider).https;
                    setState(() {
                      _fetching = true;
                    });

                    try {
                      final payload = ref.read(deviceFullInfoProvider).toRegisterDto();
                      final response = await ref
                          .read(httpProvider)
                          .v2
                          .register(
                        protocol: https ? ProtocolType.https : ProtocolType.http,
                        ip: ip,
                        port: port,
                        payload: payload,
                      );

                      final name = _aliasController.text.trim();

                      await ref
                          .redux(favoritesProvider)
                          .dispatchAsync(
                            AddFavoriteAction(
                              FavoriteDevice.fromValues(
                                fingerprint: response.body.token,
                                ip: _ipController.text,
                                port: int.parse(_portController.text),
                                alias: name.isEmpty ? response.body.alias : name,
                                trustConfig: _buildTrustConfig(),
                              ),
                            ),
                          );

                      if (context.mounted) {
                        context.pop();
                      }
                    } catch (e) {
                      setState(() {
                        _fetching = false;
                        _error = e.toString();
                      });
                    }
                  }
                },
          child: Text(t.general.confirm),
        ),
      ],
    );
  }
}
