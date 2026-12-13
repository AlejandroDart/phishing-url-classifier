Future<Uri?> discoverLinkShield({
  required bool Function(String address) acceptsHost,
  bool requireDirect = false,
  required Future<bool> Function(Uri address) verify,
}) async => null;
