import 'dart:async';

import 'package:flutter/material.dart';

import '../screens/preview_qr_camera.dart';
import '../services/preview_scan_service.dart';
import '../services/risk_notification_service.dart';
import '../theme/app_design.dart';
import 'chatbot_conversation_overlay.dart';

class MessageScanPanel extends StatefulWidget {
  const MessageScanPanel({super.key});

  @override
  State<MessageScanPanel> createState() => _MessageScanPanelState();
}

class _MessageScanPanelState extends State<MessageScanPanel> {
  final _message = TextEditingController();
  static const _linkLimit = 10;
  List<PreviewScanResult> _results = [];
  String? _error;
  int _total = 0;
  int _scanVersion = 0;
  List<String> _messageSignals = [];

  bool get _running => _results.length < _total;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  void _clearResults() {
    _scanVersion++;
    setState(() {
      _error = null;
      _total = 0;
      _results = [];
      _messageSignals = [];
    });
  }

  void _clear() {
    _message.clear();
    FocusManager.instance.primaryFocus?.unfocus();
    _clearResults();
  }

  Future<void> _run() async {
    if (_running) return;
    final message = _message.text;
    final links = extractMessageLinks(message);
    final error = links.isEmpty
        ? 'No encontré enlaces web en el mensaje.'
        : links.length > _linkLimit
        ? 'Se encontraron ${links.length} enlaces. Divide el texto en partes de hasta $_linkLimit enlaces.'
        : null;
    if (error != null) {
      setState(() => _error = error);
      return;
    }

    final scanVersion = ++_scanVersion;
    FocusManager.instance.primaryFocus?.unfocus();
    final normalized = message.toLowerCase();
    final signals = [
      if (RegExp(
        r'\b(urgente|inmediatamente|último aviso|vence hoy)\b',
      ).hasMatch(normalized))
        'El texto usa palabras de urgencia.',
      if (RegExp(
        r'\b(contraseña|credenciales|clave|código de verificación)\b',
      ).hasMatch(normalized))
        'El texto menciona claves o códigos de acceso.',
    ];
    setState(() {
      _error = null;
      _total = links.length;
      _results = [];
      _messageSignals = signals;
    });

    for (final link in links) {
      final result = await scanPreviewLink(link);
      if (!mounted || scanVersion != _scanVersion) return;
      setState(() => _results.add(result));
    }
    unawaited(
      RiskNotificationService().notifyIfRiskDetected(
        _results.any((result) => result.isPhishing == true),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final flagged = _results
        .where((result) => result.isPhishing == true)
        .length;
    final failed = _results.where((result) => result.failed).length;
    final String summary;
    if (flagged == 0 && failed == _results.length) {
      summary =
          'No pude comprobar los enlaces. Verifica la solicitud por un canal oficial.';
    } else if (flagged > 0) {
      summary = flagged == 1
          ? 'El modelo marcó un enlace como sospechoso. Verifica la solicitud por un canal oficial.'
          : 'El modelo marcó $flagged enlaces como sospechosos. Verifica la solicitud por un canal oficial.';
    } else {
      summary =
          'El modelo no marcó como phishing los enlaces analizados. Si el mensaje te pide datos, verifica la solicitud por un canal oficial.';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _PanelTitle(
          icon: Icons.mark_chat_unread_outlined,
          title: 'Revisar mensaje',
          description:
              'Pega el texto de un SMS, correo o WhatsApp. Solo los enlaces extraídos se envían a la API.',
        ),
        const SizedBox(height: AppDesign.gapStandard),
        TextField(
          controller: _message,
          enabled: !_running,
          minLines: 4,
          maxLines: 7,
          maxLength: 12000,
          textCapitalization: TextCapitalization.none,
          decoration: InputDecoration(
            labelText: 'Mensaje',
            hintText: 'Pega aquí el mensaje que recibiste',
            alignLabelWithHint: true,
            errorText: _error,
            errorMaxLines: 4,
          ),
          onChanged: (_) => _clearResults(),
        ),
        const SizedBox(height: AppDesign.gapCompact),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppDesign.gapSmall,
          runSpacing: AppDesign.gapTiny,
          children: [
            FilledButton.icon(
              onPressed: _running || _message.text.trim().isEmpty ? null : _run,
              icon: const Icon(Icons.search_rounded),
              label: const Text('Analizar enlaces'),
            ),
            _ClearScanButton(
              onPressed: _message.text.isNotEmpty || _total > 0 ? _clear : null,
            ),
          ],
        ),
        if (_total > 0) ...[
          const SizedBox(height: AppDesign.gapSection),
          Text(
            _running
                ? 'Analizando ${_results.length} de $_total enlaces'
                : _total == 1
                ? '1 enlace detectado'
                : '$_total enlaces detectados',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (_running) ...[
            const SizedBox(height: AppDesign.gapSmall),
            LinearProgressIndicator(value: _results.length / _total),
          ],
          for (final result in _results) ...[
            const SizedBox(height: AppDesign.gapCompact),
            _LinkResultCard(link: result.link, result: result),
          ],
          if (!_running) ...[
            const SizedBox(height: AppDesign.gapStandard),
            _AnitaNote(
              lines: [
                ..._messageSignals,
                summary,
                if (failed > 0 && failed < _results.length)
                  failed == 1
                      ? 'Quedó un enlace sin comprobar.'
                      : 'Quedaron $failed enlaces sin comprobar.',
              ],
            ),
          ],
        ],
      ],
    );
  }
}

class QrScanPanel extends StatefulWidget {
  const QrScanPanel({super.key});

