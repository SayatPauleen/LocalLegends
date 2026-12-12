import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/admin_models.dart';
import '../models/app_models.dart';
import '../models/dashboard_models.dart';
import 'activity_store.dart';

/// A collection photo (one year of a collection) waiting for review.
class PendingEntry {
  const PendingEntry({
    required this.collectionId,
    required this.collectionTitle,
    required this.entry,
    this.newCollection = false,
  });

  final String collectionId;
  final String collectionTitle;
  final TimelineEntry entry;

  /// True when this photo started the collection: rejecting it removes
  /// the empty collection too.
  final bool newCollection;
}

/// One account, as the admin's Users list shows it.
class UserSummary {
  const UserSummary({
    required this.uid,
    required this.username,
    required this.displayName,
    this.createdAt,
  });

  final String uid;
  final String username;
  final String displayName;
  final DateTime? createdAt;

  String get name => displayName.isNotEmpty ? displayName : '@$username';
}

/// What a report points at, as the admin's Reports tab shows it.
class ReportTarget {
  const ReportTarget({
    required this.title,
    this.text = '',
    this.photoIds = const [],
    this.ownerUid,
  });

  final String title;
  final String text;
  final List<String> photoIds;
  final String? ownerUid;
}

/// Totals on the admin overview.
class AdminCounts {
  const AdminCounts({required this.users, required this.stories});

  final int users;

  /// Published (approved) stories.
  final int stories;
}

/// Posts from before the admin review, with no review status yet. Others
/// can't see them until they are published once (Admin > Overview).
class OldContent {
  const OldContent({
    this.stories = const [],
    this.entries = const [],
    this.suggestionIds = const [],
  });

  final List<Story> stories;

  /// (collectionId, entryId)
  final List<(String, String)> entries;
  final List<String> suggestionIds;

  bool get isEmpty => stories.isEmpty && entries.isEmpty && suggestionIds.isEmpty;
  int get count => stories.length + entries.length + suggestionIds.length;
}

/// What only admins can do (admin interface). Who is an admin is decided
/// in the Firebase console: a document `admins/{uid}` that the app itself
/// can never create. The rules check the same document, so a changed app
/// can't make itself an admin.
///
/// Every change an admin makes is written to `adminLog` in the same
/// batch, so the log can't miss one.
///
/// The app uses [FirestoreAdminStore]; tests use [MemoryAdminStore].
abstract class AdminStore {
  Future<bool> isAdmin(String uid);
  Future<AdminCounts> counts();

  // Review: nothing users post is public until approved.
  Future<List<Story>> pendingStories();
  Future<void> approveStory(Story story, {required String adminUid});

  /// [builtIn] are the built-in collections (id -> title), which have no
  /// document in `collections`.
  Future<List<PendingEntry>> pendingEntries(Map<String, String> builtIn);
  Future<void> approveEntry(PendingEntry e, {required String adminUid});
  Future<void> rejectEntry(PendingEntry e, {required String adminUid, String why = 'Rejected'});

  // Published collections (Admin > Manage > Collections).
  Future<void> deleteEntry(String collectionId, String collectionTitle, TimelineEntry entry,
      {required String adminUid});
  Future<void> editEntry(String collectionId, String collectionTitle, TimelineEntry entry,
      {required int year, required String caption, required String adminUid});
  Future<void> renameCollection(String collectionId, String oldTitle, String title,
      {required String adminUid});

  /// Deletes every photo users added to the collection, with their entries.
  /// A collection a user started is deleted too; a built-in one stays with
  /// the years that are in the code.
  Future<void> deleteCollection(String collectionId, String title, {required String adminUid});

  Future<List<Place>> suggestionsToReview();
  Future<void> approveSuggestion(Place place, {required String adminUid});
  Future<void> rejectSuggestion(Place place, {required String adminUid, String why = 'Rejected'});

  /// Makes an approved suggestion one of the official places, keeping its
  /// id so its stories, supports and check-ins stay linked.
  Future<void> promoteSuggestion(Place place, {required String adminUid});

  /// Deletes a story and its photos (rejected, reported, or removed).
  Future<void> deleteStory(Story story, {required String adminUid, String why = 'Deleted'});

  // Reports.
  Future<List<Report>> reports();
  Future<Story?> storyById(String id);

