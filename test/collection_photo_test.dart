import 'package:flutter_test/flutter_test.dart';
import 'package:local_legends/data/activity_store.dart';
import 'package:local_legends/models/app_models.dart';
import 'package:local_legends/providers/content_provider.dart';

/// P11: adding a then/now photo to a collection, and weekly mission w2.
void main() {
  late MemoryActivityStore store;
  late DateTime now;

  Future<ContentProvider> loggedIn({String uid = 'u1'}) async {
    final c = ContentProvider(store: store, clock: () => now);
    c.attachUser(uid, 'Pauleen');
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    return c;
  }

  setUp(() {
    store = MemoryActivityStore()
      ..collections = [
        const TransformationCollection(
          id: 'c1',
          title: "Aling Rosa's Lomi House",
          kind: CollectionKind.business,
          timeline: [TimelineEntry(year: 1998, caption: 'One pot and a bench.')],
        ),
      ];
    now = DateTime(2026, 12, 10, 10); // a Thursday
  });

  test('the built-in collections come first, then the ones from the store', () async {
    final c = await loggedIn();
    final ids = c.collections.map((x) => x.id).toList();
    expect(ids.last, 'c1');
    expect(ids.where((id) => !id.startsWith(builtInCollectionPrefix)), ['c1']);
    expect(ids.first, startsWith(builtInCollectionPrefix));
    expect(c.collectionById('c1')!.timeline.single.year, 1998);
    expect(c.collectionById('nope'), isNull);
  });

  test('adding a photo saves the entry, sorted by year, and completes w2 once', () async {
    final c = await loggedIn();
    final first = await c.addCollectionPhoto(
      collectionId: 'c1',
      year: 1985,
      caption: 'Before the shop.',
      photoId: 'ph1',
    );
    expect(first.single.title, 'Add a photo to a Neighborhood Collection');
    expect(first.single.points, 100);
    expect(c.points, 100);
    expect(c.missions.firstWhere((m) => m.id == 'w2').isComplete, isTrue);

    final years = c.collectionById('c1')!.timeline.map((e) => e.year).toList();
    expect(years, [1985, 1998]);
    expect(c.collectionById('c1')!.timeline.first.photoId, 'ph1');

    // Second photo the same week: saved, but no more points.
    final second = await c.addCollectionPhoto(
      collectionId: 'c1',
      year: 2026,
      caption: 'Now.',
      photoId: 'ph2',
    );
    expect(second, isEmpty);
    expect(c.points, 100);
    expect(store.completionsOf('u1'), contains('w2_2026-12-07'));
  });

  test('starting a new collection adds it to the list', () async {
    final c = await loggedIn();
    await c.addCollectionPhoto(
      newTitle: 'Calicanto Bridge',
      newKind: CollectionKind.town,
      year: 1950,
      caption: 'The old stone bridge.',
      photoId: 'ph3',
    );
    final added = c.collections.firstWhere((x) => x.title == 'Calicanto Bridge');
    expect(added.kind, CollectionKind.town);
    expect(added.timeline.single.photoId, 'ph3');
  });

  test('bad input is rejected and nothing is saved', () async {
    final c = await loggedIn();
    await expectLater(
      () => c.addCollectionPhoto(collectionId: 'c1', year: 1998, caption: '  ', photoId: 'p'),
      throwsArgumentError,
    );
    await expectLater(
      () => c.addCollectionPhoto(collectionId: 'c1', year: 2099, caption: 'Future', photoId: 'p'),
      throwsArgumentError,
    );
    await expectLater(
      () => c.addCollectionPhoto(newTitle: '', year: 1998, caption: 'Hi', photoId: 'p'),
      throwsArgumentError,
    );
    expect(c.collectionById('c1')!.timeline, hasLength(1));
    expect(c.points, 0);
  });
}