  @override
  State<QrScanPanel> createState() => _QrScanPanelState();
}

class _QrScanPanelState extends State<QrScanPanel> {
  Uri? _link;
  PreviewScanResult? _result;
  bool _scanning = false;
  bool _invalidCode = false;
  int _scanVersion = 0;

  void _clear() {
    _scanVersion++;
    setState(() {
      _link = null;
      _result = null;
      _scanning = false;
      _invalidCode = false;
    });
  }

  Future<void> _openCamera() async {
    final value = await Navigator.of(
      context,
    ).push<String>(MaterialPageRoute(builder: (_) => const PreviewQrCamera()));
    if (!mounted || value == null) return;
    final link = parseWebLink(value);
    setState(() {
      _link = link;
      _result = null;
      _invalidCode = link == null;
    });
  }

  Future<void> _analyze(Uri link) async {
    if (_scanning) return;
    final scanVersion = ++_scanVersion;
    setState(() => _scanning = true);
    final result = await scanPreviewLink(link);
    if (!mounted || scanVersion != _scanVersion) return;
    setState(() {
      _result = result;
      _scanning = false;
    });
    unawaited(
      RiskNotificationService().notifyIfRiskDetected(result.isPhishing == true),
    );
  }

  @override
  Widget build(BuildContext context) {
    final link = _link;
    final result = _result;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _PanelTitle(
          icon: Icons.qr_code_scanner_rounded,
          title: 'Escanear QR',
          description: 'Lee el código y revisa el destino antes de abrirlo.',
        ),
        const SizedBox(height: AppDesign.gapStandard),
        if (link == null && !_invalidCode) ...[
          const _QrScanIllustration(key: ValueKey('qr-scan-illustration')),
          const SizedBox(height: AppDesign.gapStandard),
        ],
        if (_invalidCode)
          Padding(
            padding: const EdgeInsets.only(bottom: AppDesign.gapCompact),
            child: Text(
              'El código no contiene un enlace HTTP o HTTPS válido.',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (link != null) ...[
          _LinkResultCard(link: link, result: result),
          const SizedBox(height: AppDesign.gapCompact),
          const Text('El enlace sigue cerrado.'),
          const SizedBox(height: AppDesign.gapSmall),
          if (result == null || result.failed)
            FilledButton.icon(
              onPressed: _scanning ? null : () => _analyze(link),
              icon: const Icon(Icons.shield_outlined),
              label: Text(_scanning ? 'Analizando…' : 'Analizar destino'),
            ),
          if (_scanning) const LinearProgressIndicator(),
          const SizedBox(height: AppDesign.gapCompact),
        ],
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppDesign.gapSmall,
          runSpacing: AppDesign.gapTiny,
          children: [
            OutlinedButton.icon(
              onPressed: _scanning ? null : _openCamera,
              icon: const Icon(Icons.qr_code_scanner_rounded),
              label: Text(link == null ? 'Abrir cámara' : 'Escanear otro QR'),
            ),
            if (link != null || _invalidCode)
              _ClearScanButton(onPressed: _clear),
          ],
        ),
      ],
    );
  }
}

class _QrScanIllustration extends StatefulWidget {
  const _QrScanIllustration({super.key});

  @override
  State<_QrScanIllustration> createState() => _QrScanIllustrationState();
}

