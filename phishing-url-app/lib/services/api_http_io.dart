import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

http.Client createApiClient() {
  const certificate = String.fromEnvironment('LINKSHIELD_CA_BASE64');
  if (certificate.isEmpty) return http.Client();

  final context = SecurityContext(withTrustedRoots: false)
    ..setTrustedCertificatesBytes(base64Decode(certificate));
  return IOClient(
    HttpClient(context: context)
      ..connectionTimeout = const Duration(seconds: 5),
  );
}
