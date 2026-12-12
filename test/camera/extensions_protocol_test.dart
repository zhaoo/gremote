import 'package:flutter_test/flutter_test.dart';
import 'package:gremote/camera/companion/extensions_protocol.dart';
import 'extensions_controller_test.dart' show extCaps, extSnapshot;

void main() {
  test('R28 fields require negotiated service and legal native values', () {
    final caps = extCaps(assistContractHash);
    for (final field in (caps['fields'] as List).cast<Map<String, dynamic>>()) {
      field['supported'] = true;
    }
    final parsed = ExtensionCapabilities.fromJson(caps);
    expect(parsed.accepts('dngFilter', 2), isFalse);
    expect(parsed.accepts('shootingAssist', 3), isTrue);
    expect(parsed.accepts('filmAdjustments', 8), isFalse);
    expect(parsed.accepts('filmAdjustments', 1 << 20), isFalse);
    expect(
        extensionWriteSupported(
            photoRecipeExtensionContractHash, 'dngFilter', 1),
        isFalse);
    expect(
        extensionWriteSupported(assistContractHash, 'filmTexture', 1), isTrue);
    for (int i = 0; i < 5; i++) {
      for (int v = -4; v <= 4; v++) {
        final a =
            const FilmAdjustments(0).withBalance(-14, 14).withSlider(i, v);
        expect(parsed.accepts('filmAdjustments', a.word), isTrue);
        expect((a.gm, a.ba, a.slider(i)), (-14, 14, v));
        expect(a.inherit().slider(i), v);
        expect(a.inherit().independent, isFalse);
        expect(a.withBalance(0, 0).independent, isTrue);
      }
    }
  });
  test('last pre-torn contract preserves all vignette settings', () {
    final caps = extCaps()..['contractHash'] = vignetteExtensionContractHash;
    caps['fields'] = (caps['fields'] as List)
        .where((f) => f['key'] != 'tornSession')
        .toList();
    expect(ExtensionCapabilities.fromJson(caps).contractHash,
        vignetteExtensionContractHash);
    expect(
        extensionValueSupported(
            vignetteExtensionContractHash, 'vignetteStrength', 3),
        isTrue);
    final state = extSnapshot()
      ..['contractHash'] = vignetteExtensionContractHash
      ..['supported'] = ['vignetteEnabled', 'vignetteStrength']
      ..['values'] = {'vignetteEnabled': 1, 'vignetteStrength': 3};
    expect(ExtensionSnapshot.fromJson(state).values['vignetteStrength'], 3);
    state['supported'] = ['tornSession'];
    state['values'] = {'tornSession': 1};
    expect(() => ExtensionSnapshot.fromJson(state), throwsFormatException);
  });
  test(
      'torn session reads native stages but only accepts start and cancel writes',
      () {
    expect(extensionFields['tornSession'], isNotNull);
    final caps = extCaps();
    for (final field in caps['fields'] as List) {
      if (field['key'] == 'tornSession') field['supported'] = true;
    }
    final parsed = ExtensionCapabilities.fromJson(caps);
    for (var stage = 0; stage <= 4; stage++) {
      final state = extSnapshot()
        ..['supported'] = ['tornSession']
        ..['values'] = {'tornSession': stage};
      expect(ExtensionSnapshot.fromJson(state).values['tornSession'], stage);
      expect(parsed.accepts('tornSession', stage), stage <= 1);
    }
    for (final hash in supportedExtensionContractHashes.where((h) =>
        h != extensionContractHash &&
        h != whiteBalanceExtensionContractHash &&
        h != photoRecipeExtensionContractHash &&
        h != assistContractHash)) {
      expect(extensionValueSupported(hash, 'tornSession', 1), isFalse);
    }
  });
  test('photo recipe contract carries white balance and per-film texture', () {
    final caps = extCaps(photoRecipeExtensionContractHash);
    for (final field in (caps['fields'] as List).cast<Map<String, dynamic>>()) {
      if (whiteBalanceExtensionKeys.contains(field['key']) ||
          field['key'] == 'filmTexture') field['supported'] = true;
    }
    final parsed = ExtensionCapabilities.fromJson(caps);
    expect(parsed.accepts('filmTexture', 420), isTrue);
    expect(parsed.accepts('wbKelvin', 5800), isTrue);
    expect(ExtensionCapabilities.fromJson(extCaps()).supported,
        isNot(contains('filmTexture')));
  });
  test('previous camera contract remains readable and cannot write vignette',
      () {
    final caps = extCaps()..['contractHash'] = previousExtensionContractHash;
    caps['fields'] = (caps['fields'] as List)
        .where((f) =>
            f['key'] != 'tornSession' &&
            !(f['key'] as String).startsWith('vignette'))
        .toList();
    expect(ExtensionCapabilities.fromJson(caps).supported, contains('hdf'));
    expect(
        extensionValueSupported(
            previousExtensionContractHash, 'vignetteEnabled', 1),
        isFalse);
    expect(
        extensionValueSupported(extensionContractHash, 'vignetteStrength', 0),
        isFalse);
    expect(
        extensionValueSupported(extensionContractHash, 'vignetteStrength', 3),
        isTrue);
  });
  test('legacy extensions remain readable without exposing imprint', () {
    final caps = extCaps()..['contractHash'] = legacyExtensionContractHash;
    for (final field in caps['fields'] as List) {
      if (field['key'] == 'leakPosition') field['max'] = 2;
    }
    caps['fields'] = (caps['fields'] as List)
        .where((field) =>
            field['key'] != 'tornSession' &&
            field['key'] != 'imprint' &&
            !(field['key'] as String).startsWith('vignette'))
        .toList();
    final legacy = ExtensionCapabilities.fromJson(caps);
    expect(legacy.supported, contains('hdf'));
    expect(legacy.supported, isNot(contains('imprint')));
    final state = extSnapshot()..['contractHash'] = legacyExtensionContractHash;
    expect(ExtensionSnapshot.fromJson(state).values['hdf'], 0);
    state['supported'] = ['imprint'];
    state['values'] = {'imprint': 1};
    expect(() => ExtensionSnapshot.fromJson(state), throwsFormatException);
  });

  test('imprint exposes seven named styles and rejects out of range values',
      () {
    final field = extensionFields['imprint'];
    expect(field, isNotNull);
    expect(field!.label, '胶卷印花');
    expect(field.accepts(7), isTrue);
    expect(field.accepts(8), isFalse);
    expect(field.choices![0], '关闭');
    expect(field.choices![7], '宝可梦');
  });

  test('extension fields preserve raw aspect IDs and explicit ranges', () {
    expect(extensionFields['aspect']!.choices![6], 'Half 3:4');
    expect(extensionFields['aspect']!.choices![3], '1:1');
    expect(extensionFields['focalA']!.accepts(27), isFalse);
    expect(extensionFields['focalA']!.accepts(50), isTrue);
    expect(extensionFields['hdf']!.accepts(4), isFalse);
  });
  test('invalid values and unknown extension keys fail closed', () {
    final snapshot = {
      'schema': extensionSchema,
      'contractHash': extensionContractHash,
      'instanceId': '01' * 16,
      'buildId': '02' * 32,
      'bootId': '03' * 16,
      'revision': '04' * 32,
      'busy': false,
      'supported': ['hdf'],
      'values': {'hdf': 8}
    };
    expect(() => ExtensionSnapshot.fromJson(snapshot), throwsFormatException);
    snapshot['values'] = {'hdf': 1, 'unknown': 1};
    expect(() => ExtensionSnapshot.fromJson(snapshot), throwsFormatException);
  });
}
