import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:local_legends/providers/settings_provider.dart';
import 'package:local_legends/screens/settings_screens.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<SettingsProvider> loggedIn(String uid, [SettingsProvider? s]) async {
    final settings = s ?? SettingsProvider();
    settings.attachUser(uid);
    await settings.ready();
    return settings;
  }

  test('a new user gets the defaults', () async {
    final s = await loggedIn('u1');
    expect(s.isLoaded, isTrue);
    expect(s.missionReminders, isTrue);
    expect(s.nearbyAlerts, isTrue);
    expect(s.radiusKm, 3);
    expect(s.publicProfile, isTrue);
    expect(s.showSupported, isTrue);
    expect(s.shareLocation, isFalse);
  });

  test('changes are saved on the phone and load again', () async {
    final s = await loggedIn('u1');
    await s.setMissionReminders(false);
    await s.setNearbyAlerts(false);
    await s.setRadiusKm(7);
    await s.setPublicProfile(false);
    await s.setShowSupported(false);
    await s.setShareLocation(true);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getDouble('settings_u1_radiusKm'), 7);

    final again = await loggedIn('u1'); // e.g. after closing the app
    expect(again.missionReminders, isFalse);
    expect(again.nearbyAlerts, isFalse);
    expect(again.radiusKm, 7);
    expect(again.publicProfile, isFalse);
    expect(again.showSupported, isFalse);
    expect(again.shareLocation, isTrue);
  });

  test('dragging the radius is saved only when released', () async {
    final s = await loggedIn('u1');
    s.previewRadiusKm(5);
    expect(s.radiusKm, 5);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getDouble('settings_u1_radiusKm'), isNull);

    await s.setRadiusKm(5);
    expect(prefs.getDouble('settings_u1_radiusKm'), 5);
  });

  test('two accounts on one phone keep their own settings', () async {
    final s = await loggedIn('u1');
    await s.setShareLocation(true);

    await loggedIn('u2', s); // switch account
    expect(s.shareLocation, isFalse);
    await s.setRadiusKm(9);

    await loggedIn('u1', s);
    expect(s.shareLocation, isTrue);
    expect(s.radiusKm, 3);
  });

  test('logged out: defaults, nothing saved', () async {
    final s = await loggedIn('u1');
    await s.setShareLocation(true);
    s.attachUser(null);
    expect(s.shareLocation, isFalse);

    await s.setShareLocation(true);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), {'settings_u1_shareLocation'});
  });

  testWidgets('Privacy switch stays after leaving the page', (tester) async {
    final s = SettingsProvider();
    await tester.runAsync(() => loggedIn('u1', s));

    Widget app() => ChangeNotifierProvider.value(
          value: s,
          child: const MaterialApp(home: PrivacyScreen()),
        );

    await tester.pumpWidget(app());
    final publicProfile = find.widgetWithText(SwitchListTile, 'Public profile');
    expect(tester.widget<SwitchListTile>(publicProfile).value, isTrue);
    await tester.tap(publicProfile);
    await tester.pumpAndSettle();

    // Leave the page and open it again.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app());
    expect(tester.widget<SwitchListTile>(publicProfile).value, isFalse);
  });
}
