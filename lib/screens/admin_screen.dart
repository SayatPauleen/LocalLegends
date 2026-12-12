import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/admin_store.dart';
import '../models/admin_models.dart';
import '../models/app_models.dart';
import '../models/dashboard_models.dart';
import '../providers/admin_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/content_provider.dart';
import '../services/directions.dart';
import '../theme/app_theme.dart';
import '../widgets/admin_widgets.dart';
import '../widgets/stored_photo.dart';
import 'admin_manage_screen.dart';
import 'story_detail_screen.dart';
import 'user_profile_screen.dart';

/// The app an admin gets after logging in (AuthGate shows it instead of
/// the user app). "View as user" in the top bar shows the user app.
///
/// - Overview: totals, older posts to publish once.
/// - Review: new stories, collection photos and suggested places. Others
///   see them only after an admin approves them.
/// - Reports: what users reported.
/// - Manage: places, Mystery clues, missions, announcements, stories and
///   the activity log.
/// - Users: every account; suspend or lift a suspension.
class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  int _tab = 0;

  static const _titles = ['Admin', 'Review', 'Reports', 'Manage', 'Users'];

  void _go(int i) => setState(() => _tab = i);

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_tab]),
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: admin.isLoading ? null : admin.refresh,
          ),
          TextButton.icon(
            icon: const Icon(Icons.visibility_outlined, size: 18),
            label: const Text('View as user'),
            onPressed: admin.viewAsUser,
          ),
          PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (v) {
              if (v == 'log') AdminLogScreen.open(context);
              if (v == 'logout') _logOut(context);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'log', child: Text('Activity log')),
              PopupMenuItem(value: 'logout', child: Text('Log out')),
            ],
          ),
        ],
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
          Expanded(
            child: IndexedStack(
              index: _tab,
              children: [
                _Overview(onGo: _go),
                const _Review(),
                const _Reports(),
                const AdminManage(),
                const _Users(),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _go,
        destinations: [
          const NavigationDestination(
              icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Overview'),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: admin.toReview > 0,
              label: Text('${admin.toReview}'),
              child: const Icon(Icons.fact_check_outlined),
            ),
            selectedIcon: const Icon(Icons.fact_check),
            label: 'Review',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: admin.reports.isNotEmpty,
              label: Text('${admin.reports.length}'),
              child: const Icon(Icons.flag_outlined),
            ),
            selectedIcon: const Icon(Icons.flag),
            label: 'Reports',
          ),
          const NavigationDestination(
              icon: Icon(Icons.tune_outlined), selectedIcon: Icon(Icons.tune), label: 'Manage'),
          const NavigationDestination(
              icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'Users'),
        ],
      ),
    );
  }

  Future<void> _logOut(BuildContext context) async {
    if (await adminConfirm(context, 'Log out?', 'You can log in again any time.', 'Log out')) {
      if (context.mounted) await context.read<AuthProvider>().signOut();
    }
  }
}

// ------------------------------------------------------------------ overview

class _Overview extends StatelessWidget {
  const _Overview({required this.onGo});

  final void Function(int tab) onGo;

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    final counts = admin.counts;
    return RefreshIndicator(
      onRefresh: admin.refresh,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Row(children: [
            _Stat(value: admin.toReview, label: 'Waiting for review',
                highlight: admin.toReview > 0, onTap: () => onGo(1)),
            const SizedBox(width: 10),
            _Stat(value: admin.reports.length, label: 'Reported',
                highlight: admin.reports.isNotEmpty, onTap: () => onGo(2)),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            _Stat(value: counts?.users, label: 'Users', onTap: () => onGo(4)),
            const SizedBox(width: 10),
            _Stat(value: counts?.stories, label: 'Published stories', onTap: () => onGo(3)),
            const SizedBox(width: 10),
            _Stat(value: admin.suspendedCount, label: 'Suspended', onTap: () => onGo(4)),
          ]),
          if (!admin.oldContent.isEmpty) ...[
            const SizedBox(height: 20),
            const _OldContentCard(),
          ],
          const SizedBox(height: 20),
          Text(
            'New stories, collection photos and suggested places stay hidden from other users '
            'until you approve them. Whoever posted them sees them marked "In review". '
            'Rejecting deletes them. Every change you make is saved in the activity log.',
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

/// Posts saved before the admin review have no review status, so nobody
/// else can see them. Publishing them once makes them public again.
class _OldContentCard extends StatelessWidget {
  const _OldContentCard();

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    final old = admin.oldContent;
    return AdminCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Posts from before the review',
              style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink)),
          const SizedBox(height: 4),
          Text(
            '${old.count} older post(s) (${old.stories.length} stories, ${old.entries.length} '
            'collection photos, ${old.suggestionIds.length} suggested places) are hidden from '
            'other users until you publish them. Do this once.',
            style: TextStyle(color: AppColors.muted, height: 1.4),
          ),
          AdminActions(children: [
            FilledButton(
              style: adminRowButton,
              onPressed: () => _publish(context),
              child: const Text('Publish older posts'),
            ),
          ]),
        ],
      ),
    );
  }

  Future<void> _publish(BuildContext context) async {
    final admin = context.read<AdminProvider>();
    final content = context.read<ContentProvider>();
    // Test stories about the sample places that were replaced (plan D1).
    final suggestions = admin.oldContent.suggestionIds.toSet();
    final orphans = [
      for (final s in admin.oldContent.stories)
        if (s.placeId != null &&
            content.placeById(s.placeId!) == null &&
            !suggestions.contains(s.placeId))
          s,
    ];
    var deleteOrphans = orphans.isNotEmpty;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Publish older posts?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Everyone will see the posts made before the admin review.'),
              if (orphans.isNotEmpty) ...[
                const SizedBox(height: 12),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: deleteOrphans,
                  onChanged: (v) => setState(() => deleteOrphans = v ?? false),
                  title: Text('Delete ${orphans.length} old test stories about places that '
                      'are no longer in the app'),
                  subtitle: Text(orphans.map((s) => s.placeName).toSet().join(', '),
                      maxLines: 3, overflow: TextOverflow.ellipsis),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Publish')),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    final deleted = deleteOrphans ? orphans : const <Story>[];
    final done = await adminAct(
      context,
      () => admin.publishOldContent(deleteStories: deleted),
      'Older posts published.',
    );
    if (done) {
      for (final s in deleted) {
        content.forgetStory(s.id);
      }
      await content.refresh();
    }
  }
}

