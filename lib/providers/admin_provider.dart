import 'package:flutter/foundation.dart';

import '../data/admin_store.dart';
import '../data/sample_content_repository.dart';
import '../models/admin_models.dart';
import '../models/app_models.dart';
import '../models/dashboard_models.dart';

/// The reports about one thing (a story, a collection photo or a suggested
/// place), with what it is.
class ReportGroup {
  ReportGroup(this.reports, this.target);

  final List<Report> reports;

  /// Null when it was deleted already.
  final ReportTarget? target;

  Report get first => reports.first;
  ReportKind get kind => first.kind;
  String get title => target?.title ?? 'Already deleted';
}

/// The admin interface's state: whether the logged-in user is an admin,
/// and everything the admin screens show. Follows the logged-in user like
/// the other providers ([attachUser] is called from main.dart).
class AdminProvider extends ChangeNotifier {
  AdminProvider(this._store, {SampleContentRepository repo = const SampleContentRepository()})
      : builtInCollections = {for (final c in repo.collections()) c.id: c.title};

  final AdminStore _store;

  /// The built-in collections (id -> title): users add photos to them too.
  final Map<String, String> builtInCollections;

  String? _uid;
  String? get uid => _uid;

  bool _isAdmin = false;
  bool _checked = false;

  /// True only for users with an `admins/{uid}` document.
  bool get isAdmin => _isAdmin;

  /// True once we know whether this user is an admin (the app waits on
  /// the splash until then, so an admin never sees the user app first).
  bool get checked => _checked;

  bool _viewingAsUser = false;

  /// True while an admin looks at the app as users see it.
  bool get viewingAsUser => _viewingAsUser;

  void viewAsUser() {
    _viewingAsUser = true;
    notifyListeners();
  }

  void backToAdmin() {
    _viewingAsUser = false;
    notifyListeners();
  }

  bool _loading = false;
  bool get isLoading => _loading;

  String? _error;
  String? get error => _error;

  AdminCounts? _counts;
  AdminCounts? get counts => _counts;

  List<Story> _stories = const [];
  List<Story> get pendingStories => _stories;

  List<PendingEntry> _entries = const [];
  List<PendingEntry> get pendingEntries => _entries;

  List<Place> _suggestions = const [];
  List<Place> get suggestionsToReview => _suggestions;

  /// Everything waiting for review.
  int get toReview => _stories.length + _entries.length + _suggestions.length;

  List<ReportGroup> _reports = const [];

  /// Open reports, one group per reported thing, most reported first.
  List<ReportGroup> get reports => _reports;

  List<UserSummary> _users = const [];
  List<UserSummary> get users => _users;

  Set<String> _suspended = const {};
  bool isSuspended(String uid) => _suspended.contains(uid);
  int get suspendedCount => _suspended.length;

  List<Announcement> _announcements = const [];
  List<Announcement> get announcements => _announcements;

  List<AdminLogEntry> _log = const [];
  List<AdminLogEntry> get log => _log;

  OldContent _old = const OldContent();

