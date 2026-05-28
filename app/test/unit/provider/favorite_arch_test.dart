import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('Favorite layer architecture', () {
    final libDir = _findLibDir();
    final providerDir = p.join(libDir, 'provider');
    final dialogsDir = p.join(libDir, 'widget', 'dialogs');
    final networkDir = p.join(providerDir, 'network');

    const forbiddenDialogImports = [
      'favorite_policy.dart',
      'favorite_presenter.dart',
      'favorite_service.dart',
    ];

    const forbiddenNearbyImports = [
      'favorite_vm.dart',
    ];

    final dialogFiles = [
      p.join(dialogsDir, 'favorite_dialog.dart'),
      p.join(dialogsDir, 'favorite_edit_dialog.dart'),
    ];

    final nearbyFile = p.join(networkDir, 'nearby_devices_provider.dart');

    for (final dialogFile in dialogFiles) {
      final displayName = p.relative(dialogFile, from: libDir);
      test('$displayName must not import favorite_policy / favorite_presenter / favorite_service', () {
        final content = File(dialogFile).readAsStringSync();
        for (final forbidden in forbiddenDialogImports) {
          expect(
            containsForbiddenImport(content, forbidden),
            isFalse,
            reason: '$displayName must not import $forbidden. Dialogs should only depend on favorite_vm.dart.',
          );
        }
      });
    }

    test('nearby_devices_provider.dart must not import favorite_vm.dart', () {
      final displayName = p.relative(nearbyFile, from: libDir);
      final content = File(nearbyFile).readAsStringSync();
      for (final forbidden in forbiddenNearbyImports) {
        expect(
          containsForbiddenImport(content, forbidden),
          isFalse,
          reason: '$displayName must not import $forbidden. It should only depend on favorite_policy.dart.',
        );
      }
    });

    test('dialogs must only import favorite_vm.dart from the favorite layer', () {
      for (final dialogFile in dialogFiles) {
        final displayName = p.relative(dialogFile, from: libDir);
        final content = File(dialogFile).readAsStringSync();
        final lines = content.split('\n');
        for (final line in lines) {
          final trimmed = line.trim();
          if (trimmed.startsWith("import 'package:localsend_app/provider/favorite_")) {
            expect(
              trimmed.contains('favorite_vm.dart'),
              isTrue,
              reason: '$displayName imports a favorite_* file that is not favorite_vm.dart. Found: $line',
            );
          }
        }
      }
    });

    test('nearby_devices_provider.dart must not import any favorite layer file except favorite_policy.dart', () {
      final displayName = p.relative(nearbyFile, from: libDir);
      final content = File(nearbyFile).readAsStringSync();
      final lines = content.split('\n');
      for (final line in lines) {
        final trimmed = line.trim();
        if (trimmed.startsWith("import 'package:localsend_app/provider/favorite_")) {
          expect(
            trimmed.contains('favorite_policy.dart'),
            isTrue,
            reason: '$displayName imports a favorite_* file that is not favorite_policy.dart. Found: $line',
          );
        }
      }
    });

    test('favorite_vm.dart must import policy/presenter/service but not be imported by them', () {
      final vmFile = p.join(providerDir, 'favorite_vm.dart');
      final policyFile = p.join(providerDir, 'favorite_policy.dart');
      final presenterFile = p.join(providerDir, 'favorite_presenter.dart');
      final serviceFile = p.join(providerDir, 'favorite_service.dart');

      final vmContent = File(vmFile).readAsStringSync();
      expect(
        vmContent.contains("import 'package:localsend_app/provider/favorite_policy.dart'"),
        isTrue,
        reason: 'favorite_vm.dart should import favorite_policy.dart',
      );
      expect(
        vmContent.contains("import 'package:localsend_app/provider/favorite_presenter.dart'"),
        isTrue,
        reason: 'favorite_vm.dart should import favorite_presenter.dart',
      );
      expect(
        vmContent.contains("import 'package:localsend_app/provider/favorite_service.dart'"),
        isTrue,
        reason: 'favorite_vm.dart should import favorite_service.dart',
      );

      final policyContent = File(policyFile).readAsStringSync();
      expect(
        policyContent.contains("import 'package:localsend_app/provider/favorite_vm.dart'"),
        isFalse,
        reason: 'favorite_policy.dart must not import favorite_vm.dart (cyclic dependency)',
      );

      final presenterContent = File(presenterFile).readAsStringSync();
      expect(
        presenterContent.contains("import 'package:localsend_app/provider/favorite_vm.dart'"),
        isFalse,
        reason: 'favorite_presenter.dart must not import favorite_vm.dart (cyclic dependency)',
      );

      final serviceContent = File(serviceFile).readAsStringSync();
      expect(
        serviceContent.contains("import 'package:localsend_app/provider/favorite_vm.dart'"),
        isFalse,
        reason: 'favorite_service.dart must not import favorite_vm.dart (cyclic dependency)',
      );
    });
  });
}

String _findLibDir() {
  final scriptPath = Platform.script.toFilePath();
  final testDir = p.dirname(p.dirname(p.dirname(scriptPath)));
  final projectDir = p.dirname(testDir);
  final libDir = p.join(projectDir, 'lib');

  if (Directory(libDir).existsSync()) {
    return libDir;
  }

  final cwd = Directory.current.path;
  final cwdLib = p.join(cwd, 'lib');
  if (Directory(cwdLib).existsSync()) {
    return cwdLib;
  }

  throw StateError('Could not find lib directory. Script: $scriptPath, CWD: $cwd');
}

bool containsForbiddenImport(String content, String forbiddenFile) {
  final forbiddenPattern = "import 'package:localsend_app/provider/$forbiddenFile'";
  return content.contains(forbiddenPattern);
}
