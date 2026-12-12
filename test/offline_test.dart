import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:local_legends/data/activity_store.dart';
import 'package:local_legends/models/app_models.dart';
import 'package:local_legends/providers/content_provider.dart';
import 'package:local_legends/screens/collections_screen.dart';

/// C4: the offline notice and empty messages.
void main() {
  late MemoryActivityStore store;

  ContentProvider loggedIn({Duration delay = const Duration(milliseconds: 30)}) =>
      ContentProvider(store: store, offlineDelay: delay)..attachUser('u1', 'Pauleen');

  Future<void> wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

  setUp(() => store = MemoryActivityStore());

  test('offline only after the delay, and gone when back online', () async {
    final c = loggedIn();
    store.online.add(false);
    await wait(5);
    expect(c.isOffline, isFalse); // not yet: could be the app starting
    await wait(60);
    expect(c.isOffline, isTrue);

    store.online.add(true);
    await wait(5);
    expect(c.isOffline, isFalse);
  });

  test('a short drop does not show the notice', () async {
    final c = loggedIn();
    store.online.add(false);
    await wait(5);
    store.online.add(true);
    await wait(60);
    expect(c.isOffline, isFalse);
  });

  test('logging out clears the offline state', () async {
    final c = loggedIn();
    store.online.add(false);
    await wait(60);
    expect(c.isOffline, isTrue);
    c.attachUser(null, 'Explorer');
    expect(c.isOffline, isFalse);
  });

  testWidgets('Collections shows the notice offline and a message when empty', (tester) async {
    late ContentProvider c;
    await tester.runAsync(() async {
      store.collections = [
        const TransformationCollection(
          id: 'c1',
          title: 'Old Market',
          kind: CollectionKind.town,
          timeline: [TimelineEntry(year: 1990, caption: 'Wooden stalls.')],
        ),
      ];
      c = loggedIn(delay: Duration.zero);
      await wait(10);
    });
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: c,
      child: const MaterialApp(home: Scaffold(body: CollectionsScreen())),
    ));
    expect(find.textContaining('Offline'), findsNothing);

    await tester.runAsync(() async {
      store.online.add(false);
      await wait(10);
    });
    await tester.pump();
    expect(find.textContaining('Offline: showing saved data'), findsOneWidget);

    // Only Town and the built-in City collections exist, so Business is empty.
    await tester.tap(find.text('Business'));
    await tester.pump();
    expect(find.text('No business collections yet. Start one with a photo.'), findsOneWidget);
  });
}
