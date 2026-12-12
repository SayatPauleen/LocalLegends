import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/dashboard_models.dart';
import '../models/app_models.dart';
import '../models/admin_models.dart';
import 'sample_content_repository.dart' show distanceFromCenterKm, cityCenterLat, cityCenterLng;

/// Where a user's activity (points, supported places, mission progress,
/// drafts) and the community stories are saved.
///
/// The app uses [FirestoreActivityStore]. Tests use [MemoryActivityStore]
/// so they run without Firebase.
abstract class ActivityStore {
  /// The user's saved activity, or an empty map for a new user.
  Future<Map<String, dynamic>> loadActivity(String uid);

  /// Saves the activity document.
  ///
  /// `points` in [data] is ignored: the saved total only grows through
  /// [completions] (completionId -> points), and each completion counts
  /// once ever, even from two phones. With completions this is one
  /// transaction that needs internet; without them it's a plain write that
  /// also works offline.
  Future<SaveResult> saveActivity(
    String uid,
    Map<String, dynamic> data, {
    Map<String, int> completions = const {},
  });

  /// Newest community stories first: the approved ones, plus [uid]'s own
  /// stories still waiting for review (admin interface).
  Future<List<Story>> loadStories({String? uid});

  /// Saves a new story and returns it with its real id.
  Future<Story> publishStory(Story story);

   /// Live list of places. Empty until the `places` collection has documents.
  Stream<List<Place>> watchPlaces();

  /// True while the app can reach Firestore, false while it shows saved
  /// (cached) data because the phone is offline (plan C4).
  Stream<bool> watchOnline();

  /// Live list of places that users suggested (F-11), from the
  /// `suggestedPlaces` collection: the ones an admin approved, plus the
  /// ones [uid] suggested that are still waiting for review.
  Stream<List<Place>> watchSuggestedPlaces(String uid);

  /// Saves a place a user suggested and returns it with its id
  /// (starting with [suggestedPlaceIdPrefix]).
  Future<Place> suggestPlace(Place place);

  /// Adds [uid] to the people who confirmed suggested place [placeId] by
  /// checking in there.
  Future<void> confirmSuggestedPlace(String placeId, String uid);

  /// Makes Firestore `places` exactly [places]: writes each one and deletes
  /// any other (e.g. the old sample places). Used once, see
  /// ContentProvider.uploadPlaces.
  Future<void> replacePlaces(List<Place> places);

  /// Saves what others see on [uid]'s profile in users/{uid} (plan D4).
  /// [supportedPlaceIds] is null to keep the supported places hidden.
  Future<void> savePublicProfile(
    String uid, {
    required bool isPublic,
    List<String>? supportedPlaceIds,
  });

  /// [uid]'s public profile, or null when users/{uid} doesn't exist.
  Future<PublicProfile?> loadPublicProfile(String uid);

  /// All Neighborhood Transformation collections with their entries,
  /// oldest year first: approved entries, plus [uid]'s own still waiting
  /// for review. Collections with no entries to show are skipped.
  Future<List<TransformationCollection>> loadCollections({String? uid});

  /// Starts a new collection with no entries yet and returns its id.
  Future<String> createCollection({
    required String uid,
    required String title,
    required CollectionKind kind,
    String? placeId,
  });

  /// The years users added to collection [collectionId], oldest first.
  /// Used for the built-in collections, which have no document of their
  /// own in `collections`.
  Future<List<TimelineEntry>> loadEntries(String collectionId, {String? uid});

  /// True when an admin suspended [uid]: they can browse but not post.
  Future<bool> isSuspended(String uid);

  /// What admins changed in the app content (missions, clues), live.
  Stream<AppConfig> watchConfig();

  /// Announcements that are on, newest first, live.
  Stream<List<Announcement>> watchAnnouncements();

  /// Saves a user's report. Throws [AlreadyReportedException] if this user
  /// already reported it.
  Future<void> submitReport(Report report);

  /// Adds one year (then or now photo) to a collection.
  Future<TimelineEntry> addCollectionEntry({
    required String uid,
    required String collectionId,
    required int year,
    required String caption,
    String? photoId,
  });
}

/// What [ActivityStore.saveActivity] reports back.
class SaveResult {
  const SaveResult({this.points, this.alreadyDone = const {}});

  /// The saved points total, when completions were sent.
  final int? points;

  /// Completion ids that were saved before (e.g. from another phone), so
  /// their points were not added again.
  final Set<String> alreadyDone;
}