// -------------------------------------------------------------------- review

class _Review extends StatelessWidget {
  const _Review();

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          TabBar(tabs: [
            Tab(text: 'Stories (${admin.pendingStories.length})'),
            Tab(text: 'Photos (${admin.pendingEntries.length})'),
            Tab(text: 'Places (${admin.suggestionsToReview.length})'),
          ]),
          Expanded(
            child: TabBarView(children: [
              _ReviewList(
                empty: 'No stories waiting for review.',
                children: [for (final s in admin.pendingStories) _StoryCard(story: s)],
              ),
              _ReviewList(
                empty: 'No collection photos waiting for review.',
                children: [for (final e in admin.pendingEntries) _EntryCard(entry: e)],
              ),
              _ReviewList(
                empty: 'No suggested places waiting for review.',
                children: [for (final p in admin.suggestionsToReview) _PlaceCard(place: p)],
              ),
            ]),
          ),
        ],
      ),
    );
  }
}

class _ReviewList extends StatelessWidget {
  const _ReviewList({required this.empty, required this.children});

  final String empty;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: context.read<AdminProvider>().refresh,
      child: children.isEmpty
          ? ListView(children: [AdminEmpty(empty)])
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: children.length,
              separatorBuilder: (_, _) => const SizedBox(height: 14),
              itemBuilder: (_, i) => children[i],
            ),
    );
  }
}

/// Photos of a post, side by side.
class _Photos extends StatelessWidget {
  const _Photos(this.ids);

  final List<String> ids;

  @override
  Widget build(BuildContext context) {
    if (ids.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: SizedBox(
        height: 160,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: ids.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (_, i) => ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(width: 200, child: StoredPhoto(photoId: ids[i])),
          ),
        ),
      ),
    );
  }
}

class _StoryCard extends StatelessWidget {
  const _StoryCard({required this.story});

  final Story story;

