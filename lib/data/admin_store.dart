import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/app_models.dart';
import '../models/dashboard_models.dart';
import 'activity_store.dart';

/// A photo waiting for an admin to approve it.
class PendingPhoto {
  const PendingPhoto({
    required this.id,
    required this.ownerUid,
    required this.usedFor,
    required this.bytes,
    this.createdAt,
  });

  final String id;
  final String ownerUid;

  /// Where it's used: 'story', 'collection', ...
  final String usedFor;
  final Uint8List bytes;
  final DateTime? createdAt;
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
}

/// Totals on the admin overview.
class AdminCounts {
  const AdminCounts({required this.users, required this.stories});

  final int users;
  final int stories;
}

/// What only admins can do (admin interface). Who is an admin is decided
/// in the Firebase console: a document `admins/{uid}` that the app itself
/// can never create. The rules check the same document, so a changed app
/// can't make itself an admin.
///
/// The app uses [FirestoreAdminStore]; tests use [MemoryAdminStore].
abstract class AdminStore {
  Future<bool> isAdmin(String uid);

  Future<AdminCounts> counts();

  /// Photos nobody approved yet, oldest first.
  Future<List<PendingPhoto>> pendingPhotos();

  /// Others can see the photo from now on.
  Future<void> approvePhoto(String photoId, {required String adminUid});

  /// Deletes the photo. Where it was used, a placeholder shows instead.
  Future<void> removePhoto(String photoId);

  /// Suggested places waiting for review, oldest first.
  Future<List<Place>> suggestionsToReview();

  /// Everyone can see the place from now on.
  Future<void> approveSuggestion(String placeId, {required String adminUid});

  /// Deletes the suggestion.
  Future<void> rejectSuggestion(String placeId);

  /// Deletes a story and its photos.
  Future<void> deleteStory(Story story);

  /// Every account, newest first.
  Future<List<UserSummary>> users();
}

class FirestoreAdminStore implements AdminStore {
  FirestoreAdminStore({FirebaseFirestore? db}) : _dbOverride = db;

  final FirebaseFirestore? _dbOverride;
  FirebaseFirestore get _db => _dbOverride ?? FirebaseFirestore.instance;

  static DateTime? _date(Object? v) => v is Timestamp ? v.toDate() : null;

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
    // count() reads no documents: about 1 read per 1000 counted.
    final users = await _db.collection('users').count().get();
    final stories = await _db.collection('stories').count().get();
    return AdminCounts(users: users.count ?? 0, stories: stories.count ?? 0);
  }

  @override
  Future<List<PendingPhoto>> pendingPhotos() async {
    // Downloads the photos too (each under 700 KB), so keep the page short.
    final snap = await _db
        .collection('photos')
        .where('status', isEqualTo: 'pending')
        .limit(30)
        .get();
    final list = <PendingPhoto>[];
    for (final d in snap.docs) {
      final m = d.data();
      final blob = m['data'];
      if (blob is! Blob) continue;
      list.add(PendingPhoto(
        id: d.id,
        ownerUid: m['ownerUid'] as String? ?? '',
        usedFor: m['usedFor'] as String? ?? '',
        bytes: blob.bytes,
        createdAt: _date(m['createdAt']),
      ));
    }
    return list..sort(_oldestFirst((p) => p.createdAt));
  }

  @override
  Future<void> approvePhoto(String photoId, {required String adminUid}) =>
      _db.collection('photos').doc(photoId).update({
        'status': 'approved',
        'reviewedBy': adminUid,
        'reviewedAt': FieldValue.serverTimestamp(),
      });

  @override
  Future<void> removePhoto(String photoId) => _db.collection('photos').doc(photoId).delete();

  @override
  Future<List<Place>> suggestionsToReview() async {
    // Pending ones, and old ones from before the review (no status yet):
    // approving those makes them visible again.
    final snap = await _db.collection('suggestedPlaces').get();
    return [
      for (final d in snap.docs)
        if (d.data()['status'] != 'approved') suggestedPlaceFromMap(d.id, d.data()),
    ]..sort(_oldestFirst((p) => p.suggestedAt));
  }

  @override
  Future<void> approveSuggestion(String placeId, {required String adminUid}) =>
      _db.collection('suggestedPlaces').doc(placeId).update({
        'status': 'approved',
        'reviewedBy': adminUid,
        'reviewedAt': FieldValue.serverTimestamp(),
      });

  @override
  Future<void> rejectSuggestion(String placeId) =>
      _db.collection('suggestedPlaces').doc(placeId).delete();

  @override
  Future<void> deleteStory(Story story) async {
    final batch = _db.batch();
    batch.delete(_db.collection('stories').doc(story.id));
    for (final id in story.photoIds) {
      batch.delete(_db.collection('photos').doc(id));
    }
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
}

int Function(T, T) _oldestFirst<T>(DateTime? Function(T) at) =>
    (a, b) => (at(a) ?? DateTime(0)).compareTo(at(b) ?? DateTime(0));

/// Keeps everything in memory, on top of a [MemoryActivityStore]. Used by
/// widget tests.
class MemoryAdminStore implements AdminStore {
  MemoryAdminStore(this.activity);

  final MemoryActivityStore activity;

  /// Uids that are admins.
  final Set<String> admins = {};

  /// Photos waiting for review. Tests add to it.
  final List<PendingPhoto> photos = [];
  final Set<String> approvedPhotos = {};
  final List<UserSummary> accounts = [];
  final List<String> deletedStories = [];

  @override
  Future<bool> isAdmin(String uid) async => admins.contains(uid);

  @override
  Future<AdminCounts> counts() async => AdminCounts(
        users: accounts.length,
        stories: (await activity.loadStories()).length,
      );

  @override
  Future<List<PendingPhoto>> pendingPhotos() async => List.of(photos);

  @override
  Future<void> approvePhoto(String photoId, {required String adminUid}) async {
    photos.removeWhere((p) => p.id == photoId);
    approvedPhotos.add(photoId);
  }

  @override
  Future<void> removePhoto(String photoId) async => photos.removeWhere((p) => p.id == photoId);

  @override
  Future<List<Place>> suggestionsToReview() async =>
      activity.suggested.where((p) => p.pendingReview).toList();

  @override
  Future<void> approveSuggestion(String placeId, {required String adminUid}) async =>
      activity.reviewSuggestion(placeId, approve: true);

  @override
  Future<void> rejectSuggestion(String placeId) async =>
      activity.reviewSuggestion(placeId, approve: false);

  @override
  Future<void> deleteStory(Story story) async {
    activity.removeStory(story.id);
    deletedStories.add(story.id);
  }

  @override
  Future<List<UserSummary>> users() async => List.of(accounts);
}
