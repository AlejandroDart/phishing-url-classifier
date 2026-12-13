import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import 'api_server_identity.dart';

InternetAddress? _directIp(Uri endpoint) {
  if (!useDirectServer || endpoint.scheme != 'https') return null;
  return InternetAddress.tryParse(endpoint.host);
}

Uri apiRequestUri(Uri endpoint) => _directIp(endpoint) == null
    ? endpoint
    : endpoint.replace(host: apiServerName);

http.Client createApiClient({required Uri endpoint}) {
  if (apiLabCertificate.isEmpty) return http.Client();

  final context = SecurityContext(withTrustedRoots: false)
    ..setTrustedCertificatesBytes(base64Decode(apiLabCertificate));
  final client = HttpClient(context: context)
    ..connectionTimeout = const Duration(seconds: 5);

  if (useDirectServer) client.findProxy = (_) => 'DIRECT';
  final address = _directIp(endpoint);
  if (address != null) {
    // The connection uses the discovered or entered IP. TLS still validates
    // the name issued to Ubuntu so a DHCP change does not change its identity.
    client.connectionFactory = (uri, proxyHost, proxyPort) async {
      if (uri.host != apiServerName ||
          uri.port != endpoint.port ||
          proxyHost != null ||
          proxyPort != null) {
        throw const SocketException(
          'Destino no autorizado para esta conexión.',
        );
      }
      final connection = await Socket.startConnect(address, endpoint.port);
      Socket? rawSocket;
      final secured = connection.socket.then((socket) {
        rawSocket = socket;
        return SecureSocket.secure(
          socket,
          host: apiServerName,
          context: context,
        );
      });
      return ConnectionTask.fromSocket(secured, () {
        rawSocket?.destroy();
        connection.cancel();
      });
    };
  }
  return IOClient(client);
}
