import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';

/// Preferences and Privacy settings (LA2 F-10), saved on the phone with
/// shared_preferences. Keys include the uid (`settings_{uid}_radiusKm`),
/// so two accounts on one phone keep their own settings.
///
/// Follows the logged-in user like ContentProvider: [attachUser] is called
/// from main.dart. Logged out, the defaults show and nothing is saved.
class SettingsProvider extends ChangeNotifier {
  static const defaultMissionReminders = true;
  static const defaultNearbyAlerts = true;
  static const defaultRadiusKm = 3.0;
  static const minRadiusKm = 1.0;
  static const maxRadiusKm = 10.0;
  static const defaultPublicProfile = true;
  static const defaultShowSupported = false; // supported places were private before plan D4
  static const defaultShareLocation = false;

  /// Light, Dark or System (plan C1). Saved for the whole phone, not per
  /// account, so the login screen uses it too.
  static const themeModeKey = 'settings_themeMode';
  ThemeMode _themeMode = ThemeMode.system;
  ThemeMode get themeMode => _themeMode;

  SettingsProvider() {
    _themeLoading = _loadThemeMode();
  }

  late final Future<void> _themeLoading;

  Future<void> _loadThemeMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final name = prefs.getString(themeModeKey);
      final mode = ThemeMode.values.where((m) => m.name == name).firstOrNull;
      if (mode != null && mode != _themeMode) {
        _themeMode = mode;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Could not load the theme: $e');
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (mode == _themeMode) return;
    _themeMode = mode;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(themeModeKey, mode.name);
    } catch (e) {
      debugPrint('Could not save the theme: $e');
    }
  }

  String? _uid;
  bool _loaded = false;
  Future<void>? _loading;

  bool _missionReminders = defaultMissionReminders;
  bool _nearbyAlerts = defaultNearbyAlerts;
  double _radiusKm = defaultRadiusKm;
  bool _publicProfile = defaultPublicProfile;
  bool _showSupported = defaultShowSupported;
  bool _shareLocation = defaultShareLocation;

  String? get uid => _uid;

  /// False until this user's saved settings were read.
  bool get isLoaded => _loaded;

  // Preferences
  bool get missionReminders => _missionReminders;
  bool get nearbyAlerts => _nearbyAlerts;
  double get radiusKm => _radiusKm;

  // Privacy
  bool get publicProfile => _publicProfile;
  bool get showSupported => _showSupported;
  bool get shareLocation => _shareLocation;

  static String keyFor(String uid, String name) => 'settings_${uid}_$name';

  /// Called by the ProxyProvider in main.dart whenever AuthProvider changes.
  void attachUser(String? uid) {
    if (uid == _uid) return;
    _uid = uid;
    _resetToDefaults();
    notifyListeners();
    _loading = uid == null ? null : _load(uid);
  }

  void _resetToDefaults() {
    _loaded = false;
    _missionReminders = defaultMissionReminders;
    _nearbyAlerts = defaultNearbyAlerts;
    _radiusKm = defaultRadiusKm;
    _publicProfile = defaultPublicProfile;
    _showSupported = defaultShowSupported;
    _shareLocation = defaultShareLocation;
  }

  Future<void> _load(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (uid != _uid) return; // logged out or switched user meanwhile
      String k(String name) => keyFor(uid, name);
      _missionReminders = prefs.getBool(k('missionReminders')) ?? defaultMissionReminders;
      _nearbyAlerts = prefs.getBool(k('nearbyAlerts')) ?? defaultNearbyAlerts;
      _radiusKm = (prefs.getDouble(k('radiusKm')) ?? defaultRadiusKm)
          .clamp(minRadiusKm, maxRadiusKm)
          .toDouble();
      _publicProfile = prefs.getBool(k('publicProfile')) ?? defaultPublicProfile;
      _showSupported = prefs.getBool(k('showSupported')) ?? defaultShowSupported;
      _shareLocation = prefs.getBool(k('shareLocation')) ?? defaultShareLocation;
    } catch (e) {
      debugPrint('Could not load settings: $e');
    }
    if (uid != _uid) return;
    _loaded = true;
    notifyListeners();
  }

  /// Waits for the current user's settings to load (used by tests).
  Future<void> ready() async {
    await _themeLoading;
    await (_loading ?? Future<void>.value());
  }

  Future<void> setMissionReminders(bool v) =>
      _setBool('missionReminders', v, () => _missionReminders = v);
  Future<void> setNearbyAlerts(bool v) => _setBool('nearbyAlerts', v, () => _nearbyAlerts = v);
  Future<void> setPublicProfile(bool v) => _setBool('publicProfile', v, () => _publicProfile = v);
  Future<void> setShowSupported(bool v) => _setBool('showSupported', v, () => _showSupported = v);
  Future<void> setShareLocation(bool v) => _setBool('shareLocation', v, () => _shareLocation = v);

  /// Moves the radius while the slider is dragged, without saving.
  void previewRadiusKm(double km) {
    _radiusKm = km.clamp(minRadiusKm, maxRadiusKm).toDouble();
    notifyListeners();
  }

  /// Saves the radius, when the slider is released.
  Future<void> setRadiusKm(double km) async {
    previewRadiusKm(km);
    final uid = _uid;
    if (uid == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(keyFor(uid, 'radiusKm'), _radiusKm);
    } catch (e) {
      debugPrint('Could not save settings: $e');
    }
  }

  Future<void> _setBool(String name, bool value, VoidCallback apply) async {
    apply();
    notifyListeners();
    final uid = _uid;
    if (uid == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(keyFor(uid, name), value);
    } catch (e) {
      debugPrint('Could not save settings: $e');
    }
  }
}