  @override
  Widget build(BuildContext context) {
    final admin = context.read<AdminProvider>();
    final s = story;
    return AdminCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.placeName, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.ink)),
          const SizedBox(height: 2),
          Text('by ${s.authorName} · ${adminDate(s.createdAt)}',
              style: TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 8),
          Text(s.excerpt, style: TextStyle(color: AppColors.ink, height: 1.4)),
          if ((s.whoTheyMet ?? '').isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('Who they met: ${s.whoTheyMet}', style: TextStyle(color: AppColors.ink, height: 1.4)),
          ],
          if ((s.whatMakesItSpecial ?? '').isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('What makes it special: ${s.whatMakesItSpecial}',
                style: TextStyle(color: AppColors.ink, height: 1.4)),
          ],
          _Photos(s.photoIds),
          AdminActions(children: [
            TextButton(onPressed: () => StoryDetailScreen.open(context, s), child: const Text('Open')),
            AdminDangerButton(
              label: 'Reject',
              onPressed: () async {
                if (await adminConfirm(context, 'Reject this story?',
                    'The story and its photos are deleted for good.', 'Reject')) {
                  if (context.mounted) {
                    await adminAct(context, () => admin.rejectStory(s), 'Story rejected.');
                  }
                }
              },
            ),
            FilledButton.icon(
              style: adminRowButton,
              icon: const Icon(Icons.check),
              label: const Text('Approve'),
              onPressed: () async {
                final content = context.read<ContentProvider>();
                if (await adminAct(context, () => admin.approveStory(s), 'Story published.')) {
                  content.refresh();
                }
              },
            ),
          ]),
        ],
      ),
    );
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({required this.entry});

  final PendingEntry entry;

  @override
  Widget build(BuildContext context) {
    final admin = context.read<AdminProvider>();
    final e = entry.entry;
    return AdminCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(entry.collectionTitle,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.ink)),
          const SizedBox(height: 2),
          Text(
            '${e.yearText} · by ${admin.nameOf(e.uploadedBy ?? '')}'
            '${entry.newCollection ? ' · new collection' : ''}',
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
          if (e.caption.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(e.caption, style: TextStyle(color: AppColors.ink, height: 1.4)),
          ],
          _Photos([?e.photoId]),
          AdminActions(children: [
            AdminDangerButton(
              label: 'Reject',
              onPressed: () async {
                if (await adminConfirm(
                    context,
                    'Reject this photo?',
                    entry.newCollection
                        ? 'The photo and the new collection it started are deleted for good.'
                        : 'The photo is deleted for good.',
                    'Reject')) {
                  if (context.mounted) {
                    await adminAct(context, () => admin.rejectEntry(entry), 'Photo rejected.');
                  }
                }
              },
            ),
            FilledButton.icon(
              style: adminRowButton,
              icon: const Icon(Icons.check),
              label: const Text('Approve'),
              onPressed: () async {
                final content = context.read<ContentProvider>();
                if (await adminAct(context, () => admin.approveEntry(entry), 'Photo published.')) {
                  content.refresh();
                }
              },
            ),
          ]),
        ],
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
    return AdminCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(place.name, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.ink)),
          const SizedBox(height: 2),
          Text(
            '${place.category.label} · by ${admin.nameOf(place.suggestedBy ?? '')}'
            '${place.suggestedAt == null ? '' : ' · ${adminDate(place.suggestedAt)}'}',
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
          const SizedBox(height: 8),
          Text(place.blurb, style: TextStyle(color: AppColors.ink, height: 1.4)),
          if (similar != null && similar.id != place.id) ...[
            const SizedBox(height: 8),
            Text('Possible repeat of "${similar.name}".',
                style: TextStyle(fontSize: 13, color: AppColors.errorText)),
          ],
          AdminActions(children: [
            TextButton.icon(
              icon: const Icon(Icons.map_outlined, size: 18),
              label: const Text('See location'),
              onPressed: () => openDirections(context, place),
            ),
            AdminDangerButton(
              label: 'Reject',
              onPressed: () async {
                if (await adminConfirm(context, 'Reject "${place.name}"?', 'The suggestion is deleted.', 'Reject')) {
                  if (context.mounted) {
                    await adminAct(context, () => admin.rejectSuggestion(place), 'Suggestion rejected.');
                  }
                }
              },
            ),
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () => adminAct(context, () => admin.promoteSuggestion(place),
                  '${place.name} is now an official place.'),
              child: const Text('Make official'),
            ),
            FilledButton(
              style: adminRowButton,
              onPressed: () =>
                  adminAct(context, () => admin.approveSuggestion(place), '${place.name} is on the map.'),
              child: const Text('Approve'),
            ),
          ]),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------- reports

