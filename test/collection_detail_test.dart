import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:local_legends/data/activity_store.dart';
import 'package:local_legends/models/app_models.dart';
import 'package:local_legends/providers/content_provider.dart';
import 'package:local_legends/screens/collection_detail_screen.dart';
import 'package:local_legends/screens/collections_screen.dart';

/// C3: the page for one collection.
void main() {
  late ContentProvider content;

  Future<void> pump(WidgetTester tester, Widget home) async {
    // Tall, so the store's collection below the built-in ones is built.
    tester.view.physicalSize = const Size(1080, 9000);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    final store = MemoryActivityStore()
      ..collections = [
        const TransformationCollection(
          id: 'c1',
          title: "Aling Rosa's Lomi House",
          kind: CollectionKind.business,
          timeline: [
            TimelineEntry(year: 1998, caption: 'One pot and a bench.'),
            TimelineEntry(year: 2024, caption: 'Now with ten tables.'),
          ],
        ),
      ];
    content = ContentProvider(store: store);
    content.attachUser('u1', 'Pauleen');
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: content,
      child: MaterialApp(home: Scaffold(body: home)),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('tapping a card opens the collection with every year', (tester) async {
    await pump(tester, const CollectionsScreen());
    await tester.tap(find.text("Aling Rosa's Lomi House"));
    await tester.pumpAndSettle();

    expect(find.byType(CollectionDetailScreen), findsOneWidget);
    expect(find.text('2 eras · 1998–2024'), findsOneWidget);
    expect(find.text('One pot and a bench.'), findsOneWidget);
    expect(find.text('Now with ten tables.'), findsOneWidget);
    expect(find.text('Add a photo'), findsOneWidget);
  });

  testWidgets('a missing collection says "Collection not found."', (tester) async {
    await pump(tester, const CollectionDetailScreen(collectionId: 'gone'));
    expect(find.text('Collection not found.'), findsOneWidget);
  });
}
