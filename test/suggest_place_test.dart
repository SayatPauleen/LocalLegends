import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:local_legends/data/activity_store.dart';
import 'package:local_legends/models/app_models.dart';
import 'package:local_legends/models/dashboard_models.dart';
import 'package:local_legends/providers/content_provider.dart';
import 'package:local_legends/providers/location_provider.dart';
import 'package:local_legends/screens/suggest_place_screen.dart';
import 'package:local_legends/services/visit_check.dart';
import 'package:local_legends/theme/app_theme.dart';
import 'package:local_legends/widgets/place_tile.dart';
import 'package:provider/provider.dart';

/// F-11: users suggest places that aren't in the app yet.
void main() {
  late MemoryActivityStore store;
  late DateTime now;

  // A spot in Batangas City away from the team's places.
  const lat = 13.7700;
  const lng = 121.0700;

  Future<ContentProvider> loggedIn(String uid) async {
    final c = ContentProvider(store: store, clock: () => now);
    c.attachUser(uid, uid);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    return c;
  }

  Future<Place> suggest(ContentProvider c, {String name = "Mang Ben's Goto"}) =>
      c.suggestPlace(
        name: name,
        category: GemCategory.streetFood,
        blurb: 'Goto with tokwa since 1990.',
        lat: lat,
        lng: lng,
      );

  setUp(() {
    store = MemoryActivityStore();
    now = DateTime(2026, 12, 12, 10);
  });

  test('a suggested place waits for an admin, then shows for everyone, marked New', () async {
    final a = await loggedIn('u1');
    final saved = await suggest(a);

    expect(saved.id, startsWith(suggestedPlaceIdPrefix));
    expect(saved.isNew, isTrue);
    expect(saved.pendingReview, isTrue);
    expect(saved.suggestedBy, 'u1');
    expect(a.placeById(saved.id)?.name, "Mang Ben's Goto");

    // Others don't see it until an admin approves it (admin interface).
    final b = await loggedIn('u2');
    expect(b.placeById(saved.id), isNull);

    store.reviewSuggestion(saved.id, approve: true);
    await Future<void>.delayed(Duration.zero);
    expect(b.placeById(saved.id)?.isNew, isTrue);
    expect(b.placeById(saved.id)?.pendingReview, isFalse);
  });

  test('name, reason and place in Batangas City are required', () async {
    final c = await loggedIn('u1');
    expect(
      () => c.suggestPlace(name: 'A', category: GemCategory.cultural, blurb: 'x', lat: lat, lng: lng),
      throwsA(isA<SuggestPlaceException>()),
    );
    expect(
      () => c.suggestPlace(name: 'Lola Nena', category: GemCategory.cultural, blurb: ' ', lat: lat, lng: lng),
      throwsA(isA<SuggestPlaceException>()),
    );
    // Manila is outside the city the app covers.
    expect(
      () => c.suggestPlace(
          name: 'Far Away Cafe', category: GemCategory.smallBusiness, blurb: 'Nice', lat: 14.59, lng: 120.98),
      throwsA(isA<SuggestPlaceException>()),
    );
    expect(store.suggested, isEmpty);
  });

  test('at most 3 suggestions a day, more the next day', () async {
    final c = await loggedIn('u1');
    for (var i = 1; i <= ContentProvider.maxSuggestionsPerDay; i++) {
      await suggest(c, name: 'Stall number $i');
    }
    expect(() => suggest(c, name: 'One too many'), throwsA(isA<SuggestPlaceException>()));

    now = now.add(const Duration(days: 1));
    await suggest(c, name: 'Next day stall');
    expect(store.suggested, hasLength(ContentProvider.maxSuggestionsPerDay + 1));
  });

  test('a similar name within 100 m is flagged as a possible duplicate', () async {
    final c = await loggedIn('u1');
    final team = c.places.first;
    final shortName = team.name.split(' ').first;

    expect(c.similarPlaceNear(team.name, team.lat, team.lng)?.id, team.id);
    if (shortName.length >= 3) {
      expect(c.similarPlaceNear(shortName, team.lat + 0.0003, team.lng)?.id, team.id);
    }
    // Same name but about 1 km away: a different place.
    expect(c.similarPlaceNear(team.name, team.lat + 0.01, team.lng), isNull);
    expect(c.similarPlaceNear('Totally different', team.lat, team.lng), isNull);
  });

  test('two other visitors confirm it; the suggester cannot', () async {
    final a = await loggedIn('u1');
    final saved = await suggest(a);
    store.reviewSuggestion(saved.id, approve: true); // an admin approved it
    await Future<void>.delayed(Duration.zero);
    const here = LatLng(lat, lng);

    final own = await a.visitPlace(a.placeById(saved.id)!, userLocation: here);
    expect(own.check, VisitCheck.ok);
    expect(own.confirmedNewPlace, isFalse);

    final b = await loggedIn('u2');
    final r1 = await b.visitPlace(b.placeById(saved.id)!, userLocation: here);
    expect(r1.confirmedNewPlace, isTrue);
    expect(b.placeById(saved.id)!.isNew, isTrue);

    // A visit from far away confirms nothing.
    final c = await loggedIn('u3');
    final far = await c.visitPlace(c.placeById(saved.id)!, userLocation: const LatLng(lat + 0.01, lng));
    expect(far.check, VisitCheck.tooFar);
    expect(store.suggested.single.confirmedBy, ['u2']);

    final r2 = await c.visitPlace(c.placeById(saved.id)!, userLocation: here);
    expect(r2.confirmedNewPlace, isTrue);
    expect(c.placeById(saved.id)!.isNew, isFalse);
    expect(store.suggested.single.confirmedBy, ['u2', 'u3']);
  });

  test('stories about a suggested place are not hidden as old test stories', () async {
    store = MemoryActivityStore(stories: [
      const Story(
        id: 's1',
        placeId: '${suggestedPlaceIdPrefix}abc',
        placeName: "Mang Ben's Goto",
        category: GemCategory.streetFood,
        authorName: '@u2',
        excerpt: 'Best goto in town.',
        distanceKm: 1,
        supportCount: 0,
        postedAgo: 'now',
      ),
    ]);
    final c = await loggedIn('u1');
    expect(c.feedStories.map((s) => s.id), contains('s1'));
  });

  // In widget tests timers only run on pump, so no Future.delayed here.
  Future<ContentProvider> loggedInForWidgets(WidgetTester tester, String uid) async {
    final c = ContentProvider(store: store, clock: () => now);
    c.attachUser(uid, uid);
    await tester.pump();
    return c;
  }

  testWidgets('a suggested place shows "In review", then the New label', (tester) async {
    final c = await loggedInForWidgets(tester, 'u1');
    final saved = await suggest(c);
    Widget tile(Place p) => ChangeNotifierProvider.value(
          value: c,
          child: MaterialApp(
            theme: buildAppTheme(),
            home: Scaffold(body: PlaceTile(place: p)),
          ),
        );
    await tester.pumpWidget(tile(saved));
    expect(find.text('In review'), findsOneWidget);

    await tester.pumpWidget(tile(copyPlace(saved, pendingReview: false)));
    expect(find.text('New'), findsOneWidget);
  });

  testWidgets('the form asks for a category, then a pin on the map', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final c = await loggedInForWidgets(tester, 'u1');

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: c),
        // Not started: no GPS, so there is no pin at first.
        ChangeNotifierProvider(create: (_) => LocationProvider()),
      ],
      child: MaterialApp(
        theme: buildAppTheme(),
        home: const SuggestPlaceScreen(initialName: "Mang Ben's Goto"),
      ),
    ));

    expect(find.text("Mang Ben's Goto"), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('suggest_blurb')), 'Goto with tokwa.');

    await tester.tap(find.text('Suggest this place'));
    await tester.pump();
    expect(find.text('Choose a category.'), findsOneWidget);

    await tester.tap(find.text(GemCategory.streetFood.label));
    await tester.tap(find.text('Suggest this place'));
    await tester.pump();
    expect(find.text('Tap the map to show where the place is.'), findsOneWidget);
    expect(store.suggested, isEmpty);
  });
}