  /// What [r] is about, or null if it was deleted already.
  Future<ReportTarget?> reportTarget(Report r);

  /// Deletes what [reports] are about (and its photos), and closes them.
  Future<void> removeReported(List<Report> reports, ReportTarget? target,
      {required String adminUid});
  Future<void> dismissReports(List<Report> reports, {required String adminUid, required String target});

  // Users.
  Future<List<UserSummary>> users();
  Future<Set<String>> suspendedUids();
  Future<void> suspend(UserSummary user, {required String adminUid, String reason = ''});
  Future<void> unsuspend(UserSummary user, {required String adminUid});

  // Official places.
  Future<void> savePlace(Place place, {required String adminUid, required bool isNew});
  Future<void> removePlace(Place place, {required String adminUid});

  // Missions and Mystery clues.
  Future<void> saveConfig(AppConfig config, {required String adminUid, required String what});

  // Announcements.
  Future<List<Announcement>> allAnnouncements();
  Future<void> postAnnouncement(String text, {required String adminUid});
  Future<void> endAnnouncement(Announcement a, {required String adminUid});

  Future<List<AdminLogEntry>> log();

  // Posts from before the review.
  Future<OldContent> findOldContent(Iterable<String> collectionIds);

  /// Publishes [approve] and deletes [delete] (stories about places that
  /// no longer exist).
  Future<void> publishOldContent(OldContent approve,
      {required List<Story> delete, required String adminUid});
}

class FirestoreAdminStore implements AdminStore {
  FirestoreAdminStore({FirebaseFirestore? db}) : _dbOverride = db;

  final FirebaseFirestore? _dbOverride;
  FirebaseFirestore get _db => _dbOverride ?? FirebaseFirestore.instance;

  static DateTime? _date(Object? v) => v is Timestamp ? v.toDate() : null;

  CollectionReference<Map<String, dynamic>> _entries(String collectionId) =>
      _db.collection('collections').doc(collectionId).collection('entries');

  /// Adds the log line to [batch].
  void _log(WriteBatch batch, String adminUid, String action, String target, [String detail = '']) {
    batch.set(_db.collection('adminLog').doc(), {
      'by': adminUid,
      'action': action,
      'target': target,
      'detail': detail,
      'at': FieldValue.serverTimestamp(),
    });
  }

  Map<String, dynamic> _approved(String adminUid) => {
        'status': 'approved',
        'reviewedBy': adminUid,
        'reviewedAt': FieldValue.serverTimestamp(),
      };

  @override
  Future<bool> isAdmin(String uid) async {
    try {
      return (await _db.collection('admins').doc(uid).get()).exists;
    } catch (e) {
      debugPrint('Could not check admin: $e');
      return false;
    }
  }

  @override
  Future<AdminCounts> counts() async {
    // count() downloads no documents: about 1 read per 1000 counted.
    final users = await _db.collection('users').count().get();
    final stories =
        await _db.collection('stories').where('status', isEqualTo: 'approved').count().get();
    return AdminCounts(users: users.count ?? 0, stories: stories.count ?? 0);
  }

  @override
  Future<List<Story>> pendingStories() async {
    final snap = await _db.collection('stories').where('status', isEqualTo: 'pending').get();
    return [for (final d in snap.docs) storyFromMap(d.id, d.data())]
      ..sort((a, b) => (a.createdAt ?? DateTime(0)).compareTo(b.createdAt ?? DateTime(0)));
  }

  @override
  Future<void> approveStory(Story story, {required String adminUid}) async {
    final batch = _db.batch();
    batch.update(_db.collection('stories').doc(story.id), _approved(adminUid));
    for (final id in story.photoIds) {
      batch.update(_db.collection('photos').doc(id), _approved(adminUid));
    }
    _log(batch, adminUid, 'Approved story', story.placeName, 'by ${story.authorName}');
    await batch.commit();
  }

  @override
  Future<List<PendingEntry>> pendingEntries(Map<String, String> builtIn) async {
    final cols = await _db.collection('collections').get();
    final titles = {
      ...builtIn,
      for (final d in cols.docs) d.id: d.data()['title'] as String? ?? 'Untitled collection',
    };
    final list = <PendingEntry>[];
    for (final e in titles.entries) {
      final snap = await _entries(e.key).get();
      for (final d in snap.docs) {
        if (d.data()['status'] != 'pending') continue;
        list.add(PendingEntry(
          collectionId: e.key,
          collectionTitle: e.value,
          entry: timelineEntryFromMap(d.id, d.data()),
          // Its only entry, in a collection a user started.
          newCollection: !builtIn.containsKey(e.key) && snap.docs.length == 1,
        ));
      }
    }
    return list;
  }