class _QrScanIllustrationState extends State<_QrScanIllustration>
    with SingleTickerProviderStateMixin {
  late final _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2100),
    value: 0.5,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final visible = TickerMode.of(context);
    if (reduceMotion || !visible) {
      _sweep.stop();
      _sweep.value = 0.5;
    } else if (!_sweep.isAnimating) {
      _sweep.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.brightness == Brightness.dark
        ? const Color(0xFF00E5FF)
        : const Color(0xFF007C9E);

    return IgnorePointer(
      child: ExcludeSemantics(
        child: Center(
          child: SizedBox(
            width: 280,
            child: AspectRatio(
              aspectRatio: 2,
              child: RepaintBoundary(
                child: CustomPaint(painter: _QrScanPainter(accent, _sweep)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QrScanPainter extends CustomPainter {
  _QrScanPainter(this.color, this.sweep) : super(repaint: sweep);

  final Color color;
  final Animation<double> sweep;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 248, size.height / 124);
    const backdrop = Rect.fromLTWH(1, 1, 246, 122);
    const phone = Rect.fromLTWH(39, 12, 51, 100);
    const code = Rect.fromLTWH(139, 26, 72, 72);
    final paint = Paint()..strokeCap = StrokeCap.round;

    canvas.drawRRect(
      RRect.fromRectAndRadius(backdrop, const Radius.circular(20)),
      paint
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: 0.14),
            color.withValues(alpha: 0.025),
          ],
        ).createShader(backdrop),
    );
    paint.shader = null;

    final beam = Path()
      ..moveTo(phone.right, 56)
      ..lineTo(code.left, code.top)
      ..lineTo(code.left, code.bottom)
      ..lineTo(phone.right, 68)
      ..close();
    canvas.drawPath(beam, paint..color = color.withValues(alpha: 0.10));

    final device = RRect.fromRectAndRadius(phone, const Radius.circular(10));
    canvas.drawRRect(device, paint..color = color.withValues(alpha: 0.08));
    canvas.drawRRect(
      device,
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..color = color.withValues(alpha: 0.78),
    );
    canvas.drawLine(const Offset(60, 20), const Offset(69, 20), paint);
    canvas.drawLine(const Offset(58, 103), const Offset(71, 103), paint);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: phone.center, width: 28, height: 25),
        const Radius.circular(5),
      ),
      paint..color = color.withValues(alpha: 0.42),
    );
    canvas.drawCircle(phone.center, 3, paint..color = color);

    final corners = Path();
    for (final (corner, dx, dy) in [
      (code.topLeft, 1.0, 1.0),
      (code.topRight, -1.0, 1.0),
      (code.bottomLeft, 1.0, -1.0),
      (code.bottomRight, -1.0, -1.0),
    ]) {
      corners
        ..moveTo(corner.dx + 10 * dx, corner.dy)
        ..lineTo(corner.dx, corner.dy)
        ..lineTo(corner.dx, corner.dy + 10 * dy);
    }
    canvas.drawPath(corners, paint);

    // Sparse shapes suggest a QR without encoding a scannable symbol.
    paint.color = color.withValues(alpha: 0.65);
    for (final corner in const [
      Offset(150, 37),
      Offset(187, 37),
      Offset(150, 74),
    ]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          corner & const Size.square(13),
          const Radius.circular(2),
        ),
        paint,
      );
    }
    paint.style = PaintingStyle.fill;
    for (final block in const [
      Offset(173, 56),
      Offset(188, 62),
      Offset(173, 75),
      Offset(193, 80),
    ]) {
      canvas.drawRect(block & const Size.square(5), paint);
    }

    final scanY = code.top + 6 + (code.height - 12) * sweep.value;
    final scanLine = Rect.fromLTWH(code.left + 4, scanY - 1, code.width - 8, 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(scanLine, const Radius.circular(1)),
      paint
        ..color = color
        ..shader = LinearGradient(
          colors: [
            color.withValues(alpha: 0.1),
            color,
            color.withValues(alpha: 0.1),
          ],
        ).createShader(scanLine),
    );
  }

  @override
  bool shouldRepaint(covariant _QrScanPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.sweep != sweep;
}

class _PanelTitle extends StatelessWidget {
  const _PanelTitle({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          color: theme.colorScheme.primary,
          size: AppDesign.sectionIconSize,
        ),
        const SizedBox(width: AppDesign.gapCompact),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleLarge),
              const SizedBox(height: AppDesign.gapXSmall),
              Text(description, textAlign: TextAlign.justify),
            ],
          ),
        ),
      ],
    );
  }
}

