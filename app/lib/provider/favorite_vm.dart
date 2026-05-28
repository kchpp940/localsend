import 'package:common/model/device.dart';
import 'package:localsend_app/model/persistence/favorite_device.dart';
import 'package:localsend_app/provider/favorite_policy.dart';
import 'package:localsend_app/provider/favorite_presenter.dart';
import 'package:localsend_app/provider/favorite_service.dart';
import 'package:localsend_app/provider/favorites_provider.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:refena_flutter/refena_flutter.dart';

class FavoriteEditVm {
  final FavoriteDevice? existingFavorite;
  final Device? prefilledDevice;
  final String initialIp;
  final String initialPort;
  final String initialAlias;
  final bool isEditing;
  final Future<bool> Function(String ip, String port, String alias) onSubmit;
  final Future<void> Function() onDelete;

  FavoriteEditVm({
    required this.existingFavorite,
    required this.prefilledDevice,
    required this.initialIp,
    required this.initialPort,
    required this.initialAlias,
    required this.isEditing,
    required this.onSubmit,
    required this.onDelete,
  });
}

final _favoriteDialogBusyProvider = StateProvider<bool>((ref) => false, debugLabel: 'favoriteDialogBusy');
final _favoriteDialogErrorProvider = StateProvider<String?>((ref) => null, debugLabel: 'favoriteDialogError');

class FavoriteDialogVm {
  final bool busy;
  final String? error;
  final List<FavoriteListItemVm> items;
  final Future<Device?> Function(FavoriteDevice favorite) onDeviceTap;
  final void Function() clearError;

  FavoriteDialogVm({
    required this.busy,
    required this.error,
    required this.items,
    required this.onDeviceTap,
    required this.clearError,
  });
}

class FavoriteListItemVm {
  final FavoriteDevice device;
  final String displaySummary;

  FavoriteListItemVm(this.device) : displaySummary = FavoritePresenter(device).displaySummary;
}

final favoriteDialogVmProvider = ViewProvider<FavoriteDialogVm>((ref) {
  final busy = ref.watch(_favoriteDialogBusyProvider);
  final error = ref.watch(_favoriteDialogErrorProvider);

  return FavoriteDialogVm(
    busy: busy,
    error: error,
    items: [],
    onDeviceTap: (favorite) async {
      ref.notifier(_favoriteDialogBusyProvider).setState((_) => true);
      ref.notifier(_favoriteDialogErrorProvider).setState((_) => null);
      try {
        final device = await FavoriteConnectionService(ref).connect(favorite);
        ref.notifier(_favoriteDialogBusyProvider).setState((_) => false);
        return device;
      } catch (e) {
        ref.notifier(_favoriteDialogErrorProvider).setState((_) => e.toString());
        ref.notifier(_favoriteDialogBusyProvider).setState((_) => false);
        return null;
      }
    },
    clearError: () {
      ref.notifier(_favoriteDialogErrorProvider).setState((_) => null);
    },
  );
});

final _favoriteEditBusyProvider = StateProvider<bool>((ref) => false, debugLabel: 'favoriteEditBusy');
final _favoriteEditErrorProvider = StateProvider<String?>((ref) => null, debugLabel: 'favoriteEditError');

final favoriteEditVmProvider = ViewProvider<FavoriteEditVm>((ref) {
  return FavoriteEditVm(
    existingFavorite: null,
    prefilledDevice: null,
    initialIp: '',
    initialPort: '',
    initialAlias: '',
    isEditing: false,
    onSubmit: (_, __, ___) async => false,
    onDelete: () async {},
  );
});

FavoriteEditVm createFavoriteEditVm(Ref ref, {FavoriteDevice? existingFavorite, Device? prefilledDevice}) {
  final connectionService = FavoriteConnectionService(ref);
  final initialPort = prefilledDevice?.port.toString() ?? existingFavorite?.port.toString() ?? ref.read(settingsProvider).port.toString();

  return FavoriteEditVm(
    existingFavorite: existingFavorite,
    prefilledDevice: prefilledDevice,
    initialIp: prefilledDevice?.ip ?? existingFavorite?.ip ?? '',
    initialAlias: prefilledDevice?.alias ?? existingFavorite?.alias ?? '',
    initialPort: initialPort,
    isEditing: existingFavorite != null,
    onSubmit: (ip, port, alias) async {
      ref.notifier(_favoriteEditBusyProvider).setState((_) => true);
      ref.notifier(_favoriteEditErrorProvider).setState((_) => null);
      try {
        if (existingFavorite != null) {
          final trimmedAlias = alias.trim();
          if (trimmedAlias.isEmpty) {
            ref.notifier(_favoriteEditBusyProvider).setState((_) => false);
            return false;
          }
          await ref.redux(favoritesProvider).dispatchAsync(
                UpdateFavoriteAction(
                  existingFavorite.copyWith(
                    ip: ip,
                    port: int.parse(port),
                    alias: trimmedAlias,
                    customAlias: FavoritePolicy.shouldMarkCustomAlias(existingFavorite, trimmedAlias),
                  ),
                ),
              );
          ref.notifier(_favoriteEditBusyProvider).setState((_) => false);
          return true;
        } else {
          final parsedPort = int.parse(port);
          final device = await connectionService.connectByAddress(ip, parsedPort);
          final resolvedAlias = FavoritePolicy.resolveAliasForNewDevice(alias, device.alias);

          await ref.redux(favoritesProvider).dispatchAsync(
                AddFavoriteAction(
                  FavoriteDevice.fromValues(
                    fingerprint: device.fingerprint,
                    ip: ip,
                    port: parsedPort,
                    alias: resolvedAlias,
                  ),
                ),
              );

          ref.notifier(_favoriteEditBusyProvider).setState((_) => false);
          return true;
        }
      } catch (e) {
        ref.notifier(_favoriteEditErrorProvider).setState((_) => e.toString());
        ref.notifier(_favoriteEditBusyProvider).setState((_) => false);
        return false;
      }
    },
    onDelete: () async {
      if (existingFavorite == null) return;
      await ref.redux(favoritesProvider).dispatchAsync(
            RemoveFavoriteAction(deviceFingerprint: existingFavorite.fingerprint),
          );
    },
  );
}

bool watchFavoriteEditBusy(Ref ref) => ref.watch(_favoriteEditBusyProvider);
String? watchFavoriteEditError(Ref ref) => ref.watch(_favoriteEditErrorProvider);