  @override
  Future<void> approveEntry(PendingEntry e, {required String adminUid}) async {
    final batch = _db.batch();
    batch.update(_entries(e.collectionId).doc(e.entry.id), _approved(adminUid));
    final photo = e.entry.photoId;
    if (photo != null) batch.update(_db.collection('photos').doc(photo), _approved(adminUid));
    _log(batch, adminUid, 'Approved collection photo', e.collectionTitle, '${e.entry.year}');
    await batch.commit();
  }

  @override
  Future<void> rejectEntry(PendingEntry e, {required String adminUid, String why = 'Rejected'}) async {
    final batch = _db.batch();
    batch.delete(_entries(e.collectionId).doc(e.entry.id));
    final photo = e.entry.photoId;
    if (photo != null) batch.delete(_db.collection('photos').doc(photo));
    if (e.newCollection) batch.delete(_db.collection('collections').doc(e.collectionId));
    _log(batch, adminUid, '$why collection photo', e.collectionTitle, '${e.entry.year}');
    await batch.commit();
  }

  @override
  Future<void> deleteEntry(String collectionId, String collectionTitle, TimelineEntry entry,
          {required String adminUid}) =>
      rejectEntry(
        PendingEntry(collectionId: collectionId, collectionTitle: collectionTitle, entry: entry),
        adminUid: adminUid,
        why: 'Deleted',
      );

  @override
  Future<void> editEntry(String collectionId, String collectionTitle, TimelineEntry entry,
      {required int year, required String caption, required String adminUid}) async {
    final batch = _db.batch();
    batch.update(_entries(collectionId).doc(entry.id), {'year': year, 'caption': caption});
    _log(batch, adminUid, 'Edited collection photo', collectionTitle, '$year');
    await batch.commit();
  }

  @override
  Future<void> renameCollection(String collectionId, String oldTitle, String title,
      {required String adminUid}) async {
    final batch = _db.batch();
    batch.update(_db.collection('collections').doc(collectionId), {'title': title});
    _log(batch, adminUid, 'Renamed collection', title, 'was "$oldTitle"');
    await batch.commit();
  }

  @override
  Future<void> deleteCollection(String collectionId, String title,
      {required String adminUid}) async {
    final entries = await _entries(collectionId).get();
    var batch = _db.batch();
    var writes = 0;
    Future<void> add(void Function(WriteBatch b) write) async {
      write(batch);
      if (++writes == 450) {
        await batch.commit();
        batch = _db.batch();
        writes = 0;
      }
    }

    for (final d in entries.docs) {
      final photo = d.data()['photoId'];
      if (photo is String) await add((b) => b.delete(_db.collection('photos').doc(photo)));
      await add((b) => b.delete(d.reference));
    }
    final builtIn = collectionId.startsWith(builtInCollectionPrefix);
    if (!builtIn) batch.delete(_db.collection('collections').doc(collectionId));
    _log(batch, adminUid, builtIn ? 'Removed added photos from collection' : 'Deleted collection',
        title, '${entries.docs.length} photo(s)');
    await batch.commit();
  }

  @override
  Future<List<Place>> suggestionsToReview() async {
    final snap = await _db.collection('suggestedPlaces').where('status', isEqualTo: 'pending').get();
    return [for (final d in snap.docs) suggestedPlaceFromMap(d.id, d.data())]
      ..sort((a, b) => (a.suggestedAt ?? DateTime(0)).compareTo(b.suggestedAt ?? DateTime(0)));
  }

  @override
  Future<void> approveSuggestion(Place place, {required String adminUid}) async {
    final batch = _db.batch();
    batch.update(_db.collection('suggestedPlaces').doc(place.id), _approved(adminUid));
    _log(batch, adminUid, 'Approved suggested place', place.name);
    await batch.commit();
  }

