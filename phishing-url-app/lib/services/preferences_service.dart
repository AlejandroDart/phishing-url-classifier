import 'package:shared_preferences/shared_preferences.dart';

import '../models/sensitivity_profile.dart';

class PreferencesService {
  static const _localApiAddressKey = 'localApiAddress';
  static const _themeKey = 'isDarkMode';
  static const _riskNotificationsKey = 'riskNotificationsEnabled';
  static const _hapticAlertsKey = 'hapticAlertsEnabled';
  static const _globalStorageKey = 'globalStorageEnabled';
  static const _selectedModelKey = 'selectedPredictionModel';
  static const _sensitivityProfileKey = 'sensitivityProfile';
  static const defaultModelId = 'hybrid_ensemble';

  String _apiAddressKey(String scope) =>
      scope.isEmpty ? _localApiAddressKey : '$_localApiAddressKey.$scope';

  Future<String?> getLocalApiAddress({String scope = ''}) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_apiAddressKey(scope));
  }

  Future<void> setLocalApiAddress(String value, {String scope = ''}) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString(_apiAddressKey(scope), value)) {
      throw StateError('No fue posible guardar la dirección de la API.');
    }
  }

  Future<void> clearLocalApiAddress({String scope = ''}) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.remove(_apiAddressKey(scope))) {
      throw StateError('No fue posible guardar el modo automático.');
    }
  }

  Future<bool> getIsDarkMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_themeKey) ?? true;
  }

  Future<void> setIsDarkMode(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_themeKey, value);
  }

  Future<bool> getHapticAlertsEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_hapticAlertsKey) ?? false;
  }

  Future<void> setHapticAlertsEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_hapticAlertsKey, value);
  }

  Future<bool> getRiskNotificationsEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_riskNotificationsKey) ?? false;
  }

  Future<void> setRiskNotificationsEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setBool(_riskNotificationsKey, value)) {
      throw StateError(
        'No fue posible guardar la preferencia de notificaciones.',
      );
    }
  }

  Future<bool> getGlobalStorageEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_globalStorageKey) ?? false;
  }

  Future<void> setGlobalStorageEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_globalStorageKey, value);
  }

  Future<String> getSelectedModelId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_selectedModelKey) ?? defaultModelId;
  }

  Future<void> setSelectedModelId(String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_selectedModelKey, value);
  }

  Future<SensitivityProfile> getSensitivityProfile() async {
    final prefs = await SharedPreferences.getInstance();
    return SensitivityProfile.fromApiValue(
      prefs.getString(_sensitivityProfileKey),
    );
  }

  Future<void> setSensitivityProfile(SensitivityProfile value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sensitivityProfileKey, value.apiValue);
  }
}
