import 'dart:async';
import 'dart:convert';

import 'package:detector_url/models/sensitivity_profile.dart';
import 'package:detector_url/services/preview_scan_service.dart';
import 'package:detector_url/widgets/chatbot_conversation_overlay.dart';
import 'package:detector_url/widgets/preview_scan_panels.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'extracts distinct links in order without picking up email addresses',
    () {
      final links = extractMessageLinks(
        'Revisa (https://cuenta.example/login), ayuda.example. '
        'Escribe a soporte@correo.example si hay problemas. '
        'https://cuenta.example/login HXXPS://otro.example/ruta',
      );
      expect(links.map((link) => link.toString()), [
        'https://cuenta.example/login',
        'https://ayuda.example',
        'https://otro.example/ruta',
      ]);
    },
  );

  test('preserves parentheses belonging to a URL path', () {
    expect(
      extractMessageLinks(
        'Consulta (https://ayuda.example/ruta(a)).',
      ).single.path,
      '/ruta(a)',
    );
  });

  test('validates QR URLs without converting other payloads into URLs', () {
    for (final payload in [
      'WIFI:S:guest;;',
      'javascript:alert(1)',
      'cualquier texto',
      'https://name:secret@cuenta.example',
      'https://cuenta.example:70000',
      'https://cuenta.example/x y',
    ]) {
      expect(parseWebLink(payload), isNull, reason: payload);
    }
    expect(
      parseWebLink('https://cuenta.example/path?q=1')?.host,
      'cuenta.example',
    );
  });

  testWidgets('sends each extracted link and renders partial results', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final sent = <Map<String, dynamic>>[];
    final chatReply = Completer<http.Response>();
    final client = MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      sent.add(body);
      if (request.url.path == '/chat') return chatReply.future;
      if (body['url'] == 'https://ayuda.example') {
        return http.Response('{}', 503);
      }
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'label': 'phishing',
            'probability': 0.95,
            'effective_threshold': 0.5,
            'scan_reference': 'a0b9cf99128644669aad3421766b862d',
            'explanation': {
              'shap': {
                'method': 'ExactBranchShapley',
                'supporting_phishing': [
                  {'display_name': 'Random Forest Top 25'},
                ],
                'feature_factors': [
                  {'display_name': 'Longitud del dominio', 'shap_value': 0.1},
                  {'display_name': 'Cantidad de puntos', 'shap_value': -0.1},
                ],
              },
            },
          }),
        ),
        200,
      );
    });

    await http.runWithClient(() async {
      await tester.pumpWidget(
        MaterialApp(
          home: ChatbotConversationOverlay(
            isDark: true,
            sensitivityProfile: SensitivityProfile.balanced,
            onSensitivityChanged: (_) async {},
            globalStorageEnabled: false,
            onGlobalStorageChanged: (_) async {},
            child: const Scaffold(
              body: SingleChildScrollView(child: MessageScanPanel()),
            ),
          ),
        ),
      );
      await tester.enterText(
        find.byType(TextField),
        'Urgente. Revisa cuenta.example y ayuda.example.',
      );
      await tester.pump();
      _expectCenteredActions(tester, 'Analizar enlaces');
      await tester.tap(find.text('Analizar enlaces'));
      await tester.pumpAndSettle();

      expect(find.text('2 enlaces detectados'), findsOneWidget);
      expect(find.text('Posible phishing'), findsOneWidget);
      expect(find.text('Análisis no disponible'), findsOneWidget);
      expect(find.text('• Longitud del dominio'), findsOneWidget);
      expect(find.text('• Cantidad de puntos'), findsNothing);
      expect(find.textContaining('Random Forest Top 25'), findsNothing);
      expect(find.text('95.0 %'), findsOneWidget);
      expect(find.text('El texto usa palabras de urgencia.'), findsOneWidget);
      expect(sent.map((body) => body['url']), [
        'https://cuenta.example',
        'https://ayuda.example',
      ]);
      expect(sent.every((body) => body['store_global'] == false), isTrue);
      expect(
        sent.every((body) => !jsonEncode(body).contains('Urgente')),
        isTrue,
      );
      final askAnita = find.text('Preguntar a Anita');
      await tester.ensureVisible(askAnita);
      await tester.tap(askAnita);
      await tester.pumpAndSettle();
      final composer = tester.widget<TextField>(
        find.widgetWithText(TextField, 'Tu pregunta'),
      );
      expect(
        composer.controller!.text,
        '¿Por qué el modelo dio este resultado?',
      );
      expect(sent, hasLength(2));
      expect(
        sent.every((body) => body['include_chat_context'] == true),
        isTrue,
      );
      await tester.tap(find.byTooltip('Enviar'));
      await tester.pump();
      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pumpAndSettle();
      await tester.tap(askAnita);
      await tester.pump(const Duration(milliseconds: 400));
      chatReply.complete(
        http.Response('{"answer":"Revisa el dominio antes de abrirlo."}', 200),
      );
      await tester.pumpAndSettle();
      expect(sent.last['scan_reference'], 'a0b9cf99128644669aad3421766b862d');
      expect(sent.last.containsKey('url'), isFalse);
      expect(find.text('Revisa el dominio antes de abrirlo.'), findsOneWidget);
      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Limpiar'));
      await tester.tap(find.text('Limpiar'));
      await tester.pumpAndSettle();
      expect(find.text('2 enlaces detectados'), findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '',
      );
    }, () => client);
  });

  testWidgets('shows QR destination before any request and supports retry', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final illustration = find.byKey(const ValueKey('qr-scan-illustration'));
    SharedPreferences.setMockInitialValues({});
    final camera = _TestScanner();
    final previous = MobileScannerPlatform.instance;
    MobileScannerPlatform.instance = camera;
    addTearDown(() async {
      MobileScannerPlatform.instance = previous;
      await camera.codes.close();
    });

    final sent = <String>[];
    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(body: SingleChildScrollView(child: QrScanPanel())),
          ),
        );
        expect(illustration, findsOneWidget);
        await tester.tap(find.text('Abrir cámara'));
        await tester.pumpAndSettle();
        expect(illustration, findsNothing);
        camera.codes.add(
          const BarcodeCapture(
            barcodes: [
              Barcode(
                format: BarcodeFormat.qrCode,
                rawValue: 'https://destino.example/path',
              ),
            ],
          ),
        );
        await tester.pumpAndSettle();

        expect(sent, isEmpty);
        expect(illustration, findsNothing);
        expect(find.text('destino.example'), findsOneWidget);
        expect(find.text('El enlace sigue cerrado.'), findsOneWidget);
        await tester.tap(find.text('Analizar destino'));
        await tester.pumpAndSettle();

        expect(find.text('Sin alerta del modelo'), findsOneWidget);
        expect(sent, ['https://destino.example/path']);
        _expectCenteredActions(tester, 'Escanear otro QR');
        await tester.ensureVisible(find.text('Limpiar'));
        await tester.tap(find.text('Limpiar'));
        await tester.pumpAndSettle();
        expect(find.text('destino.example'), findsNothing);
        expect(illustration, findsOneWidget);
        expect(find.text('Abrir cámara'), findsOneWidget);
      },
      () => MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['store_global'], false);
        sent.add(body['url'] as String);
        return http.Response('{"label":"no-phishing","probability":0.05}', 200);
      }),
    );
  });
}