  @override
  Future<void> rejectSuggestion(Place place, {required String adminUid, String why = 'Rejected'}) async {
    final batch = _db.batch();
    batch.delete(_db.collection('suggestedPlaces').doc(place.id));
    _log(batch, adminUid, '$why suggested place', place.name);
    await batch.commit();
  }

  @override
  Future<void> promoteSuggestion(Place place, {required String adminUid}) async {
    final batch = _db.batch();
    batch.set(_db.collection('places').doc(place.id), placeToMap(place));
    batch.delete(_db.collection('suggestedPlaces').doc(place.id));
    _log(batch, adminUid, 'Made official place', place.name);
    await batch.commit();
  }

  @override
  Future<void> deleteStory(Story story, {required String adminUid, String why = 'Deleted'}) async {
    final batch = _db.batch();
    batch.delete(_db.collection('stories').doc(story.id));
    for (final id in story.photoIds) {
      batch.delete(_db.collection('photos').doc(id));
    }
    _log(batch, adminUid, '$why story', story.placeName, 'by ${story.authorName}');
    await batch.commit();
  }

  @override
  Future<List<Report>> reports() async {
    final snap = await _db.collection('reports').get();
    return [
      for (final d in snap.docs)
        Report(
          id: d.id,
          kind: ReportKind.values.firstWhere((k) => k.name == d.data()['kind'],
              orElse: () => ReportKind.story),
          targetId: d.data()['targetId'] as String? ?? '',
          collectionId: d.data()['collectionId'] as String?,
          targetOwner: d.data()['targetOwner'] as String?,
          reason: ReportReason.values.firstWhere((r) => r.name == d.data()['reason'],
              orElse: () => ReportReason.other),
          note: d.data()['note'] as String? ?? '',
          reportedBy: d.data()['reportedBy'] as String? ?? '',
          createdAt: _date(d.data()['createdAt']),
        ),
    ]..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
  }

  @override
  Future<Story?> storyById(String id) async {
    final snap = await _db.collection('stories').doc(id).get();
    final m = snap.data();
    return m == null ? null : storyFromMap(snap.id, m);
  }

  DocumentReference<Map<String, dynamic>> _reportedDoc(Report r) => switch (r.kind) {
        ReportKind.story => _db.collection('stories').doc(r.targetId),
        ReportKind.entry => _entries(r.collectionId ?? '_').doc(r.targetId),
        ReportKind.place => _db.collection('suggestedPlaces').doc(r.targetId),
      };

  @override
  Future<ReportTarget?> reportTarget(Report r) async {
    final m = (await _reportedDoc(r).get()).data();
    if (m == null) return null;
    switch (r.kind) {
      case ReportKind.story:
        final s = storyFromMap(r.targetId, m);
        return ReportTarget(
            title: 'Story about ${s.placeName} by ${s.authorName}',
            text: s.excerpt,
            photoIds: s.photoIds,
            ownerUid: s.authorUid);
      case ReportKind.entry:
        final e = timelineEntryFromMap(r.targetId, m);
        return ReportTarget(
            title: 'Collection photo (${e.year})',
            text: e.caption,
            photoIds: [?e.photoId],
            ownerUid: e.uploadedBy);
      case ReportKind.place:
        final p = suggestedPlaceFromMap(r.targetId, m);
        return ReportTarget(title: 'Suggested place: ${p.name}', text: p.blurb, ownerUid: p.suggestedBy);
    }
  }

  @override
  Future<void> removeReported(List<Report> reports, ReportTarget? target,
      {required String adminUid}) async {
    final r = reports.first;
    final batch = _db.batch();
    batch.delete(_reportedDoc(r));
    for (final id in target?.photoIds ?? const <String>[]) {
      batch.delete(_db.collection('photos').doc(id));
    }
    for (final x in reports) {
      batch.delete(_db.collection('reports').doc(x.id));
    }
    _log(batch, adminUid, 'Removed reported ${r.kind.name}', target?.title ?? r.targetId,
        '${reports.length} report(s)');
    await batch.commit();
  }

  @override
  Future<void> dismissReports(List<Report> reports,
      {required String adminUid, required String target}) async {
    final batch = _db.batch();
    for (final r in reports) {
      batch.delete(_db.collection('reports').doc(r.id));
    }
    _log(batch, adminUid, 'Closed reports', target, '${reports.length} report(s)');
    await batch.commit();
  }

