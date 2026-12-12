import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/admin_store.dart';
import '../models/app_models.dart';
import '../models/dashboard_models.dart';
import '../providers/admin_provider.dart';
import '../providers/content_provider.dart';
import '../services/directions.dart';
import '../theme/app_theme.dart';
import 'story_detail_screen.dart';
import 'user_profile_screen.dart';

/// The admin interface, opened from Profile > Admin (only admins see it).
///
/// - Overview: totals and what waits for review.
/// - Photos: every new photo waits here; others see it only once approved.
/// - Places: suggested places wait here; others see them once approved.
/// - Stories: the newest stories; an admin can delete one.
/// - Users: every account; tap one to see their profile and stories.
class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const AdminScreen()),
      );

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<AdminProvider>().refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    if (!admin.isAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Admin')),
        body: const _Empty('Only admins can open this page.'),
      );
    }
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Admin'),
          backgroundColor: Colors.transparent,
          actions: [
            IconButton(
              tooltip: 'Refresh',
              icon: const Icon(Icons.refresh),
              onPressed: admin.isLoading ? null : admin.refresh,
            ),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              const Tab(text: 'Overview'),
              Tab(text: 'Photos (${admin.pendingPhotos.length})'),
              Tab(text: 'Places (${admin.suggestionsToReview.length})'),
              const Tab(text: 'Stories'),
              const Tab(text: 'Users'),
            ],
          ),
        ),
        body: Column(
          children: [
            if (admin.isLoading) const LinearProgressIndicator(minHeight: 2),
            if (admin.error != null)
              Container(
                width: double.infinity,
                color: AppColors.errorTint,
                padding: const EdgeInsets.all(12),
                child: Text(admin.error!, style: TextStyle(color: AppColors.errorText)),
              ),
            const Expanded(
              child: TabBarView(
                children: [_Overview(), _Photos(), _Places(), _Stories(), _Users()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Runs an admin action and says how it went.
Future<void> _act(BuildContext context, Future<void> Function() action, String done) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(done)));
  } catch (e) {
    debugPrint('Admin action failed: $e');
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('That didn\'t work. Check your connection.')));
  }
}

Future<bool> _confirm(BuildContext context, String title, String body, String action) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(context, true), child: Text(action)),
      ],
    ),
  );
  return ok == true;
}

String _date(DateTime? d) => d == null ? '' : '${d.year}-${_two(d.month)}-${_two(d.day)}';
String _two(int n) => n.toString().padLeft(2, '0');

// The app's theme makes filled buttons full width; these sit in a row.
final _rowButton = FilledButton.styleFrom(minimumSize: const Size(0, 44));

class _Overview extends StatelessWidget {
  const _Overview();

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    final counts = admin.counts;
    final tabs = DefaultTabController.of(context);
    return RefreshIndicator(
      onRefresh: admin.refresh,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Row(children: [
            _Stat(value: counts?.users, label: 'Users', onTap: () => tabs.animateTo(4)),
            const SizedBox(width: 10),
            _Stat(value: counts?.stories, label: 'Stories', onTap: () => tabs.animateTo(3)),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            _Stat(
              value: admin.pendingPhotos.length,
              label: 'Photos to review',
              highlight: admin.pendingPhotos.isNotEmpty,
              onTap: () => tabs.animateTo(1),
            ),
            const SizedBox(width: 10),
            _Stat(
              value: admin.suggestionsToReview.length,
              label: 'Places to review',
              highlight: admin.suggestionsToReview.isNotEmpty,
              onTap: () => tabs.animateTo(2),
            ),
          ]),
          const SizedBox(height: 20),
          Text(
            'New photos and suggested places stay hidden from other users until you approve '
            'them. Their owner still sees them, marked "in review". Removing deletes them.',
            style: TextStyle(color: AppColors.muted, height: 1.4),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, this.onTap, this.highlight = false});

  final int? value;
  final String label;
  final VoidCallback? onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: highlight ? AppColors.tealTint : AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value == null ? '–' : '$value',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.ink)),
                Text(label, style: TextStyle(fontSize: 12, color: AppColors.muted)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Photos extends StatelessWidget {
  const _Photos();

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    final photos = admin.pendingPhotos;
    return RefreshIndicator(
      onRefresh: admin.refresh,
      child: photos.isEmpty
          ? ListView(children: const [_Empty('No photos waiting for review.')])
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: photos.length,
              separatorBuilder: (_, _) => const SizedBox(height: 14),
              itemBuilder: (context, i) => _PhotoCard(photo: photos[i]),
            ),
    );
  }
}

class _PhotoCard extends StatelessWidget {
  const _PhotoCard({required this.photo});

  final PendingPhoto photo;

  @override
  Widget build(BuildContext context) {
    final admin = context.read<AdminProvider>();
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 4 / 3,
            child: Image.memory(photo.bytes, fit: BoxFit.cover, gaplessPlayback: true),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
            child: Text(
              '${admin.nameOf(photo.ownerUid)} · for a ${photo.usedFor.isEmpty ? 'post' : photo.usedFor}'
              '${photo.createdAt == null ? '' : ' · ${_date(photo.createdAt)}'}',
              style: TextStyle(fontSize: 13, color: AppColors.muted),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Remove'),
                  style: TextButton.styleFrom(foregroundColor: AppColors.errorText),
                  onPressed: () async {
                    if (await _confirm(context, 'Remove this photo?',
                        'It is deleted for good. Its owner will see a placeholder instead.', 'Remove')) {
                      if (context.mounted) {
                        await _act(context, () => admin.removePhoto(photo), 'Photo removed.');
                      }
                    }
                  },
                ),
                const SizedBox(width: 6),
                FilledButton.icon(
                  style: _rowButton,
                  icon: const Icon(Icons.check),
                  label: const Text('Approve'),
                  onPressed: () => _act(context, () => admin.approvePhoto(photo), 'Photo approved.'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Places extends StatelessWidget {
  const _Places();

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    final places = admin.suggestionsToReview;
    return RefreshIndicator(
      onRefresh: admin.refresh,
      child: places.isEmpty
          ? ListView(children: const [_Empty('No suggested places waiting for review.')])
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: places.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, i) => _PlaceCard(place: places[i]),
            ),
    );
  }
}

class _PlaceCard extends StatelessWidget {
  const _PlaceCard({required this.place});

