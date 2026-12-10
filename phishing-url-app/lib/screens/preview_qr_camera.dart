import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../services/preview_scan_service.dart';

class PreviewQrCamera extends StatefulWidget {
  const PreviewQrCamera({super.key});

  @override
  State<PreviewQrCamera> createState() => _PreviewQrCameraState();
}

class _PreviewQrCameraState extends State<PreviewQrCamera> {
  final _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _returned = false;

  @override
  void dispose() {
    unawaited(_controller.dispose());
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_returned || !mounted || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final values = capture.barcodes
        .map((barcode) => barcode.rawValue)
        .whereType<String>()
        .where((value) => value.trim().isNotEmpty);
    if (values.isEmpty) return;
    final value = values.firstWhere(
      (value) => parseWebLink(value) != null,
      orElse: () => values.first,
    );
    _returned = true;
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Escanear QR')),
      body: SafeArea(
        child: MobileScanner(
          controller: _controller,
          onDetect: _onDetect,
          placeholderBuilder: (_) =>
              const Center(child: CircularProgressIndicator()),
          overlayBuilder: (context, constraints) {
            final side =
                math.min(constraints.maxWidth, constraints.maxHeight) * 0.65;
            return IgnorePointer(
              child: Stack(
                children: [
                  Center(
                    child: Container(
                      width: side,
                      height: side,
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: const Color(0xFF00E5FF),
                          width: 2,
                        ),
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ),
                  const Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Chip(label: Text('Encuadra el código')),
                    ),
                  ),
                ],
              ),
            );
          },
          errorBuilder: (context, error) => ColoredBox(
            color: Theme.of(context).colorScheme.surface,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  error.errorCode == MobileScannerErrorCode.permissionDenied
                      ? 'Permite el acceso a la cámara para leer el código QR.'
                      : 'La cámara no está disponible en este dispositivo o navegador.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
