import 'package:flutter/material.dart';

import '../services/api_service.dart';
import '../services/network_diagnostic_service.dart';
import '../theme/app_design.dart';

class ApiAddressDialog extends StatefulWidget {
  const ApiAddressDialog({super.key});

  @override
  State<ApiAddressDialog> createState() => _ApiAddressDialogState();
}

class _ApiAddressDialogState extends State<ApiAddressDialog> {
  final _formKey = GlobalKey<FormState>();
  final _address = TextEditingController(text: ApiConfig.baseUrl);
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  String? _validateAddress(String? value) {
    try {
      ApiConfig.parseLocalAddress(value ?? '');
      return null;
    } on FormatException catch (error) {
      return error.message;
    }
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;

    final address = ApiConfig.parseLocalAddress(_address.text);
    setState(() {
      _saving = true;
      _error = null;
    });

    final result = await const NetworkDiagnosticService().testConnection(
      candidate: address,
    );
    if (!mounted) return;
    if (!result.isOnline) {
      setState(() {
        _saving = false;
        _error =
            '${result.message}. Revisa la dirección y que el servidor esté activo.';
      });
      return;
    }

    try {
      await ApiConfig.saveLocalAddress(address);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'No se pudo guardar la dirección. Vuelve a intentarlo.';
      });
      return;
    }
    if (mounted) Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = isDark ? const Color(0xFF00E5FF) : const Color(0xFF1565C0);
    final panel = isDark ? const Color(0xFF071423) : Colors.white;
    final subtleText = isDark
        ? const Color(0xFF9CC4E8)
        : const Color(0xFF376D9A);

    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        scrollable: true,
        backgroundColor: panel,
        surfaceTintColor: Colors.transparent,
        constraints: const BoxConstraints(maxWidth: 420),
        insetPadding: const EdgeInsets.all(AppDesign.gapStandard),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppDesign.radiusDialog),
          side: BorderSide(color: accent.withValues(alpha: 0.48)),
        ),
        titlePadding: AppDesign.cardHeaderPadding,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppDesign.gapMedium,
        ),
        actionsPadding: AppDesign.cardPadding,
        title: Row(
          children: [
            Container(
              width: AppDesign.cardHeaderIconSize,
              height: AppDesign.cardHeaderIconSize,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(AppDesign.radiusItem),
                border: Border.all(color: accent.withValues(alpha: 0.24)),
              ),
              child: Icon(Icons.dns_rounded, color: accent),
            ),
            const SizedBox(width: AppDesign.gapCompact),
            const Expanded(
              child: Text(
                'Configurar IP de la API',
                style: TextStyle(
                  fontSize: AppDesign.fontHeading,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        content: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Ingresa la dirección que aparece al iniciar LinkShield en tu Mac.',
                textAlign: TextAlign.justify,
                style: TextStyle(
                  color: subtleText,
                  fontSize: AppDesign.fontBody,
                  height: AppDesign.bodyLineHeight,
                ),
              ),
              const SizedBox(height: AppDesign.gapStandard),
              TextFormField(
                controller: _address,
                enabled: !_saving,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.done,
                autocorrect: false,
                enableSuggestions: false,
                validator: _validateAddress,
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                onFieldSubmitted: (_) => _save(),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: accent.withValues(alpha: 0.06),
                  prefixIcon: Icon(Icons.lan_outlined, color: accent),
                  labelText: 'Dirección de la API',
                  hintText: '192.168.1.20:5058',
                  labelStyle: TextStyle(color: subtleText),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppDesign.gapCompact,
                    vertical: AppDesign.gapStandard,
                  ),
                  errorMaxLines: 3,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: AppDesign.gapCompact),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: subtleText),
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: isDark ? panel : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppDesign.radiusCompact),
              ),
            ),
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check_rounded),
            label: Text(_saving ? 'Probando…' : 'Probar y guardar'),
          ),
        ],
      ),
    );
  }
}