/// Firestore layout:
///   users/{uid}/private/activity       one document, only the owner can read it
///   users/{uid}/completions/{id}       one per completed mission, never changed
///   stories/{storyId}                  every signed-in user can read
///   places/{placeId}                   every signed-in user can read
///   suggestedPlaces/{sug_id}           places users suggested (F-11)
///   collections/{id}                   title, kind, placeId?
///   collections/{id}/entries/{id}      year, caption, photoId?
///   photos/{photoId}                   saved by PhotoService
class FirestoreActivityStore implements ActivityStore {
  FirestoreActivityStore({FirebaseFirestore? db}) : _dbOverride = db;

  final FirebaseFirestore? _dbOverride;
  FirebaseFirestore get _db => _dbOverride ?? FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> _activityDoc(String uid) =>
      _db.collection('users').doc(uid).collection('private').doc('activity');

  @override
  Future<Map<String, dynamic>> loadActivity(String uid) async {
    final snap = await _activityDoc(uid).get();
    return snap.data() ?? <String, dynamic>{};

  }

  DocumentReference<Map<String, dynamic>> _completionDoc(String uid, String id) =>
      _db.collection('users').doc(uid).collection('completions').doc(id);

  @override
  Future<SaveResult> saveActivity(
    String uid,
    Map<String, dynamic> data, {
    Map<String, int> completions = const {},
  }) async {
    final doc = _activityDoc(uid);
    final fields = Map<String, dynamic>.from(data)..remove('points');

    if (completions.isEmpty) {
      // Replaces these fields and leaves `points` as it is on the server.
      await doc.set(fields, SetOptions(mergeFields: fields.keys.toList()));
      return const SaveResult();
    }

    return _db.runTransaction((tx) async {
      // A transaction does all its reads before any write.
      final snap = await tx.get(doc);
      final done = <String>{};
      for (final id in completions.keys) {
        if ((await tx.get(_completionDoc(uid, id))).exists) done.add(id);
      }

      var total = (snap.data()?['points'] as num?)?.toInt() ?? 0;
      for (final e in completions.entries) {
        if (done.contains(e.key)) continue;
        total += e.value;
        tx.set(_completionDoc(uid, e.key), {
          'points': e.value,
          'completedAt': FieldValue.serverTimestamp(),
        });
      }
      tx.set(
        doc,
        {...fields, 'points': total},
        SetOptions(mergeFields: [...fields.keys, 'points']),
      );
      return SaveResult(points: total, alreadyDone: done);
    });
  }

  /// Two queries, because the rules only let a user list approved stories
  /// and their own. Sorted here: ordering in the query would need a
  /// composite index.
  @override
  Future<List<Story>> loadStories({String? uid}) async {
    final col = _db.collection('stories');
    final snaps = await Future.wait([
      col.where('status', isEqualTo: 'approved').limit(300).get(),
      if (uid != null) col.where('authorUid', isEqualTo: uid).limit(100).get(),
    ]);
    final byId = <String, Story>{
      for (final snap in snaps)
        for (final d in snap.docs) d.id: storyFromMap(d.id, d.data()),
    };
    return byId.values.toList()
      ..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
  }

  @override
  Future<Story> publishStory(Story story) async {
    final ref = await _db.collection('stories').add({
      ...storyToMap(story),
      'createdAt': FieldValue.serverTimestamp(),
      // Others see it once an admin approves it (admin interface).
      'status': 'pending',
    });
    return copyStoryWithId(story, ref.id, pendingReview: true);
  }

  @override
  Stream<List<Place>> watchPlaces() => _db
      .collection('places')
      .snapshots()
      .map((snap) => [for (final d in snap.docs) placeFromMap(d.id, d.data())]);

  /// Two queries, because the rules only let a user read approved
  /// suggestions and their own (a query must match what the rules allow).
  @override
  Stream<List<Place>> watchSuggestedPlaces(String uid) {
    final col = _db.collection('suggestedPlaces');
    return _latestOfBoth(
      col.where('status', isEqualTo: 'approved').snapshots(),
      col.where('createdBy', isEqualTo: uid).snapshots(),
    ).map((pair) {
      final byId = <String, Place>{};
      for (final snap in [pair.$1, pair.$2]) {
        for (final d in snap.docs) {
          byId[d.id] = suggestedPlaceFromMap(d.id, d.data());
        }
      }
      return byId.values.toList();
    });
  }

