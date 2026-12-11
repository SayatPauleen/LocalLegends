import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_models.dart';
import '../services/notification_service.dart';
import 'content_provider.dart';
import 'settings_provider.dart';

/// Makes the two notification switches in Preferences work (plan D4):
///
/// - Daily mission reminders: every day at 9:00 AM ("missions" payload).
///   On the web, where nothing can be scheduled, it comes once a day when
///   the app is opened after 9:00 AM.
/// - Hidden gems nearby: when the phone is within 200 m of a place, once
///   per place per day, skipping places already checked in today
///   ("place:{id}" payload). Works while the app is open.
///
/// main.dart calls [update] whenever the settings, the user's activity or
/// the GPS position change. Without notification permission, nearby alerts
/// are shown inside the app through [onInApp].
class NotificationProvider extends ChangeNotifier {
  NotificationProvider(this._notifier, {DateTime Function()? clock, this.onTap, this.onInApp})
      : _clock = clock ?? DateTime.now {
    _ready = _notifier.init(onTap: (p) => onTap?.call(p)).then((_) => refreshPermission());
  }

  static const reminderId = 1;
  static const reminderHour = 9;
  static const reminderTitle = 'New daily missions are ready';
  static const reminderBody = 'Visit a local spot, share a story or support a place to earn points.';
  static const nearbyTitle = 'A hidden gem is nearby';
  static const nearbyRadiusKm = 0.2;

  final Notifier _notifier;
  final DateTime Function() _clock;
  late final Future<void> _ready;

  /// A notification was tapped: its payload ("missions" or "place:{id}").
  void Function(String? payload)? onTap;

  /// Shows a nearby alert inside the app when notifications aren't allowed.
  void Function(String title, String body, String payload)? onInApp;

  bool? _allowed;

  /// Whether notifications are allowed; null until checked.
  bool? get allowed => _allowed;

  /// Waits for the plugin and the permission check (used by tests).
  Future<void> ready() => _ready;

  SettingsProvider? _settings;
  ContentProvider? _content;
  LatLng? _user;

  bool? _reminderOn; // what the plugin was last told
  bool _askedThisRun = false;

  String? _alertsUid;
  String _alertsDay = '';
  final Set<String> _alerted = {};

  Future<void> refreshPermission() async {
    final allowed = await _notifier.isAllowed();
    if (allowed != _allowed) {
      _allowed = allowed;
      notifyListeners();
    }
  }

  /// Asks for permission (after a tap, so browsers show the prompt).
  Future<bool> requestPermission() async {
    await _ready;
    final ok = await _notifier.requestPermission();
    _allowed = ok;
    notifyListeners();
    _apply();
    return ok;
  }

  /// Called from main.dart (a ProxyProvider) with the latest values.
  void update({
    required SettingsProvider settings,
    required ContentProvider content,
    LatLng? user,
  }) {
    _settings = settings;
    _content = content;
    _user = user;
    _apply();
  }

  Future<void> _apply() async {
    await _ready;
    final s = _settings;
    final c = _content;
    if (s == null || c == null) return;
    final uid = s.isLoaded && s.uid != null && s.uid == c.uid ? s.uid : null;
    if (s.uid != null && uid == null) return; // still loading this user's settings
    final now = _clock();
    final wantsAny = uid != null && (s.missionReminders || s.nearbyAlerts);

    // On a phone, ask once per install while a switch is on. Browsers only
    // show the prompt after a tap: Preferences has an "Allow" button.
    if (wantsAny && _allowed == false && !kIsWeb && !_askedThisRun) {
      _askedThisRun = true;
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool('notifications_asked') != true) {
        await prefs.setBool('notifications_asked', true);
        await requestPermission();
        return; // requestPermission runs _apply again
      }
    }

    // Daily mission reminder.
    final wantReminder = uid != null && s.missionReminders;
    if (_notifier.canScheduleDaily) {
      if (wantReminder != _reminderOn) {
        _reminderOn = wantReminder;
        if (wantReminder) {
          await _notifier.scheduleDaily(reminderId,
              hour: reminderHour,
              minute: 0,
              title: reminderTitle,
              body: reminderBody,
              payload: 'missions');
        } else {
          await _notifier.cancel(reminderId);
        }
      }
    } else if (wantReminder && _allowed == true && now.hour >= reminderHour) {
      final prefs = await SharedPreferences.getInstance();
      final key = 'notifications_${uid}_reminderDay';
      final today = _day(now);
      if (prefs.getString(key) != today) {
        await prefs.setString(key, today);
        await _notifier.show(reminderId, reminderTitle, reminderBody, payload: 'missions');
      }
    }

    // Hidden gems nearby.
    final user = _user;
    if (uid == null || !s.nearbyAlerts || user == null) return;
    await _loadAlerted(uid, now);
    final place = placeToAlert(
      places: c.places,
      user: user,
      radiusKm: nearbyRadiusKm,
      skip: (Place p) => _alerted.contains(p.id) || c.checkedInToday(p.id),
    );
    if (place == null || _alerted.contains(place.id)) return;
    _alerted.add(place.id);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_alertsKey(uid), [_alertsDay, ..._alerted]);

    final body = 'You\'re near ${place.name}. Drop by and tap "I visited" for points.';
    final payload = 'place:${place.id}';
    if (_allowed == true) {
      await _notifier.show(100 + c.places.indexOf(place), nearbyTitle, body, payload: payload);
    } else {
      onInApp?.call(nearbyTitle, body, payload);
    }
  }

  static String _alertsKey(String uid) => 'notifications_${uid}_nearby';

  static String _day(DateTime t) =>
      '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

  /// Places alerted about today, kept on the phone so a restart doesn't
  /// repeat them. Saved as [day, placeId, placeId, ...].
  Future<void> _loadAlerted(String uid, DateTime now) async {
    final today = _day(now);
    if (_alertsUid == uid && _alertsDay == today) return;
    _alertsUid = uid;
    _alertsDay = today;
    _alerted.clear();
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList(_alertsKey(uid)) ?? const [];
    if (saved.isNotEmpty && saved.first == today) _alerted.addAll(saved.skip(1));
  }
}
