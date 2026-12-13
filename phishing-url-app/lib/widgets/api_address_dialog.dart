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
  final _address = TextEditingController(text: ApiConfig.manualAddress ?? '');
  bool _automatic = ApiConfig.isAutomatic;
  bool _saving = false;
  String? _error;
  NetworkDiagnosticResult? _result;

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

  Future<void> _connect() async {
    if (_saving || (!_automatic && !_formKey.currentState!.validate())) return;

    setState(() {
      _saving = true;
      _error = null;
      _result = null;
    });

    try {
      final mode = _automatic;
      final address = mode ? null : ApiConfig.parseLocalAddress(_address.text);
      final result = address == null
          ? await ApiConfig.enableAutomatic()
          : await ApiConfig.testAddress(address);
      if (!mounted) return;

      if (result == null || !result.isOnline) {
        setState(() {
          _saving = false;
          _error =
              result?.message ??
              'No se encontró LinkShield. Comprueba que Ubuntu esté activo, que ambos equipos estén en la misma Wi-Fi y que la app tenga permiso para usar la red local. También puedes ingresar la dirección manualmente.';
          if (mode) _result = NetworkDiagnosticResult.disconnected(_error!);
        });
        return;
      }

      if (address != null) await ApiConfig.saveLocalAddress(address);
      if (!mounted) return;
      setState(() {
        _saving = false;
        _result = result;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'No se pudo guardar la conexión. Vuelve a intentarlo.';
      });
    }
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
                'Conexión con el servidor',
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
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: true, label: Text('Automático')),
                  ButtonSegment(value: false, label: Text('Manual')),
                ],
                selected: {_automatic},
                onSelectionChanged: _saving
                    ? null
                    : (selection) {
                        setState(() {
                          _automatic = selection.single;
                          _error = null;
                        });
                      },
              ),
              const SizedBox(height: AppDesign.gapStandard),
              Text(
                _automatic
                    ? 'Busca LinkShield Ubuntu en la red actual.'
                    : 'Ingresa la IP que muestra Iniciar demo LinkShield o el nombre de Ubuntu.',
                textAlign: TextAlign.justify,
                style: TextStyle(
                  color: subtleText,
                  fontSize: AppDesign.fontBody,
                  height: AppDesign.bodyLineHeight,
                ),
              ),
              if (!_automatic) ...[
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
                    setState(() {
                      _error = null;
                      _result = null;
                    });
                  },
                  onFieldSubmitted: (_) => _connect(),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: accent.withValues(alpha: 0.06),
                    prefixIcon: Icon(Icons.lan_outlined, color: accent),
                    labelText: 'Dirección de la API',
                    hintText: 'https://192.168.1.20:8443',
                    labelStyle: TextStyle(color: subtleText),
                    errorMaxLines: 3,
                  ),
                ),
              ],
              if (_result case final result? when result.isOnline) ...[
                const SizedBox(height: AppDesign.gapStandard),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    'Conectado · ${result.scheme.toLowerCase()}://${result.host}:${result.port}',
                    style: TextStyle(
                      color: accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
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
            onPressed: _saving
                ? null
                : () => Navigator.of(context).pop(_result),
            child: const Text('Cerrar'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: isDark ? panel : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppDesign.radiusCompact),
              ),
            ),
            onPressed: _saving ? null : _connect,
            icon: _saving
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check_rounded),
            label: Text(
              _saving
                  ? (_automatic ? 'Buscando…' : 'Probando…')
                  : (_automatic ? 'Buscar servidor' : 'Probar y guardar'),
            ),
          ),
        ],
      ),
    );
  }
}
