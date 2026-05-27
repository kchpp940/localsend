import 'package:dart_mappable/dart_mappable.dart';
import 'package:localsend_app/model/send_mode.dart';

part 'device_trust_config.mapper.dart';

@MappableClass()
class DeviceTrustConfig with DeviceTrustConfigMappable {
  final SendMode? sendMode;
  final bool skipConfirmation;
  final bool preferHttps;
  final bool fallbackToHttp;

  const DeviceTrustConfig({
    this.sendMode,
    this.skipConfirmation = false,
    this.preferHttps = true,
    this.fallbackToHttp = true,
  });

  static const fromJson = DeviceTrustConfigMapper.fromJson;
}
