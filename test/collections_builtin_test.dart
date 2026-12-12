import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_legends/data/activity_store.dart';
import 'package:local_legends/data/sample_content_repository.dart';
import 'package:local_legends/models/app_models.dart';
import 'package:local_legends/providers/content_provider.dart';
import 'package:local_legends/screens/collection_detail_screen.dart';
import 'package:provider/provider.dart';

/// The built-in Batangas City collections and their photos.
void main() {
  final builtIn = const SampleContentRepository().collections();

  test('five real Batangas City collections, years in order', () {
    expect(builtIn.map((c) => c.title), [
      'Minor Basilica of the Immaculate Conception',
      'Batangas Provincial Capitol',
      'Plaza Mabini',
      'Batangas Port',
      'Batangas City downtown',
    ]);
    for (final c in builtIn) {
      expect(c.id, startsWith(builtInCollectionPrefix));
      final years = c.timeline.map((e) => e.year).toList();
      expect(years, [...years]..sort(), reason: c.title);
    }
  });

  test('every bundled photo exists and is listed in pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('- assets/collections/'));
    for (final c in builtIn) {
      for (final e in c.timeline) {
        if (e.asset != null) expect(File(e.asset!).existsSync(), isTrue, reason: e.asset);
      }
    }
  });

  test('a photo a user adds to a built-in collection joins its timeline', () async {
    final store = MemoryActivityStore();
    final c = ContentProvider(store: store, clock: () => DateTime(2026, 12, 12, 10));
    c.attachUser('u1', 'Pauleen');
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    await c.addCollectionPhoto(
      collectionId: '${builtInCollectionPrefix}port',
      year: 1999,
      caption: 'Waiting for the boat to Mindoro.',
      photoId: 'ph1',
    );

    final port = c.collectionById('${builtInCollectionPrefix}port')!;
    expect(port.title, 'Batangas Port');
    expect(port.timeline.map((e) => e.year), [1956, 1999, 2005, 2008, 2024]);
    // Merged into the built-in card, not shown as a second collection.
    expect(c.collections.where((x) => x.id == port.id), hasLength(1));
  });

  test('undated built-in years show a word instead of a year', () {
    final downtown = builtIn.firstWhere((c) => c.title == 'Batangas City downtown');
    expect(downtown.timeline.map((e) => e.yearText),
        ['1909', '1969', 'For decades', 'Later', '2020']);
    expect(downtown.rangeText, '1909–2020');
  });

  test('old test collections saved in Firestore are hidden', () async {
    final store = MemoryActivityStore()
      ..collections = [
        for (final title in ['Alangilan town plaza', 'Batangas City downtown', 'Plaza Mabini', 'Old Market'])
          TransformationCollection(
            id: title,
            title: title,
            kind: CollectionKind.town,
            timeline: const [TimelineEntry(year: 2000, caption: 'x')],
          ),
      ];
    final c = ContentProvider(store: store);
    c.attachUser('u1', 'Pauleen');
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    final community =
        c.collections.where((x) => !x.id.startsWith(builtInCollectionPrefix)).map((x) => x.title);
    expect(community, ['Old Market']);
    // The built-in ones with the same names are still there, once each.
    expect(c.collections.where((x) => x.title == 'Batangas City downtown'), hasLength(1));
    expect(c.collections.where((x) => x.title == 'Plaza Mabini'), hasLength(1));
  });

  testWidgets('the collection page shows the photo credits', (tester) async {
    tester.view.physicalSize = const Size(1080, 9000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    final c = ContentProvider(store: MemoryActivityStore());
    c.attachUser('u1', 'Pauleen');
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: c,
      child: const MaterialApp(
        home: CollectionDetailScreen(collectionId: '${builtInCollectionPrefix}capitol'),
      ),
    ));
    await tester.pump();

    // The title, and the link to the place of the same name.
    expect(find.text('Batangas Provincial Capitol'), findsWidgets);
    expect(find.textContaining('Photo: United States National Archives, 1935'), findsOneWidget);
    expect(find.byType(Image), findsWidgets);
  });
}
