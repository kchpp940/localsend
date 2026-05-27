// coverage:ignore-file
// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format off
// ignore_for_file: type=lint
// ignore_for_file: unused_element, unnecessary_cast, override_on_non_overriding_member
// ignore_for_file: strict_raw_type, inference_failure_on_untyped_parameter

part of 'send_policy_snapshot.dart';

class SendPolicySnapshotMapper extends ClassMapperBase<SendPolicySnapshot> {
  SendPolicySnapshotMapper._();

  static SendPolicySnapshotMapper? _instance;
  static SendPolicySnapshotMapper ensureInitialized() {
    if (_instance == null) {
      MapperContainer.globals.use(_instance = SendPolicySnapshotMapper._());
    }
    return _instance!;
  }

  @override
  final String id = 'SendPolicySnapshot';

  static SendMode _$sendMode(SendPolicySnapshot v) => v.sendMode;
  static const Field<SendPolicySnapshot, SendMode> _f$sendMode = Field(
    'sendMode',
    _$sendMode,
  );
  static bool _$skipConfirmation(SendPolicySnapshot v) => v.skipConfirmation;
  static const Field<SendPolicySnapshot, bool> _f$skipConfirmation = Field(
    'skipConfirmation',
    _$skipConfirmation,
    def: false,
  );
  static bool _$preferHttps(SendPolicySnapshot v) => v.preferHttps;
  static const Field<SendPolicySnapshot, bool> _f$preferHttps = Field(
    'preferHttps',
    _$preferHttps,
    def: true,
  );
  static bool _$fallbackToHttp(SendPolicySnapshot v) => v.fallbackToHttp;
  static const Field<SendPolicySnapshot, bool> _f$fallbackToHttp = Field(
    'fallbackToHttp',
    _$fallbackToHttp,
    def: true,
  );

  @override
  final MappableFields<SendPolicySnapshot> fields = const {
    #sendMode: _f$sendMode,
    #skipConfirmation: _f$skipConfirmation,
    #preferHttps: _f$preferHttps,
    #fallbackToHttp: _f$fallbackToHttp,
  };

  static SendPolicySnapshot _instantiate(DecodingData data) {
    return SendPolicySnapshot(
      sendMode: data.dec(_f$sendMode),
      skipConfirmation: data.dec(_f$skipConfirmation),
      preferHttps: data.dec(_f$preferHttps),
      fallbackToHttp: data.dec(_f$fallbackToHttp),
    );
  }

  @override
  final Function instantiate = _instantiate;

  static SendPolicySnapshot fromJson(Map<String, dynamic> map) {
    return ensureInitialized().decodeMap<SendPolicySnapshot>(map);
  }

  static SendPolicySnapshot deserialize(String json) {
    return ensureInitialized().decodeJson<SendPolicySnapshot>(json);
  }
}

mixin SendPolicySnapshotMappable {
  String serialize() {
    return SendPolicySnapshotMapper.ensureInitialized().encodeJson<SendPolicySnapshot>(
      this as SendPolicySnapshot,
    );
  }

  Map<String, dynamic> toJson() {
    return SendPolicySnapshotMapper.ensureInitialized().encodeMap<SendPolicySnapshot>(
      this as SendPolicySnapshot,
    );
  }

  SendPolicySnapshotCopyWith<SendPolicySnapshot, SendPolicySnapshot, SendPolicySnapshot>
  get copyWith =>
      _SendPolicySnapshotCopyWithImpl<SendPolicySnapshot, SendPolicySnapshot>(
        this as SendPolicySnapshot,
        $identity,
        $identity,
      );
  @override
  String toString() {
    return SendPolicySnapshotMapper.ensureInitialized().stringifyValue(
      this as SendPolicySnapshot,
    );
  }

  @override
  bool operator ==(Object other) {
    return SendPolicySnapshotMapper.ensureInitialized().equalsValue(
      this as SendPolicySnapshot,
      other,
    );
  }

  @override
  int get hashCode {
    return SendPolicySnapshotMapper.ensureInitialized().hashValue(
      this as SendPolicySnapshot,
    );
  }
}

extension SendPolicySnapshotValueCopy<$R, $Out>
    on ObjectCopyWith<$R, SendPolicySnapshot, $Out> {
  SendPolicySnapshotCopyWith<$R, SendPolicySnapshot, $Out> get $asSendPolicySnapshot =>
      $base.as((v, t, t2) => _SendPolicySnapshotCopyWithImpl<$R, $Out>(v, t, t2));
}

abstract class SendPolicySnapshotCopyWith<$R, $In extends SendPolicySnapshot, $Out>
    implements ClassCopyWith<$R, $In, $Out> {
  $R call({
    SendMode? sendMode,
    bool? skipConfirmation,
    bool? preferHttps,
    bool? fallbackToHttp,
  });
  SendPolicySnapshotCopyWith<$R2, $In, $Out2> $chain<$R2, $Out2>(
    Then<$Out2, $R2> t,
  );
}

class _SendPolicySnapshotCopyWithImpl<$R, $Out>
    extends ClassCopyWithBase<$R, SendPolicySnapshot, $Out>
    implements SendPolicySnapshotCopyWith<$R, SendPolicySnapshot, $Out> {
  _SendPolicySnapshotCopyWithImpl(super.value, super.then, super.then2);

  @override
  late final ClassMapperBase<SendPolicySnapshot> $mapper =
      SendPolicySnapshotMapper.ensureInitialized();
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
  SendPolicySnapshot $make(CopyWithData data) => SendPolicySnapshot(
    sendMode: data.get(#sendMode, or: $value.sendMode),
    skipConfirmation: data.get(#skipConfirmation, or: $value.skipConfirmation),
    preferHttps: data.get(#preferHttps, or: $value.preferHttps),
    fallbackToHttp: data.get(#fallbackToHttp, or: $value.fallbackToHttp),
  );

  @override
  SendPolicySnapshotCopyWith<$R2, SendPolicySnapshot, $Out2> $chain<$R2, $Out2>(
    Then<$Out2, $R2> t,
  ) => _SendPolicySnapshotCopyWithImpl<$R2, $Out2>($value, $cast, t);
}