class _Reports extends StatelessWidget {
  const _Reports();

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    final groups = admin.reports;
    return RefreshIndicator(
      onRefresh: admin.refresh,
      child: groups.isEmpty
          ? ListView(children: const [AdminEmpty('No open reports.')])
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: groups.length,
              separatorBuilder: (_, _) => const SizedBox(height: 14),
              itemBuilder: (_, i) => _ReportCard(group: groups[i]),
            ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({required this.group});

  final ReportGroup group;

  static const _icons = {
    ReportKind.story: Icons.menu_book_outlined,
    ReportKind.entry: Icons.photo_outlined,
    ReportKind.place: Icons.place_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final admin = context.read<AdminProvider>();
    final g = group;
    final reasons = <ReportReason, int>{};
    for (final r in g.reports) {
      reasons[r.reason] = (reasons[r.reason] ?? 0) + 1;
    }
    final notes = [for (final r in g.reports) if (r.note.trim().isNotEmpty) r.note.trim()];
    final owner = g.target?.ownerUid;
    final ownerUser = admin.users.where((u) => u.uid == owner).firstOrNull;
    return AdminCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(_icons[g.kind], size: 20, color: AppColors.muted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(g.title,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.ink)),
            ),
          ]),
          const SizedBox(height: 4),
          Text(
            '${g.reports.length} report(s): '
            '${reasons.entries.map((e) => '${e.key.label}${e.value > 1 ? ' ×${e.value}' : ''}').join(', ')}'
            '${owner == null ? '' : ' · posted by ${admin.nameOf(owner)}'}',
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
          if ((g.target?.text ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(g.target!.text,
                maxLines: 6, overflow: TextOverflow.ellipsis, style: TextStyle(color: AppColors.ink, height: 1.4)),
          ],
          for (final n in notes)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('"$n"', style: TextStyle(fontStyle: FontStyle.italic, color: AppColors.muted)),
            ),
          _Photos(g.target?.photoIds ?? const []),
          AdminActions(children: [
            if (ownerUser != null && ownerUser.uid != admin.uid && !admin.isSuspended(ownerUser.uid))
              AdminDangerButton(
                label: 'Suspend poster',
                onPressed: () => suspendUser(context, ownerUser),
              ),
            TextButton(
              onPressed: () => adminAct(context, () => admin.dismissReports(g), 'Kept. Reports closed.'),
              child: const Text('Keep it'),
            ),
            FilledButton(
              style: adminRowButton,
              onPressed: g.target == null
                  ? () => adminAct(context, () => admin.dismissReports(g), 'Reports closed.')
                  : () async {
                      if (!await adminConfirm(context, 'Remove it?',
                          '${g.title} and its photos are deleted for good.', 'Remove')) {
                        return;
                      }
                      if (!context.mounted) return;
                      final content = context.read<ContentProvider>();
                      if (await adminAct(context, () => admin.removeReported(g), 'Removed.')) {
                        if (g.kind == ReportKind.story) content.forgetStory(g.first.targetId);
                        content.refresh();
                      }
                    },
              child: Text(g.target == null ? 'Close' : 'Remove it'),
            ),
          ]),
        ],
      ),
    );
  }
}

// --------------------------------------------------------------------- users

/// Asks for a reason, then suspends [user]: they can browse but not post.
Future<void> suspendUser(BuildContext context, UserSummary user) async {
  final reason = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Suspend ${user.name}?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('They can still browse, but can\'t post stories, photos or places '
              'until you lift the suspension.'),
          const SizedBox(height: 12),
          TextField(
            controller: reason,
            maxLength: 200,
            decoration: const InputDecoration(labelText: 'Reason (only admins see it)'),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Suspend')),
      ],
    ),
  );
  if (ok == true && context.mounted) {
    await adminAct(context, () => context.read<AdminProvider>().suspend(user, reason: reason.text.trim()),
        '${user.name} is suspended.');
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
          ? ListView(children: const [AdminEmpty('No users loaded.')])
          : ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: users.length,
              separatorBuilder: (_, _) => Divider(height: 1, color: AppColors.border),
              itemBuilder: (context, i) {
                final u = users[i];
                final name = u.name;
                final initial = name.replaceAll('@', '');
                final stories = content.storiesBy(u.uid).length;
                final suspended = admin.isSuspended(u.uid);
                return ListTile(
                  leading: CircleAvatar(
                    backgroundColor: suspended ? AppColors.errorText : AppColors.teal,
                    child: Text(initial.isEmpty ? '?' : initial[0].toUpperCase(),
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                  ),
                  title: Text(name),
                  subtitle: Text([
                    if (suspended) 'Suspended',
                    if (u.username.isNotEmpty) '@${u.username}',
                    '$stories ${stories == 1 ? 'story' : 'stories'}',
                    if (u.createdAt != null) 'joined ${adminDate(u.createdAt)}',
                  ].join(' · ')),
                  trailing: Icon(Icons.more_vert, color: AppColors.muted),
                  onTap: () => _actions(context, u),
                );
              },
            ),
    );
  }

  void _actions(BuildContext context, UserSummary u) {
    final admin = context.read<AdminProvider>();
    final suspended = admin.isSuspended(u.uid);
    showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: const Text('See profile and stories'),
              onTap: () {
                Navigator.pop(sheet);
                UserProfileScreen.open(context, uid: u.uid, name: u.name);
              },
            ),
            if (u.uid != admin.uid)
              ListTile(
                leading: Icon(suspended ? Icons.lock_open : Icons.block,
                    color: suspended ? null : AppColors.errorText),
                title: Text(suspended ? 'Lift suspension' : 'Suspend'),
                subtitle: Text(suspended
                    ? 'They can post again.'
                    : 'They can browse, but can\'t post stories, photos or places.'),
                onTap: () {
                  Navigator.pop(sheet);
                  suspended
                      ? adminAct(context, () => admin.unsuspend(u), 'Suspension lifted.')
                      : suspendUser(context, u);
                },
              ),
          ],
        ),
      ),
    );
  }
}