  final Place place;

  @override
  Widget build(BuildContext context) {
    final admin = context.read<AdminProvider>();
    // A place already in the app with the same name nearby: likely a repeat.
    final similar = context.read<ContentProvider>().similarPlaceNear(place.name, place.lat, place.lng);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(place.name,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.ink)),
          const SizedBox(height: 2),
          Text(
            '${place.category.label} · by ${admin.nameOf(place.suggestedBy ?? '')}'
            '${place.suggestedAt == null ? '' : ' · ${_date(place.suggestedAt)}'}',
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
          const SizedBox(height: 8),
          Text(place.blurb, style: TextStyle(color: AppColors.ink, height: 1.4)),
          if (similar != null && similar.id != place.id) ...[
            const SizedBox(height: 8),
            Text('Possible repeat of "${similar.name}".',
                style: TextStyle(fontSize: 13, color: AppColors.errorText)),
          ],
          const SizedBox(height: 4),
          // Wraps to two lines on a narrow phone.
          Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            children: [
              TextButton.icon(
                icon: const Icon(Icons.map_outlined, size: 18),
                label: const Text('See location'),
                onPressed: () => openDirections(context, place),
              ),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: AppColors.errorText),
                onPressed: () async {
                  if (await _confirm(context, 'Reject "${place.name}"?',
                      'The suggestion is deleted.', 'Reject')) {
                    if (context.mounted) {
                      await _act(context, () => admin.rejectSuggestion(place), 'Suggestion rejected.');
                    }
                  }
                },
                child: const Text('Reject'),
              ),
              FilledButton(
                style: _rowButton,
                onPressed: () =>
                    _act(context, () => admin.approveSuggestion(place), '${place.name} is on the map.'),
                child: const Text('Approve'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stories extends StatelessWidget {
  const _Stories();

  @override
  Widget build(BuildContext context) {
    final content = context.watch<ContentProvider>();
    final admin = context.read<AdminProvider>();
    final stories = content.feedStories.where((s) => s.authorUid != null).toList();
    return RefreshIndicator(
      onRefresh: () async {
        await content.refresh();
        await admin.refresh();
      },
      child: stories.isEmpty
          ? ListView(children: const [_Empty('No stories yet.')])
          : ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: stories.length,
              separatorBuilder: (_, _) => Divider(height: 1, color: AppColors.border),
              itemBuilder: (context, i) {
                final s = stories[i];
                return ListTile(
                  title: Text(s.placeName, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    '${s.authorName} · ${s.postedAgo}'
                    '${s.photoIds.isEmpty ? '' : ' · ${s.photoIds.length} photo(s)'}\n${s.excerpt}',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                  isThreeLine: true,
                  onTap: () => StoryDetailScreen.open(context, s),
                  trailing: IconButton(
                    tooltip: 'Delete story',
                    icon: Icon(Icons.delete_outline, color: AppColors.errorText),
                    onPressed: () => _delete(context, s),
                  ),
                );
              },
            ),
    );
  }

  Future<void> _delete(BuildContext context, Story s) async {
    if (!await _confirm(context, 'Delete this story?',
        'The story by ${s.authorName} about ${s.placeName} and its photos are deleted for good.',
        'Delete')) {
      return;
    }
    if (!context.mounted) return;
    final content = context.read<ContentProvider>();
    await _act(context, () async {
      await context.read<AdminProvider>().deleteStory(s);
      content.forgetStory(s.id);
    }, 'Story deleted.');
  }
}

class _Users extends StatelessWidget {
  const _Users();

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    final content = context.watch<ContentProvider>();
    final users = admin.users;
    return RefreshIndicator(
      onRefresh: admin.refresh,
      child: users.isEmpty
          ? ListView(children: const [_Empty('No users loaded.')])
          : ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: users.length,
              separatorBuilder: (_, _) => Divider(height: 1, color: AppColors.border),
              itemBuilder: (context, i) {
                final u = users[i];
                final name = u.displayName.isEmpty ? '@${u.username}' : u.displayName;
                final stories = content.storiesBy(u.uid).length;
                return ListTile(
                  leading: CircleAvatar(
                    backgroundColor: AppColors.teal,
                    child: Text(name.replaceAll('@', '').isEmpty ? '?' : name.replaceAll('@', '')[0].toUpperCase(),
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                  ),
                  title: Text(name),
                  subtitle: Text([
                    if (u.username.isNotEmpty) '@${u.username}',
                    '$stories ${stories == 1 ? 'story' : 'stories'}',
                    if (u.createdAt != null) 'joined ${_date(u.createdAt)}',
                  ].join(' · ')),
                  trailing: Icon(Icons.chevron_right, color: AppColors.muted),
                  onTap: () => UserProfileScreen.open(context, uid: u.uid, name: name),
                );
              },
            ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(32),
        child: Text(text, textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
      );
}
