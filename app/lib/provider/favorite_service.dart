import 'package:common/model/device.dart';
import 'package:localsend_app/model/persistence/favorite_device.dart';
import 'package:localsend_app/provider/device_info_provider.dart';
import 'package:localsend_app/provider/http_provider.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:localsend_app/rust/api/model.dart';
import 'package:localsend_app/util/rust.dart';
import 'package:refena_flutter/refena_flutter.dart';

class FavoriteConnectionService {
  final Ref _ref;

  FavoriteConnectionService(this._ref);

  Future<Device> connect(FavoriteDevice favorite) async {
    final https = _ref.read(settingsProvider).https;
    final payload = _ref.read(deviceFullInfoProvider).toRegisterDto();

    final response = await _ref
        .read(httpProvider)
        .v2
        .register(
          protocol: https ? ProtocolType.https : ProtocolType.http,
          ip: favorite.ip,
          port: favorite.port,
          payload: payload,
        );

    return response.body.toDevice(
      favorite.ip,
      favorite.port,
      https,
      HttpDiscovery(ip: favorite.ip),
    );
  }

  Future<Device> connectByAddress(String ip, int port) async {
    final https = _ref.read(settingsProvider).https;
    final payload = _ref.read(deviceFullInfoProvider).toRegisterDto();

    final response = await _ref
        .read(httpProvider)
        .v2
        .register(
          protocol: https ? ProtocolType.https : ProtocolType.http,
          ip: ip,
          port: port,
          payload: payload,
        );

    return response.body.toDevice(
      ip,
      port,
      https,
      HttpDiscovery(ip: ip),
    );
  }
}