class _ClearScanButton extends StatelessWidget {
  const _ClearScanButton({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.cleaning_services_outlined),
      label: const Text('Limpiar'),
    );
  }
}

class _LinkResultCard extends StatelessWidget {
  const _LinkResultCard({required this.link, required this.result});

  final Uri link;
  final PreviewScanResult? result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final askAnita = result?.isPhishing == null
        ? null
        : ChatbotConversationOverlay.linkQuestionAction(
            context,
            link,
            scanReference: result?.scanReference,
          );
    final (status, icon, accent) = switch (result?.isPhishing) {
      true => (
        'Posible phishing',
        Icons.warning_amber_rounded,
        isDark ? const Color(0xFFFF92A6) : const Color(0xFFB42347),
      ),
      false => (
        'Sin alerta del modelo',
        Icons.shield_outlined,
        isDark ? const Color(0xFF43D4A5) : const Color(0xFF08765D),
      ),
      null => (
        result == null ? 'Pendiente de análisis' : 'Análisis no disponible',
        result == null ? Icons.hourglass_empty_rounded : Icons.info_outline,
        isDark ? const Color(0xFF6FB6FF) : const Color(0xFF1565C0),
      ),
    };
    final probability = result?.probability;
    final threshold = result?.threshold;
    final factors = result?.riskFactors ?? const <String>[];
    final blue = isDark ? const Color(0xFF6FB6FF) : const Color(0xFF1565C0);

    return Card.outlined(
      margin: EdgeInsets.zero,
      color: isDark ? const Color(0xFF071423) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppDesign.radiusPanel),
        side: BorderSide(color: accent.withValues(alpha: 0.40)),
      ),
      child: Padding(
        padding: AppDesign.itemPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: AppDesign.gapSmall,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Icon(Icons.language_rounded, color: blue, size: 18),
                Text(
                  'Dominio de destino',
                  style: theme.textTheme.labelMedium?.copyWith(color: blue),
                ),
              ],
            ),
            const SizedBox(height: AppDesign.gapTiny),
            SelectableText(
              link.host,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            SelectableText(
              link.toString(),
              maxLines: 2,
              style: theme.textTheme.bodySmall?.copyWith(color: blue),
            ),
            const SizedBox(height: AppDesign.gapCompact),
            Container(
              padding: AppDesign.chipPadding,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.09),
                borderRadius: BorderRadius.circular(AppDesign.radiusCompact),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(icon, color: accent, size: 18),
                      const SizedBox(width: AppDesign.gapSmall),
                      Expanded(
                        child: Text(
                          status,
                          style: TextStyle(
                            color: accent,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (probability != null && probability.isFinite) ...[
                    const SizedBox(height: AppDesign.gapSmall),
                    Text(
                      '${(probability * 100).toStringAsFixed(1)} %',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: accent,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Text('Probabilidad estimada de phishing'),
                    if (threshold != null && threshold > 0 && threshold <= 1)
                      Text(
                        'Umbral aplicado: ${(threshold * 100).toStringAsFixed(1)} %',
                        style: theme.textTheme.bodySmall,
                      ),
                  ],
                ],
              ),
            ),
            if (factors.isNotEmpty) ...[
              const SizedBox(height: AppDesign.gapCompact),
              Text(
                'Señales que apuntaron a riesgo',
                style: theme.textTheme.labelMedium,
              ),
              const SizedBox(height: AppDesign.gapTiny),
              for (final factor in factors)
                Text('• $factor', style: theme.textTheme.bodySmall),
            ],
            if (askAnita != null) ...[
              const SizedBox(height: AppDesign.gapSmall),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: askAnita,
                  icon: const Icon(Icons.smart_toy_outlined),
                  label: const Text('Preguntar a Anita'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AnitaNote extends StatelessWidget {
  const _AnitaNote({required this.lines});
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card.outlined(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: AppDesign.itemPadding,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.smart_toy_rounded, color: theme.colorScheme.primary),
            const SizedBox(width: AppDesign.gapCompact),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Orientación de Anita',
                    style: theme.textTheme.titleMedium,
                  ),
                  for (final line in lines) ...[
                    const SizedBox(height: AppDesign.gapXSmall),
                    Text(line, style: theme.textTheme.bodyMedium),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