  @override
  Future<List<UserSummary>> users() async {
    final snap = await _db.collection('users').limit(500).get();
    final list = [
      for (final d in snap.docs)
        UserSummary(
          uid: d.id,
          username: d.data()['username'] as String? ?? '',
          displayName: d.data()['displayName'] as String? ?? '',
          createdAt: _date(d.data()['createdAt']),
        ),
    ];
    return list..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
  }

  @override
  Future<Set<String>> suspendedUids() async =>
      {for (final d in (await _db.collection('suspensions').get()).docs) d.id};

  @override
  Future<void> suspend(UserSummary user, {required String adminUid, String reason = ''}) async {
    final batch = _db.batch();
    batch.set(_db.collection('suspensions').doc(user.uid), {
      'by': adminUid,
      'reason': reason,
      'at': FieldValue.serverTimestamp(),
    });
    _log(batch, adminUid, 'Suspended user', user.name, reason);
    await batch.commit();
  }

  @override
  Future<void> unsuspend(UserSummary user, {required String adminUid}) async {
    final batch = _db.batch();
    batch.delete(_db.collection('suspensions').doc(user.uid));
    _log(batch, adminUid, 'Lifted suspension', user.name);
    await batch.commit();
  }

  @override
  Future<void> savePlace(Place place, {required String adminUid, required bool isNew}) async {
    final batch = _db.batch();
    batch.set(_db.collection('places').doc(place.id), placeToMap(place));
    _log(batch, adminUid, isNew ? 'Added place' : 'Edited place', place.name);
    await batch.commit();
  }

  @override
  Future<void> removePlace(Place place, {required String adminUid}) async {
    final batch = _db.batch();
    batch.delete(_db.collection('places').doc(place.id));
    _log(batch, adminUid, 'Removed place', place.name);
    await batch.commit();
  }

  @override
  Future<void> saveConfig(AppConfig config, {required String adminUid, required String what}) async {
    final batch = _db.batch();
    batch.set(_db.collection('appConfig').doc('content'), appConfigToMap(config));
    _log(batch, adminUid, 'Changed $what', what);
    await batch.commit();
  }

  @override
  Future<List<Announcement>> allAnnouncements() async {
    final snap = await _db
        .collection('announcements')
        .orderBy('createdAt', descending: true)
        .limit(20)
        .get();
    return [for (final d in snap.docs) announcementFromMap(d.id, d.data())];
  }

  @override
  Future<void> postAnnouncement(String text, {required String adminUid}) async {
    final batch = _db.batch();
    batch.set(_db.collection('announcements').doc(), {
      'text': text,
      'active': true,
      'createdBy': adminUid,
      'createdAt': FieldValue.serverTimestamp(),
    });
    _log(batch, adminUid, 'Posted announcement', text);
    await batch.commit();
  }

  @override
  Future<void> endAnnouncement(Announcement a, {required String adminUid}) async {
    final batch = _db.batch();
    batch.update(_db.collection('announcements').doc(a.id), {'active': false});
    _log(batch, adminUid, 'Ended announcement', a.text);
    await batch.commit();
  }

  @override
  Future<List<AdminLogEntry>> log() async {
    final snap =
        await _db.collection('adminLog').orderBy('at', descending: true).limit(200).get();
    return [
      for (final d in snap.docs)
        AdminLogEntry(
          adminUid: d.data()['by'] as String? ?? '',
          action: d.data()['action'] as String? ?? '',
          target: d.data()['target'] as String? ?? '',
          detail: d.data()['detail'] as String? ?? '',
          at: _date(d.data()['at']),
        ),
    ];
  }

  @override
  Future<OldContent> findOldContent(Iterable<String> collectionIds) async {
    bool old(Map<String, dynamic> m) => !m.containsKey('status');
    final stories = await _db.collection('stories').get();
    final suggestions = await _db.collection('suggestedPlaces').get();
    final cols = await _db.collection('collections').get();
    final entries = <(String, String)>[];
    for (final id in {...collectionIds, for (final d in cols.docs) d.id}) {
      for (final d in (await _entries(id).get()).docs) {
        if (old(d.data())) entries.add((id, d.id));
      }
    }
    return OldContent(
      stories: [for (final d in stories.docs) if (old(d.data())) storyFromMap(d.id, d.data())],
      entries: entries,
      suggestionIds: [for (final d in suggestions.docs) if (old(d.data())) d.id],
    );
  }

