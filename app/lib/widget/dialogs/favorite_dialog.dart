import 'package:common/model/device.dart';
import 'package:flutter/material.dart';
import 'package:localsend_app/config/theme.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/persistence/favorite_device.dart';
import 'package:localsend_app/provider/device_info_provider.dart';
import 'package:localsend_app/provider/device_policy_provider.dart';
import 'package:localsend_app/provider/favorites_provider.dart';
import 'package:localsend_app/provider/http_provider.dart';
import 'package:localsend_app/rust/api/model.dart';
import 'package:localsend_app/util/rust.dart';
import 'package:localsend_app/widget/dialogs/error_dialog.dart';
import 'package:localsend_app/widget/dialogs/favorite_edit_dialog.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';

/// A dialog showing a list of favorites
class FavoritesDialog extends StatefulWidget {
  const FavoritesDialog();

  @override
  State<FavoritesDialog> createState() => _FavoritesDialogState();
}

class _FavoritesDialogState extends State<FavoritesDialog> with Refena {
  bool _fetching = false;
  String? _error;

  /// Checks if the device is reachable and pops the dialog with the result if it is.
  Future<void> _checkConnectionToDevice(FavoriteDevice favorite) async {
    setState(() {
      _fetching = true;
    });

    final policy = ref.read(favoriteDevicePolicyProvider(favorite));

    try {
      final payload = ref.read(deviceFullInfoProvider).toRegisterDto();
      dynamic response;
      bool usedHttps = policy.preferHttps;

      try {
        response = await ref
            .read(httpProvider)
            .v2
            .register(
          protocol: policy.preferHttps ? ProtocolType.https : ProtocolType.http,
          ip: favorite.ip,
          port: favorite.port,
          payload: payload,
        );
      } catch (e) {
        if (policy.preferHttps && policy.fallbackToHttp) {
          usedHttps = false;
          response = await ref
              .read(httpProvider)
              .v2
              .register(
            protocol: ProtocolType.http,
            ip: favorite.ip,
            port: favorite.port,
            payload: payload,
          );
        } else {
          rethrow;
        }
      }

      final device = response.body.toDevice(favorite.ip, favorite.port, usedHttps, HttpDiscovery(ip: favorite.ip));

      if (mounted) {
        context.pop(device);
      }
    } catch (e) {
      setState(() {
        _fetching = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _showDeviceDialog([FavoriteDevice? favorite]) async {
    await showDialog(
      context: context,
      builder: (_) => FavoriteEditDialog(favorite: favorite),
    );
  }

  @override
  Widget build(BuildContext context) {
    final favorites = ref.watch(favoritesProvider);

    return AlertDialog(
      title: Text(t.dialogs.favoriteDialog.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (favorites.isEmpty)
            Text(
              t.dialogs.favoriteDialog.noFavorites,
              style: const TextStyle(color: Colors.grey),
            ),
          for (final favorite in favorites)
            _FavoriteDeviceTile(
              favorite: favorite,
              fetching: _fetching,
              onTap: () async => await _checkConnectionToDevice(favorite),
              onEdit: () async => await _showDeviceDialog(favorite),
            ),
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
      actions: [
        TextButton(
          onPressed: () => context.pop(),
          child: Text(t.general.cancel),
        ),
        FilledButton(
          onPressed: _showDeviceDialog,
          child: Text(t.dialogs.favoriteDialog.addFavorite),
        ),
      ],
    );
  }
}

class _FavoriteDeviceTile extends StatelessWidget with Refena {
  final FavoriteDevice favorite;
  final bool fetching;
  final VoidCallback onTap;
  final VoidCallback onEdit;

  const _FavoriteDeviceTile({
    required this.favorite,
    required this.fetching,
    required this.onTap,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final policy = ref.watch(favoriteDevicePolicyProvider(favorite));
    final summary = policy.rawTrustConfig != null && policy.summary.isNotEmpty ? policy.summary : null;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: TextButton(
            style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.onSurface),
            onPressed: fetching ? null : onTap,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(favorite.alias),
                  Text(
                    favorite.ip,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).textTheme.bodySmall?.color?.withOpacity(0.6),
                    ),
                  ),
                  if (summary != null)
                    Text(
                      summary,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.onSurface),
          onPressed: fetching ? null : onEdit,
          child: const Icon(Icons.edit),
        ),
      ],
    );
  }
}
