import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_legends/data/activity_store.dart';
import 'package:local_legends/data/sample_dashboard_repository.dart';
import 'package:local_legends/models/admin_models.dart';
import 'package:local_legends/providers/content_provider.dart';
import 'package:local_legends/providers/location_provider.dart';
import 'package:local_legends/providers/settings_provider.dart';
import 'package:local_legends/providers/tab_navigator.dart';
import 'package:local_legends/screens/dashboard_screen.dart';
import 'package:local_legends/theme/app_theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late ContentProvider content;
  late TabNavigator nav;
  late MemoryActivityStore store;

  Future<void> pumpDashboard(WidgetTester tester, {Set<String> suspended = const {}}) async {
    // Tall test screen so the whole feed is built.
    tester.view.physicalSize = const Size(1080, 5000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    store = MemoryActivityStore()..suspended.addAll(suspended);
    content = ContentProvider(store: store);
    nav = TabNavigator();
    content.attachUser('u1', 'Pauleen');

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: content),
          ChangeNotifierProvider.value(value: nav),
          // Not started, so there's no GPS: stored distances are used.
          ChangeNotifierProvider(create: (_) => LocationProvider()),
          ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ],
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: DashboardScreen(userName: 'Pauleen', onSignOut: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('my new story shows "In review"; announcements can be closed', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await pumpDashboard(tester);
    await tester.runAsync(() => content.publishStory(
        place: content.placeById('p1')!, text: 'Rainy afternoon, steaming bowl of goto.'));
    await tester.pumpAndSettle();
    expect(find.text('In review'), findsOneWidget);

    store.announcements.add(const [Announcement(id: 'a1', text: 'Festival this weekend!', active: true)]);
    await tester.pumpAndSettle();
    expect(find.text('Festival this weekend!'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.text('Festival this weekend!'), findsNothing);
    expect(
        (await SharedPreferences.getInstance()).getStringList('dismissedAnnouncements'), ['a1']);
  });

  testWidgets('a suspended user sees why and cannot write a story', (tester) async {
    await pumpDashboard(tester, suspended: {'u1'});
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.text(ContentProvider.suspendedMessage), findsOneWidget);
    await expectLater(
      content.publishStory(place: content.placeById('p1')!, text: 'spam'),
      throwsArgumentError,
    );
  });

  testWidgets('greets the user and shows points and stats', (tester) async {
    await pumpDashboard(tester);
    expect(find.textContaining('Pauleen'), findsOneWidget);
    expect(find.text('0 pts'), findsOneWidget);
    expect(find.text('0/3'), findsOneWidget); // weekly missions
    expect(find.text('Places supported'), findsOneWidget);
  });

  testWidgets('category chip filters the story feed', (tester) async {
    await pumpDashboard(tester);
    // The sample stories are gone (plan D1), so post two real ones.
    await tester.runAsync(() async {
      await content.publishStory(
          place: content.placeById('p1')!, text: 'Rainy afternoon, steaming bowl of goto.');
      await content.publishStory(
          place: content.placeById('p4')!, text: 'Local art students restored the old doors.');
    });
    await tester.pumpAndSettle();
    // Story text only appears in the feed, not in the gem cards.
    expect(find.textContaining('Rainy afternoon'), findsOneWidget);
    expect(find.textContaining('Local art students'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Cultural'));
    await tester.pump();

    expect(find.textContaining('Rainy afternoon'), findsNothing);
    expect(find.textContaining('Local art students'), findsOneWidget);
  });

  testWidgets('Stories near you: only places within the radius, Show all for the rest',
      (tester) async {
    await pumpDashboard(tester);
    await tester.runAsync(() async {
      // No GPS in tests: distances are from downtown, radius is 3 km.
      await content.publishStory(
          place: content.placeById('p4')!, text: 'Mass at the basilica downtown.');
      await content.publishStory(
          place: content.placeById('p12')!, text: 'Sunset at Montemaria, far south.');
    });
    await tester.pumpAndSettle();
    expect(find.textContaining('basilica downtown'), findsOneWidget);
    expect(find.textContaining('Montemaria, far south'), findsNothing);
    expect(find.textContaining(RegExp(r'\d+ supported')), findsNothing); // no fake count

    await tester.tap(find.text('Show all (+1)'));
    await tester.pump();
    expect(find.textContaining('Montemaria, far south'), findsOneWidget);
  });

  testWidgets('Different one changes the clue, Accept starts the mission', (tester) async {
    await pumpDashboard(tester);
    final first = SampleDashboardRepository().load().missionClues.first.clue;
    expect(find.text(first), findsOneWidget);

    await tester.tap(find.text('Different one'));
    await tester.pumpAndSettle();
    expect(find.text(first), findsNothing);

    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();
    expect(find.text('I found it'), findsOneWidget);
    expect(content.mysteryAccepted, isTrue);
  });

  testWidgets('points card opens the Missions tab', (tester) async {
    await pumpDashboard(tester);
    await tester.tap(find.text('0 pts'));
    expect(nav.index, HomeTabs.missions);
  });

  testWidgets('search sends the text to Explore', (tester) async {
    await pumpDashboard(tester);
    await tester.enterText(find.byType(TextField).first, 'lomi');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();

    expect(nav.index, HomeTabs.explore);
    expect(nav.takeExploreSearch()?.query, 'lomi');
  });

  testWidgets('supporting a gem updates the stat and shows points', (tester) async {
    await pumpDashboard(tester);
    await tester.tap(find.byTooltip('Support').first);
    await tester.pumpAndSettle();

    expect(find.text('Mission completed!'), findsOneWidget);
    await tester.tap(find.text('Nice!'));
    await tester.pumpAndSettle();

    expect(content.supportedCount, 1);
    expect(find.text('20 pts'), findsOneWidget);
  });
}
