import 'dart:async';
import 'dart:convert';

import 'package:nsd/nsd.dart' as nsd;

const linkShieldServiceType = '_linkshield._tcp';

Future<Uri?> discoverLinkShield({
  required bool Function(String address) acceptsHost,
  bool requireDirect = false,
  required Future<bool> Function(Uri address) verify,
}) async {
  final discovery = await nsd.startDiscovery(
    linkShieldServiceType,
    ipLookupType: nsd.IpLookupType.v4,
  );
  final found = Completer<Uri?>();
  final checked = <Uri>{};

  Future<void> verifyCandidate(Uri candidate) async {
    if (await verify(candidate) && !found.isCompleted) {
      found.complete(candidate);
    }
  }

  void search() {
    if (found.isCompleted) return;
    for (final service in discovery.services) {
      final port = service.port;
      if (port == null || port < 1 || port > 65535) continue;
      final transport = service.txt?['transport'];
      if (requireDirect &&
          (transport == null ||
              ascii.decode(transport, allowInvalid: true) != 'direct')) {
        continue;
      }
      final advertisedAddress = requireDirect ? null : service.txt?['address'];
      final hosts = <String>[
        if (advertisedAddress != null)
          ascii.decode(advertisedAddress, allowInvalid: true),
        if (service.addresses case final addresses?)
          for (final address in addresses) address.address,
      ];
      for (final host in hosts.where(acceptsHost)) {
        final candidate = Uri(scheme: 'https', host: host, port: port);
        if (checked.length < 6 && checked.add(candidate)) {
          unawaited(verifyCandidate(candidate));
        }
      }
    }
  }

  discovery.addListener(search);
  try {
    search();
    return await found.future.timeout(
      const Duration(seconds: 5),
      onTimeout: () => null,
    );
  } finally {
    discovery.removeListener(search);
    await nsd.stopDiscovery(discovery);
  }
}
