import 'package:localsend_app/model/persistence/favorite_device.dart';

class FavoritePolicy {
  static bool shouldMarkCustomAlias(FavoriteDevice existing, String newAlias) {
    return existing.customAlias || newAlias != existing.alias;
  }

  static String resolveAliasForNewDevice(String? userInput, String deviceAlias) {
    final trimmed = userInput?.trim();
    return (trimmed != null && trimmed.isNotEmpty) ? trimmed! : deviceAlias;
  }

  static bool shouldAutoUpdateAlias(FavoriteDevice favorite) {
    return !favorite.customAlias;
  }
}
