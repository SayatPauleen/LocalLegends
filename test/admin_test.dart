import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:local_legends/data/activity_store.dart';
import 'package:local_legends/data/admin_store.dart';
import 'package:local_legends/data/sample_content_repository.dart';
import 'package:local_legends/models/admin_models.dart';
import 'package:local_legends/models/app_models.dart';
import 'package:local_legends/models/dashboard_models.dart';
import 'package:local_legends/providers/admin_provider.dart';
import 'package:local_legends/providers/content_provider.dart';
import 'package:local_legends/screens/admin_manage_screen.dart';
import 'package:local_legends/screens/admin_screen.dart';
import 'package:local_legends/screens/story_detail_screen.dart';
import 'package:local_legends/services/photo_service.dart';
import 'package:local_legends/theme/app_theme.dart';
import 'package:local_legends/widgets/stored_photo.dart';

/// A photo the rules hide: someone else's, not approved yet.
class _InReviewPhotos extends PhotoService {
  @override
  Future<Uint8List?> load(String photoId) async => null;

  @override
  bool isInReview(String photoId) => true;
}

/// Admin interface: review posts, reports, suspensions, places, missions,
/// clues, announcements and the activity log.
void main() {
  late MemoryActivityStore store;
  late MemoryAdminStore adminStore;
  final builtInId = const SampleContentRepository().collections().first.id;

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

  Future<AdminProvider> admin([String uid = 'admin1']) async {
    final a = AdminProvider(adminStore)..attachUser(uid);
    await settle();
    await a.refresh();
    return a;
  }

  test('only users in admins/ are admins; the app waits until it knows', () async {
    final a = AdminProvider(adminStore)..attachUser('admin1');
    expect(a.checked, isFalse);
    await settle();
    expect(a.checked, isTrue);
    expect(a.isAdmin, isTrue);

    // "View as user" and back.
    a.viewAsUser();
    expect(a.viewingAsUser, isTrue);
    a.backToAdmin();
    expect(a.viewingAsUser, isFalse);

    // A non-admin loads nothing.
    final u1 = await loggedIn('u1');
    await u1.publishStory(place: u1.placeById('p4')!, text: 'Hello');
    final user = await admin('u1');
    expect(user.isAdmin, isFalse);
    expect(user.checked, isTrue);
    expect(user.pendingStories, isEmpty);
  });

  test('a new story is hidden from others until an admin approves it', () async {
    final u1 = await loggedIn('u1');
    await u1.publishStory(place: u1.placeById('p4')!, text: 'Great lomi here');
    expect(u1.myStories.single.pendingReview, isTrue);
    expect((await loggedIn('u2')).feedStories.where((s) => s.authorUid == 'u1'), isEmpty);

    final a = await admin();
    expect(a.pendingStories.single.excerpt, 'Great lomi here');
    await a.approveStory(a.pendingStories.single);
    expect(a.pendingStories, isEmpty);

    final u2 = await loggedIn('u2');
    final seen = u2.feedStories.where((s) => s.authorUid == 'u1').single;
    expect(seen.excerpt, 'Great lomi here');
    expect(seen.pendingReview, isFalse);
  });

  test('a rejected story is deleted, also for its author', () async {
    final u1 = await loggedIn('u1');
    await u1.publishStory(place: u1.placeById('p4')!, text: 'asdfasdf');
    final a = await admin();
    await a.rejectStory(a.pendingStories.single);
    await u1.refresh();
    expect(u1.myStories, isEmpty);
    expect(adminStore.logEntries.first.action, 'Rejected story');
  });

  test('a collection photo is hidden from others until approved', () async {
    final u1 = await loggedIn('u1');
    await u1.addCollectionPhoto(collectionId: builtInId, year: 1995, caption: 'Back then', photoId: 'ph1');
    final mine = u1.collectionById(builtInId)!.timeline.where((e) => e.year == 1995).single;
    expect(mine.pendingReview, isTrue);
    var u2 = await loggedIn('u2');
    expect(u2.collectionById(builtInId)!.timeline.where((e) => e.year == 1995), isEmpty);

    final a = await admin();
    expect(a.pendingEntries.single.entry.caption, 'Back then');
    await a.approveEntry(a.pendingEntries.single);

    u2 = await loggedIn('u2');
    final seen = u2.collectionById(builtInId)!.timeline.where((e) => e.year == 1995).single;
    expect(seen.pendingReview, isFalse);
  });

  test('suggested places: approve, reject, or make official', () async {
    final u1 = await loggedIn('u1');
    final good = await u1.suggestPlace(
        name: "Mang Ben's Goto", category: GemCategory.streetFood, blurb: 'Goto since 1990.',
        lat: 13.77, lng: 121.07);
    final bad = await u1.suggestPlace(
        name: 'asdfgh', category: GemCategory.cultural, blurb: 'test', lat: 13.78, lng: 121.08);
    final best = await u1.suggestPlace(
        name: 'Old Bakery', category: GemCategory.smallBusiness, blurb: 'Pandesal since 1950.',
        lat: 13.76, lng: 121.06);
    final u2 = await loggedIn('u2');
    expect(u2.placeById(good.id), isNull);

    final a = await admin();
    expect(a.suggestionsToReview.map((p) => p.name), ["Mang Ben's Goto", 'asdfgh', 'Old Bakery']);
    await a.approveSuggestion(a.suggestionsToReview[0]);
    await a.rejectSuggestion(a.suggestionsToReview[0]);
    await a.promoteSuggestion(a.suggestionsToReview[0]);
    await settle();
    expect(u2.placeById(good.id)?.name, "Mang Ben's Goto");
    expect(u2.placeById(bad.id), isNull);
    expect(adminStore.officialPlaces[best.id]?.name, 'Old Bakery');
    expect(a.suggestionsToReview, isEmpty);
  });

  test('a suspended user can browse but not post, until it is lifted', () async {
    adminStore.accounts.add(const UserSummary(uid: 'u1', username: 'maria', displayName: 'Maria'));
    final a = await admin();
    await a.suspend(a.users.single, reason: 'spam');
    expect(a.isSuspended('u1'), isTrue);

    final u1 = await loggedIn('u1');
    expect(u1.isSuspended, isTrue);
    expect(u1.places, isNotEmpty); // still browses
    expect(() => u1.publishStory(place: u1.placeById('p4')!, text: 'spam'), throwsArgumentError);

    await a.unsuspend(a.users.single);
    await u1.refresh();
    await settle();
    expect(u1.isSuspended, isFalse);
    await u1.publishStory(place: u1.placeById('p4')!, text: 'Back again');
    expect(u1.myStories, hasLength(1));
  });

  test('reports: once per user; the admin removes or keeps the thing', () async {
    final u1 = await loggedIn('u1');
    await u1.publishStory(place: u1.placeById('p4')!, text: 'Buy cheap phones at my shop!!!');
    final a = await admin();
    await a.approveStory(a.pendingStories.single);
    final storyId = store.allStories.single.id;

    final u2 = await loggedIn('u2');
    await u2.report(kind: ReportKind.story, targetId: storyId, reason: ReportReason.spam, targetOwner: 'u1');
    expect(
      () => u2.report(kind: ReportKind.story, targetId: storyId, reason: ReportReason.spam),
      throwsA(isA<AlreadyReportedException>()),
    );
    final u3 = await loggedIn('u3');
    await u3.report(kind: ReportKind.story, targetId: storyId, reason: ReportReason.offensive, note: 'ad');

    await a.refresh();
    final group = a.reports.single;
    expect(group.reports, hasLength(2));
    expect(group.title, contains('by u1'));
    expect(group.target?.ownerUid, 'u1');

    await a.removeReported(group);
    expect(a.reports, isEmpty);
    expect(store.allStories, isEmpty);
    expect(store.reports, isEmpty);
  });

  test('missions, clues and announcements change for everyone', () async {
    final u1 = await loggedIn('u1');
    final first = u1.missionDefinitions.first;
    final a = await admin();

    await a.saveConfig(
      AppConfig(
        missions: {first.id: const MissionOverride(title: 'Try the goto', detail: 'Any goto stall', points: 40)},
        clues: const [MissionClue(clue: 'Where the bells ring', placeId: 'p1', radiusKm: 0.2)],
      ),
      what: 'missions',
    );
    await settle();
    expect(u1.missionDefinitions.first.title, 'Try the goto');
    expect(u1.missionDefinitions.first.points, 40);
    expect(u1.missionDefinitions.first.goal, first.goal); // the task stays
    expect(u1.missionClues.single.clue, 'Where the bells ring');

    await a.postAnnouncement('Festival this weekend!');
    await settle();
    expect(u1.announcements.single.text, 'Festival this weekend!');
    await a.endAnnouncement(a.announcements.single);
    await settle();
    expect(u1.announcements, isEmpty);

    await a.loadLog();
    expect(a.log.map((e) => e.action),
        ['Ended announcement', 'Posted announcement', 'Changed missions']);
  });

  test('older posts are published once, old test stories deleted', () async {
    const keep = Story(
        id: 'old1', placeName: 'Plaza', category: GemCategory.cultural, authorName: 'A',
        excerpt: 'x', distanceKm: 0, supportCount: 0, postedAgo: '', placeId: 'p1');
    const orphan = Story(
        id: 'old2', placeName: 'Fake', category: GemCategory.cultural, authorName: 'A',
        excerpt: 'x', distanceKm: 0, supportCount: 0, postedAgo: '', placeId: 'gone');
    adminStore.oldContent = const OldContent(stories: [keep, orphan], suggestionIds: ['sug_1']);
    final a = await admin();
    expect(a.oldContent.count, 3);

    await a.publishOldContent(deleteStories: [orphan]);
    expect(adminStore.published!.stories.map((s) => s.id), ['old1']);
    expect(adminStore.published!.suggestionIds, ['sug_1']);
    expect(adminStore.deletedOld.map((s) => s.id), ['old2']);
    expect(a.oldContent.isEmpty, isTrue);
  });

  testWidgets('a photo in review shows a placeholder to others', (tester) async {
    await tester.pumpWidget(Provider<PhotoService>.value(
      value: _InReviewPhotos(),
      child: const MaterialApp(home: SizedBox(width: 200, height: 150, child: StoredPhoto(photoId: 'x'))),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Photo in review'), findsOneWidget);
  });

  Future<(ContentProvider, AdminProvider)> pumpAdmin(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    late ContentProvider content;
    late AdminProvider a;
    await tester.runAsync(() async {
      content = await loggedIn('admin1');
      a = await admin();
    });
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: content),
        ChangeNotifierProvider.value(value: a),
        Provider<PhotoService>.value(value: _InReviewPhotos()),
      ],
      child: MaterialApp(theme: buildAppTheme(), home: const AdminScreen()),
    ));
    await tester.pumpAndSettle();
    return (content, a);
  }

  testWidgets('the admin app reviews a story and a place', (tester) async {
    await tester.runAsync(() async {
      final u1 = await loggedIn('u1');
      await u1.publishStory(place: u1.placeById('p4')!, text: 'Great lomi here');
      await u1.suggestPlace(
          name: "Mang Ben's Goto", category: GemCategory.streetFood, blurb: 'Goto since 1990.',
          lat: 13.77, lng: 121.07);
    });
    await pumpAdmin(tester);
    expect(find.text('Waiting for review'), findsOneWidget);
    expect(find.text('2'), findsWidgets);

    await tester.tap(find.widgetWithText(NavigationDestination, 'Review'));
    await tester.pumpAndSettle();
    expect(find.text('Great lomi here'), findsOneWidget);
    await tester.tap(find.text('Approve'));
    await tester.runAsync(settle);
    await tester.pumpAndSettle();
    expect(find.text('Stories (0)'), findsOneWidget);
    expect(store.allStories.single.pendingReview, isFalse);

    await tester.tap(find.text('Places (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Goto since 1990.'), findsOneWidget);
    await tester.tap(find.text('Approve'));
    await tester.runAsync(settle);
    await tester.pumpAndSettle();
    expect(find.text('Places (0)'), findsOneWidget);
    expect(store.suggested.single.pendingReview, isFalse);
  });

  testWidgets('the admin app suspends a user and shows reports and Manage', (tester) async {
    adminStore.accounts.add(const UserSummary(uid: 'u1', username: 'maria', displayName: 'Maria'));
    await tester.runAsync(() async {
      final u2 = await loggedIn('u2');
      await u2.report(kind: ReportKind.place, targetId: 'sug_x', reason: ReportReason.wrong);
    });
    await pumpAdmin(tester);

    await tester.tap(find.widgetWithText(NavigationDestination, 'Users'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Maria'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Suspend'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'spam');
    await tester.tap(find.widgetWithText(TextButton, 'Suspend'));
    await tester.runAsync(settle);
    await tester.pumpAndSettle();
    expect(store.suspended, {'u1'});
    expect(find.textContaining('Suspended'), findsWidgets);

    await tester.tap(find.widgetWithText(NavigationDestination, 'Reports'));
    await tester.pumpAndSettle();
    expect(find.text('Already deleted'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.runAsync(settle);
    await tester.pumpAndSettle();
    expect(find.text('No open reports.'), findsOneWidget);

    await tester.tap(find.widgetWithText(NavigationDestination, 'Manage'));
    await tester.pumpAndSettle();
    expect(find.text('Mystery clues'), findsOneWidget);
    expect(find.text('Announcements'), findsOneWidget);
    await tester.tap(find.text('Missions'));
    await tester.pumpAndSettle();
    expect(find.textContaining('pts'), findsWidgets);
  });
  testWidgets('a user reports someone else\'s story from the story page', (tester) async {
    late ContentProvider u2;
    await tester.runAsync(() async {
      final u1 = await loggedIn('u1');
      await u1.publishStory(place: u1.placeById('p4')!, text: 'Buy my phones');
      store.approveStory(store.allStories.single.id);
      u2 = await loggedIn('u2');
    });
    final story = u2.feedStories.firstWhere((s) => s.authorUid == 'u1');
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: u2,
      child: MaterialApp(theme: buildAppTheme(), home: StoryDetailScreen(story: story)),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Report story'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Spam or nonsense'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Report'));
    await tester.runAsync(settle);
    await tester.pumpAndSettle();
    expect(store.reports.values.single.reason, ReportReason.spam);
    expect(store.reports.values.single.targetOwner, 'u1');
    expect(find.text('Thanks. An admin will look at it.'), findsOneWidget);
  });
  test('a mission an admin adds shows for users and counts their check-ins', () async {
    final u1 = await loggedIn('u1');
    final a = await admin();
    await a.saveConfig(
      u1.config.copyWith(customMissions: const [
        CustomMission(
          id: 'c_1',
          title: 'Visit two cultural places',
          detail: 'Any two',
          points: 30,
          period: MissionPeriod.daily,
          task: MissionTask.checkInCultural,
          goal: 2,
        ),
      ]),
      what: 'missions',
    );
    await settle();
    expect(u1.missions.last.title, 'Visit two cultural places');
    final before = u1.points;

    final cultural = u1.places.where((p) => p.category == GemCategory.cultural).take(2).toList();
    await u1.checkIn(cultural[0]);
    expect(u1.missions.last.done, 1);
    final rewards = await u1.checkIn(cultural[1]);
    expect(u1.missions.last.isComplete, isTrue);
    expect(rewards.map((r) => r.title), contains('Visit two cultural places'));
    expect(u1.points - before, greaterThanOrEqualTo(30));

    // Deleting it takes it off the list.
    await a.saveConfig(u1.config.copyWith(customMissions: const []), what: 'missions');
    await settle();
    expect(u1.missions.where((m) => m.id == 'c_1'), isEmpty);
  });

  test('an admin edits or deletes published collection photos and collections', () async {
    final u1 = await loggedIn('u1');
    await u1.addCollectionPhoto(collectionId: builtInId, year: 1995, caption: 'Back then', photoId: 'ph1');
    await u1.addCollectionPhoto(
        newTitle: 'Our street', newKind: CollectionKind.values.first, year: 2001, caption: 'x', photoId: 'ph2');
    final a = await admin();
    for (final e in [...a.pendingEntries]) {
      await a.approveEntry(e);
    }
    final adminView = await loggedIn('admin1');
    final built = adminView.collectionById(builtInId)!;
    final added = built.timeline.singleWhere((e) => e.year == 1995);

    await a.editEntry(built, added, year: 1996, caption: 'Fixed caption');
    var u2 = await loggedIn('u2');
    expect(u2.collectionById(builtInId)!.timeline.singleWhere((e) => e.id == added.id).caption,
        'Fixed caption');

    await a.deleteEntry(built, added);
    u2 = await loggedIn('u2');
    expect(u2.collectionById(builtInId)!.timeline.where((e) => e.id == added.id), isEmpty);
    expect(u2.collectionById(builtInId), isNotNull); // the built-in years stay

    final ours = adminView.collections.singleWhere((c) => c.title == 'Our street');
    await a.renameCollection(ours, 'Rizal Avenue');
    u2 = await loggedIn('u2');
    expect(u2.collectionById(ours.id)!.title, 'Rizal Avenue');
    await a.deleteCollection(ours);
    u2 = await loggedIn('u2');
    expect(u2.collectionById(ours.id), isNull);
    expect(adminStore.logEntries.first.action, 'Deleted collection');
  });

  testWidgets('Manage > Missions adds a mission', (tester) async {
    final (_, _) = await pumpAdmin(tester);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Manage'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Missions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add mission'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Title'), 'Share two stories');
    await tester.enterText(find.widgetWithText(TextField, 'Description'), 'About any places');
    await tester.tap(find.text('Save'));
    await tester.runAsync(settle);
    await tester.pumpAndSettle();
    expect(adminStore.savedConfig.customMissions.single.title, 'Share two stories');
    expect(find.text('Share two stories'), findsOneWidget);
  });

  testWidgets('Manage > Collections lists collections', (tester) async {
    await pumpAdmin(tester);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Manage'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Collections'));
    await tester.pumpAndSettle();
    expect(find.byType(AdminCollectionsScreen), findsOneWidget);
    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();
    expect(find.byType(AdminCollectionScreen), findsOneWidget);
    expect(find.textContaining('built-in collection'), findsOneWidget);
  });
  test('badges an admin edits, adds or deletes change for users; earned ones stay', () async {
    final u1 = await loggedIn('u1');
    final original = u1.badges.length;
    final cultural = u1.places.firstWhere((p) => p.category == GemCategory.cultural);
    await u1.checkIn(cultural);

    final a = await admin();
    final edited = [
      for (final b in u1.badgeDefinitions)
        if (b.id != 'legend') b,
      const MissionBadge(
          id: 'b_1', name: 'First steps', icon: 'walk', rule: BadgeRule.allCheckIns, minimum: 1,
          howTo: 'Check in at 1 places'),
    ];
    await a.saveConfig(u1.config.copyWith(badges: edited), what: 'badges');
    await settle();
    expect(u1.badges.length, original); // one deleted, one added
    expect(u1.badges.any((b) => b.id == 'legend'), isFalse);
    final added = u1.badges.singleWhere((b) => b.id == 'b_1');
    expect(added.unlocked, isTrue); // already has a check-in

    // Back to the code's badges.
    await a.saveConfig(u1.config.copyWith(resetBadges: true), what: 'badges');
    await settle();
    expect(u1.badges.any((b) => b.id == 'legend'), isTrue);
  });

  testWidgets('Manage > Badges adds a badge with a picked icon', (tester) async {
    await pumpAdmin(tester);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Manage'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Badges'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add badge'));
    await tester.pumpAndSettle();
    expect(find.text('Icon: Miscellaneous'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Shutterbug');
    await tester.tap(find.byTooltip('Photographer (camera)'));
    await tester.pumpAndSettle();
    expect(find.text('Icon: Photographer (camera)'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.runAsync(settle);
    await tester.pumpAndSettle();
    final saved = adminStore.savedConfig.badges!.last;
    expect(saved.name, 'Shutterbug');
    expect(saved.icon, 'camera');
    expect(saved.howTo, 'Check in at 3 places');
    expect(find.text('Shutterbug'), findsOneWidget);
  });
}
