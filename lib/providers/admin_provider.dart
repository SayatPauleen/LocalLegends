import 'package:flutter/foundation.dart';

import '../data/admin_store.dart';
import '../models/app_models.dart';
import '../models/dashboard_models.dart';

/// The admin interface's state: whether the logged-in user is an admin,
/// and the lists to review. Follows the logged-in user like the other
/// providers ([attachUser] is called from main.dart).
class AdminProvider extends ChangeNotifier {
  AdminProvider(this._store);

  final AdminStore _store;

  String? _uid;
  bool _isAdmin = false;

  /// True only for users with an `admins/{uid}` document.
  bool get isAdmin => _isAdmin;

  bool _loading = false;
  bool get isLoading => _loading;

  String? _error;
  String? get error => _error;

  AdminCounts? _counts;
  AdminCounts? get counts => _counts;

  List<PendingPhoto> _photos = const [];
  List<PendingPhoto> get pendingPhotos => _photos;

  List<Place> _suggestions = const [];
  List<Place> get suggestionsToReview => _suggestions;

  List<UserSummary> _users = const [];
  List<UserSummary> get users => _users;

  /// "@username" for [uid], or a short form of the uid if unknown.
  String nameOf(String uid) {
    for (final u in _users) {
      if (u.uid == uid) return u.username.isEmpty ? u.displayName : '@${u.username}';
    }
    return uid.length > 6 ? 'user ${uid.substring(0, 6)}…' : 'user $uid';
  }

  void attachUser(String? uid) {
    if (uid == _uid) return;
    _uid = uid;
    _isAdmin = false;
    _counts = null;
    _photos = const [];
    _suggestions = const [];
    _users = const [];
    _error = null;
    notifyListeners();
    if (uid != null) _checkAdmin(uid);
  }

  Future<void> _checkAdmin(String uid) async {
    final admin = await _store.isAdmin(uid);
    if (uid != _uid) return;
    _isAdmin = admin;
    notifyListeners();
  }

  /// Loads everything the admin screen shows.
  Future<void> refresh() async {
    if (!_isAdmin) return;
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final results = await Future.wait([
        _store.counts(),
        _store.pendingPhotos(),
        _store.suggestionsToReview(),
        _store.users(),
      ]);
      _counts = results[0] as AdminCounts;
      _photos = results[1] as List<PendingPhoto>;
      _suggestions = results[2] as List<Place>;
      _users = results[3] as List<UserSummary>;
    } catch (e) {
      debugPrint('Admin refresh failed: $e');
      _error = 'Could not load. Check your connection and pull down to try again.';
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> approvePhoto(PendingPhoto photo) async {
    await _store.approvePhoto(photo.id, adminUid: _uid!);
    _photos = [..._photos]..remove(photo);
    notifyListeners();
  }

  Future<void> removePhoto(PendingPhoto photo) async {
    await _store.removePhoto(photo.id);
    _photos = [..._photos]..remove(photo);
    notifyListeners();
  }

  Future<void> approveSuggestion(Place place) async {
    await _store.approveSuggestion(place.id, adminUid: _uid!);
    _suggestions = [..._suggestions]..remove(place);
    notifyListeners();
  }

  Future<void> rejectSuggestion(Place place) async {
    await _store.rejectSuggestion(place.id);
    _suggestions = [..._suggestions]..remove(place);
    notifyListeners();
  }

  Future<void> deleteStory(Story story) async {
    await _store.deleteStory(story);
    final c = _counts;
    if (c != null) _counts = AdminCounts(users: c.users, stories: c.stories - 1);
    notifyListeners();
  }
}
