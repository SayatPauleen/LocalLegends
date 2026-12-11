import 'package:flutter_test/flutter_test.dart';
import 'package:local_legends/data/activity_store.dart';
import 'package:local_legends/data/sample_content_repository.dart';
import 'package:local_legends/data/sample_dashboard_repository.dart';
import 'package:local_legends/models/dashboard_models.dart';
import 'package:local_legends/providers/content_provider.dart';

/// D1: the real places of Batangas City.
void main() {
  final places = const SampleContentRepository().places();

  test('19 places with unique ids, names and all three categories', () {
    expect(places, hasLength(19));
    expect(places.map((p) => p.id).toSet(), hasLength(19));
    expect(places.map((p) => p.name).toSet(), hasLength(19));
    for (final c in GemCategory.values) {
      expect(places.where((p) => p.category == c), isNotEmpty, reason: c.label);
    }
    for (final p in places) {
      expect(p.blurb, isNotEmpty, reason: p.name);
    }
  });

  test('every place is in Batangas City', () {
    for (final p in places) {
      expect(p.lat, inInclusiveRange(13.60, 13.85), reason: p.name);
      expect(p.lng, inInclusiveRange(120.95, 121.15), reason: p.name);
      // Without GPS, the distance is measured from downtown.
      expect(p.distanceKm, distanceFromCenterKm(p.lat, p.lng));
    }
  });

  test('each Mystery clue points to a real place of its category', () {
    final clues = SampleDashboardRepository().load().missionClues;
    final expected = [GemCategory.streetFood, GemCategory.smallBusiness, GemCategory.cultural];
    for (var i = 0; i < clues.length; i++) {
      final place = places.firstWhere((p) => p.id == clues[i].placeId);
      expect(place.category, expected[i], reason: clues[i].clue);
    }
  });

  test('distance and story count are not saved to Firestore', () {
    final m = placeToMap(places.first);
    expect(m.keys, containsAll(['name', 'category', 'blurb', 'lat', 'lng']));
    expect(m.containsKey('distanceKm'), isFalse);
    expect(m.containsKey('storyCount'), isFalse);
    final back = placeFromMap('p1', m);
    expect(back.distanceKm, places.first.distanceKm);
  });

  test('the upload runs only when Firestore differs from the code', () {
    final c = ContentProvider(store: MemoryActivityStore());
    expect(c.placesDifferFromCode(places), isFalse);
    expect(c.placesDifferFromCode([]), isTrue);
    expect(c.placesDifferFromCode(places.sublist(1)), isTrue);
  });

  test('supports of removed sample places are not counted', () async {
    final store = MemoryActivityStore()
      ..seed('u1', {
        'supported': ['p1', 'old-sample-place'],
      });
    final c = ContentProvider(store: store)..attachUser('u1', 'Pauleen');
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(c.supportedCount, 1);
  });
}