  @override
  Future<Place> suggestPlace(Place place) async {
    final ref = _db
        .collection('suggestedPlaces')
        .doc('$suggestedPlaceIdPrefix${_db.collection('suggestedPlaces').doc().id}');
    await ref.set({
      ...placeToMap(place),
      'createdBy': place.suggestedBy,
      'createdAt': FieldValue.serverTimestamp(),
      'confirmedBy': <String>[],
      // Hidden from others until an admin approves it (admin interface).
      'status': 'pending',
    });
    return suggestedPlaceFromMap(ref.id, {
      ...placeToMap(place),
      'createdBy': place.suggestedBy,
      'confirmedBy': <String>[],
      'status': 'pending',
    }, createdAt: place.suggestedAt);
  }

  @override
  Future<void> confirmSuggestedPlace(String placeId, String uid) =>
      _db.collection('suggestedPlaces').doc(placeId).update({
        'confirmedBy': FieldValue.arrayUnion([uid]),
      });

  /// Firestore says whether a snapshot came from the server or only from
  /// the cache on the phone; from the cache means it can't reach the server.
  @override
  Stream<bool> watchOnline() => _db
      .collection('places')
      .limit(1)
      .snapshots(includeMetadataChanges: true)
      .map((snap) => !snap.metadata.isFromCache);

  @override
  Future<void> replacePlaces(List<Place> places) async {
    final col = _db.collection('places');
    final existing = await col.get();
    final keep = {for (final p in places) p.id};
    final batch = _db.batch();
    for (final d in existing.docs) {
      if (!keep.contains(d.id)) batch.delete(d.reference);
    }
    for (final p in places) {
      batch.set(col.doc(p.id), placeToMap(p));
    }
    await batch.commit();
  }

  @override
  Future<void> savePublicProfile(
    String uid, {
    required bool isPublic,
    List<String>? supportedPlaceIds,
  }) =>
      _db.collection('users').doc(uid).set({
        'publicProfile': isPublic,
        'supportedPlaceIds': supportedPlaceIds ?? FieldValue.delete(),
      }, SetOptions(merge: true));

  @override
  Future<PublicProfile?> loadPublicProfile(String uid) async {
    final snap = await _db.collection('users').doc(uid).get();
    final m = snap.data();
    return m == null ? null : publicProfileFromMap(uid, m);
  }

  @override
  Future<List<TransformationCollection>> loadCollections({String? uid}) async {
    final snap = await _db.collection('collections').get();
    final list = await Future.wait(snap.docs.map((d) async {
      return collectionFromMap(d.id, d.data(), await loadEntries(d.id, uid: uid));
    }));
    // A card needs at least one year, so skip empty collections.
    return list.where((c) => c.timeline.isNotEmpty).toList();
  }

  /// Approved entries plus [uid]'s own (two queries, like the stories).
  @override
  Future<List<TimelineEntry>> loadEntries(String collectionId, {String? uid}) async {
    final col = _db.collection('collections').doc(collectionId).collection('entries');
    final snaps = await Future.wait([
      col.where('status', isEqualTo: 'approved').get(),
      if (uid != null) col.where('uploadedBy', isEqualTo: uid).get(),
    ]);
    final byId = <String, TimelineEntry>{
      for (final snap in snaps)
        for (final e in snap.docs) e.id: timelineEntryFromMap(e.id, e.data()),
    };
    return byId.values.toList()..sort((a, b) => a.year.compareTo(b.year));
  }

  @override
  Future<bool> isSuspended(String uid) async =>
      (await _db.collection('suspensions').doc(uid).get()).exists;

  @override
  Stream<AppConfig> watchConfig() => _db
      .collection('appConfig')
      .doc('content')
      .snapshots()
      .map((snap) => appConfigFromMap(snap.data()));

