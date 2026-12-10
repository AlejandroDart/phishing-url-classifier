import 'package:detector_url/services/preferences_service.dart';
import 'package:detector_url/services/risk_notification_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('detector_url/risk_notifications');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    test('sends a risk alert only with opt-in on ${platform.name}', () async {
      debugDefaultTargetPlatformOverride = platform;
      SharedPreferences.setMockInitialValues({});
      var alerts = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'showAlert');
        alerts++;
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        debugDefaultTargetPlatformOverride = null;
      });

      final preferences = PreferencesService();
      final notifications = RiskNotificationService();

      await notifications.notifyIfRiskDetected(true);
      expect(alerts, 0);

      await preferences.setRiskNotificationsEnabled(true);
      await notifications.notifyIfRiskDetected(false);
      expect(alerts, 0);

      await notifications.notifyIfRiskDetected(true);
      expect(alerts, 1);

      await preferences.setRiskNotificationsEnabled(false);
      await notifications.notifyIfRiskDetected(true);
      expect(alerts, 1);
    });
  }
}
