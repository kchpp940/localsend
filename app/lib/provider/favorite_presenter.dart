import 'package:localsend_app/model/persistence/favorite_device.dart';

class FavoritePresenter {
  final FavoriteDevice device;

  FavoritePresenter(this.device);

  String get displaySummary => '${device.alias} (${device.ip})';
}
