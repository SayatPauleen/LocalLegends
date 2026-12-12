import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../data/sample_content_repository.dart';
import '../models/admin_models.dart';
import '../models/app_models.dart';
import '../models/dashboard_models.dart';
import '../providers/admin_provider.dart';
import '../providers/content_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/admin_widgets.dart';
import 'story_detail_screen.dart';

/// Admin > Manage: what admins can change without a new version of the
/// app. Each change is written to the activity log.
class AdminManage extends StatelessWidget {
  const AdminManage({super.key});

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    final active = admin.announcements.where((a) => a.active).length;
    Widget tile(IconData icon, String title, String subtitle, Widget page) => ListTile(
          leading: Icon(icon, color: AppColors.teal),
          title: Text(title),
          subtitle: Text(subtitle),
          trailing: Icon(Icons.chevron_right, color: AppColors.muted),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page)),
        );
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      children: [
        tile(Icons.place_outlined, 'Places', 'Edit, add or remove the official places',
            const AdminPlacesScreen()),
        tile(Icons.search, 'Mystery clues', 'The clues of the Mystery Mission', const AdminCluesScreen()),
        tile(Icons.flag_outlined, 'Missions', 'Titles, descriptions and points',
            const AdminMissionsScreen()),
        tile(Icons.campaign_outlined, 'Announcements',
            active == 0 ? 'Show a message on everyone\'s Home' : '$active showing on Home now',
            const AdminAnnouncementsScreen()),
        tile(Icons.menu_book_outlined, 'Stories', 'Published stories; delete one',
            const AdminStoriesScreen()),
        tile(Icons.history, 'Activity log', 'Who approved or removed what, and when',
            const AdminLogScreen()),
      ],
    );
  }
}

// -------------------------------------------------------------------- places

class AdminPlacesScreen extends StatelessWidget {
  const AdminPlacesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final content = context.watch<ContentProvider>();
    final official = [for (final p in content.places) if (p.suggestedBy == null) p]
      ..sort((a, b) => a.name.compareTo(b.name));
    final suggested = [
      for (final p in content.places)
        if (p.suggestedBy != null && !p.pendingReview) p,
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Places')),
      floatingActionButton: content.placesFromCode
          ? null
          : FloatingActionButton.extended(
              icon: const Icon(Icons.add_location_alt_outlined),
              label: const Text('Add place'),
              onPressed: () => AdminPlaceForm.open(context),
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          if (content.placesFromCode)
            AdminCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'The places come from the app\'s code because Firestore has none yet. '
                    'Upload them once to edit them here.',
                    style: TextStyle(color: AppColors.ink, height: 1.4),
                  ),
                  AdminActions(children: [
                    FilledButton(
                      style: adminRowButton,
                      onPressed: () => adminAct(context, content.uploadPlaces, 'Places uploaded.'),
                      child: const Text('Upload places'),
                    ),
                  ]),
                ],
              ),
            ),
          if (suggested.isNotEmpty) ...[
            _Heading('Suggested by users (approved)'),
            for (final p in suggested)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(p.name),
                subtitle: Text('${p.category.label} · ${p.confirmedBy.length} visitor(s) confirmed'),
                trailing: OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
                  onPressed: content.placesFromCode
                      ? null
                      : () => adminAct(context, () => context.read<AdminProvider>().promoteSuggestion(p),
                          '${p.name} is now an official place.'),
                  child: const Text('Make official'),
                ),
              ),
          ],
          _Heading('Official places (${official.length})'),
          for (final p in official)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(p.name),
              subtitle: Text(p.category.label),
              trailing: Icon(Icons.edit_outlined, color: AppColors.muted),
              onTap: content.placesFromCode ? null : () => AdminPlaceForm.open(context, place: p),
            ),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 4),
        child: Text(text, style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink)),
      );
}

/// Adds an official place, or edits or removes one.
class AdminPlaceForm extends StatefulWidget {
  const AdminPlaceForm({super.key, this.place});

  final Place? place;

  static Future<void> open(BuildContext context, {Place? place}) => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => AdminPlaceForm(place: place)));

  @override
  State<AdminPlaceForm> createState() => _AdminPlaceFormState();
}

class _AdminPlaceFormState extends State<AdminPlaceForm> {
  late final _name = TextEditingController(text: widget.place?.name);
  late final _blurb = TextEditingController(text: widget.place?.blurb);
  late final _lat = TextEditingController(text: widget.place?.lat.toString());
  late final _lng = TextEditingController(text: widget.place?.lng.toString());
  late GemCategory _category = widget.place?.category ?? GemCategory.values.first;
  String? _error;
  bool _saving = false;

