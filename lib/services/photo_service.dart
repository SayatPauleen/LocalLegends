import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

/// Thrown when a picked photo is still too big after compression.
class PhotoTooLargeException implements Exception {
  const PhotoTooLargeException(this.bytes);

  final int bytes;

  @override
  String toString() =>
      'This photo is too large (${(bytes / 1024).round()} KB). Please choose a smaller one.';
}

/// Saves photos as bytes inside Firestore, so the app works on the free
/// Spark plan without Cloud Storage.
///
/// Each photo is its own document:
///   photos/{photoId}   data (bytes), ownerUid, usedFor, sizeBytes, createdAt,
///                      status (pending / approved; set by an admin)
///
/// Other documents (collection entries, stories) only keep the photoId.
/// That keeps lists light: a photo is downloaded only when it is shown.
///
/// Shared by Collections (P11), Write a Story (X2) and mission w2.
class PhotoService {
  PhotoService({FirebaseFirestore? db, ImagePicker? picker})
      : _dbOverride = db,
        _picker = picker ?? ImagePicker();

  final FirebaseFirestore? _dbOverride;
  FirebaseFirestore get _db => _dbOverride ?? FirebaseFirestore.instance;
  final ImagePicker _picker;

  /// A Firestore document can be at most 1 MB, so stay well under it.
  static const int maxBytes = 700 * 1024;

  /// Photos already downloaded in this session.
  final Map<String, Uint8List> _cache = {};

  /// Lets the user pick a photo and shrinks it (usually 80 to 250 KB).
  /// Returns null if the user cancels. Throws [PhotoTooLargeException].
  ///
  /// Picking and saving are separate so the screen can show a preview
  /// and ask for the year and caption before anything is saved.
  Future<Uint8List?> pick(ImageSource source) async {
    final file = await _picker.pickImage(
      source: source,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 60,
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    if (bytes.length > maxBytes) throw PhotoTooLargeException(bytes.length);
    return bytes;
  }

  /// Saves the photo and returns its id. [usedFor] is e.g. 'collection' or 'story'.
  Future<String> save(
    Uint8List bytes, {
    required String ownerUid,
    required String usedFor,
  }) async {
    if (bytes.length > maxBytes) throw PhotoTooLargeException(bytes.length);
    final ref = _db.collection('photos').doc();
    await ref.set({
      'data': Blob(bytes),
      'ownerUid': ownerUid,
      'usedFor': usedFor,
      'sizeBytes': bytes.length,
      'createdAt': FieldValue.serverTimestamp(),
      // Others see it only after an admin approves it (admin interface).
      'status': 'pending',
    });
    _cache[ref.id] = bytes;
    return ref.id;
  }

  String? _uid;

  /// Called from main.dart when the logged-in user changes. Forgets the
  /// photos kept in memory, so a photo still in review never shows to
  /// the next user of the same phone from this cache.
  void attachUser(String? uid) {
    if (uid == _uid) return;
    _uid = uid;
    _cache.clear();
    _inReview.clear();
  }

  /// Photos the rules didn't let this user see: someone else's photo that
  /// an admin hasn't approved yet.
  final Set<String> _inReview = {};

  /// True when [photoId] couldn't be shown because it waits for review.
  bool isInReview(String photoId) => _inReview.contains(photoId);

  /// The photo's bytes, or null if it doesn't exist or waits for review
  /// (see [isInReview]).
  Future<Uint8List?> load(String photoId) async {
    final cached = _cache[photoId];
    if (cached != null) return cached;
    final DocumentSnapshot<Map<String, dynamic>> snap;
    try {
      snap = await _db.collection('photos').doc(photoId).get();
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
      _inReview.add(photoId);
      return null;
    }
    final blob = snap.data()?['data'];
    if (blob is! Blob) return null;
    return _cache[photoId] = blob.bytes;
  }

  /// Deletes photos nothing uses anymore (removed from a story before
  /// posting, a discarded draft, a collection entry that failed to save),
  /// so they don't fill up the free Spark plan's 1 GB.
  ///
  /// Best effort: a failure is only logged, because the screen has already
  /// moved on and a leftover photo does no harm besides taking space.
  Future<void> deleteUnused(Iterable<String> photoIds) async {
    for (final id in {...photoIds}) {
      if (id.isEmpty) continue;
      _cache.remove(id);
      try {
        await _db.collection('photos').doc(id).delete();
      } catch (e) {
        debugPrint('Could not delete unused photo $id: $e');
      }
    }
  }
}