  /// Posts from before the review, not public until published once.
  OldContent get oldContent => _old;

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
    _checked = uid == null;
    _viewingAsUser = false;
    _counts = null;
    _stories = const [];
    _entries = const [];
    _suggestions = const [];
    _reports = const [];
    _users = const [];
    _suspended = const {};
    _announcements = const [];
    _log = const [];
    _old = const OldContent();
    _error = null;
    notifyListeners();
    if (uid != null) _checkAdmin(uid);
  }

  Future<void> _checkAdmin(String uid) async {
    final admin = await _store.isAdmin(uid);
    if (uid != _uid) return;
    _isAdmin = admin;
    _checked = true;
    notifyListeners();
    if (admin) refresh();
  }

  /// Loads everything the admin screens show.
  Future<void> refresh() async {
    if (!_isAdmin) return;
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final results = await Future.wait([
        _store.counts(),
        _store.pendingStories(),
        _store.pendingEntries(builtInCollections),
        _store.suggestionsToReview(),
        _store.users(),
        _store.suspendedUids(),
        _store.allAnnouncements(),
        _store.findOldContent(builtInCollections.keys),
      ]);
      _counts = results[0] as AdminCounts;
      _stories = results[1] as List<Story>;
      _entries = results[2] as List<PendingEntry>;
      _suggestions = results[3] as List<Place>;
      _users = results[4] as List<UserSummary>;
      _suspended = results[5] as Set<String>;
      _announcements = results[6] as List<Announcement>;
      _old = results[7] as OldContent;
      _reports = await _groupReports(await _store.reports());
    } catch (e) {
      debugPrint('Admin refresh failed: $e');
      _error = 'Could not load. Check your connection and try again.';
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<List<ReportGroup>> _groupReports(List<Report> all) async {
    final byTarget = <String, List<Report>>{};
    for (final r in all) {
      byTarget.putIfAbsent('${r.kind.name}/${r.collectionId}/${r.targetId}', () => []).add(r);
    }
    final groups = [
      for (final list in byTarget.values) ReportGroup(list, await _store.reportTarget(list.first)),
    ];
    return groups..sort((a, b) => b.reports.length.compareTo(a.reports.length));
  }

  Future<void> loadLog() async {
    _log = await _store.log();
    notifyListeners();
  }

  String get _admin => _uid!;

  // ------------------------------------------------------------------ review

  Future<void> approveStory(Story s) async {
    await _store.approveStory(s, adminUid: _admin);
    _stories = [..._stories]..remove(s);
    final c = _counts;
    if (c != null) _counts = AdminCounts(users: c.users, stories: c.stories + 1);
    notifyListeners();
  }

  Future<void> rejectStory(Story s) async {
    await _store.deleteStory(s, adminUid: _admin, why: 'Rejected');
    _stories = [..._stories]..remove(s);
    notifyListeners();
  }

  Future<void> approveEntry(PendingEntry e) async {
    await _store.approveEntry(e, adminUid: _admin);
    _entries = [..._entries]..remove(e);
    notifyListeners();
  }

  Future<void> rejectEntry(PendingEntry e) async {
    await _store.rejectEntry(e, adminUid: _admin);
    _entries = [..._entries]..remove(e);
    notifyListeners();
  }

  Future<void> approveSuggestion(Place place) async {
    await _store.approveSuggestion(place, adminUid: _admin);
    _suggestions = [..._suggestions]..remove(place);
    notifyListeners();
  }

  Future<void> rejectSuggestion(Place place) async {
    await _store.rejectSuggestion(place, adminUid: _admin);
    _suggestions = [..._suggestions]..remove(place);
    notifyListeners();
  }

  /// Makes a suggested place official (from review, or an approved one).
  Future<void> promoteSuggestion(Place place) async {
    await _store.promoteSuggestion(place, adminUid: _admin);
    _suggestions = [..._suggestions]..remove(place);
    notifyListeners();
  }

  /// Deletes any story (Manage > Stories).
  Future<void> deleteStory(Story story) async {
    await _store.deleteStory(story, adminUid: _admin);
    final c = _counts;
    if (c != null && !story.pendingReview) {
      _counts = AdminCounts(users: c.users, stories: c.stories - 1);
    }
    notifyListeners();
  }

  // ----------------------------------------------------------------- reports

  /// Deletes the reported thing and closes its reports.
  Future<void> removeReported(ReportGroup g) async {
    await _store.removeReported(g.reports, g.target, adminUid: _admin);
    _reports = [..._reports]..remove(g);
    notifyListeners();
  }

  /// Keeps the reported thing and closes its reports.
  Future<void> dismissReports(ReportGroup g) async {
    await _store.dismissReports(g.reports, adminUid: _admin, target: g.title);
    _reports = [..._reports]..remove(g);
    notifyListeners();
  }

  // ------------------------------------------------------------------- users

  Future<void> suspend(UserSummary user, {String reason = ''}) async {
    await _store.suspend(user, adminUid: _admin, reason: reason);
    _suspended = {..._suspended, user.uid};
    notifyListeners();
  }

  Future<void> unsuspend(UserSummary user) async {
    await _store.unsuspend(user, adminUid: _admin);
    _suspended = {..._suspended}..remove(user.uid);
    notifyListeners();
  }

  // ------------------------------------------------------------- collections

  Future<void> deleteEntry(TransformationCollection c, TimelineEntry e) =>
      _store.deleteEntry(c.id, c.title, e, adminUid: _admin);

  Future<void> editEntry(TransformationCollection c, TimelineEntry e,
          {required int year, required String caption}) =>
      _store.editEntry(c.id, c.title, e, year: year, caption: caption, adminUid: _admin);

  Future<void> renameCollection(TransformationCollection c, String title) =>
      _store.renameCollection(c.id, c.title, title, adminUid: _admin);

  Future<void> deleteCollection(TransformationCollection c) =>
      _store.deleteCollection(c.id, c.title, adminUid: _admin);

  // ------------------------------------------------------------------ places

  Future<void> savePlace(Place place, {required bool isNew}) =>
      _store.savePlace(place, adminUid: _admin, isNew: isNew);

  Future<void> removePlace(Place place) => _store.removePlace(place, adminUid: _admin);

  // ------------------------------------------------------- missions, clues

  Future<void> saveConfig(AppConfig config, {required String what}) =>
      _store.saveConfig(config, adminUid: _admin, what: what);

  // ----------------------------------------------------------- announcements

  Future<void> postAnnouncement(String text) async {
    await _store.postAnnouncement(text, adminUid: _admin);
    _announcements = await _store.allAnnouncements();
    notifyListeners();
  }

  Future<void> endAnnouncement(Announcement a) async {
    await _store.endAnnouncement(a, adminUid: _admin);
    _announcements = await _store.allAnnouncements();
    notifyListeners();
  }

  // ------------------------------------------------------------- older posts

  /// Publishes the posts from before the review, and deletes [deleteStories]
  /// (old test stories about places that no longer exist).
  Future<void> publishOldContent({List<Story> deleteStories = const []}) async {
    final keep = {for (final s in deleteStories) s.id};
    final approve = OldContent(
      stories: [for (final s in _old.stories) if (!keep.contains(s.id)) s],
      entries: _old.entries,
      suggestionIds: _old.suggestionIds,
    );
    await _store.publishOldContent(approve, delete: deleteStories, adminUid: _admin);
    _old = const OldContent();
    notifyListeners();
  }
}
