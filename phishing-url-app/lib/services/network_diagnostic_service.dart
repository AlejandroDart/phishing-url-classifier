import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_http.dart';

class NetworkDiagnosticResult {
  final bool isOnline;
  final String statusText;
  final String host;
  final String port;
  final String scheme;
  final String endpoint;
  final int? latencyMs;
  final String message;

  const NetworkDiagnosticResult({
    required this.isOnline,
    required this.statusText,
    required this.host,
    required this.port,
    required this.scheme,
    required this.endpoint,
    required this.message,
    this.latencyMs,
  });

  factory NetworkDiagnosticResult.disconnected(String message) =>
      NetworkDiagnosticResult(
        isOnline: false,
        statusText: 'OFFLINE',
        host: '-',
        port: '-',
        scheme: '-',
        endpoint: '-',
        message: message,
      );
}

class NetworkDiagnosticService {
  const NetworkDiagnosticService();

  Future<NetworkDiagnosticResult> testConnection({
    required String baseAddress,
    required String apiKey,
    bool verifyCatalog = false,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final endpoint = verifyCatalog ? '/models' : '/stats/count';
    final baseUri = Uri.parse(baseAddress);
    final stopwatch = Stopwatch()..start();
    final client = createApiClient(endpoint: baseUri);

    try {
      final uri = apiRequestUri(
        baseUri,
      ).replace(path: '${baseUri.path}$endpoint');
      final request = http.Request('GET', uri)
        ..followRedirects = false
        ..headers['X-API-KEY'] = apiKey;

      final response = await client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(timeout);

      stopwatch.stop();

      if (response.statusCode == 200 &&
          (!verifyCatalog || _isModelCatalog(response.body))) {
        return NetworkDiagnosticResult(
          isOnline: true,
          statusText: 'READY',
          host: baseUri.host,
          port: baseUri.hasPort
              ? baseUri.port.toString()
              : (baseUri.scheme == 'https' ? '443' : '80'),
          scheme: baseUri.scheme.toUpperCase(),
          endpoint: endpoint,
          latencyMs: stopwatch.elapsedMilliseconds,
          message: 'Conexión exitosa',
        );
      }

      var serverMessage = 'Servidor respondió ${response.statusCode}';
      if (verifyCatalog) {
        if (response.statusCode == 401 || response.statusCode == 403) {
          serverMessage = 'La API no aceptó la clave de esta app.';
        } else if (response.statusCode == 200) {
          serverMessage = 'La dirección no devolvió un catálogo de LinkShield.';
        }
      } else {
        try {
          serverMessage = jsonDecode(response.body).toString();
        } on FormatException {
          // Conserva el código HTTP cuando la respuesta no es JSON.
        }
      }

      return NetworkDiagnosticResult(
        isOnline: false,
        statusText: 'ERROR',
        host: baseUri.host,
        port: baseUri.hasPort
            ? baseUri.port.toString()
            : (baseUri.scheme == 'https' ? '443' : '80'),
        scheme: baseUri.scheme.toUpperCase(),
        endpoint: endpoint,
        message: serverMessage,
      );
    } on TimeoutException {
      stopwatch.stop();
      return NetworkDiagnosticResult(
        isOnline: false,
        statusText: 'TIMEOUT',
        host: baseUri.host,
        port: baseUri.hasPort
            ? baseUri.port.toString()
            : (baseUri.scheme == 'https' ? '443' : '80'),
        scheme: baseUri.scheme.toUpperCase(),
        endpoint: endpoint,
        message: 'Tiempo agotado',
      );
    } catch (e) {
      stopwatch.stop();
      return NetworkDiagnosticResult(
        isOnline: false,
        statusText: 'OFFLINE',
        host: baseUri.host,
        port: baseUri.hasPort
            ? baseUri.port.toString()
            : (baseUri.scheme == 'https' ? '443' : '80'),
        scheme: baseUri.scheme.toUpperCase(),
        endpoint: endpoint,
        message: 'Error de conexión',
      );
    } finally {
      client.close();
    }
  }

  bool _isModelCatalog(String body) {
    try {
      final data = jsonDecode(body);
      if (data is! Map<String, dynamic>) return false;
      final models = data['models'];
      final defaultId = data['default_model_id'];
      return defaultId is String &&
          models is List &&
          models.any((model) => model is Map && model['id'] == defaultId);
    } on FormatException {
      return false;
    }
  }
}