  bool get _isNew => widget.place == null;

  @override
  void dispose() {
    _name.dispose();
    _blurb.dispose();
    _lat.dispose();
    _lng.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final blurb = _blurb.text.trim();
    final lat = double.tryParse(_lat.text.trim());
    final lng = double.tryParse(_lng.text.trim());
    String? error;
    if (name.length < 3) {
      error = 'Give the place a name (at least 3 letters).';
    } else if (blurb.length < 10) {
      error = 'Describe the place in a sentence or two.';
    } else if (lat == null || lng == null) {
      error = 'Latitude and longitude must be numbers, e.g. 13.7565 and 121.0583.';
    } else if (!ContentProvider.isInCity(lat, lng)) {
      error = 'That point is outside Batangas City.';
    }
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    final old = widget.place;
    final place = Place(
      id: old?.id ?? 'p_${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      category: _category,
      distanceKm: old?.distanceKm ?? 0,
      storyCount: old?.storyCount ?? 0,
      blurb: blurb,
      lat: lat!,
      lng: lng!,
    );
    setState(() {
      _error = null;
      _saving = true;
    });
    final ok = await adminAct(
      context,
      () => context.read<AdminProvider>().savePlace(place, isNew: _isNew),
      _isNew ? '$name added.' : '$name saved.',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context);
  }

  Future<void> _remove() async {
    final p = widget.place!;
    if (!await adminConfirm(
        context,
        'Remove ${p.name}?',
        'It disappears from the map and lists, and so do the stories about it.',
        'Remove')) {
      return;
    }
    if (!mounted) return;
    final ok = await adminAct(
        context, () => context.read<AdminProvider>().removePlace(p), '${p.name} removed.');
    if (ok && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final number = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.\-]'))];
    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? 'Add place' : 'Edit place'),
        actions: [
          if (!_isNew)
            IconButton(
              tooltip: 'Remove place',
              icon: Icon(Icons.delete_outline, color: AppColors.errorText),
              onPressed: _saving ? null : _remove,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextField(controller: _name, maxLength: 60, decoration: const InputDecoration(labelText: 'Name')),
          const SizedBox(height: 8),
          DropdownButtonFormField<GemCategory>(
            initialValue: _category,
            decoration: const InputDecoration(labelText: 'Category'),
            items: [
              for (final c in GemCategory.values) DropdownMenuItem(value: c, child: Text(c.label)),
            ],
            onChanged: (c) => setState(() => _category = c ?? _category),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _blurb,
            maxLength: 300,
            maxLines: 4,
            minLines: 2,
            decoration: const InputDecoration(labelText: 'Description'),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _lat,
                inputFormatters: number,
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                decoration: const InputDecoration(labelText: 'Latitude'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _lng,
                inputFormatters: number,
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                decoration: const InputDecoration(labelText: 'Longitude'),
              ),
            ),
          ]),
          const SizedBox(height: 6),
          Text('Tip: in Google Maps, long-press the spot and copy the two numbers.',
              style: TextStyle(fontSize: 12, color: AppColors.muted)),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: AppColors.errorText)),
          ],
          const SizedBox(height: 20),
          FilledButton(onPressed: _saving ? null : _save, child: Text(_isNew ? 'Add place' : 'Save')),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ missions