  @override
  Future<void> publishOldContent(OldContent approve,
      {required List<Story> delete, required String adminUid}) async {
    // A batch holds at most 500 writes.
    var batch = _db.batch();
    var writes = 0;
    Future<void> add(void Function(WriteBatch b) write) async {
      write(batch);
      if (++writes == 450) {
        await batch.commit();
        batch = _db.batch();
        writes = 0;
      }
    }

    for (final s in approve.stories) {
      await add((b) => b.update(_db.collection('stories').doc(s.id), _approved(adminUid)));
    }
    for (final (col, id) in approve.entries) {
      await add((b) => b.update(_entries(col).doc(id), _approved(adminUid)));
    }
    for (final id in approve.suggestionIds) {
      await add((b) => b.update(_db.collection('suggestedPlaces').doc(id), _approved(adminUid)));
    }
    for (final s in delete) {
      await add((b) => b.delete(_db.collection('stories').doc(s.id)));
      for (final p in s.photoIds) {
        await add((b) => b.delete(_db.collection('photos').doc(p)));
      }
    }
    _log(batch, adminUid, 'Published older posts', '${approve.count} post(s)',
        delete.isEmpty ? '' : 'deleted ${delete.length} old test stories');
    await batch.commit();
  }
}

Map<String, dynamic> appConfigToMap(AppConfig c) => {
      'missions': {
        for (final e in c.missions.entries)
          e.key: {'title': e.value.title, 'detail': e.value.detail, 'points': e.value.points},
      },
      if (c.clues != null)
        'clues': [
          for (final clue in c.clues!)
            {'clue': clue.clue, 'placeId': clue.placeId, 'radiusKm': clue.radiusKm},
        ],
      if (c.badges != null)
        'badges': [
          for (final b in c.badges!)
            {
              'id': b.id,
              'name': b.name,
              'icon': b.icon,
              'rule': b.rule.name,
              'minimum': b.minimum,
              'howTo': b.howTo,
            },
        ],
      'customMissions': [
        for (final m in c.customMissions)
          {
            'id': m.id,
            'title': m.title,
            'detail': m.detail,
            'points': m.points,
            'period': m.period.name,
            'task': m.task.name,
            'goal': m.goal,
          },
      ],
    };

/// Keeps everything in memory, on top of a [MemoryActivityStore]. Used by
/// tests.
class MemoryAdminStore implements AdminStore {
  MemoryAdminStore(this.activity);

  final MemoryActivityStore activity;

  final Set<String> admins = {};
  final List<UserSummary> accounts = [];
  final List<AdminLogEntry> logEntries = [];
  final List<Announcement> announcementList = [];
  final Map<String, Place> officialPlaces = {};
  final Set<String> removedPlaces = {};
  AppConfig savedConfig = AppConfig.empty;
  int _next = 1;

  void _log(String adminUid, String action, String target, [String detail = '']) => logEntries
      .insert(0, AdminLogEntry(adminUid: adminUid, action: action, target: target, detail: detail));

  @override
  Future<bool> isAdmin(String uid) async => admins.contains(uid);

  @override
  Future<AdminCounts> counts() async => AdminCounts(
        users: accounts.length,
        stories: (await activity.loadStories()).length,
      );

  @override
  Future<List<Story>> pendingStories() async =>
      activity.allStories.where((s) => s.pendingReview).toList();

  @override
  Future<void> approveStory(Story story, {required String adminUid}) async {
    activity.approveStory(story.id);
    _log(adminUid, 'Approved story', story.placeName);
  }

  @override
  Future<List<PendingEntry>> pendingEntries(Map<String, String> builtIn) async => [
        for (final e in builtIn.entries)
          for (final entry in activity.builtInEntries[e.key] ?? const <TimelineEntry>[])
            if (entry.pendingReview)
              PendingEntry(collectionId: e.key, collectionTitle: e.value, entry: entry),
        for (final c in activity.collections)
          for (final entry in c.timeline)
            if (entry.pendingReview)
              PendingEntry(
                collectionId: c.id,
                collectionTitle: c.title,
                entry: entry,
                newCollection: c.timeline.length == 1,
              ),
      ];

