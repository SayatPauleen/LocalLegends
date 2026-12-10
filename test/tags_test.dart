import 'package:flutter_test/flutter_test.dart';
import 'package:local_legends/data/activity_store.dart';
import 'package:local_legends/models/dashboard_models.dart';
import 'package:local_legends/providers/content_provider.dart';
import 'package:local_legends/utils/tags.dart';

/// D3: story tags.
void main() {
  test('tags are saved lowercase, without # or spaces', () {
    expect(normalizeTag('#Family Owned'), 'familyowned');
    expect(normalizeTag('BUDGET!'), 'budget');
    expect(normalizeTag('#a'), isNull); // too short
    expect(normalizeTag('x' * 21), isNull); // too long
    expect(cleanTags(['#Budget', 'budget', 'cozy', '!', 'a', 'b1', 'c2', 'd3', 'e4']),
        ['budget', 'cozy', 'b1', 'c2', 'd3']); // no repeats, max 5
  });

  test('tags are kept on stories and drafts, and survive saving', () async {
    final store = MemoryActivityStore();
    final c = ContentProvider(store: store)..attachUser('u1', 'Pauleen');
    await Future<void>.delayed(Duration.zero);
    final p = c.places.first;

    await c.publishStory(place: p, text: 'Cheap and good', tags: ['#Budget', 'cozy']);
    expect(c.myStories.single.tags, ['budget', 'cozy']);
    expect(c.tagsForPlace(p), containsAll(['budget', 'cozy']));

    await c.saveDraft(place: p, text: 'Later', tags: ['heritage']);
    final again = ContentProvider(store: store)..attachUser('u1', 'Pauleen');
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(again.drafts.single.tags, ['heritage']);

    final s = Story(
      id: '',
      placeName: 'X',
      category: GemCategory.cultural,
      authorName: 'A',
      excerpt: 'Hi',
      distanceKm: 0,
      supportCount: 0,
      postedAgo: '',
      tags: const ['heritage'],
    );
    expect(storyFromMap('s', storyToMap(s)).tags, ['heritage']);
  });
}