class AdminMissionsScreen extends StatelessWidget {
  const AdminMissionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final content = context.watch<ContentProvider>();
    final config = content.config;
    return Scaffold(
      appBar: AppBar(title: const Text('Missions')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(
              'Change the words and points of a mission. What each mission asks users to do '
              'stays the same.',
              style: TextStyle(color: AppColors.muted, height: 1.4),
            ),
          ),
          for (final m in content.missionDefinitions)
            ListTile(
              title: Text(m.title),
              subtitle: Text(
                '${m.period == MissionPeriod.daily ? 'Daily' : 'Weekly'} · ${m.points} pts'
                '${config.missions.containsKey(m.id) ? ' · changed' : ''}',
              ),
              trailing: Icon(Icons.edit_outlined, color: AppColors.muted),
              onTap: () => _edit(context, m),
            ),
        ],
      ),
    );
  }

  Future<void> _edit(BuildContext context, Mission m) async {
    final content = context.read<ContentProvider>();
    final admin = context.read<AdminProvider>();
    final original = const SampleContentRepository().missions().firstWhere((x) => x.id == m.id);
    final title = TextEditingController(text: m.title);
    final detail = TextEditingController(text: m.detail);
    final points = TextEditingController(text: '${m.points}');
    String? error;
    final result = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Edit mission'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: title, maxLength: 80, decoration: const InputDecoration(labelText: 'Title')),
                TextField(
                  controller: detail,
                  maxLength: 200,
                  maxLines: 3,
                  minLines: 1,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
                TextField(
                  controller: points,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(labelText: 'Points (5 to 150)'),
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(error!, style: TextStyle(color: AppColors.errorText)),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, 'reset'), child: const Text('Use original')),
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            TextButton(
              onPressed: () {
                final p = int.tryParse(points.text) ?? 0;
                if (title.text.trim().length < 3 || detail.text.trim().length < 3) {
                  setState(() => error = 'Write a title and a description.');
                } else if (p < 5 || p > 150) {
                  setState(() => error = 'Points must be from 5 to 150.');
                } else {
                  Navigator.pop(context, 'save');
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !context.mounted) return;
    final missions = {...content.config.missions};
    if (result == 'reset') {
      missions.remove(m.id);
    } else {
      missions[m.id] = MissionOverride(
        title: title.text.trim(),
        detail: detail.text.trim(),
        points: int.parse(points.text),
      );
    }
    await adminAct(
      context,
      () => admin.saveConfig(AppConfig(missions: missions, clues: content.config.clues),
          what: 'mission "${original.title}"'),
      result == 'reset' ? 'Mission back to the original.' : 'Mission saved.',
    );
  }
}

// --------------------------------------------------------------------- clues

class AdminCluesScreen extends StatelessWidget {
  const AdminCluesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final content = context.watch<ContentProvider>();
    final clues = content.missionClues;
    final custom = content.config.clues != null;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mystery clues'),
        actions: [
          if (custom)
            TextButton(onPressed: () => _save(context, null, 'Back to the original clues.'),
                child: const Text('Use original')),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('Add clue'),
        onPressed: () => _edit(context, null),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(0, 8, 0, 96),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(
              'Users get one clue at a time and solve it by checking in near the place.',
              style: TextStyle(color: AppColors.muted, height: 1.4),
            ),
          ),
          for (final (i, c) in clues.indexed)
            ListTile(
              title: Text(c.clue),
              subtitle: Text(
                '${content.placeById(c.placeId)?.name ?? 'No place'} · within ${(c.radiusKm * 1000).round()} m',
              ),
              trailing: Icon(Icons.edit_outlined, color: AppColors.muted),
              onTap: () => _edit(context, i),
            ),
        ],
      ),
    );
  }

  Future<void> _save(BuildContext context, List<MissionClue>? clues, String done) {
    final content = context.read<ContentProvider>();
    return adminAct(
      context,
      () => context
          .read<AdminProvider>()
          .saveConfig(AppConfig(missions: content.config.missions, clues: clues), what: 'Mystery clues'),
      done,
    );
  }

  Future<void> _edit(BuildContext context, int? index) async {
    final content = context.read<ContentProvider>();
    final clues = [...content.missionClues];
    final old = index == null ? null : clues[index];
    final places = [for (final p in content.places) if (!p.pendingReview) p]
      ..sort((a, b) => a.name.compareTo(b.name));
    final text = TextEditingController(text: old?.clue);
    final radius = TextEditingController(text: '${((old?.radiusKm ?? 0.3) * 1000).round()}');
    String? placeId = places.any((p) => p.id == old?.placeId) ? old?.placeId : null;
    String? error;
    final result = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text(old == null ? 'Add clue' : 'Edit clue'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: text,
                  maxLength: 200,
                  maxLines: 3,
                  minLines: 1,
                  decoration: const InputDecoration(labelText: 'Clue'),
                ),
                DropdownButtonFormField<String>(
                  initialValue: placeId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'The answer (place)'),
                  items: [
                    for (final p in places)
                      DropdownMenuItem(value: p.id, child: Text(p.name, overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) => setState(() => placeId = v),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: radius,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(labelText: 'Solved within (meters, 50 to 2000)'),
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(error!, style: TextStyle(color: AppColors.errorText)),
                  ),
              ],
            ),
          ),
          actions: [
            if (old != null && clues.length > 1)
              TextButton(
                style: TextButton.styleFrom(foregroundColor: AppColors.errorText),
                onPressed: () => Navigator.pop(context, 'delete'),
                child: const Text('Delete'),
              ),
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            TextButton(
              onPressed: () {
                final m = int.tryParse(radius.text) ?? 0;
                if (text.text.trim().length < 5) {
                  setState(() => error = 'Write the clue.');
                } else if (placeId == null) {
                  setState(() => error = 'Pick the place that solves it.');
                } else if (m < 50 || m > 2000) {
                  setState(() => error = 'Use 50 to 2000 meters.');
                } else {
                  Navigator.pop(context, 'save');
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !context.mounted) return;
    if (result == 'delete') {
      clues.removeAt(index!);
    } else {
      final clue = MissionClue(
        clue: text.text.trim(),
        placeId: placeId,
        radiusKm: int.parse(radius.text) / 1000,
      );
      index == null ? clues.add(clue) : clues[index] = clue;
    }
    await _save(context, clues, result == 'delete' ? 'Clue deleted.' : 'Clue saved.');
  }
}

// ------------------------------------------------------------- announcements

class AdminAnnouncementsScreen extends StatefulWidget {
  const AdminAnnouncementsScreen({super.key});

  @override
  State<AdminAnnouncementsScreen> createState() => _AdminAnnouncementsScreenState();
}

class _AdminAnnouncementsScreenState extends State<AdminAnnouncementsScreen> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _post() async {
    final text = _text.text.trim();
    if (text.length < 5) return;
    final ok = await adminAct(
        context, () => context.read<AdminProvider>().postAnnouncement(text), 'Announcement posted.');
    if (ok) _text.clear();
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('Announcements')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _text,
            maxLength: 200,
            maxLines: 3,
            minLines: 2,
            decoration: const InputDecoration(
              labelText: 'New announcement',
              hintText: 'e.g. Sublian Festival this weekend: share a story from it!',
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(style: adminRowButton, onPressed: _post, child: const Text('Post to Home')),
          ),
          const SizedBox(height: 16),
          if (admin.announcements.isEmpty) const AdminEmpty('No announcements yet.'),
          for (final a in admin.announcements)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(a.active ? Icons.campaign : Icons.campaign_outlined,
                  color: a.active ? AppColors.teal : AppColors.muted),
              title: Text(a.text),
              subtitle: Text('${a.active ? 'On Home now' : 'Ended'} · ${adminDate(a.createdAt)}'),
              trailing: a.active
                  ? TextButton(
                      onPressed: () => adminAct(context, () => admin.endAnnouncement(a), 'Announcement ended.'),
                      child: const Text('End'),
                    )
                  : null,
            ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------- stories

class AdminStoriesScreen extends StatelessWidget {
  const AdminStoriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final content = context.watch<ContentProvider>();
    final stories =
        content.feedStories.where((s) => s.authorUid != null && !s.pendingReview).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Stories')),
      body: RefreshIndicator(
        onRefresh: content.refresh,
        child: stories.isEmpty
            ? ListView(children: const [AdminEmpty('No published stories yet.')])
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
      ),
    );
  }

  Future<void> _delete(BuildContext context, Story s) async {
    if (!await adminConfirm(context, 'Delete this story?',
        'The story by ${s.authorName} about ${s.placeName} and its photos are deleted for good.',
        'Delete')) {
      return;
    }
    if (!context.mounted) return;
    final content = context.read<ContentProvider>();
    final admin = context.read<AdminProvider>();
    if (await adminAct(context, () => admin.deleteStory(s), 'Story deleted.')) {
      content.forgetStory(s.id);
    }
  }
}

