import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import 'preferences_service.dart';

class RiskNotificationService {
  static const _channel = MethodChannel('detector_url/risk_notifications');

  static bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<bool> isAllowed() async {
    if (!isSupported) return false;
    try {
      return await _channel.invokeMethod<bool>('isAllowed') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<bool> requestPermission() async {
    if (await isAllowed()) return true;
    if (!isSupported) return false;

    if (defaultTargetPlatform == TargetPlatform.android) {
      await Permission.notification.request();
    } else {
      await _channel.invokeMethod<void>('requestPermission');
    }
    return isAllowed();
  }

  Future<void> notifyIfRiskDetected(bool detected) async {
    if (!detected || !isSupported) return;
    try {
      if (await PreferencesService().getRiskNotificationsEnabled()) {
        await _channel.invokeMethod<void>('showAlert');
      }
    } on PlatformException catch (error) {
      debugPrint('No se pudo mostrar la notificación de riesgo: ${error.code}');
    } on MissingPluginException {
      // The prediction is still available when a build lacks the native channel.
    }
  }
}