  @override
  Future<void> approveEntry(PendingEntry e, {required String adminUid}) async {
    activity.reviewEntry(e.collectionId, e.entry.id!, approve: true);
    _log(adminUid, 'Approved collection photo', e.collectionTitle);
  }

  @override
  Future<void> rejectEntry(PendingEntry e, {required String adminUid, String why = 'Rejected'}) async {
    activity.reviewEntry(e.collectionId, e.entry.id!, approve: false);
    if (e.newCollection) activity.collections.removeWhere((c) => c.id == e.collectionId);
    _log(adminUid, '$why collection photo', e.collectionTitle);
  }

  @override
  Future<void> deleteEntry(String collectionId, String collectionTitle, TimelineEntry entry,
      {required String adminUid}) async {
    activity.reviewEntry(collectionId, entry.id!, approve: false);
    _log(adminUid, 'Deleted collection photo', collectionTitle);
  }

  @override
  Future<void> editEntry(String collectionId, String collectionTitle, TimelineEntry entry,
      {required int year, required String caption, required String adminUid}) async {
    TimelineEntry change(TimelineEntry e) => e.id != entry.id
        ? e
        : TimelineEntry(
            year: year,
            caption: caption,
            id: e.id,
            photoId: e.photoId,
            uploadedBy: e.uploadedBy,
            pendingReview: e.pendingReview);
    final built = activity.builtInEntries[collectionId];
    if (built != null) activity.builtInEntries[collectionId] = built.map(change).toList();
    final i = activity.collections.indexWhere((c) => c.id == collectionId);
    if (i >= 0) {
      final c = activity.collections[i];
      activity.collections[i] = TransformationCollection(
          id: c.id, title: c.title, kind: c.kind, placeId: c.placeId, timeline: c.timeline.map(change).toList());
    }
    _log(adminUid, 'Edited collection photo', collectionTitle);
  }

  @override
  Future<void> renameCollection(String collectionId, String oldTitle, String title,
      {required String adminUid}) async {
    final i = activity.collections.indexWhere((c) => c.id == collectionId);
    if (i >= 0) {
      final c = activity.collections[i];
      activity.collections[i] = TransformationCollection(
          id: c.id, title: title, kind: c.kind, placeId: c.placeId, timeline: c.timeline);
    }
    _log(adminUid, 'Renamed collection', title);
  }

  @override
  Future<void> deleteCollection(String collectionId, String title, {required String adminUid}) async {
    activity.builtInEntries.remove(collectionId);
    activity.collections.removeWhere((c) => c.id == collectionId);
    _log(adminUid, 'Deleted collection', title);
  }

  @override
  Future<List<Place>> suggestionsToReview() async =>
      activity.suggested.where((p) => p.pendingReview).toList();

  @override
  Future<void> approveSuggestion(Place place, {required String adminUid}) async {
    activity.reviewSuggestion(place.id, approve: true);
    _log(adminUid, 'Approved suggested place', place.name);
  }

  @override
  Future<void> rejectSuggestion(Place place, {required String adminUid, String why = 'Rejected'}) async {
    activity.reviewSuggestion(place.id, approve: false);
    _log(adminUid, '$why suggested place', place.name);
  }

  @override
  Future<void> promoteSuggestion(Place place, {required String adminUid}) async {
    activity.reviewSuggestion(place.id, approve: false);
    officialPlaces[place.id] = place;
    _log(adminUid, 'Made official place', place.name);
  }

  @override
  Future<void> deleteStory(Story story, {required String adminUid, String why = 'Deleted'}) async {
    activity.removeStory(story.id);
    _log(adminUid, '$why story', story.placeName);
  }

  @override
  Future<List<Report>> reports() async => activity.reports.values.toList();

  @override
  Future<Story?> storyById(String id) async =>
      activity.allStories.where((s) => s.id == id).firstOrNull;

