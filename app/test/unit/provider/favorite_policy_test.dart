import 'package:localsend_app/model/persistence/favorite_device.dart';
import 'package:localsend_app/provider/favorite_policy.dart';
import 'package:localsend_app/provider/favorite_presenter.dart';
import 'package:test/test.dart';

void main() {
  group('FavoritePresenter', () {
    test('displaySummary should show alias and ip', () {
      final device = _createDevice(alias: 'MyPhone', ip: '192.168.1.100');
      final presenter = FavoritePresenter(device);

      expect(presenter.displaySummary, 'MyPhone (192.168.1.100)');
    });

    test('displaySummary should handle special characters in alias', () {
      final device = _createDevice(alias: 'Phone#1', ip: '10.0.0.1');
      final presenter = FavoritePresenter(device);

      expect(presenter.displaySummary, 'Phone#1 (10.0.0.1)');
    });
  });

  group('FavoritePolicy.shouldMarkCustomAlias', () {
    test('returns true when existing already has customAlias', () {
      final existing = _createDevice(alias: 'A', customAlias: true);

      expect(FavoritePolicy.shouldMarkCustomAlias(existing, 'B'), isTrue);
      expect(FavoritePolicy.shouldMarkCustomAlias(existing, 'A'), isTrue);
    });

    test('returns true when newAlias differs from existing', () {
      final existing = _createDevice(alias: 'A', customAlias: false);

      expect(FavoritePolicy.shouldMarkCustomAlias(existing, 'B'), isTrue);
    });

    test('returns false when existing.customAlias is false and alias unchanged', () {
      final existing = _createDevice(alias: 'A', customAlias: false);

      expect(FavoritePolicy.shouldMarkCustomAlias(existing, 'A'), isFalse);
    });
  });

  group('FavoritePolicy.resolveAliasForNewDevice', () {
    test('returns user input when non-empty', () {
      expect(FavoritePolicy.resolveAliasForNewDevice('CustomName', 'DeviceAlias'), 'CustomName');
      expect(FavoritePolicy.resolveAliasForNewDevice('  CustomName  ', 'DeviceAlias'), 'CustomName');
    });

    test('returns device alias when user input is null', () {
      expect(FavoritePolicy.resolveAliasForNewDevice(null, 'DeviceAlias'), 'DeviceAlias');
    });

    test('returns device alias when user input is empty', () {
      expect(FavoritePolicy.resolveAliasForNewDevice('', 'DeviceAlias'), 'DeviceAlias');
      expect(FavoritePolicy.resolveAliasForNewDevice('   ', 'DeviceAlias'), 'DeviceAlias');
    });
  });

  group('FavoritePolicy.shouldAutoUpdateAlias', () {
    test('returns true when customAlias is false', () {
      final device = _createDevice(customAlias: false);
      expect(FavoritePolicy.shouldAutoUpdateAlias(device), isTrue);
    });

    test('returns false when customAlias is true', () {
      final device = _createDevice(customAlias: true);
      expect(FavoritePolicy.shouldAutoUpdateAlias(device), isFalse);
    });
  });
}

FavoriteDevice _createDevice({
  String id = '1',
  String fingerprint = 'fp123',
  String ip = '1.2.3.4',
  int port = 123,
  String alias = 'Device',
  bool customAlias = false,
}) {
  return FavoriteDevice(
    id: id,
    fingerprint: fingerprint,
    ip: ip,
    port: port,
    alias: alias,
    customAlias: customAlias,
  );
}
