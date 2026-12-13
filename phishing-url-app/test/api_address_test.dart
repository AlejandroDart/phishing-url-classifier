import 'package:detector_url/services/api_service.dart';
import 'package:detector_url/services/preferences_service.dart';
import 'package:detector_url/widgets/api_address_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await ApiConfig.loadLocalAddress();
  });

  test('accepts an IP with or without a port or protocol', () {
    expect(
      ApiConfig.parseLocalAddress('192.168.100.102').toString(),
      'http://192.168.100.102:5058',
    );
    expect(
      ApiConfig.parseLocalAddress(' http://10.0.0.8:8080/ ').toString(),
      'http://10.0.0.8:8080',
    );
    expect(ApiConfig.parseLocalAddress('10.0.0.8:80').port, 80);
  });

  test('rejects nonlocal addresses, credentials, paths and invalid ports', () {
    for (final value in [
      'https://example.com',
      'http://192.168.1.2@1.1.1.1',
      'http://user@192.168.1.2',
      'http://192.168.1.2/models',
      '192.168.1.300',
      '010.0.0.8',
      '172.32.0.1',
      '192.168.1.2:65536',
      '192.168.1.2:0',
    ]) {
      expect(
        () => ApiConfig.parseLocalAddress(value),
        throwsFormatException,
        reason: value,
      );
    }
  });

  test(
    'loads the saved address and ignores invalid persisted values',
    () async {
      const saved = 'http://192.168.1.20:5058';
      await ApiConfig.saveLocalAddress(Uri.parse(saved));
      expect(ApiConfig.baseUrl, saved);
      expect(await PreferencesService().getLocalApiAddress(), saved);
      await ApiConfig.loadLocalAddress();
      expect(ApiConfig.baseUrl, saved);

      await PreferencesService().setLocalApiAddress('https://example.com');
      await ApiConfig.loadLocalAddress();
      expect(ApiConfig.baseUrl, isNot('https://example.com'));
      expect(ApiConfig.baseUrl, isNot(saved));
    },
  );

  test('switches an existing manual connection back to automatic', () async {
    final manual = Uri.parse('https://192.168.1.20:8443');
    await ApiConfig.saveLocalAddress(manual);
    expect(ApiConfig.isAutomatic, isFalse);
    expect(ApiConfig.baseUrl, manual.toString());
    await ApiConfig.enableAutomatic();
    expect(ApiConfig.isAutomatic, isTrue);
    expect(await PreferencesService().getLocalApiAddress(), isNull);
  });

  testWidgets('shows an error on an invalid address without saving it', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final previousAddress = ApiConfig.baseUrl;
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ApiAddressDialog())),
    );
    await tester.tap(find.text('Manual'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'https://example.com');
    await tester.tap(find.text('Probar y guardar'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Ingresa una IP de la red local'),
      findsOneWidget,
    );
    expect(ApiConfig.baseUrl, previousAddress);
    expect(tester.takeException(), isNull);
  });
}