  @override
  Future<ReportTarget?> reportTarget(Report r) async {
    switch (r.kind) {
      case ReportKind.story:
        final s = activity.allStories.where((s) => s.id == r.targetId).firstOrNull;
        return s == null
            ? null
            : ReportTarget(
                title: 'Story about ${s.placeName} by ${s.authorName}',
                text: s.excerpt,
                photoIds: s.photoIds,
                ownerUid: s.authorUid);
      case ReportKind.entry:
        final all = [
          ...activity.builtInEntries[r.collectionId] ?? const <TimelineEntry>[],
          for (final c in activity.collections)
            if (c.id == r.collectionId) ...c.timeline,
        ];
        final e = all.where((e) => e.id == r.targetId).firstOrNull;
        return e == null
            ? null
            : ReportTarget(title: 'Collection photo (${e.year})', text: e.caption, ownerUid: e.uploadedBy);
      case ReportKind.place:
        final p = activity.suggested.where((p) => p.id == r.targetId).firstOrNull;
        return p == null ? null : ReportTarget(title: 'Suggested place: ${p.name}', text: p.blurb);
    }
  }

  @override
  Future<void> removeReported(List<Report> reports, ReportTarget? target,
      {required String adminUid}) async {
    final r = reports.first;
    switch (r.kind) {
      case ReportKind.story:
        activity.removeStory(r.targetId);
      case ReportKind.entry:
        activity.reviewEntry(r.collectionId!, r.targetId, approve: false);
      case ReportKind.place:
        activity.reviewSuggestion(r.targetId, approve: false);
    }
    for (final x in reports) {
      activity.reports.remove(x.id);
    }
    _log(adminUid, 'Removed reported ${r.kind.name}', target?.title ?? r.targetId);
  }

  @override
  Future<void> dismissReports(List<Report> reports,
      {required String adminUid, required String target}) async {
    for (final r in reports) {
      activity.reports.remove(r.id);
    }
    _log(adminUid, 'Closed reports', target);
  }

  @override
  Future<List<UserSummary>> users() async => List.of(accounts);

  @override
  Future<Set<String>> suspendedUids() async => {...activity.suspended};

  @override
  Future<void> suspend(UserSummary user, {required String adminUid, String reason = ''}) async {
    activity.suspended.add(user.uid);
    _log(adminUid, 'Suspended user', user.name, reason);
  }

  @override
  Future<void> unsuspend(UserSummary user, {required String adminUid}) async {
    activity.suspended.remove(user.uid);
    _log(adminUid, 'Lifted suspension', user.name);
  }

  @override
  Future<void> savePlace(Place place, {required String adminUid, required bool isNew}) async {
    officialPlaces[place.id] = place;
    _log(adminUid, isNew ? 'Added place' : 'Edited place', place.name);
  }

  @override
  Future<void> removePlace(Place place, {required String adminUid}) async {
    officialPlaces.remove(place.id);
    removedPlaces.add(place.id);
    _log(adminUid, 'Removed place', place.name);
  }

  @override
  Future<void> saveConfig(AppConfig config, {required String adminUid, required String what}) async {
    savedConfig = config;
    activity.config.add(config);
    _log(adminUid, 'Changed $what', what);
  }

  @override
  Future<List<Announcement>> allAnnouncements() async => List.of(announcementList);

  @override
  Future<void> postAnnouncement(String text, {required String adminUid}) async {
    announcementList.insert(
        0, Announcement(id: 'a${_next++}', text: text, active: true, createdAt: DateTime.now()));
    activity.announcements.add(announcementList.where((a) => a.active).toList());
    _log(adminUid, 'Posted announcement', text);
  }

  @override
  Future<void> endAnnouncement(Announcement a, {required String adminUid}) async {
    final i = announcementList.indexWhere((x) => x.id == a.id);
    if (i >= 0) {
      announcementList[i] = Announcement(id: a.id, text: a.text, active: false, createdAt: a.createdAt);
    }
    activity.announcements.add(announcementList.where((a) => a.active).toList());
    _log(adminUid, 'Ended announcement', a.text);
  }

  @override
  Future<List<AdminLogEntry>> log() async => List.of(logEntries);

  /// Tests put older posts here.
  OldContent oldContent = const OldContent();
  OldContent? published;
  List<Story> deletedOld = const [];

  @override
  Future<OldContent> findOldContent(Iterable<String> collectionIds) async => oldContent;

  @override
  Future<void> publishOldContent(OldContent approve,
      {required List<Story> delete, required String adminUid}) async {
    published = approve;
    deletedOld = delete;
    oldContent = const OldContent();
    _log(adminUid, 'Published older posts', '${approve.count} post(s)');
  }
}
