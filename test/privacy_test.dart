import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:local_legends/data/activity_store.dart';
import 'package:local_legends/models/dashboard_models.dart';
import 'package:local_legends/providers/content_provider.dart';
import 'package:local_legends/screens/user_profile_screen.dart';

/// D4: the Privacy switches, the author's profile page, and hiding the
/// stories posted for the old sample places.
void main() {
  Story story(String id, {required String placeId, required String placeName, String uid = 'u2'}) =>
      Story(
        id: id,
        placeId: placeId,
        placeName: placeName,
        category: GemCategory.streetFood,
        authorName: '@maria',
        authorUid: uid,
        excerpt: 'Good food.',
        distanceKm: 1,
        supportCount: 0,
        postedAgo: '1d ago',
      );

  Future<ContentProvider> loggedIn(MemoryActivityStore store) async {
    final c = ContentProvider(store: store)..attachUser('u1', 'Pauleen');
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    return c;
  }

  test('stories about the old sample places are hidden', () async {
    final real = ContentProvider(store: MemoryActivityStore()).placeById('p1')!;
    final store = MemoryActivityStore(stories: [
      story('s1', placeId: 'p1', placeName: real.name),
      story('s2', placeId: 'p1', placeName: "Aling Rosa's Lomi House"), // old p1
      story('s3', placeId: 'gone', placeName: 'A removed place'),
    ]);
    final c = await loggedIn(store);
    expect(c.feedStories.map((s) => s.id), ['s1']);
  });

  test('privacy switches are saved to the public profile', () async {
    final store = MemoryActivityStore();
    final c = await loggedIn(store);
    await c.toggleSupport('p4');

    c.setPrivacy(publicProfile: true, showSupported: false);
    await Future<void>.delayed(Duration.zero);
    var p = (await store.loadPublicProfile('u1'))!;
    expect(p.isPublic, isTrue);
    expect(p.supportedPlaceIds, isNull);

    c.setPrivacy(publicProfile: true, showSupported: true);
    await Future<void>.delayed(Duration.zero);
    p = (await store.loadPublicProfile('u1'))!;
    expect(p.supportedPlaceIds, ['p4']);

    // Supporting another place updates the list.
    await c.toggleSupport('p11');
    p = (await store.loadPublicProfile('u1'))!;
    expect(p.supportedPlaceIds, ['p11', 'p4']);

    // A private profile shows neither.
    c.setPrivacy(publicProfile: false, showSupported: true);
    await Future<void>.delayed(Duration.zero);
    p = (await store.loadPublicProfile('u1'))!;
    expect(p.isPublic, isFalse);
    expect(p.supportedPlaceIds, isNull);
  });

  test('an old profile without the fields counts as public, places hidden', () {
    final p = publicProfileFromMap('u2', {'username': 'maria', 'displayName': 'Maria'});
    expect(p.isPublic, isTrue);
    expect(p.supportedPlaceIds, isNull);
  });

  test('a story is marked on-site only when posted at the place', () async {
    final c = await loggedIn(MemoryActivityStore());
    final place = c.placeById('p4')!;
    final at = LatLng(place.lat, place.lng);

    await c.publishStory(place: place, text: 'Here now', postedFrom: at);
    expect(c.myStories.first.onSite, isTrue);
    expect(storyToMap(c.myStories.first)['onSite'], isTrue);

    await c.publishStory(place: place, text: 'From home', postedFrom: const LatLng(13.80, 121.10));
    expect(c.myStories.first.onSite, isFalse);

    await c.publishStory(place: place, text: 'Location not attached');
    expect(c.myStories.first.onSite, isFalse);
    expect(storyToMap(c.myStories.first).containsKey('onSite'), isFalse);
  });

  Future<void> openProfile(WidgetTester tester, MemoryActivityStore store) async {
    final c = await loggedIn(store);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: c,
        child: const MaterialApp(home: UserProfileScreen(uid: 'u2', name: '@maria')),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a public profile shows supported places and stories', (tester) async {
    final p4 = ContentProvider(store: MemoryActivityStore()).placeById('p4')!;
    final store = MemoryActivityStore(stories: [story('s1', placeId: 'p4', placeName: p4.name)])
      ..seedUser('u2', {
        'username': 'maria',
        'displayName': 'Maria',
        'publicProfile': true,
        'supportedPlaceIds': ['p4'],
      });
    await tester.runAsync(() => openProfile(tester, store));
    await tester.pumpAndSettle();

    expect(find.text('Maria'), findsOneWidget);
    expect(find.text('@maria'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, p4.name), findsOneWidget);
    expect(find.text('STORIES (1)'), findsOneWidget);
  });

  testWidgets('a private profile shows only the name', (tester) async {
    final p4 = ContentProvider(store: MemoryActivityStore()).placeById('p4')!;
    final store = MemoryActivityStore(stories: [story('s1', placeId: 'p4', placeName: p4.name)])
      ..seedUser('u2', {
        'username': 'maria',
        'displayName': 'Maria',
        'publicProfile': false,
        'supportedPlaceIds': ['p4'],
      });
    await tester.runAsync(() => openProfile(tester, store));
    await tester.pumpAndSettle();

    expect(find.text('Maria'), findsOneWidget);
    expect(find.text('This profile is private.'), findsOneWidget);
    expect(find.textContaining('STORIES'), findsNothing);
  });
}
