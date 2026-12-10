import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:local_legends/data/activity_store.dart';
import 'package:local_legends/providers/content_provider.dart';
import 'package:local_legends/providers/location_provider.dart';
import 'package:local_legends/screens/write_story_screen.dart';
import 'package:local_legends/services/photo_service.dart';

/// A 1x1 PNG, so Image.memory can show the preview.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

/// PhotoService without Firebase or the camera.
class FakePhotoService extends PhotoService {
  FakePhotoService({this.failSave = false});

  final bool failSave;
  final List<String> saved = [];
  final List<String> deleted = [];

  @override
  Future<void> deleteUnused(Iterable<String> photoIds) async => deleted.addAll(photoIds);

  @override
  Future<Uint8List?> pick(ImageSource source) async => _png;

  @override
  Future<String> save(Uint8List bytes, {required String ownerUid, required String usedFor}) async {
    if (failSave) throw Exception('offline');
    final id = 'ph${saved.length + 1}';
    saved.add('$id:$usedFor');
    return id;
  }
}

void main() {
  late ContentProvider content;

  Future<void> openEditor(WidgetTester tester, PhotoService photos) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    content = ContentProvider(store: MemoryActivityStore(), clock: () => DateTime(2026, 12, 10, 10));
    content.attachUser('u1', 'Pauleen');
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: content),
          ChangeNotifierProvider(create: (_) => LocationProvider()),
          Provider<PhotoService>.value(value: photos),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () =>
                    WriteStoryScreen.open(context, place: content.placeById('p1')),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextFormField, 'Your story'), 'Best lomi.');
    await tester.tap(find.text('Add photo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose from gallery'));
    await tester.pumpAndSettle();
    expect(find.text('Photos (1 of 5, optional)'), findsOneWidget);
  }

  testWidgets('posting saves the photo first and keeps its id on the story', (tester) async {
    final photos = FakePhotoService();
    await openEditor(tester, photos);

    await tester.tap(find.text('Post'));
    await tester.pumpAndSettle();

    expect(photos.saved, ['ph1:story']);
    expect(content.myStories.single.photoIds, ['ph1']);
    // The "Story posted" screen (plan D3) with the points for mission d2.
    expect(find.text('Story posted!'), findsOneWidget);
    expect(find.text('+30 pts'), findsOneWidget);
    await tester.tap(find.text('See my story'));
    await tester.pumpAndSettle();
    expect(find.text('Best lomi.'), findsOneWidget);
  });

  testWidgets('a failed photo keeps the story as a draft', (tester) async {
    await openEditor(tester, FakePhotoService(failSave: true));

    await tester.tap(find.text('Post'));
    await tester.pumpAndSettle();

    expect(content.myStories, isEmpty);
    expect(content.drafts.single.text, 'Best lomi.');
    expect(find.text('Photo upload failed. Saved as draft.'), findsOneWidget);
  });

  testWidgets('discarding the story deletes its saved photos', (tester) async {
    final photos = FakePhotoService();
    await openEditor(tester, photos);
    // Save it as a draft first, so the photo is stored.
    await tester.tap(find.text('Save draft'));
    await tester.pumpAndSettle();
    final draft = content.drafts.single;
    expect(draft.photoIds, ['ph1']);

    await tester.runAsync(() async {
      final ctx = tester.element(find.text('open'));
      WriteStoryScreen.open(ctx, draft: draft);
    });
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Discard').last);
    await tester.pumpAndSettle();

    expect(content.drafts, isEmpty);
    expect(photos.deleted, ['ph1']);
  });

  testWidgets('tags picked in the editor are posted with the story', (tester) async {
    await openEditor(tester, FakePhotoService());
    await tester.tap(find.text('#budget'));
    await tester.enterText(find.widgetWithText(TextField, 'Add your own tag'), 'Late Night');
    await tester.tap(find.byTooltip('Add tag'));
    await tester.pump();
    expect(find.text('Tags (2 of 5, optional)'), findsOneWidget);

    await tester.tap(find.text('Post'));
    await tester.pumpAndSettle();
    expect(content.myStories.single.tags, ['budget', 'latenight']);
    expect(find.text('#budget  #latenight'), findsOneWidget);
  });
}
