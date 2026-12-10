import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:local_legends/main.dart' show ThemeSync;
import 'package:local_legends/providers/settings_provider.dart';
import 'package:local_legends/screens/settings_screens.dart';
import 'package:local_legends/theme/app_theme.dart';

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

  test('Terms and Privacy policy have real text, no placeholders', () {
    for (final (title, body) in [...TermsScreen.sections, ...PrivacyPolicyScreen.sections]) {
      expect(title.trim(), isNotEmpty);
      expect(body, isNot(contains('[')), reason: title);
      expect(body.length, greaterThan(40), reason: title);
    }
  });

  testWidgets('Privacy page opens the privacy policy', (tester) async {
    final s = SettingsProvider();
    await tester.runAsync(() => loggedIn('u1', s));
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: s,
      child: const MaterialApp(home: PrivacyScreen()),
    ));
    await tester.tap(find.text('Privacy policy'));
    await tester.pumpAndSettle();
    expect(find.text('Your location'), findsOneWidget);
  });

  test('theme: System by default, saved for the whole phone', () async {
    final s = await loggedIn('u1');
    expect(s.themeMode, ThemeMode.system);
    await s.setThemeMode(ThemeMode.dark);

    // Another account on the same phone, or logged out: still dark.
    final other = await loggedIn('u2');
    expect(other.themeMode, ThemeMode.dark);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(SettingsProvider.themeModeKey), 'dark');
  });

  testWidgets('switching to Dark redraws screens with the dark colors', (tester) async {
    addTearDown(() => AppColors.isDark = false);
    final s = SettingsProvider();
    await tester.runAsync(() => loggedIn('u1', s));

    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: s,
      child: Builder(
        builder: (context) => MaterialApp(
          theme: buildAppTheme(),
          darkTheme: buildAppTheme(Brightness.dark),
          themeMode: context.watch<SettingsProvider>().themeMode == ThemeMode.dark
              ? ThemeMode.dark
              : ThemeMode.light,
          builder: (context, child) => ThemeSync(child: child!),
          home: const _Probe(),
        ),
      ),
    ));
    Color probe() => tester.widget<ColoredBox>(find.byKey(const Key('probe'))).color;
    expect(probe(), AppPalette.light.surface);

    await tester.runAsync(() => s.setThemeMode(ThemeMode.dark));
    await tester.pumpAndSettle();
    expect(AppColors.isDark, isTrue);
    expect(probe(), AppPalette.dark.surface);
  });
}

/// A const widget that reads AppColors, like most of the app's widgets.
class _Probe extends StatelessWidget {
  const _Probe();

  @override
  Widget build(BuildContext context) =>
      ColoredBox(key: const Key('probe'), color: AppColors.surface);
}
