import 'api_service.dart';

final _messageLink = RegExp(
  r'''(?:^|[\s<(['"“])((?:https?://|hxxps?://)[^\s<>"“”]+|(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z][a-z0-9-]{1,62}(?::\d{1,5})?(?:[/?#][^\s<>"“”]*)?)(?=$|[\s<>()\[\]{}'"“”.,;:!?])''',
  caseSensitive: false,
);
final _defangedScheme = RegExp(r'^hxxp(s?)://', caseSensitive: false);
final _trailingPunctuation = RegExp(r'''[.,;!?"'”\]>}]+$''');
final _whitespace = RegExp(r'\s');

Uri? parseWebLink(String value) {
  final input = value.trim();
  if (_whitespace.hasMatch(input)) return null;

  final uri = Uri.tryParse(input);
  if (uri == null ||
      !const {'http', 'https'}.contains(uri.scheme) ||
      !uri.hasAuthority ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.port < 1 ||
      uri.port > 65535) {
    return null;
  }
  return uri;
}

List<Uri> extractMessageLinks(String text) {
  final links = <Uri>{};
  for (final match in _messageLink.allMatches(text)) {
    var candidate = match.group(1)!.replaceFirst(_trailingPunctuation, '');
    final closing = RegExp(r'\)+$').firstMatch(candidate);
    if (closing != null) {
      final unmatched =
          ')'.allMatches(candidate).length - '('.allMatches(candidate).length;
      if (unmatched > 0) {
        candidate = candidate.substring(
          0,
          candidate.length - unmatched.clamp(0, closing[0]!.length),
        );
      }
    }
    candidate = candidate.replaceFirstMapped(
      _defangedScheme,
      (match) => 'http${match[1]!.toLowerCase()}://',
    );
    final link = parseWebLink(
      candidate.contains('://') ? candidate : 'https://$candidate',
    );
    if (link != null) links.add(link);
  }
  return links.toList();
}

class PreviewScanResult {
  const PreviewScanResult({
    required this.link,
    this.isPhishing,
    this.probability,
    this.threshold,
    this.scanReference,
    this.riskFactors = const [],
  });

  final Uri link;
  final bool? isPhishing;
  final double? probability;
  final double? threshold;
  final String? scanReference;
  final List<String> riskFactors;

  bool get failed => isPhishing == null;
}

Future<PreviewScanResult> scanPreviewLink(Uri link) async {
  try {
    final prediction = await predictPhishing(
      link.toString(),
      storeGlobal: false,
      includeChatContext: true,
    ).timeout(const Duration(seconds: 25));
    final label = prediction['label'];
    if (label == 'phishing' || label == 'no-phishing') {
      final explanation = prediction['explanation'];
      final shap = explanation is Map ? explanation['shap'] : null;
      final factors = shap is Map
          ? shap['feature_factors'] ?? shap['supporting_phishing']
          : null;
      final isHybrid = shap is Map && shap['method'] == 'ExactBranchShapley';
      return PreviewScanResult(
        link: link,
        isPhishing: label == 'phishing',
        probability: (prediction['probability'] as num?)?.toDouble(),
        threshold: (prediction['effective_threshold'] as num?)?.toDouble(),
        scanReference: prediction['scan_reference'] as String?,
        riskFactors:
            factors is List && (!isHybrid || shap['feature_factors'] is List)
            ? factors
                  .whereType<Map>()
                  .where((factor) {
                    final impact = factor['shap_value'];
                    return impact is! num || impact > 0;
                  })
                  .map(
                    (factor) => factor['display_name']?.toString().trim() ?? '',
                  )
                  .where((name) => name.isNotEmpty)
                  .toSet()
                  .take(2)
                  .toList()
            : const [],
      );
    }
  } on Exception {
    // The preview can still display results for the remaining links.
  }
  return PreviewScanResult(link: link);
}