// ------------------------------------------------------------------------ log

class AdminLogScreen extends StatefulWidget {
  const AdminLogScreen({super.key});

  static Future<void> open(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AdminLogScreen()));

  @override
  State<AdminLogScreen> createState() => _AdminLogScreenState();
}

class _AdminLogScreenState extends State<AdminLogScreen> {
  late Future<void> _loading;

  @override
  void initState() {
    super.initState();
    _loading = context.read<AdminProvider>().loadLog();
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    return Scaffold(
      appBar: AppBar(title: const Text('Activity log')),
      body: FutureBuilder<void>(
        future: _loading,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return const AdminEmpty('Could not load the log. Check your connection.');
          }
          if (admin.log.isEmpty) return const AdminEmpty('Nothing yet.');
          return RefreshIndicator(
            onRefresh: () => _loading = admin.loadLog(),
            child: ListView.separated(
              itemCount: admin.log.length,
              separatorBuilder: (_, _) => Divider(height: 1, color: AppColors.border),
              itemBuilder: (_, i) {
                final e = admin.log[i];
                return ListTile(
                  title: Text('${e.action}: ${e.target}'),
                  subtitle: Text([
                    admin.nameOf(e.adminUid),
                    adminDateTime(e.at),
                    if (e.detail.isNotEmpty) e.detail,
                  ].join(' · ')),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
