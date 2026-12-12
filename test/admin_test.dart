import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:local_legends/data/activity_store.dart';
import 'package:local_legends/data/admin_store.dart';
import 'package:local_legends/models/dashboard_models.dart';
import 'package:local_legends/providers/admin_provider.dart';
import 'package:local_legends/providers/content_provider.dart';
import 'package:local_legends/screens/admin_screen.dart';
import 'package:local_legends/services/photo_service.dart';
import 'package:local_legends/theme/app_theme.dart';
import 'package:local_legends/widgets/stored_photo.dart';

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

/// A photo the rules hide: someone else's, not approved yet.
class _InReviewPhotos extends PhotoService {
  @override
  Future<Uint8List?> load(String photoId) async => null;

  @override
  bool isInReview(String photoId) => true;
}

/// Admin interface: review photos and suggested places, delete stories.
void main() {
  late MemoryActivityStore store;
  late MemoryAdminStore adminStore;

  setUp(() {
    store = MemoryActivityStore();
    adminStore = MemoryAdminStore(store)..admins.add('admin1');
  });

  Future<void> settle() async {
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<ContentProvider> loggedIn(String uid) async {
    final c = ContentProvider(store: store)..attachUser(uid, uid);
    await settle();
    return c;
  }

  Future<AdminProvider> admin(String uid) async {
    final a = AdminProvider(adminStore)..attachUser(uid);
    await settle();
    return a;
  }

  test('only users in admins/ are admins', () async {
    expect((await admin('admin1')).isAdmin, isTrue);
    expect((await admin('u1')).isAdmin, isFalse);

    // A non-admin loads nothing.
    adminStore.photos.add(PendingPhoto(id: 'ph1', ownerUid: 'u1', usedFor: 'story', bytes: _png));
    final user = await admin('u1');
    await user.refresh();
    expect(user.pendingPhotos, isEmpty);
  });

  test('approving or removing a photo takes it off the list', () async {
    adminStore.photos.addAll([
      PendingPhoto(id: 'ph1', ownerUid: 'u1', usedFor: 'story', bytes: _png),
      PendingPhoto(id: 'ph2', ownerUid: 'u2', usedFor: 'collection', bytes: _png),
    ]);
    final a = await admin('admin1');
    await a.refresh();
    expect(a.pendingPhotos.map((p) => p.id), ['ph1', 'ph2']);

    await a.approvePhoto(a.pendingPhotos.first);
    expect(adminStore.approvedPhotos, {'ph1'});
    await a.removePhoto(a.pendingPhotos.single);
    expect(a.pendingPhotos, isEmpty);
    expect(adminStore.photos, isEmpty);
  });

  test('an approved suggestion shows for everyone; a rejected one is gone', () async {
    final u1 = await loggedIn('u1');
    final good = await u1.suggestPlace(
        name: "Mang Ben's Goto", category: GemCategory.streetFood, blurb: 'Goto since 1990.',
        lat: 13.77, lng: 121.07);
    final bad = await u1.suggestPlace(
        name: 'asdfgh', category: GemCategory.cultural, blurb: 'test', lat: 13.78, lng: 121.08);
    final u2 = await loggedIn('u2');
    expect(u2.placeById(good.id), isNull);

    final a = await admin('admin1');
    await a.refresh();
    expect(a.suggestionsToReview.map((p) => p.name), ["Mang Ben's Goto", 'asdfgh']);

    await a.approveSuggestion(a.suggestionsToReview.first);
    await a.rejectSuggestion(a.suggestionsToReview.single);
    await settle();
    expect(u2.placeById(good.id)?.name, "Mang Ben's Goto");
    expect(u2.placeById(bad.id), isNull);
    expect(u1.placeById(bad.id), isNull);
    expect(a.suggestionsToReview, isEmpty);
  });

  test('an admin can delete any story', () async {
    final u1 = await loggedIn('u1');
    await u1.publishStory(place: u1.placeById('p4')!, text: 'nonsense');
    final story = u1.myStories.single;

    final a = await admin('admin1');
    await a.deleteStory(story);
    u1.forgetStory(story.id);
    expect(adminStore.deletedStories, [story.id]);
    expect(u1.feedStories, isEmpty);
    expect(await store.loadStories(), isEmpty);
  });

  testWidgets('a photo in review shows a placeholder to others', (tester) async {
    await tester.pumpWidget(Provider<PhotoService>.value(
      value: _InReviewPhotos(),
      child: const MaterialApp(home: SizedBox(width: 200, height: 150, child: StoredPhoto(photoId: 'x'))),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Photo in review'), findsOneWidget);
  });

  testWidgets('the admin screen approves a photo', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    adminStore.photos.add(PendingPhoto(id: 'ph1', ownerUid: 'u1', usedFor: 'story', bytes: _png));
    adminStore.accounts.add(const UserSummary(uid: 'u1', username: 'maria', displayName: 'Maria'));

    late ContentProvider content;
    late AdminProvider a;
    await tester.runAsync(() async {
      content = await loggedIn('admin1');
      a = await admin('admin1');
    });
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: content),
        ChangeNotifierProvider.value(value: a),
      ],
      child: MaterialApp(theme: buildAppTheme(), home: const AdminScreen()),
    ));
    await tester.runAsync(settle);
    await tester.pumpAndSettle();
    expect(find.text('Photos (1)'), findsOneWidget);

    await tester.tap(find.text('Photos (1)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('@maria · for a story'), findsOneWidget);

    await tester.tap(find.text('Approve'));
    await tester.runAsync(settle);
    await tester.pumpAndSettle();
    expect(adminStore.approvedPhotos, {'ph1'});
    expect(find.text('Photos (0)'), findsOneWidget);

    // The other tabs draw too.
    await tester.ensureVisible(find.widgetWithText(Tab, 'Users'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Tab, 'Users'));
    await tester.pumpAndSettle();
    expect(find.text('Maria'), findsOneWidget);
    await tester.tap(find.widgetWithText(Tab, 'Stories'));
    await tester.pumpAndSettle();
    expect(find.text('No stories yet.'), findsOneWidget);
    await tester.ensureVisible(find.widgetWithText(Tab, 'Overview'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(Tab, 'Overview'));
    await tester.pumpAndSettle();
    expect(find.text('Photos to review'), findsOneWidget);
  });

  testWidgets('the admin screen approves a suggested place', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    late ContentProvider u1;
    late ContentProvider content;
    late AdminProvider a;
    await tester.runAsync(() async {
      u1 = await loggedIn('u1');
      await u1.suggestPlace(
          name: "Mang Ben's Goto", category: GemCategory.streetFood, blurb: 'Goto since 1990.',
          lat: 13.77, lng: 121.07);
      content = await loggedIn('admin1');
      a = await admin('admin1');
    });
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: content),
        ChangeNotifierProvider.value(value: a),
      ],
      child: MaterialApp(theme: buildAppTheme(), home: const AdminScreen()),
    ));
    await tester.runAsync(settle);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Places (1)'));
    await tester.pumpAndSettle();
    expect(find.text("Mang Ben's Goto"), findsOneWidget);
    expect(find.text('Goto since 1990.'), findsOneWidget);

    await tester.tap(find.text('Approve'));
    await tester.runAsync(settle);
    await tester.pumpAndSettle();
    expect(find.text('Places (0)'), findsOneWidget);
    expect(store.suggested.single.pendingReview, isFalse);
  });

  testWidgets('non-admins cannot open the admin screen', (tester) async {
    late AdminProvider a;
    await tester.runAsync(() async => a = await admin('u1'));
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: a,
      child: const MaterialApp(home: AdminScreen()),
    ));
    await tester.pump();
    expect(find.text('Only admins can open this page.'), findsOneWidget);
  });
}
