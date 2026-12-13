import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'api_discovery.dart';
import 'api_http.dart';
import 'api_server_identity.dart';
import 'network_diagnostic_service.dart';
import 'preferences_service.dart';

class ApiConfig {
  static const _configuredBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: kReleaseMode ? '' : 'http://127.0.0.1:5000',
  );
  static const apiKey = String.fromEnvironment('API_KEY');
  static const _hasLabCertificate = apiLabCertificate != '';
  static const _preferenceScope = useDirectServer ? apiServerName : '';
  static const canConfigureLocalAddress = !kIsWeb;
  static const requiresHttps = kReleaseMode || _hasLabCertificate;

  static final _preferences = PreferencesService();
  static Uri? _manualAddress;
  static Uri? _automaticAddress;
  static Future<NetworkDiagnosticResult?>? _search;
  static int _revision = 0;

  static bool get isAutomatic => _manualAddress == null;
  static String? get manualAddress => _manualAddress?.toString();
  static String get baseUrl =>
      _manualAddress?.toString() ??
      _automaticAddress?.toString() ??
      (_hasLabCertificate && !kIsWeb ? '' : _configuredBaseUrl);

  static Future<void> loadLocalAddress() async {
    if (!canConfigureLocalAddress) return;
    final saved = await _preferences.getLocalApiAddress(
      scope: _preferenceScope,
    );
    try {
      _manualAddress = saved == null ? null : parseLocalAddress(saved);
    } on FormatException {
      _manualAddress = null;
    }
    _automaticAddress = null;
    _search = null;
    _revision++;
  }

  static Future<http.Response> get(Uri url, {Map<String, String>? headers}) =>
      _send(url, (client, target) => client.get(target, headers: headers));

  static Future<http.Response> post(
    Uri url, {
    Map<String, String>? headers,
    Object? body,
  }) => _send(
    url,
    (client, target) => client.post(target, headers: headers, body: body),
  );

  static Future<http.Response> _send(
    Uri endpoint,
    Future<http.Response> Function(http.Client, Uri) run,
  ) async {
    final client = _ApiClient(createApiClient(endpoint: endpoint), endpoint);
    try {
      return await run(client, apiRequestUri(endpoint));
    } finally {
      client.close();
    }
  }

  static Future<String> resolveBaseUrl() async {
    if (canConfigureLocalAddress &&
        isAutomatic &&
        (_search != null ||
            (_automaticAddress == null && _hasLabCertificate))) {
      await reconnect();
    }
    final address = baseUrl;
    if (address.isEmpty) {
      throw StateError(
        'Inicia LinkShield Ubuntu y busca el servidor en Configuración.',
      );
    }
    if (!kIsWeb && requiresHttps && Uri.tryParse(address)?.scheme != 'https') {
      throw StateError('La conexión con el servidor requiere HTTPS.');
    }
    return address;
  }

  static Future<NetworkDiagnosticResult?> enableAutomatic() async {
    await _preferences.clearLocalApiAddress(scope: _preferenceScope);
    _manualAddress = null;
    return reconnect();
  }

  static Future<NetworkDiagnosticResult?> reconnect() async {
    if (!canConfigureLocalAddress || !isAutomatic || !_hasLabCertificate) {
      return null;
    }
    final pending = _search;
    if (pending != null) return pending;
    final revision = _revision;
    final search = _findServer(revision);
    _search = search;
    try {
      return await search;
    } finally {
      if (identical(_search, search)) _search = null;
    }
  }

  static Future<NetworkDiagnosticResult?> _findServer(int revision) async {
    final results = <Uri, NetworkDiagnosticResult>{};
    Future<bool> verify(Uri address) async {
      final result = await testAddress(
        address,
        timeout: const Duration(seconds: 2),
      );
      if (result.isOnline) results[address] = result;
      return result.isOnline;
    }

    final loopback = Uri.parse('https://127.0.0.1:8443');
    Uri? selected;
    try {
      final previous = _automaticAddress;
      if (!useDirectServer && await verify(loopback)) {
        selected = loopback;
      } else if (previous != null &&
          previous != loopback &&
          await verify(previous)) {
        selected = previous;
      } else {
        selected = await discoverLinkShield(
          acceptsHost: (host) => _isPrivateIPv4(host, includeLoopback: false),
          requireDirect: useDirectServer,
          verify: verify,
        );
      }
    } catch (error) {
      debugPrint(
        'LinkShield: descubrimiento no disponible (${error.runtimeType})',
      );
    }
    if (revision == _revision && isAutomatic) _automaticAddress = selected;
    return results[selected];
  }

  static Future<NetworkDiagnosticResult> testAddress(
    Uri address, {
    Duration timeout = const Duration(seconds: 5),
  }) => const NetworkDiagnosticService().testConnection(
    baseAddress: address.toString(),
    apiKey: apiKey,
    verifyCatalog: true,
    timeout: timeout,
  );

  static Future<NetworkDiagnosticResult> diagnose() async {
    String address;
    try {
      address = await resolveBaseUrl();
    } on StateError catch (error) {
      return NetworkDiagnosticResult.disconnected(error.message);
    }
    return const NetworkDiagnosticService().testConnection(
      baseAddress: address,
      apiKey: apiKey,
    );
  }

  static Uri parseLocalAddress(String value) {
    final input = value.trim();
    final hasScheme = input.contains('://');
    const defaultScheme = requiresHttps ? 'https' : 'http';
    final uri = Uri.tryParse(hasScheme ? input : '$defaultScheme://$input');
    final localName =
        uri != null &&
        RegExp(r'^[a-z0-9](?:[a-z0-9-]*[a-z0-9])?\.local$').hasMatch(uri.host);
    if (uri == null ||
        (!(uri.scheme == 'https' ||
            (uri.scheme == 'http' && !requiresHttps))) ||
        uri.userInfo.isNotEmpty ||
        input.contains('@') ||
        RegExp(r'\s').hasMatch(input) ||
        (uri.path.isNotEmpty && uri.path != '/') ||
        uri.hasQuery ||
        uri.hasFragment ||
        !((!useDirectServer &&
                (uri.host == 'localhost' || uri.host == '::1')) ||
            (localName && (!useDirectServer || uri.host == apiServerName)) ||
            _isPrivateIPv4(uri.host, includeLoopback: !useDirectServer))) {
      throw const FormatException(
        'Ingresa una IP de la red local o un nombre .local. Ejemplo: https://192.168.1.20:8443.',
      );
    }
    final includesPort = RegExp(r':\d+/?$').hasMatch(input);
    final port = includesPort || (hasScheme && !useDirectServer)
        ? uri.port
        : (requiresHttps ? 8443 : 5058);
    if (port < 1 || port > 65535) {
      throw const FormatException('El puerto debe estar entre 1 y 65535.');
    }
    return Uri(scheme: uri.scheme, host: uri.host, port: port);
  }

  static bool _isPrivateIPv4(String host, {bool includeLoopback = true}) {
    if (!RegExp(r'^([0-9]{1,3}\.){3}[0-9]{1,3}$').hasMatch(host)) {
      return false;
    }
    final octets = host.split('.');
    if (octets.any((part) => part.length > 1 && part.startsWith('0'))) {
      return false;
    }
    final parts = octets.map(int.parse).toList();
    if (parts.any((part) => part > 255)) return false;
    return parts[0] == 10 ||
        (includeLoopback && parts[0] == 127) ||
        (parts[0] == 172 && parts[1] >= 16 && parts[1] <= 31) ||
        (parts[0] == 192 && parts[1] == 168);
  }

  static Future<void> saveLocalAddress(Uri address) async {
    if (!canConfigureLocalAddress) {
      throw StateError('La aplicación web usa el servidor que la aloja.');
    }
    final normalized = parseLocalAddress(address.toString());
    await _preferences.setLocalApiAddress(
      normalized.toString(),
      scope: _preferenceScope,
    );
    _revision++;
    _manualAddress = normalized;
  }
}

class _ApiClient extends http.BaseClient {
  _ApiClient(this._client, this._endpoint);
  final http.Client _client;
  final Uri _endpoint;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    request.followRedirects = false;
    try {
      return await _client.send(request);
    } on Exception {
      final automaticAddress = ApiConfig._automaticAddress;
      if (automaticAddress != null &&
          ApiConfig.isAutomatic &&
          _endpoint.origin == automaticAddress.origin) {
        ApiConfig._automaticAddress = null;
        unawaited(ApiConfig.reconnect());
      }
      rethrow;
    }
  }

  @override
  void close() => _client.close();
}
