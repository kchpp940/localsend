import 'package:common/model/device.dart';
import 'package:localsend_app/model/persistence/device_trust_config.dart';
import 'package:localsend_app/model/persistence/favorite_device.dart';
import 'package:localsend_app/model/send_mode.dart';
import 'package:localsend_app/provider/favorites_provider.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:refena_flutter/refena_flutter.dart';

/// Resolved policy for a specific device, combining global settings and
/// device-specific trust configuration.
class DevicePolicy {
  final SendMode sendMode;
  final bool skipConfirmation;
  final bool preferHttps;
  final bool fallbackToHttp;
  final bool isFavorite;
  final String? favoriteAlias;
  final DeviceTrustConfig? rawTrustConfig;

  const DevicePolicy({
    required this.sendMode,
    required this.skipConfirmation,
    required this.preferHttps,
    required this.fallbackToHttp,
    required this.isFavorite,
    this.favoriteAlias,
    this.rawTrustConfig,
  });

  /// Returns a human-readable summary of the policy for display.
  String get summary {
    final parts = <String>[];
    if (rawTrustConfig?.sendMode != null) {
      parts.add('发送: ${sendMode.name}');
    }
    if (skipConfirmation) {
      parts.add('免确认');
    }
    if (preferHttps) {
      parts.add('HTTPS优先');
    }
    if (fallbackToHttp) {
      parts.add('回退HTTP');
    }
    return parts.join(' · ');
  }

  /// Returns the effective send mode for this device.
  SendMode get effectiveSendMode => sendMode;

  /// Returns whether to use background mode for sending.
  bool get useBackgroundMode => sendMode == SendMode.multiple;
}

/// Provider that resolves the effective policy for a given device.
/// This is the single source of truth for device policy resolution.
final devicePolicyProvider = ViewProvider.family<DevicePolicy, Device>((ref, device) {
  final settings = ref.watch(settingsProvider);
  final favorites = ref.watch(favoritesProvider);
  final favoriteDevice = favorites.findDevice(device);
  final trustConfig = favoriteDevice?.trustConfig;

  return DevicePolicy(
    sendMode: trustConfig?.sendMode ?? settings.sendMode,
    skipConfirmation: trustConfig?.skipConfirmation ?? false,
    preferHttps: trustConfig?.preferHttps ?? settings.https,
    fallbackToHttp: trustConfig?.fallbackToHttp ?? true,
    isFavorite: favoriteDevice != null,
    favoriteAlias: favoriteDevice?.alias,
    rawTrustConfig: trustConfig,
  );
});

/// Provider that resolves the effective policy for a favorite device directly.
final favoriteDevicePolicyProvider = ViewProvider.family<DevicePolicy, FavoriteDevice>((ref, favorite) {
  final settings = ref.watch(settingsProvider);
  final trustConfig = favorite.trustConfig;

  return DevicePolicy(
    sendMode: trustConfig?.sendMode ?? settings.sendMode,
    skipConfirmation: trustConfig?.skipConfirmation ?? false,
    preferHttps: trustConfig?.preferHttps ?? settings.https,
    fallbackToHttp: trustConfig?.fallbackToHttp ?? true,
    isFavorite: true,
    favoriteAlias: favorite.alias,
    rawTrustConfig: trustConfig,
  );
});