void _expectCenteredActions(WidgetTester tester, String action) {
  final buttons = find.byWidgetPredicate(
    (widget) => widget is ButtonStyleButton,
  );
  final actionButton = find.ancestor(of: find.text(action), matching: buttons);
  final clearButton = find.ancestor(
    of: find.text('Limpiar'),
    matching: buttons,
  );
  final group = find.ancestor(of: clearButton, matching: find.byType(Wrap));

  final actionRect = tester.getRect(actionButton);
  final clearRect = tester.getRect(clearButton);
  expect(actionRect.center.dy, closeTo(clearRect.center.dy, 0.5));
  expect(
    (actionRect.left + clearRect.right) / 2,
    closeTo(tester.getCenter(group).dx, 0.5),
  );
}

class _TestScanner extends MobileScannerPlatform {
  final codes = StreamController<BarcodeCapture?>.broadcast();

  @override
  Stream<BarcodeCapture?> get barcodesStream => codes.stream;

  @override
  Stream<TorchState> get torchStateStream => const Stream.empty();

  @override
  Stream<double> get zoomScaleStateStream => const Stream.empty();

  @override
  Widget buildCameraView() => const SizedBox(width: 400, height: 700);

  @override
  Future<MobileScannerViewAttributes> start(StartOptions startOptions) async {
    return const MobileScannerViewAttributes(
      cameraDirection: CameraFacing.back,
      currentTorchMode: TorchState.off,
      size: Size(400, 700),
    );
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {}
}
