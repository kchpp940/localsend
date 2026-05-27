// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
// ignore_for_file: type=lint
// ignore_for_file: unused_element, unnecessary_cast, override_on_non_overriding_member
// ignore_for_file: strict_raw_type, inference_failure_on_untyped_parameter

part of 'device_trust_config.dart';

class DeviceTrustConfigMapper extends ClassMapperBase<DeviceTrustConfig> {
  DeviceTrustConfigMapper._();

  static DeviceTrustConfigMapper? _instance;
  static DeviceTrustConfigMapper ensureInitialized() {
    if (_instance == null) {
      MapperContainer.globals.use(_instance = DeviceTrustConfigMapper._());
    }
    return _instance!;
  }

  @override
  final String id = 'DeviceTrustConfig';

  static SendMode? _$sendMode(DeviceTrustConfig v) => v.sendMode;
  static const Field<DeviceTrustConfig, SendMode> _f$sendMode = Field(
    'sendMode',
    _$sendMode,
    opt: true,
  );
  static bool _$skipConfirmation(DeviceTrustConfig v) => v.skipConfirmation;
  static const Field<DeviceTrustConfig, bool> _f$skipConfirmation = Field(
    'skipConfirmation',
    _$skipConfirmation,
    opt: true,
    def: false,
  );
  static bool _$preferHttps(DeviceTrustConfig v) => v.preferHttps;
  static const Field<DeviceTrustConfig, bool> _f$preferHttps = Field(
    'preferHttps',
    _$preferHttps,
    opt: true,
    def: true,
  );
  static bool _$fallbackToHttp(DeviceTrustConfig v) => v.fallbackToHttp;
  static const Field<DeviceTrustConfig, bool> _f$fallbackToHttp = Field(
    'fallbackToHttp',
    _$fallbackToHttp,
    opt: true,
    def: true,
  );

  @override
  final MappableFields<DeviceTrustConfig> fields = const {
    #sendMode: _f$sendMode,
    #skipConfirmation: _f$skipConfirmation,
    #preferHttps: _f$preferHttps,
    #fallbackToHttp: _f$fallbackToHttp,
  };

  static DeviceTrustConfig _instantiate(DecodingData data) {
    return DeviceTrustConfig(
      sendMode: data.dec(_f$sendMode),
      skipConfirmation: data.dec(_f$skipConfirmation),
      preferHttps: data.dec(_f$preferHttps),
      fallbackToHttp: data.dec(_f$fallbackToHttp),
    );
  }

  @override
  final Function instantiate = _instantiate;

  static DeviceTrustConfig fromJson(Map<String, dynamic> map) {
    return ensureInitialized().decodeMap<DeviceTrustConfig>(map);
  }

  static DeviceTrustConfig deserialize(String json) {
    return ensureInitialized().decodeJson<DeviceTrustConfig>(json);
  }
}

mixin DeviceTrustConfigMappable {
  String serialize() {
    return DeviceTrustConfigMapper.ensureInitialized().encodeJson<DeviceTrustConfig>(
      this as DeviceTrustConfig,
    );
  }

  Map<String, dynamic> toJson() {
    return DeviceTrustConfigMapper.ensureInitialized().encodeMap<DeviceTrustConfig>(
      this as DeviceTrustConfig,
    );
  }

  DeviceTrustConfigCopyWith<DeviceTrustConfig, DeviceTrustConfig, DeviceTrustConfig>
  get copyWith => _DeviceTrustConfigCopyWithImpl<DeviceTrustConfig, DeviceTrustConfig>(
    this as DeviceTrustConfig,
    $identity,
    $identity,
  );
  @override
  String toString() {
    return DeviceTrustConfigMapper.ensureInitialized().stringifyValue(
      this as DeviceTrustConfig,
    );
  }

  @override
  bool operator ==(Object other) {
    return DeviceTrustConfigMapper.ensureInitialized().equalsValue(
      this as DeviceTrustConfig,
      other,
    );
  }

  @override
  int get hashCode {
    return DeviceTrustConfigMapper.ensureInitialized().hashValue(
      this as DeviceTrustConfig,
    );
  }
}

extension DeviceTrustConfigValueCopy<$R, $Out>
    on ObjectCopyWith<$R, DeviceTrustConfig, $Out> {
  DeviceTrustConfigCopyWith<$R, DeviceTrustConfig, $Out> get $asDeviceTrustConfig =>
      $base.as((v, t, t2) => _DeviceTrustConfigCopyWithImpl<$R, $Out>(v, t, t2));
}

abstract class DeviceTrustConfigCopyWith<$R, $In extends DeviceTrustConfig, $Out>
    implements ClassCopyWith<$R, $In, $Out> {
  $R call({
    SendMode? sendMode,
    bool? skipConfirmation,
    bool? preferHttps,
    bool? fallbackToHttp,
  });
  DeviceTrustConfigCopyWith<$R2, $In, $Out2> $chain<$R2, $Out2>(
    Then<$Out2, $R2> t,
  );
}

class _DeviceTrustConfigCopyWithImpl<$R, $Out>
    extends ClassCopyWithBase<$R, DeviceTrustConfig, $Out>
    implements DeviceTrustConfigCopyWith<$R, DeviceTrustConfig, $Out> {
  _DeviceTrustConfigCopyWithImpl(super.value, super.then, super.then2);

  @override
  late final ClassMapperBase<DeviceTrustConfig> $mapper =
      DeviceTrustConfigMapper.ensureInitialized();
  @override
  $R call({
    SendMode? sendMode,
    bool? skipConfirmation,
    bool? preferHttps,
    bool? fallbackToHttp,
  }) => $apply(
    FieldCopyWithData({
      if (sendMode != null) #sendMode: sendMode,
      if (skipConfirmation != null) #skipConfirmation: skipConfirmation,
      if (preferHttps != null) #preferHttps: preferHttps,
      if (fallbackToHttp != null) #fallbackToHttp: fallbackToHttp,
    }),
  );
  @override
  DeviceTrustConfig $make(CopyWithData data) => DeviceTrustConfig(
    sendMode: data.get(#sendMode, or: $value.sendMode),
    skipConfirmation: data.get(#skipConfirmation, or: $value.skipConfirmation),
    preferHttps: data.get(#preferHttps, or: $value.preferHttps),
    fallbackToHttp: data.get(#fallbackToHttp, or: $value.fallbackToHttp),
  );

  @override
  DeviceTrustConfigCopyWith<$R2, DeviceTrustConfig, $Out2> $chain<$R2, $Out2>(
    Then<$Out2, $R2> t,
  ) => _DeviceTrustConfigCopyWithImpl<$R2, $Out2>($value, $cast, t);
}
