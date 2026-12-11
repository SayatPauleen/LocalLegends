import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:latlong2/latlong.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../models/app_models.dart';
import 'location_service.dart';

/// Shows notifications made on the phone itself (plan D4). There is no push
/// server: Firebase Cloud Messaging would need Cloud Functions, which are
/// not on the free Spark plan. The phone can still:
///
/// - schedule the daily mission reminder (Android and iPhone; even with the
///   app closed), and
/// - show "hidden gem nearby" while the app is open (also in Chrome).
///
/// The app uses [LocalNotifier]; tests use [MemoryNotifier].
abstract class Notifier {
  /// Sets up the plugin. [onTap] gets the payload of a tapped notification.
  Future<void> init({void Function(String? payload)? onTap});

  /// Whether the phone (or browser) lets the app show notifications.
  Future<bool> isAllowed();

  /// Asks for permission. On the web, call it only after a tap.
  Future<bool> requestPermission();

  /// False on the web: browsers can't show a notification at a set time
  /// while the page is closed.
  bool get canScheduleDaily;

  Future<void> show(int id, String title, String body, {String? payload});

  /// Repeats every day at [hour]:[minute], Philippine time.
  Future<void> scheduleDaily(
    int id, {
    required int hour,
    required int minute,
    required String title,
    required String body,
    String? payload,
  });

  Future<void> cancel(int id);
}

class LocalNotifier implements Notifier {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  // The app is for Batangas City, so reminders use Philippine time.
  static const timeZone = 'Asia/Manila';

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'locallegends',
      'LocalLegends',
      channelDescription: 'Mission reminders and hidden gems nearby',
      importance: Importance.high,
      priority: Priority.high,
    ),
    iOS: DarwinNotificationDetails(),
  );

  @override
  bool get canScheduleDaily => !kIsWeb;

  @override
  Future<void> init({void Function(String? payload)? onTap}) async {
    try {
      tzdata.initializeTimeZones();
      final ok = await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          // Permission is asked later (see requestPermission), not at start.
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
          web: WebInitializationSettings(),
        ),
        onDidReceiveNotificationResponse: (r) => onTap?.call(r.payload),
      );
      _ready = ok ?? false;
    } catch (e) {
      debugPrint('Notifications are not available: $e');
    }
  }

  @override
  Future<bool> isAllowed() async {
    if (!_ready) return false;
    try {
      if (kIsWeb) {
        return _plugin
                .resolvePlatformSpecificImplementation<WebFlutterLocalNotificationsPlugin>()
                ?.permissionStatus ==
            WebNotificationPermission.granted;
      }
      final android = _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) return await android.areNotificationsEnabled() ?? false;
      final ios =
          _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
      if (ios != null) return (await ios.checkPermissions())?.isEnabled ?? false;
    } catch (e) {
      debugPrint('Could not check notification permission: $e');
    }
    return false;
  }

  @override
  Future<bool> requestPermission() async {
    if (!_ready) return false;
    try {
      if (kIsWeb) {
        return await _plugin
                .resolvePlatformSpecificImplementation<WebFlutterLocalNotificationsPlugin>()
                ?.requestNotificationsPermission() ??
            false;
      }
      final android = _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) return await android.requestNotificationsPermission() ?? false;
      final ios =
          _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
      if (ios != null) {
        return await ios.requestPermissions(alert: true, sound: true, badge: true) ?? false;
      }
    } catch (e) {
      debugPrint('Could not ask for notification permission: $e');
    }
    return false;
  }

  @override
  Future<void> show(int id, String title, String body, {String? payload}) async {
    if (!_ready) return;
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: _details,
        payload: payload,
      );
    } catch (e) {
      debugPrint('Could not show a notification: $e');
    }
  }

  @override
  Future<void> scheduleDaily(
    int id, {
    required int hour,
    required int minute,
    required String title,
    required String body,
    String? payload,
  }) async {
    if (!_ready || !canScheduleDaily) return;
    try {
      final where = tz.getLocation(timeZone);
      final now = tz.TZDateTime.now(where);
      var at = tz.TZDateTime(where, now.year, now.month, now.day, hour, minute);
      if (!at.isAfter(now)) at = at.add(const Duration(days: 1));
      await _plugin.zonedSchedule(
        id: id,
        scheduledDate: at,
        notificationDetails: _details,
        // Inexact: needs no "alarms" permission; it may come a few minutes late.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: title,
        body: body,
        payload: payload,
        matchDateTimeComponents: DateTimeComponents.time, // every day
      );
    } catch (e) {
      debugPrint('Could not schedule the reminder: $e');
    }
  }

  @override
  Future<void> cancel(int id) async {
    if (!_ready) return;
    try {
      await _plugin.cancel(id: id);
    } catch (e) {
      debugPrint('Could not cancel a notification: $e');
    }
  }
}

/// Records what would be shown. Used by tests.
class MemoryNotifier implements Notifier {
  MemoryNotifier({this.allowed = true, this.canScheduleDaily = true});

  bool allowed;

  /// What [requestPermission] answers (and sets [allowed] to).
  bool grantOnRequest = true;

  @override
  final bool canScheduleDaily;

  final List<({int id, String title, String body, String? payload})> shown = [];

  /// id -> "hour:minute" of each daily notification.
  final Map<int, String> scheduled = {};

  void Function(String? payload)? onTap;

  @override
  Future<void> init({void Function(String? payload)? onTap}) async => this.onTap = onTap;

  @override
  Future<bool> isAllowed() async => allowed;

  @override
  Future<bool> requestPermission() async => allowed = grantOnRequest;

  @override
  Future<void> show(int id, String title, String body, {String? payload}) async =>
      shown.add((id: id, title: title, body: body, payload: payload));

  @override
  Future<void> scheduleDaily(
    int id, {
    required int hour,
    required int minute,
    required String title,
    required String body,
    String? payload,
  }) async =>
      scheduled[id] = '$hour:${minute.toString().padLeft(2, '0')}';

  @override
  Future<void> cancel(int id) async => scheduled.remove(id);
}

/// The nearest place within [radiusKm] of [user] that wasn't alerted about
/// today and isn't checked in today, or null.
Place? placeToAlert({
  required List<Place> places,
  required LatLng user,
  required bool Function(Place place) skip,
  double radiusKm = 0.2,
}) {
  Place? best;
  var bestKm = double.infinity;
  for (final p in places) {
    if (skip(p)) continue;
    final km = distanceBetweenKm(user, LatLng(p.lat, p.lng));
    if (km <= radiusKm && km < bestKm) {
      best = p;
      bestKm = km;
    }
  }
  return best;
}
