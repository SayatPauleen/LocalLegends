import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:local_legends/data/activity_store.dart';
import 'package:local_legends/models/app_models.dart';
import 'package:local_legends/models/dashboard_models.dart';
import 'package:local_legends/providers/content_provider.dart';
import 'package:local_legends/providers/tab_navigator.dart';
import 'package:local_legends/services/directions.dart';
import 'package:local_legends/services/location_service.dart';
import 'package:local_legends/services/mystery_check.dart';
import 'package:local_legends/services/visit_check.dart';

/// Checks that the Home features are connected: one action updates points,
/// missions, badges and the other tabs, and everything is saved.
void main() {
  late MemoryActivityStore store;
  late DateTime now;

  Future<ContentProvider> loggedIn({String uid = 'u1'}) async {
    final c = ContentProvider(store: store, clock: () => now);
    c.attachUser(uid, 'Pauleen');
    // Let the microtask load finish.
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    return c;
  }

  Place place(ContentProvider c, GemCategory category) =>
      c.places.firstWhere((p) => p.category == category);

  /// Standing right at a place.
  LatLng at(Place p) => LatLng(p.lat, p.lng);

  setUp(() {
    store = MemoryActivityStore();
    now = DateTime(2026, 11, 24, 10); // a Tuesday
  });

  test('a new user starts at 0 points, level 1, no badges', () async {
    final c = await loggedIn();
    expect(c.points, 0);
    expect(c.level, 1);
    expect(c.badgesUnlocked, 0);
    expect(c.isLoading, isFalse);
  });

  test('Support awards the daily mission once and counts in stats', () async {
    final c = await loggedIn();
    final first = await c.toggleSupport('p1');
    expect(first.single.points, 20);
    expect(c.supportedCount, 1);

    await c.toggleSupport('p1'); // un-support
    final again = await c.toggleSupport('p1');
    expect(again, isEmpty); // mission already done today
    expect(c.points, 20);
  });

  test('posting a story shows on Home and Profile and gives points', () async {
    final c = await loggedIn();
    final lomi = c.placeById('p1')!;
    final rewards =
        await c.publishStory(place: lomi, text: 'Best lomi in town.', photoIds: ['ph1']);

    expect(rewards.first.points, 30);
    expect(c.myStories, hasLength(1));
    expect(c.feedStories.first.excerpt, 'Best lomi in town.');
    expect(c.storiesForPlace(lomi).first.authorName, 'Pauleen');
    expect(c.badges.firstWhere((b) => b.icon == 'story').unlocked, isTrue);
  });

  test('story photos: kept on the story, d2 needs at least one, max 5', () async {
    final c = await loggedIn();
    final p = c.places.first;

    final none = await c.publishStory(place: p, text: 'No photos');
    expect(none, isEmpty); // d2 asks for a photo
    expect(c.myStories.single.photoIds, isEmpty);

    final withPhotos = await c.publishStory(place: p, text: 'Two photos', photoIds: ['a', 'b']);
    expect(withPhotos.single.points, 30);
    expect(c.myStories.first.photoIds, ['a', 'b']);

    await expectLater(
      c.publishStory(place: p, text: 'Too many', photoIds: ['1', '2', '3', '4', '5', '6']),
      throwsArgumentError,
    );
  });

  test('story photo ids survive saving to Firestore and back', () {
    final s = Story(
      id: '',
      placeName: 'Lomi stall',
      category: GemCategory.streetFood,
      authorName: 'Pauleen',
      excerpt: 'Hi',
      distanceKm: 1,
      supportCount: 0,
      postedAgo: 'Just now',
      photoIds: const ['a', 'b'],
    );
    expect(storyFromMap('s1', storyToMap(s)).photoIds, ['a', 'b']);
    // Stories saved before photos existed.
    final old = Map.of(storyToMap(s))..remove('photoIds');
    expect(storyFromMap('s2', old).photoIds, isEmpty);
  });

  test('a draft keeps its saved photos after logging back in', () async {
    final c = await loggedIn();
    await c.saveDraft(place: c.places.first, text: 'Later', photoIds: ['a']);
    final again = await loggedIn();
    expect(again.drafts.single.photoIds, ['a']);
  });

  test('Support tracker: grouped by month, saved, un-support removes it', () async {
    final c = await loggedIn();
    await c.toggleSupport('p1'); // November 2026
    now = DateTime(2026, 12, 3, 9);
    await c.toggleSupport('p2'); // December
    await c.toggleSupport('p4');

    var months = c.supportByMonth;
    expect(months.map((m) => m.month), [DateTime(2026, 12), DateTime(2026, 11)]);
    expect(months.first.places.map((p) => p.id), containsAll(['p2', 'p4']));
    expect(c.supportedSince('p1'), DateTime(2026, 11, 24, 10));

    final again = await loggedIn();
    expect(again.supportByMonth.first.places, hasLength(2));

    await again.toggleSupport('p1'); // un-support
    expect(again.supportedSince('p1'), isNull);
    months = again.supportByMonth;
    expect(months.single.month, DateTime(2026, 12));
  });

  test('Support tracker: supports saved before dates go under "Earlier"', () async {
    store.seed('u1', {
      'supported': ['p1', 'p2'],
    });
    final c = await loggedIn();
    final months = c.supportByMonth;
    expect(months.single.month, isNull);
    expect(months.single.places, hasLength(2));
    expect(c.supportedCount, 2);
  });

  test('empty stories are rejected', () async {
    final c = await loggedIn();
    await expectLater(
      c.publishStory(place: c.places.first, text: '   '),
      throwsArgumentError,
    );
  });

  test('check in counts once a day and completes street food mission', () async {
    final c = await loggedIn();
    final food = place(c, GemCategory.streetFood);
    final r1 = await c.checkIn(food);
    expect(r1.single.points, 50);
    expect(c.checkedInToday(food.id), isTrue);
    expect(await c.checkIn(food), isEmpty);
  });

  test('three daily missions also move weekly mission w3', () async {
    final c = await loggedIn();
    await c.toggleSupport('p1'); // d3
    await c.checkIn(place(c, GemCategory.streetFood)); // d1
    await c.publishStory(place: c.places.first, text: 'Hello', photoIds: ['ph1']); // d2
    final w3 = c.missions.firstWhere((m) => m.id == 'w3');
    expect(w3.done, 3);
    expect(c.dailyMissionsDone, 3);
  });

  test('Mystery Mission: accept, find, +60 pts for street food, done for today', () async {
    final c = await loggedIn();
    final clue = c.currentClue;
    expect(c.currentCluePlace?.category, GemCategory.streetFood);
    expect(c.currentMysteryPoints, 60);
    await c.acceptMystery();
    expect(c.mysteryAccepted, isTrue);

    final result = await c.completeMystery(userLocation: at(c.currentCluePlace!));
    expect(result.check, MysteryCheck.ok);
    expect(result.rewards.first.points, 60);
    // It also checks in at the lomi stall (p1), which completes d1 (+50).
    expect(c.checkedInToday('p1'), isTrue);
    expect(result.rewards.map((r) => r.points), [60, 50]);
    expect(c.points, 110);
    expect(c.mysteryDoneToday, isTrue);
    // The card shows what was earned, not what the next clue is worth.
    expect(c.currentMysteryPoints, 60);
    expect(c.currentClue, isNot(same(clue)));
    expect(c.badges.firstWhere((b) => b.icon == 'mystery').unlocked, isTrue);

    await c.acceptMystery(); // not again today
    expect(c.mysteryAccepted, isFalse);
  });

  test('mystery points follow the clue place: 60 / 80 / 100', () async {
    expect(ContentProvider.mysteryPointsFor(GemCategory.streetFood), 60);
    expect(ContentProvider.mysteryPointsFor(GemCategory.smallBusiness), 80);
    expect(ContentProvider.mysteryPointsFor(GemCategory.cultural), 100);

    final c = await loggedIn();
    final seen = <GemCategory, int>{};
    for (var i = 0; i < c.missionClues.length; i++) {
      seen[c.currentCluePlace!.category] = c.currentMysteryPoints;
      await c.nextClue();
    }
    expect(seen, {
      GemCategory.streetFood: 60,
      GemCategory.smallBusiness: 80,
      GemCategory.cultural: 100,
    });
  });

  test('cultural mystery gives +100 and the earned points load again', () async {
    final c = await loggedIn();
    await c.nextClue();
    await c.nextClue(); // the heritage mural clue
    expect(c.currentCluePlace?.category, GemCategory.cultural);
    await c.acceptMystery();
    await c.completeMystery(userLocation: at(c.currentCluePlace!));
    expect(c.points, 100);

    final again = await loggedIn();
    expect(again.mysteryDoneToday, isTrue);
    expect(again.currentMysteryPoints, 100);
    expect(again.points, 100);
  });

  test('liveDistanceKm: GPS distance, or the stored one without GPS', () async {
    final c = await loggedIn();
    final p = c.places.first;
    expect(liveDistanceKm(p, null), p.distanceKm);
    expect(liveDistanceKm(p, at(p)), 0);
    // About 3.3 km north of the place.
    expect(liveDistanceKm(p, LatLng(p.lat + 0.03, p.lng)), closeTo(3.3, 0.1));
  });

  test('directions link goes to the place in Google Maps', () async {
    final c = await loggedIn();
    final p = c.places.first;
    final uri = directionsUri(p);
    expect(uri.host, 'www.google.com');
    expect(uri.path, '/maps/dir/');
    expect(uri.queryParameters, {'api': '1', 'destination': '${p.lat},${p.lng}'});
  });

  test('checkVisit: the rules, without GPS', () {
    expect(checkVisit(checkedInToday: false, distanceKm: 0.05), VisitCheck.ok);
    expect(checkVisit(checkedInToday: false, distanceKm: 0.2), VisitCheck.ok); // the edge
    expect(checkVisit(checkedInToday: false, distanceKm: 0.21), VisitCheck.tooFar);
    expect(checkVisit(checkedInToday: false, distanceKm: null), VisitCheck.noLocation);
    expect(checkVisit(checkedInToday: true, distanceKm: 0.05), VisitCheck.alreadyToday);
  });

  test('"I visited" at the place checks in and completes d1', () async {
    final c = await loggedIn();
    final stall = place(c, GemCategory.streetFood);
    final result = await c.visitPlace(stall, userLocation: at(stall));
    expect(result.check, VisitCheck.ok);
    expect(result.rewards.single.completionId, startsWith('d1_'));
    expect(c.checkedInToday(stall.id), isTrue);
    expect(c.checkInsFor(GemCategory.streetFood), 1);

    final again = await c.visitPlace(stall, userLocation: at(stall));
    expect(again.check, VisitCheck.alreadyToday);
    expect(c.checkInsFor(GemCategory.streetFood), 1);
  });

  test('"I visited" from far away or without location records nothing', () async {
    final c = await loggedIn();
    final stall = place(c, GemCategory.streetFood);
    // About 330 m north of the stall.
    final far = await c.visitPlace(stall, userLocation: LatLng(stall.lat + 0.003, stall.lng));
    expect(far.check, VisitCheck.tooFar);
    final none = await c.visitPlace(stall, userLocation: null);
    expect(none.check, VisitCheck.noLocation);

    expect(c.checkedInToday(stall.id), isFalse);
    expect(c.checkInsFor(GemCategory.streetFood), 0);
    expect(c.points, 0);
  });

  test('checkMystery: the rules, without GPS', () {
    MysteryCheck run({
      bool accepted = true,
      String acceptedDay = '2026-11-24',
      bool placeKnown = true,
      double? distanceKm = 0.2,
    }) =>
        checkMystery(
          accepted: accepted,
          acceptedDay: acceptedDay,
          today: '2026-11-24',
          placeKnown: placeKnown,
          distanceKm: distanceKm,
          radiusKm: 1.5,
        );

    expect(run(), MysteryCheck.ok);
    expect(run(distanceKm: 1.5), MysteryCheck.ok); // right on the edge
    expect(run(distanceKm: 1.51), MysteryCheck.tooFar);
    expect(run(distanceKm: null), MysteryCheck.noLocation);
    expect(run(placeKnown: false), MysteryCheck.unknownPlace);
    expect(run(acceptedDay: '2026-11-23'), MysteryCheck.expired);
    expect(run(accepted: false), MysteryCheck.notAccepted);
    // Expired wins even without location, so no location prompt is needed.
    expect(run(acceptedDay: '2026-11-23', distanceKm: null), MysteryCheck.expired);
  });

  test('too far from the place: nothing is awarded, mystery stays open', () async {
    final c = await loggedIn();
    await c.acceptMystery();
    final p = c.currentCluePlace!;
    // About 3.3 km north of the lomi stall; its radius is 1.5 km.
    final result = await c.completeMystery(userLocation: LatLng(p.lat + 0.03, p.lng));
    expect(result.check, MysteryCheck.tooFar);
    expect(mysteryCheckMessage(result.check), 'You are too far from the place.');
    expect(result.rewards, isEmpty);
    expect(c.points, 0);
    expect(c.mysteryAccepted, isTrue);
    expect(c.mysteryDoneToday, isFalse);
  });

  test('no location: nothing is awarded, mystery stays open', () async {
    final c = await loggedIn();
    await c.acceptMystery();
    final result = await c.completeMystery(userLocation: null);
    expect(result.check, MysteryCheck.noLocation);
    expect(c.points, 0);
    expect(c.mysteryAccepted, isTrue);
  });

  test('accepted yesterday: "Mission expired." and it is cleared', () async {
    final c = await loggedIn();
    await c.acceptMystery();
    now = now.add(const Duration(days: 1));

    final result = await c.completeMystery(userLocation: at(c.currentCluePlace!));
    expect(result.check, MysteryCheck.expired);
    expect(mysteryCheckMessage(result.check), 'Mission expired.');
    expect(c.points, 0);
    expect(c.mysteryAccepted, isFalse);

    // Cleared in the saved data too, and a new one can be accepted.
    final again = await loggedIn();
    expect(again.mysteryAccepted, isFalse);
    await again.acceptMystery();
    expect(again.mysteryAccepted, isTrue);
  });

  test('an open mystery saved before acceptedDay existed does not expire', () async {
    store.seed('u1', {
      'mystery': {'clueIndex': 0, 'accepted': true},
    });
    final c = await loggedIn();
    expect(c.mysteryAccepted, isTrue);
    final result = await c.completeMystery(userLocation: at(c.currentCluePlace!));
    expect(result.check, MysteryCheck.ok);
  });

  MissionBadge badge(ContentProvider c, String id) => c.badges.firstWhere((b) => b.id == id);

  test('there are 6 badges and the sample data unlocks none of them', () async {
    final c = await loggedIn();
    expect(c.badges, hasLength(6));
    expect(c.badges.where((b) => b.unlocked), isEmpty);
    expect(c.badges.every((b) => b.howTo.isNotEmpty), isTrue);
  });

  test('3 street food check-ins unlock Street Food Scout', () async {
    final c = await loggedIn();
    final foods = c.places.where((p) => p.category == GemCategory.streetFood).toList();
    await c.checkIn(foods[0]);
    await c.checkIn(foods[1]);
    expect(badge(c, 'street_food_scout').unlocked, isFalse); // 2 of 3

    now = now.add(const Duration(days: 1)); // same place counts again tomorrow
    await c.checkIn(foods[0]);
    expect(c.checkInsFor(GemCategory.streetFood), 3);
    expect(badge(c, 'street_food_scout').unlocked, isTrue);
    expect(badge(c, 'street_food_scout').earnedAt, now);
  });

  test('a completed mission is saved once, with its id', () async {
    final c = await loggedIn();
    final rewards = await c.toggleSupport('p1');
    expect(rewards.single.completionId, 'd3_2026-11-24');
    expect(store.completionsOf('u1'), {'d3_2026-11-24'});
    expect((await store.loadActivity('u1'))['points'], 20);
  });

  test('two phones complete the same mission: points count once', () async {
    final phoneA = await loggedIn();
    final phoneB = await loggedIn(); // same account, loaded before A's action

    final a = await phoneA.toggleSupport('p1');
    expect(a.single.points, 20);
    expect(phoneA.points, 20);

    final b = await phoneB.toggleSupport('p2'); // d3 again, same day
    expect(b, isEmpty); // no reward pop-up
    expect(phoneB.points, 0); // taken back
    expect(store.completionsOf('u1'), {'d3_2026-11-24'});

    final again = await loggedIn();
    expect(again.points, 20);
    // Other fields are still "last save wins": B's list replaced A's.
    expect(again.isSupported('p2'), isTrue);
  });

  test("a stale phone's plain save doesn't overwrite the points", () async {
    final phoneA = await loggedIn();
    final phoneB = await loggedIn();
    await phoneA.toggleSupport('p1'); // +20 saved
    await phoneB.saveDraft(place: phoneB.places.first, text: 'later'); // B still shows 0

    final again = await loggedIn();
    expect(again.points, 20);
  });

  test('a failed save keeps the completion and sends it next time', () async {
    final c = await loggedIn();
    store.failNextSave = true;
    final rewards = await c.toggleSupport('p1');
    expect(rewards.single.points, 20); // shown right away
    expect(c.points, 20);
    expect(c.syncError, isNotNull);
    expect(store.completionsOf('u1'), isEmpty);

    await c.saveDraft(place: c.places.first, text: 'next save');
    expect(c.syncError, isNull);
    expect(store.completionsOf('u1'), {'d3_2026-11-24'});
    expect((await store.loadActivity('u1'))['points'], 20);
  });

  test('mystery and weekly completions get their own ids', () async {
    final c = await loggedIn();
    await c.acceptMystery();
    await c.completeMystery(userLocation: at(c.currentCluePlace!));
    expect(store.completionsOf('u1'), {'d1_2026-11-24', 'mystery_2026-11-24'});

    // w1 needs 3 small business check-ins; the week started Monday 11-23.
    final shop = place(c, GemCategory.smallBusiness);
    for (var i = 0; i < 3; i++) {
      await c.checkIn(shop);
      now = now.add(const Duration(days: 1));
    }
    expect(store.completionsOf('u1'), contains('w1_2026-11-23'));
  });

  test('500 pts unlocks Legend', () async {
    store.seed('u1', {'points': 490});
    final c = await loggedIn();
    expect(badge(c, 'legend').unlocked, isFalse);

    await c.toggleSupport('p1'); // +20 -> 510
    expect(c.points, 510);
    expect(badge(c, 'legend').unlocked, isTrue);
  });

  test('Local Patron stays earned after un-supporting, also after log in', () async {
    final c = await loggedIn();
    await c.toggleSupport('p1');
    await c.toggleSupport('p2');
    await c.toggleSupport('p3');
    expect(badge(c, 'local_patron').unlocked, isTrue);
    final earnedAt = badge(c, 'local_patron').earnedAt;
    expect(earnedAt, isNotNull);

    await c.toggleSupport('p1'); // un-support: only 2 left
    expect(c.supportedCount, 2);
    expect(badge(c, 'local_patron').unlocked, isTrue);

    now = now.add(const Duration(days: 2));
    final again = await loggedIn();
    expect(badge(again, 'local_patron').unlocked, isTrue);
    expect(badge(again, 'local_patron').earnedAt, earnedAt);
  });

  test('badges are per user and cleared on log out', () async {
    final c = await loggedIn();
    await c.publishStory(place: c.places.first, text: 'Mine');
    expect(badge(c, 'first_story').unlocked, isTrue);

    c.attachUser(null, 'Explorer');
    expect(c.badgesUnlocked, 0);

    final friend = await loggedIn(uid: 'u2');
    expect(badge(friend, 'first_story').unlocked, isFalse);
  });

  test('daily progress resets the next day, points stay', () async {
    final c = await loggedIn();
    await c.toggleSupport('p1');
    expect(c.dailyMissionsDone, 1);

    now = now.add(const Duration(days: 1));
    expect(c.dailyMissionsDone, 0);
    expect(c.points, 20);
    expect(c.mysteryDoneToday, isFalse);
  });

  test('drafts: save, continue, post removes the draft', () async {
    final c = await loggedIn();
    final p = c.places.first;
    final id = await c.saveDraft(place: p, text: 'Half a story');
    expect(c.drafts.single.text, 'Half a story');

    await c.saveDraft(draftId: id, place: p, text: 'A longer story');
    expect(c.drafts.single.text, 'A longer story');

    await c.publishStory(place: p, text: 'A longer story', fromDraftId: id);
    expect(c.drafts, isEmpty);
  });

  test('everything is saved and loads again after logging back in', () async {
    final c = await loggedIn();
    await c.toggleSupport('p4');
    await c.saveDraft(place: c.places.first, text: 'Saved for later');
    await c.publishStory(place: c.places.first, text: 'Posted');

    final again = await loggedIn();
    expect(again.isSupported('p4'), isTrue);
    expect(again.points, c.points);
    expect(again.drafts.single.text, 'Saved for later');
    expect(again.myStories, hasLength(1));
  });

  test('logging out clears the screen data', () async {
    final c = await loggedIn();
    await c.toggleSupport('p1');
    c.attachUser(null, 'Explorer');
    expect(c.supportedCount, 0);
    expect(c.points, 0);
  });

  test('another user sees my story once approved, never my points', () async {
    final me = await loggedIn();
    await me.publishStory(place: me.places.first, text: 'Shared with everyone');
    await me.toggleSupport('p2');

    // Waiting for an admin: only I see it, marked in review.
    expect(me.feedStories.first.pendingReview, isTrue);
    var friend = await loggedIn(uid: 'u2');
    expect(friend.feedStories.where((s) => s.excerpt == 'Shared with everyone'), isEmpty);

    store.approveStory(store.allStories.first.id);
    friend = await loggedIn(uid: 'u2');
    expect(friend.feedStories.first.excerpt, 'Shared with everyone');
    expect(friend.feedStories.first.pendingReview, isFalse);
    expect(friend.myStories, isEmpty);
    expect(friend.isSupported('p2'), isFalse);
  });

  test('TabNavigator hands the Home search to Explore once', () {
    final nav = TabNavigator();
    nav.openExplore(query: 'lomi', category: GemCategory.streetFood);
    expect(nav.index, HomeTabs.explore);
    final search = nav.takeExploreSearch();
    expect(search?.query, 'lomi');
    expect(search?.category, GemCategory.streetFood);
    expect(nav.takeExploreSearch(), isNull);
  });

  test('MissionReward totals', () {
    const rewards = [
      MissionReward(title: 'a', points: 20),
      MissionReward(title: 'b', points: 30),
    ];
    expect(rewards.fold<int>(0, (s, r) => s + r.points), 50);
  });
}
