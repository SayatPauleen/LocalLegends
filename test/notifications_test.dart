import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:local_legends/data/activity_store.dart';
import 'package:local_legends/providers/content_provider.dart';
import 'package:local_legends/providers/notification_provider.dart';
import 'package:local_legends/providers/settings_provider.dart';
import 'package:local_legends/screens/settings_screens.dart';
import 'package:local_legends/services/notification_service.dart';

/// D4: daily mission reminders and hidden gems nearby.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  late SettingsProvider settings;
  late ContentProvider content;

  Future<NotificationProvider> start(
    MemoryNotifier notifier, {
    DateTime? now,
    List<String>? inApp,
  }) async {
    settings = SettingsProvider()..attachUser('u1');
    await settings.ready();
    content = ContentProvider(store: MemoryActivityStore())..attachUser('u1', 'Pauleen');
    await Future<void>.delayed(Duration.zero);
    final n = NotificationProvider(
      notifier,
      clock: () => now ?? DateTime(2026, 12, 11, 10),
      onInApp: (title, body, payload) => inApp?.add(payload),
    );
    await n.ready();
    return n;
  }

  Future<void> settle() async {
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  test('placeToAlert picks the nearest place within 200 m', () {
    final c = ContentProvider(store: MemoryActivityStore());
    final p4 = c.placeById('p4')!;
    final at = LatLng(p4.lat, p4.lng);
    expect(placeToAlert(places: c.places, user: at, skip: (_) => false)?.id, 'p4');
    expect(placeToAlert(places: c.places, user: at, skip: (p) => p.id == 'p4')?.id, isNot('p4'));
    expect(
      placeToAlert(places: c.places, user: const LatLng(13.70, 121.20), skip: (_) => false),
      isNull,
    );
  });

  test('the daily reminder is scheduled at 9 AM and cancelled when turned off', () async {
    final notifier = MemoryNotifier();
    final n = await start(notifier);
    n.update(settings: settings, content: content);
    await settle();
    expect(notifier.scheduled[NotificationProvider.reminderId], '9:00');

    await settings.setMissionReminders(false);
    n.update(settings: settings, content: content);
    await settle();
    expect(notifier.scheduled, isEmpty);
  });

  test('on the web the reminder comes once a day after 9 AM', () async {
    final notifier = MemoryNotifier(canScheduleDaily: false);
    final n = await start(notifier, now: DateTime(2026, 12, 11, 8));
    n.update(settings: settings, content: content);
    await settle();
    expect(notifier.shown, isEmpty); // before 9 AM

    final later = await start(notifier, now: DateTime(2026, 12, 11, 10));
    later.update(settings: settings, content: content);
    await settle();
    later.update(settings: settings, content: content);
    await settle();
    expect(notifier.shown.where((s) => s.payload == 'missions'), hasLength(1));
  });

  test('near a place: one alert per place per day', () async {
    final notifier = MemoryNotifier();
    final n = await start(notifier);
    final p4 = content.placeById('p4')!;
    final at = LatLng(p4.lat, p4.lng);

    n.update(settings: settings, content: content, user: at);
    await settle();
    n.update(settings: settings, content: content, user: at);
    await settle();
    final alerts = notifier.shown.where((s) => s.payload == 'place:p4').toList();
    expect(alerts, hasLength(1));
    expect(alerts.single.body, contains(p4.name));

    // Turned off: no alerts at all.
    await settings.setNearbyAlerts(false);
    final p11 = content.placeById('p11')!;
    n.update(settings: settings, content: content, user: LatLng(p11.lat, p11.lng));
    await settle();
    expect(notifier.shown.where((s) => s.payload == 'place:p11'), isEmpty);
  });

  test('places checked in today are skipped', () async {
    final notifier = MemoryNotifier();
    final n = await start(notifier);
    final p4 = content.placeById('p4')!;
    final at = LatLng(p4.lat, p4.lng);
    await content.visitPlace(p4, userLocation: at);

    n.update(settings: settings, content: content, user: at);
    await settle();
    expect(notifier.shown.where((s) => s.payload == 'place:p4'), isEmpty);
  });

  test('without permission the nearby alert shows inside the app', () async {
    final notifier = MemoryNotifier(allowed: false)..grantOnRequest = false;
    final inApp = <String>[];
    final n = await start(notifier, inApp: inApp);
    final p4 = content.placeById('p4')!;

    n.update(settings: settings, content: content, user: LatLng(p4.lat, p4.lng));
    await settle();
    expect(notifier.shown, isEmpty);
    expect(inApp, ['place:p4']);
  });

  testWidgets('Preferences shows "Allow" while notifications are blocked', (tester) async {
    final notifier = MemoryNotifier(allowed: false)..grantOnRequest = false;
    late NotificationProvider n;
    await tester.runAsync(() async {
      SharedPreferences.setMockInitialValues({'notifications_asked': true});
      n = await start(notifier);
    });
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: n),
      ],
      child: const MaterialApp(home: PreferencesScreen()),
    ));
    expect(find.text('Notifications are blocked'), findsOneWidget);

    notifier.grantOnRequest = true;
    await tester.runAsync(() async {
      await tester.tap(find.text('Allow'));
      await settle();
    });
    await tester.pump();
    expect(n.allowed, isTrue);
    expect(find.text('Notifications are blocked'), findsNothing);
  });
}