  @override
  Stream<List<Announcement>> watchAnnouncements() => _db
      .collection('announcements')
      .where('active', isEqualTo: true)
      .snapshots()
      .map((snap) => [for (final d in snap.docs) announcementFromMap(d.id, d.data())]
        ..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0))));

  @override
  Future<void> submitReport(Report report) async {
    final ref = _db.collection('reports').doc(report.id);
    try {
      await ref.set({
        'kind': report.kind.name,
        'targetId': report.targetId,
        if (report.collectionId != null) 'collectionId': report.collectionId,
        if (report.targetOwner != null) 'targetOwner': report.targetOwner,
        'reason': report.reason.name,
        'note': report.note,
        'reportedBy': report.reportedBy,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      // The id is per user and thing: writing it again is an update, which
      // the rules don't allow.
      if (e.code == 'permission-denied') throw const AlreadyReportedException();
      rethrow;
    }
  }

  @override
  Future<String> createCollection({
    required String uid,
    required String title,
    required CollectionKind kind,
    String? placeId,
  }) async {
    final ref = await _db.collection('collections').add({
      'title': title,
      'kind': kind.name,
      if (placeId != null) 'placeId': placeId,
      'createdBy': uid,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  @override
  Future<TimelineEntry> addCollectionEntry({
    required String uid,
    required String collectionId,
    required int year,
    required String caption,
    String? photoId,
  }) async {
    final ref = await _db
        .collection('collections')
        .doc(collectionId)
        .collection('entries')
        .add({
      'year': year,
      'caption': caption,
      if (photoId != null) 'photoId': photoId,
      'uploadedBy': uid,
      'createdAt': FieldValue.serverTimestamp(),
      // Others see it once an admin approves it (admin interface).
      'status': 'pending',
    });
    return TimelineEntry(
      id: ref.id,
      year: year,
      caption: caption,
      photoId: photoId,
      uploadedBy: uid,
      pendingReview: true,
    );
  }
}

/// Keeps everything in memory. Used by widget tests.
class MemoryActivityStore implements ActivityStore {
  MemoryActivityStore({List<Story>? stories}) : _stories = [...?stories];

  final Map<String, Map<String, dynamic>> _activity = {};
  final Map<String, Set<String>> _completions = {};
  final List<Story> _stories;
  int _nextId = 1;

  /// Tests set this to make the next save fail, like having no internet.
  bool failNextSave = false;

  /// Puts a saved activity document in place as is, e.g. old data.
  void seed(String uid, Map<String, dynamic> data) =>
      _activity[uid] = Map<String, dynamic>.from(data);

  /// Completion ids saved for a user.
  Set<String> completionsOf(String uid) => {...?_completions[uid]};

  @override
  Future<Map<String, dynamic>> loadActivity(String uid) async =>
      Map<String, dynamic>.from(_activity[uid] ?? const {});

  @override
  Future<SaveResult> saveActivity(
    String uid,
    Map<String, dynamic> data, {
    Map<String, int> completions = const {},
  }) async {
    if (failNextSave) {
      failNextSave = false;
      throw StateError('Save failed (test)');
    }
    // Same rules as Firestore: points only grow through new completions.
    final old = _activity[uid] ?? const {};
    var total = (old['points'] as num?)?.toInt() ?? 0;
    final saved = _completions.putIfAbsent(uid, () => {});
    final done = <String>{};
    for (final e in completions.entries) {
      if (!saved.add(e.key)) {
        done.add(e.key);
      } else {
        total += e.value;
      }
    }
    _activity[uid] = {...Map<String, dynamic>.from(data), 'points': total};
    return completions.isEmpty
        ? const SaveResult()
        : SaveResult(points: total, alreadyDone: done);
  }

  /// Like the rules: approved stories, plus [uid]'s own pending ones.
  @override
  Future<List<Story>> loadStories({String? uid}) async =>
      [for (final s in _stories) if (!s.pendingReview || s.authorUid == uid) s];

  /// Every story, pending ones too (what an admin sees).
  List<Story> get allStories => List.of(_stories);

  /// What an admin's approve does (see MemoryAdminStore).
  void approveStory(String storyId) {
    final i = _stories.indexWhere((s) => s.id == storyId);
    if (i >= 0) _stories[i] = copyStoryWithId(_stories[i], storyId, pendingReview: false);
  }

  @override
  Future<Story> publishStory(Story story) async {
    final saved = copyStoryWithId(story, 'mem${_nextId++}', pendingReview: true);
    _stories.insert(0, saved);
    return saved;
  }

  @override
  Stream<List<Place>> watchPlaces() => const Stream.empty();

  /// Suggested places, newest last. Tests can read or seed this.
  final List<Place> suggested = [];
  final _suggestedChanges = StreamController<List<Place>>.broadcast();

  /// Like the rules: approved suggestions, plus [uid]'s own pending ones.
  @override
  Stream<List<Place>> watchSuggestedPlaces(String uid) async* {
    List<Place> visible(List<Place> all) =>
        [for (final p in all) if (!p.pendingReview || p.suggestedBy == uid) p];
    yield visible(suggested);
    yield* _suggestedChanges.stream.map(visible);
  }

  /// What an admin's approve or reject does (see MemoryAdminStore).
  void reviewSuggestion(String placeId, {required bool approve}) {
    final i = suggested.indexWhere((p) => p.id == placeId);
    if (i < 0) throw StateError('No suggested place $placeId');
    if (approve) {
      suggested[i] = copyPlace(suggested[i], pendingReview: false);
    } else {
      suggested.removeAt(i);
    }
    _suggestedChanges.add(List.of(suggested));
  }

  /// Removes a story, as an admin can (see MemoryAdminStore).
  void removeStory(String storyId) => _stories.removeWhere((s) => s.id == storyId);

  @override
  Future<Place> suggestPlace(Place place) async {
    final saved = Place(
      id: '$suggestedPlaceIdPrefix${_nextId++}',
      name: place.name,
      category: place.category,
      distanceKm: place.distanceKm,
      storyCount: 0,
      blurb: place.blurb,
      lat: place.lat,
      lng: place.lng,
      suggestedBy: place.suggestedBy,
      suggestedAt: place.suggestedAt,
      pendingReview: true,
    );
    suggested.add(saved);
    _suggestedChanges.add(List.of(suggested));
    return saved;
  }

  @override
  Future<void> confirmSuggestedPlace(String placeId, String uid) async {
    final i = suggested.indexWhere((p) => p.id == placeId);
    if (i < 0) throw StateError('No suggested place $placeId');
    suggested[i] = suggested[i].withConfirmation(uid);
    _suggestedChanges.add(List.of(suggested));
  }

  /// Tests add false or true here to go offline or back online.
  final online = StreamController<bool>.broadcast();

  @override
  Stream<bool> watchOnline() => online.stream;

  @override
  Future<void> replacePlaces(List<Place> places) async {}

  /// users/{uid} documents. Tests can put one here with [seedUser].
  final Map<String, Map<String, dynamic>> users = {};

  void seedUser(String uid, Map<String, dynamic> data) =>
      users[uid] = Map<String, dynamic>.from(data);

  @override
  Future<void> savePublicProfile(
    String uid, {
    required bool isPublic,
    List<String>? supportedPlaceIds,
  }) async {
    final doc = users.putIfAbsent(uid, () => {});
    doc['publicProfile'] = isPublic;
    if (supportedPlaceIds == null) {
      doc.remove('supportedPlaceIds');
    } else {
      doc['supportedPlaceIds'] = List.of(supportedPlaceIds);
    }
  }

  @override
  Future<PublicProfile?> loadPublicProfile(String uid) async {
    final m = users[uid];
    return m == null ? null : publicProfileFromMap(uid, m);
  }

  /// Tests can put collections here. Empty means the app shows the samples.
  List<TransformationCollection> collections = [];

  static bool _visible(TimelineEntry e, String? uid) => !e.pendingReview || e.uploadedBy == uid;

  /// Like the rules: approved entries, plus [uid]'s own pending ones.
  @override
  Future<List<TransformationCollection>> loadCollections({String? uid}) async => [
        for (final c in collections)
          if (c.timeline.any((e) => _visible(e, uid)))
            TransformationCollection(
              id: c.id,
              title: c.title,
              kind: c.kind,
              placeId: c.placeId,
              timeline: [for (final e in c.timeline) if (_visible(e, uid)) e],
            ),
      ];

  /// What an admin's approve or reject does to an entry (MemoryAdminStore).
  void reviewEntry(String collectionId, String entryId, {required bool approve}) {
    TimelineEntry? edit(TimelineEntry e) =>
        e.id != entryId ? e : (approve ? copyEntry(e, pendingReview: false) : null);
    final built = builtInEntries[collectionId];
    if (built != null) {
      builtInEntries[collectionId] = [for (final e in built) ?edit(e)];
    }
    final i = collections.indexWhere((c) => c.id == collectionId);
    if (i >= 0) {
      final c = collections[i];
      collections[i] = TransformationCollection(
        id: c.id,
        title: c.title,
        kind: c.kind,
        placeId: c.placeId,
        timeline: [for (final e in c.timeline) ?edit(e)],
      );
    }
  }

  /// Uids an admin suspended. Tests add to it.
  final Set<String> suspended = {};

  @override
  Future<bool> isSuspended(String uid) async => suspended.contains(uid);

  /// Tests add configs here to act as an admin's change.
  final config = StreamController<AppConfig>.broadcast();

  @override
  Stream<AppConfig> watchConfig() => config.stream;

  /// Tests add lists here to act as an admin's announcement.
  final announcements = StreamController<List<Announcement>>.broadcast();

  @override
  Stream<List<Announcement>> watchAnnouncements() => announcements.stream;

  /// Reports users sent, by id.
  final Map<String, Report> reports = {};

  @override
  Future<void> submitReport(Report report) async {
    if (reports.containsKey(report.id)) throw const AlreadyReportedException();
    reports[report.id] = report;
  }

  /// Years users added to the built-in collections, by collection id.
  final Map<String, List<TimelineEntry>> builtInEntries = {};

  @override
  Future<List<TimelineEntry>> loadEntries(String collectionId, {String? uid}) async =>
      [for (final e in builtInEntries[collectionId] ?? const <TimelineEntry>[]) if (_visible(e, uid)) e];

  @override
  Future<String> createCollection({
    required String uid,
    required String title,
    required CollectionKind kind,
    String? placeId,
  }) async {
    if (failNextSave) {
      failNextSave = false;
      throw StateError('Save failed (test)');
    }
    final id = 'col${_nextId++}';
    collections.add(TransformationCollection(
      id: id,
      title: title,
      kind: kind,
      placeId: placeId,
      timeline: const [],
    ));
    return id;
  }

  @override
  Future<TimelineEntry> addCollectionEntry({
    required String uid,
    required String collectionId,
    required int year,
    required String caption,
    String? photoId,
  }) async {
    if (failNextSave) {
      failNextSave = false;
      throw StateError('Save failed (test)');
    }
    final entry = TimelineEntry(
      id: 'e${_nextId++}',
      year: year,
      caption: caption,
      photoId: photoId,
      uploadedBy: uid,
      pendingReview: true,
    );
    final i = collections.indexWhere((c) => c.id == collectionId);
    if (i < 0 && collectionId.startsWith(builtInCollectionPrefix)) {
      // Built-in collections have no collection document, only entries.
      (builtInEntries[collectionId] ??= []).add(entry);
      return entry;
    }
    if (i < 0) throw StateError('Collection not found.');
    final c = collections[i];
    collections[i] = TransformationCollection(
      id: c.id,
      title: c.title,
      kind: c.kind,
      placeId: c.placeId,
      timeline: [...c.timeline, entry]..sort((a, b) => a.year.compareTo(b.year)),
    );
    return entry;
  }
}

TransformationCollection collectionFromMap(
  String id,
  Map<String, dynamic> m,
  List<TimelineEntry> timeline,
) =>
    TransformationCollection(
      id: id,
      title: m['title'] as String? ?? 'Untitled collection',
      kind: CollectionKind.values.firstWhere(
        (k) => k.name == m['kind'],
        orElse: () => CollectionKind.town,
      ),
      placeId: m['placeId'] as String?,
      timeline: timeline,
    );

TimelineEntry timelineEntryFromMap(String id, Map<String, dynamic> m) => TimelineEntry(
      id: id,
      year: (m['year'] as num?)?.toInt() ?? 0,
      caption: m['caption'] as String? ?? '',
      photoId: m['photoId'] as String?,
      uploadedBy: m['uploadedBy'] as String?,
      pendingReview: m['status'] == 'pending',
    );

/// [e] with a new review state.
TimelineEntry copyEntry(TimelineEntry e, {required bool pendingReview}) => TimelineEntry(
      year: e.year,
      caption: e.caption,
      id: e.id,
      photoId: e.photoId,
      asset: e.asset,
      credit: e.credit,
      label: e.label,
      uploadedBy: e.uploadedBy,
      pendingReview: pendingReview,
    );

AppConfig appConfigFromMap(Map<String, dynamic>? m) {
  if (m == null) return AppConfig.empty;
  final missions = <String, MissionOverride>{};
  final raw = m['missions'];
  if (raw is Map) {
    for (final e in raw.entries) {
      final v = e.value;
      if (e.key is! String || v is! Map) continue;
      final points = v['points'];
      if (v['title'] is! String || v['detail'] is! String || points is! num) continue;
      missions[e.key as String] = MissionOverride(
        title: v['title'] as String,
        detail: v['detail'] as String,
        points: points.toInt(),
      );
    }
  }
  final rawClues = m['clues'];
  List<MissionClue>? clues;
  if (rawClues is List) {
    clues = [
      for (final c in rawClues)
        if (c is Map && c['clue'] is String)
          MissionClue(
            clue: c['clue'] as String,
            placeId: c['placeId'] as String?,
            radiusKm: (c['radiusKm'] as num?)?.toDouble() ?? 0.3,
          ),
    ];
    if (clues.isEmpty) clues = null;
  }
  final custom = <CustomMission>[];
  final rawCustom = m['customMissions'];
  if (rawCustom is List) {
    for (final c in rawCustom) {
      if (c is! Map || c['id'] is! String || c['title'] is! String || c['points'] is! num) continue;
      final task = MissionTask.values.where((t) => t.name == c['task']).firstOrNull;
      if (task == null) continue;
      custom.add(CustomMission(
        id: c['id'] as String,
        title: c['title'] as String,
        detail: c['detail'] as String? ?? '',
        points: (c['points'] as num).toInt(),
        period: c['period'] == 'weekly' ? MissionPeriod.weekly : MissionPeriod.daily,
        task: task,
        goal: (c['goal'] as num?)?.toInt().clamp(1, 20) ?? 1,
      ));
    }
  }
  List<MissionBadge>? badges;
  final rawBadges = m['badges'];
  if (rawBadges is List) {
    badges = [
      for (final b in rawBadges)
        if (b is Map && b['id'] is String && b['name'] is String && b['minimum'] is num)
          if (BadgeRule.values.where((r) => r.name == b['rule']).firstOrNull case final rule?)
            MissionBadge(
              id: b['id'] as String,
              name: b['name'] as String,
              icon: b['icon'] as String? ?? 'misc',
              rule: rule,
              minimum: (b['minimum'] as num).toInt(),
              howTo: b['howTo'] as String? ?? rule.howTo((b['minimum'] as num).toInt()),
            ),
    ];
    if (badges.isEmpty) badges = null;
  }
  return AppConfig(missions: missions, clues: clues, customMissions: custom, badges: badges);
}

Announcement announcementFromMap(String id, Map<String, dynamic> m) => Announcement(
      id: id,
      text: m['text'] as String? ?? '',
      active: m['active'] == true,
      createdAt: m['createdAt'] is Timestamp ? (m['createdAt'] as Timestamp).toDate() : null,
    );

/// Thrown when a user reports the same thing twice.
class AlreadyReportedException implements Exception {
  const AlreadyReportedException();

  @override
  String toString() => 'You already reported this.';
}

Map<String, dynamic> storyToMap(Story s) => {
      'authorUid': s.authorUid,
      'authorName': s.authorName,
      'placeId': s.placeId,
      'placeName': s.placeName,
      'category': s.category.name,
      'text': s.excerpt,
      'whoTheyMet': s.whoTheyMet ?? '',
      'whatMakesItSpecial': s.whatMakesItSpecial ?? '',
      'distanceKm': s.distanceKm,
      if (s.photoIds.isNotEmpty) 'photoIds': s.photoIds,
      if (s.tags.isNotEmpty) 'tags': s.tags,
      if (s.onSite) 'onSite': true,
    };

/// Profiles made before plan D4 have no `publicProfile`: they count as
/// public, with the supported places hidden.
PublicProfile publicProfileFromMap(String uid, Map<String, dynamic> m) => PublicProfile(
      uid: uid,
      username: m['username'] as String? ?? '',
      displayName: m['displayName'] as String? ?? '',
      isPublic: m['publicProfile'] as bool? ?? true,
      supportedPlaceIds: m['supportedPlaceIds'] is List
          ? [for (final id in m['supportedPlaceIds'] as List) if (id is String) id]
          : null,
    );

Map<String, dynamic> placeToMap(Place p) => {
      'name': p.name,
      'category': p.category.name,
      'blurb': p.blurb,
      'lat': p.lat,
      'lng': p.lng,
    };

Place placeFromMap(String id, Map<String, dynamic> m) => Place(
      id: id,
      name: m['name'] as String? ?? 'A local spot',
      category: GemCategory.values.firstWhere(
        (c) => c.name == m['category'],
        orElse: () => GemCategory.smallBusiness,
      ),
      blurb: m['blurb'] as String? ?? '',
      lat: (m['lat'] as num?)?.toDouble() ?? 0,
      lng: (m['lng'] as num?)?.toDouble() ?? 0,
      // Not saved: measured from downtown until GPS gives the real distance.
      distanceKm: distanceFromCenterKm(
        (m['lat'] as num?)?.toDouble() ?? cityCenterLat,
        (m['lng'] as num?)?.toDouble() ?? cityCenterLng,
      ),
      storyCount: 0, // counted from the stories, see ContentProvider.storyCountFor
    );

/// A document of `suggestedPlaces`: a place plus who suggested it, when,
/// and who confirmed it.
Place suggestedPlaceFromMap(String id, Map<String, dynamic> m, {DateTime? createdAt}) {
  final base = placeFromMap(id, m);
  final created = m['createdAt'];
  return Place(
    id: base.id,
    name: base.name,
    category: base.category,
    distanceKm: base.distanceKm,
    storyCount: 0,
    blurb: base.blurb,
    lat: base.lat,
    lng: base.lng,
    suggestedBy: m['createdBy'] as String? ?? '',
    suggestedAt: created is Timestamp ? created.toDate() : createdAt ?? DateTime.now(),
    confirmedBy: [
      for (final u in m['confirmedBy'] as List? ?? const []) if (u is String) u,
    ],
    // Suggestions from before the admin review have no status: approved.
    pendingReview: m['status'] == 'pending',
  );
}

/// [p] with a new review state.
Place copyPlace(Place p, {required bool pendingReview}) => Place(
      id: p.id,
      name: p.name,
      category: p.category,
      distanceKm: p.distanceKm,
      storyCount: p.storyCount,
      blurb: p.blurb,
      lat: p.lat,
      lng: p.lng,
      suggestedBy: p.suggestedBy,
      suggestedAt: p.suggestedAt,
      confirmedBy: p.confirmedBy,
      pendingReview: pendingReview,
    );

/// Emits both streams' latest values once each has sent one.
Stream<(A, B)> _latestOfBoth<A, B>(Stream<A> a, Stream<B> b) {
  late StreamController<(A, B)> out;
  StreamSubscription<A>? subA;
  StreamSubscription<B>? subB;
  A? lastA;
  B? lastB;
  var hasA = false, hasB = false;
  void emit() {
    if (hasA && hasB) out.add((lastA as A, lastB as B));
  }

  out = StreamController<(A, B)>(
    onListen: () {
      subA = a.listen((v) {
        lastA = v;
        hasA = true;
        emit();
      }, onError: out.addError);
      subB = b.listen((v) {
        lastB = v;
        hasB = true;
        emit();
      }, onError: out.addError);
    },
    onCancel: () async {
      await subA?.cancel();
      await subB?.cancel();
    },
  );
  return out.stream;
}

Story storyFromMap(String id, Map<String, dynamic> m) {
  final created = m['createdAt'];
  final createdAt = created is Timestamp ? created.toDate() : DateTime.now();
  final categoryName = m['category'] as String? ?? '';
  final category = GemCategory.values.firstWhere(
    (c) => c.name == categoryName,
    orElse: () => GemCategory.smallBusiness,
  );
  return Story(
    id: id,
    placeId: m['placeId'] as String?,
    placeName: m['placeName'] as String? ?? 'A local spot',
    category: category,
    authorUid: m['authorUid'] as String?,
    authorName: m['authorName'] as String? ?? 'A local',
    excerpt: m['text'] as String? ?? '',
    whoTheyMet: m['whoTheyMet'] as String?,
    whatMakesItSpecial: m['whatMakesItSpecial'] as String?,
    distanceKm: (m['distanceKm'] as num?)?.toDouble() ?? 0,
    supportCount: 0,
    postedAgo: timeAgo(createdAt),
    createdAt: createdAt,
    photoIds: [for (final id in (m['photoIds'] as List? ?? const [])) if (id is String) id],
    tags: [for (final t in (m['tags'] as List? ?? const [])) if (t is String) t],
    onSite: m['onSite'] == true,
    pendingReview: m['status'] == 'pending',
  );
}

Story copyStoryWithId(Story s, String id, {bool? pendingReview}) => Story(
      id: id,
      placeId: s.placeId,
      placeName: s.placeName,
      category: s.category,
      authorUid: s.authorUid,
      authorName: s.authorName,
      excerpt: s.excerpt,
      whoTheyMet: s.whoTheyMet,
      whatMakesItSpecial: s.whatMakesItSpecial,
      distanceKm: s.distanceKm,
      supportCount: s.supportCount,
      postedAgo: s.postedAgo,
      createdAt: s.createdAt,
      photoIds: s.photoIds,
      tags: s.tags,
      onSite: s.onSite,
      pendingReview: pendingReview ?? s.pendingReview,
    );

/// "Just now", "5m ago", "3h ago", "Yesterday", "4d ago", or a date.
String timeAgo(DateTime time, {DateTime? now}) {
  final diff = (now ?? DateTime.now()).difference(time);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inHours < 1) return '${diff.inMinutes}m ago';
  if (diff.inDays < 1) return '${diff.inHours}h ago';
  if (diff.inDays == 1) return 'Yesterday';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return '${time.month}/${time.day}/${time.year}';
}