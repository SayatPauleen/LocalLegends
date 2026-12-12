import 'package:flutter/foundation.dart';

import '../data/activity_store.dart';
import '../data/sample_content_repository.dart';
import '../data/sample_dashboard_repository.dart';
import '../models/admin_models.dart';
import '../models/app_models.dart';
import '../models/dashboard_models.dart';
import 'dart:async';

import 'package:latlong2/latlong.dart';

import '../services/location_service.dart';
import '../services/mystery_check.dart';
import '../services/visit_check.dart';
import '../utils/tags.dart';

/// Shared state for every tab, so an action on one screen shows up on the
/// others right away:
///
/// - Support (favorite) a place  -> Home stats, Profile > Supported, mission d3
/// - Check in at a place         -> missions d1 and w1, badges
/// - Post a story                -> Home feed, Profile > Stories, mission d2
/// - Save a draft                -> Profile > Drafts (Continue opens the editor)
/// - Mystery Mission             -> Home card and Missions tab, +80 pts
/// - Points and level            -> Home points card, Missions, Profile
///
/// The user's activity is saved in Firestore (users/{uid}/private/activity)
/// and stories in the `stories` collection, through [ActivityStore].
/// Places and Neighborhood Transformation collections come from Firestore
/// (with the samples as a fallback while those are empty). Mission
/// definitions, badges and the mystery clues are app content from the
/// sample repositories.
class ContentProvider extends ChangeNotifier {
  ContentProvider({
    required ActivityStore store,
    SampleContentRepository repo = const SampleContentRepository(),
    DashboardData? seed,
    DateTime Function()? clock,
    this.offlineDelay = const Duration(seconds: 4),
  })  : _store = store,
        _repo = repo,
        _seed = seed ?? SampleDashboardRepository().load(),
        _clock = clock ?? DateTime.now;

  static const maxStoryLength = 1000;

  /// Photos per story (plan B4).
  static const maxStoryPhotos = 5;

  /// Mystery Mission points by the category of the clue's place.
  static int mysteryPointsFor(GemCategory category) {
    switch (category) {
      case GemCategory.streetFood:
        return 60;
      case GemCategory.smallBusiness:
        return 80;
      case GemCategory.cultural:
        return 100;
    }
  }

  /// Used when a clue has no place, or its place isn't found.
  static const defaultMysteryPoints = 80;

  final ActivityStore _store;
  final SampleContentRepository _repo;
  final DashboardData _seed;
  final DateTime Function() _clock;

  String? _uid;
  String _authorName = 'Explorer';
  bool _loading = false;
  String? _syncError;

  /// True once this user's saved activity was read from Firestore. Until
  /// then nothing is saved, so an empty state never overwrites real data.
  bool _activityLoaded = false;

  // Saved per user.
  int _points = 0;
  final Set<String> _supported = {};

  /// When each place was supported (plan B5). Supports saved before this
  /// existed have no date.
  final Map<String, DateTime> _supportedAt = {};
  final Map<String, String> _lastCheckIn = {}; // placeId -> day key
  final Map<GemCategory, int> _checkInsByCategory = {};
  String _dailyKey = '';
  String _weeklyKey = '';
  final Map<String, int> _dailyProgress = {};
  final Map<String, int> _weeklyProgress = {};
  int _clueIndex = 0;
  bool _mysteryAccepted = false;
  String _mysteryAcceptedDay = '';
  String _mysteryDoneDay = '';
  int _mysterySolved = 0;
  int _mysteryEarned = 0; // points from the last solved mystery
  final List<StoryDraft> _drafts = [];
  final Map<String, int> _earnedBadges = {}; // badgeId -> earned time (ms)

  // Completed missions not saved yet: completionId -> points. Sent with the
  // next save, and kept for the save after that if it fails.
  final Map<String, int> _pendingCompletions = {};

  // Shared with everyone.
  List<Story> _communityStories = [];

  // ---------------------------------------------------------------- session

  String? get uid => _uid;
  bool get isLoading => _loading;

  /// Set when saving or loading from Firestore failed.
  String? get syncError => _syncError;

  /// Called by the ProxyProvider in main.dart whenever AuthProvider changes.
  void attachUser(String? uid, String authorName) {
    _authorName = authorName;
    if (uid == _uid) return;
    _uid = uid;
    _resetUserState();
    // Not in _resetUserState: loading the activity must not clear it.
    _suspended = false;
    _placesSub?.cancel();
    _placesSub = null;
    _suggestedSub?.cancel();
    _suggestedSub = null;
    _configSub?.cancel();
    _configSub = null;
    _announcementsSub?.cancel();
    _announcementsSub = null;
    _config = AppConfig.empty;
    _announcements = const [];
    _stopWatchingOnline();
    if (uid == null) {
      _places = const [];
      _suggested = const [];
      _collections = const [];
      _builtInEntries = const {};
    } else {
      _suggestedSub = _store.watchSuggestedPlaces(uid).listen(
        (list) {
          _suggested = list;
          notifyListeners();
        },
        onError: (e) => debugPrint('Suggested places sync failed: $e'),
      );
      // Missions and clues as admins changed them, and announcements.
      _configSub = _store.watchConfig().listen(
        (config) {
          _config = config;
          notifyListeners();
        },
        onError: (e) => debugPrint('App config sync failed: $e'),
      );
      _announcementsSub = _store.watchAnnouncements().listen(
        (list) {
          _announcements = list;
          notifyListeners();
        },
        onError: (e) => debugPrint('Announcements sync failed: $e'),
      );
      // Load this user's saved activity and the community stories.
      _loading = true;
      Future.microtask(() => _load(uid));
      _placesSub = _store.watchPlaces().listen(
        (list) {
          _places = list;
          notifyListeners();
        },
        onError: (e) => debugPrint('Places sync failed: $e'),
      );
      _watchOnline();
    }
  }

  /// Loads the user's activity and the community stories again.
  Future<void> refresh() async {
    final id = _uid;
    if (id != null) await _load(id);
  }

  Future<void> _load(String uid) async {
    _loading = true;
    notifyListeners();
    // Separate from the activity: if collections fail, points still load.
    _loadCollections();
    _loadSuspension(uid);
    try {
      final results = await Future.wait([
        _store.loadActivity(uid),
        _store.loadStories(uid: uid),
      ]);
      if (uid != _uid) return; // logged out or switched user meanwhile
      _applyActivity(results[0] as Map<String, dynamic>);
      _communityStories = _withoutOldTestStories(results[1] as List<Story>);
      _activityLoaded = true;
      _syncError = null;
      _syncPublicProfile();
    } catch (e) {
      debugPrint('Could not load activity: $e');
      if (uid == _uid) _syncError = 'Could not load your data. Pull down to try again.';
    } finally {
      if (uid == _uid) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  /// Stories posted while testing with the old sample places (plan D1)
  /// point to a place that no longer exists, or to an id that now has
  /// another place's name. They are hidden, and in debug runs listed so
  /// they can be deleted in the Firebase console.
  List<Story> _withoutOldTestStories(List<Story> stories) {
    bool current(Story s) {
      // Suggested places may load after the stories, and were never samples.
      if (isSuggestedPlaceId(s.placeId)) return true;
      final p = placeById(s.placeId);
      if (p == null) return false;
      // Only stories from before the real places (plan D1) can point to an
      // id that now has another place's name. Later stories keep showing
      // when an admin renames their place.
      final created = s.createdAt;
      return p.name == s.placeName || (created != null && !created.isBefore(realPlacesSince));
    }

    final old = stories.where((s) => !current(s)).toList();
    if (old.isNotEmpty && kDebugMode) {
      debugPrint('Hidden: ${old.length} stories about places that no longer exist. '
          'Delete them in Firebase console > Firestore > stories:');
      for (final s in old) {
        final photos = s.photoIds.isEmpty ? '' : ' (also delete photos/${s.photoIds.join(', photos/')})';
        debugPrint('  stories/${s.id}: "${s.placeName}" by ${s.authorName}$photos');
      }
    }
    return stories.where(current).toList();
  }

  /// When the real places replaced the samples (plan D1).
  static final realPlacesSince = DateTime(2026, 12, 12);

  void _resetUserState() {
    _publicSaved = null;
    _profilePublic = null;
    _points = 0;
    _supported.clear();
    _supportedAt.clear();
    _lastCheckIn.clear();
    _checkInsByCategory.clear();
    _dailyKey = '';
    _weeklyKey = '';
    _dailyProgress.clear();
    _weeklyProgress.clear();
    _clueIndex = 0;
    _mysteryAccepted = false;
    _mysteryAcceptedDay = '';
    _mysteryDoneDay = '';
    _mysterySolved = 0;
    _mysteryEarned = 0;
    _drafts.clear();
    _earnedBadges.clear();
    _pendingCompletions.clear();
    _communityStories = [];
    _syncError = null;
    _loading = false;
    _activityLoaded = false;
  }

  // ------------------------------------------------------------- app content

  // Falls back to the sample data until Firestore has places. Places that
  // users suggested (F-11) come after the team's places.
  List<Place> get places => [
        ...(_places.isEmpty ? _repo.places() : _places),
        ..._suggested,
      ];
  /// The built-in Batangas City collections first (with the photos users
  /// added to them), then the collections users started.
  List<TransformationCollection> get collections => [
        for (final c in _repo.collections())
          _builtInEntries[c.id]?.isNotEmpty == true
              ? TransformationCollection(
                  id: c.id,
                  title: c.title,
                  kind: c.kind,
                  placeId: c.placeId,
                  timeline: [...c.timeline, ..._builtInEntries[c.id]!]
                    ..sort((a, b) => a.year.compareTo(b.year)),
                )
              : c,
        for (final c in _collections)
          if (!c.id.startsWith(builtInCollectionPrefix) &&
              !hiddenCollectionTitles.contains(c.title.trim().toLowerCase()))
            c,
      ];

  /// Old test collections still saved in Firestore, hidden in the app
  /// (lower case). "Batangas City downtown" and "Plaza Mabini" are now
  /// built-in collections.
  static const hiddenCollectionTitles = {
    'alangilan town plaza',
    'batangas city downtown',
    'plaza mabini',
  };

  /// Years users added to the built-in collections, by collection id.
  Map<String, List<TimelineEntry>> _builtInEntries = const {};
  /// The Mystery Mission clues: an admin's list, or the ones in the code.
  List<MissionClue> get missionClues => _config.clues ?? _seed.missionClues;

  // Admin changes to missions and clues (appConfig/content), live.
  AppConfig _config = AppConfig.empty;
  StreamSubscription<AppConfig>? _configSub;
  AppConfig get config => _config;

  /// The missions as in the code, with the words and points an admin
  /// changed. What each mission asks you to do stays the same.
  List<Mission> get missionDefinitions => [
        ..._builtInMissions,
        for (final c in _config.customMissions) c.asMission,
      ];

  List<Mission> get _builtInMissions => [
        for (final m in _repo.missions())
          if (_config.missions[m.id] case final o?)
            Mission(
              id: m.id,
              title: o.title,
              detail: o.detail,
              points: o.points,
              period: m.period,
              goal: m.goal,
            )
          else
            m,
      ];

  /// Announcements that are on, newest first (shown on Home).
  List<Announcement> get announcements => _announcements;
  List<Announcement> _announcements = const [];
  StreamSubscription<List<Announcement>>? _announcementsSub;

  // ---------------------------------------------------------------- suspended

  bool _suspended = false;

  /// True when an admin suspended this user: they can browse, but not
  /// post stories, photos or places (the rules check it too).
  bool get isSuspended => _suspended;

  static const suspendedMessage =
      'Your account is suspended, so you can\'t post for now. You can still browse.';

  Future<void> _loadSuspension(String uid) async {
    try {
      final suspended = await _store.isSuspended(uid);
      if (uid != _uid || suspended == _suspended) return;
      _suspended = suspended;
      notifyListeners();
    } catch (e) {
      debugPrint('Could not check suspension: $e');
    }
  }

  // ------------------------------------------------------------------ report

  /// Sends a report to the admins. Throws [AlreadyReportedException] when
  /// this user already reported it.
  Future<void> report({
    required ReportKind kind,
    required String targetId,
    required ReportReason reason,
    String note = '',
    String? collectionId,
    String? targetOwner,
  }) async {
    final uid = _uid;
    if (uid == null) throw StateError('Log in first.');
    await _store.submitReport(Report(
      id: Report.idFor(kind, targetId, uid),
      kind: kind,
      targetId: targetId,
      collectionId: collectionId,
      targetOwner: targetOwner,
      reason: reason,
      note: note.trim(),
      reportedBy: uid,
    ));
  }

  List<Place> _places = const [];
  StreamSubscription<List<Place>>? _placesSub;
  List<Place> _suggested = const [];
  StreamSubscription<List<Place>>? _suggestedSub;

  // Offline notice (plan C4).
  StreamSubscription<bool>? _onlineSub;
  Timer? _offlineTimer;
  bool _offline = false;

  /// How long Firestore must be unreachable before [isOffline] turns on,
  /// so the notice doesn't flash while the app is starting.
  final Duration offlineDelay;

  /// True while the phone can't reach Firestore: screens then show the
  /// saved data with an "Offline" notice.
  bool get isOffline => _offline;

  void _watchOnline() {
    _onlineSub = _store.watchOnline().listen(
      (online) {
        _offlineTimer?.cancel();
        if (online) {
          _setOffline(false);
        } else {
          _offlineTimer = Timer(offlineDelay, () => _setOffline(true));
        }
      },
      onError: (e) => debugPrint('Online check failed: $e'),
    );
  }

  void _stopWatchingOnline() {
    _onlineSub?.cancel();
    _onlineSub = null;
    _offlineTimer?.cancel();
    _offlineTimer = null;
    _offline = false;
  }

  void _setOffline(bool value) {
    if (_offline == value) return;
    _offline = value;
    notifyListeners();
  }
  List<TransformationCollection> _collections = const [];

  /// Finds a collection, or null ("Collection not found.").
  TransformationCollection? collectionById(String id) {
    for (final c in collections) {
      if (c.id == id) return c;
    }
    return null;
  }

  static const maxCaptionLength = 200;
  static const maxCollectionTitleLength = 80;
  static const oldestCollectionYear = 1800;

  /// Adds a then or now photo to a collection (P11). Pass [collectionId]
  /// for an existing collection, or [newTitle] and [newKind] to start one.
  /// The photo must already be saved with PhotoService ([photoId]).
  ///
  /// Also moves weekly mission w2 "Add a photo to a Neighborhood
  /// Collection" and returns its reward the first time this week.
  Future<List<MissionReward>> addCollectionPhoto({
    String? collectionId,
    String? newTitle,
    CollectionKind? newKind,
    required int year,
    required String caption,
    required String photoId,
  }) async {
    final uid = _uid;
    if (uid == null) throw StateError('Log in first.');
    if (_suspended) throw ArgumentError(suspendedMessage);
    final text = caption.trim();
    if (text.isEmpty || text.length > maxCaptionLength) {
      throw ArgumentError('A caption needs 1 to $maxCaptionLength characters.');
    }
    if (year < oldestCollectionYear || year > _clock().year) {
      throw ArgumentError('Enter a year from $oldestCollectionYear to ${_clock().year}.');
    }

    var id = collectionId;
    if (id == null) {
      final title = newTitle?.trim() ?? '';
      if (title.isEmpty || title.length > maxCollectionTitleLength) {
        throw ArgumentError('A collection name needs 1 to $maxCollectionTitleLength characters.');
      }
      id = await _store.createCollection(
        uid: uid,
        title: title,
        kind: newKind ?? CollectionKind.town,
      );
    }
    await _store.addCollectionEntry(
      uid: uid,
      collectionId: id,
      year: year,
      caption: text,
      photoId: photoId,
    );
    await _loadCollections(); // show the new photo right away

    // Weekly mission w2 (U4).
    final rewards = [..._progress('w2'), ..._progressTask(MissionTask.addCollectionPhoto)];
    return _onlyNew(rewards, await _save());
  }

  Future<void> _loadCollections() async {
    final uid = _uid;
    try {
      final list = await _store.loadCollections(uid: uid);
      final builtIn = {
        for (final c in _repo.collections()) c.id: await _store.loadEntries(c.id, uid: uid),
      };
      if (uid != _uid) return; // logged out meanwhile
      _collections = list;
      _builtInEntries = builtIn;
      notifyListeners();
    } catch (e) {
      // Keeps what's already shown (or the samples).
      debugPrint('Could not load collections: $e');
    }
  }

  Place? placeById(String? id) {
    if (id == null) return null;
    for (final p in places) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Finds the place for a story (sample stories only have a name).
  Place? placeForStory(Story story) {
    final byId = placeById(story.placeId);
    if (byId != null) return byId;
    for (final p in places) {
      if (p.name == story.placeName) return p;
    }
    return null;
  }

  // ------------------------------------------------------------------ points

  int get points => _points;
  int get level => _points ~/ 100 + 1;
  int get pointsToNextLevel => 100 - _points % 100;
  double get levelProgress => (_points % 100) / 100;

  // ----------------------------------------------------------------- stories

  /// Home feed: real stories first (newest), then the sample stories.
  List<Story> get feedStories => [..._communityStories, ..._seed.stories];

  List<Story> get myStories =>
      _communityStories.where((s) => s.authorUid != null && s.authorUid == _uid).toList();

  int get storiesSharedCount => myStories.length;

  List<Story> storiesForPlace(Place place) => feedStories
      .where((s) => s.placeId == place.id || s.placeName == place.name)
      .toList();

  /// How many stories are about [place] (counted, not saved).
  int storyCountFor(Place place) => storiesForPlace(place).length;

  /// Tags used in the stories about [place], most used first (plan D3).
  /// Explore's search matches places by these.
  List<String> tagsForPlace(Place place) {
    final counts = <String, int>{};
    for (final s in storiesForPlace(place)) {
      for (final t in s.tags) {
        counts[t] = (counts[t] ?? 0) + 1;
      }
    }
    return counts.keys.toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!));
  }

  /// Posts a story and returns the points it earned (may be empty).
  /// [postedFrom] is the phone's position, given only when Privacy >
  /// Attach location is on: within [visitRadiusKm] the story is marked
  /// as written on-site. The position itself is not saved.
  Future<List<MissionReward>> publishStory({
    required Place place,
    required String text,
    String whoTheyMet = '',
    String whatMakesItSpecial = '',
    String? fromDraftId,
    List<String> photoIds = const [],
    List<String> tags = const [],
    LatLng? postedFrom,
  }) async {
    final uid = _uid;
    if (uid == null) throw StateError('Log in first.');
    if (_suspended) throw ArgumentError(suspendedMessage);
    final body = text.trim();
    if (body.isEmpty || body.length > maxStoryLength) {
      throw ArgumentError('A story needs 1 to $maxStoryLength characters.');
    }
    if (photoIds.length > maxStoryPhotos) {
      throw ArgumentError('A story can have up to $maxStoryPhotos photos.');
    }
    final now = _clock();
    final draft = Story(
      id: '',
      placeId: place.id,
      placeName: place.name,
      category: place.category,
      authorUid: uid,
      authorName: _authorName,
      excerpt: body,
      whoTheyMet: whoTheyMet.trim(),
      whatMakesItSpecial: whatMakesItSpecial.trim(),
      distanceKm: place.distanceKm,
      supportCount: 0,
      postedAgo: 'Just now',
      createdAt: now,
      photoIds: List.unmodifiable(photoIds),
      tags: List.unmodifiable(cleanTags(tags)),
      // Privacy > Attach location: only "posted at the place" is saved.
      onSite: postedFrom != null &&
          distanceBetweenKm(postedFrom, LatLng(place.lat, place.lng)) <= visitRadiusKm,
    );
    final saved = await _store.publishStory(draft);
    _communityStories = [saved, ..._communityStories];
    if (fromDraftId != null) _drafts.removeWhere((d) => d.id == fromDraftId);
    // Daily mission d2 asks for a story with at least one photo.
    final rewards = [if (photoIds.isNotEmpty) ..._progress('d2')];
    rewards.addAll(_progressTask(MissionTask.shareStory));
    if (photoIds.isNotEmpty) rewards.addAll(_progressTask(MissionTask.shareStoryWithPhoto));
    return _onlyNew(rewards, await _save());
  }

  // ------------------------------------------------------------------ drafts

  List<StoryDraft> get drafts {
    final now = _clock();
    return [
      for (final d in _drafts)
        StoryDraft(
          id: d.id,
          placeId: d.placeId,
          placeName: d.placeName,
          text: d.text,
          whoTheyMet: d.whoTheyMet,
          whatMakesItSpecial: d.whatMakesItSpecial,
          savedAt: d.savedAt,
          photoIds: d.photoIds,
          tags: d.tags,
          savedAgo: d.savedAt == null ? d.savedAgo : 'Saved ${timeAgo(d.savedAt!, now: now).toLowerCase()}',
        ),
    ];
  }

  /// Creates or updates a draft and returns its id.
  Future<String> saveDraft({
    String? draftId,
    required Place place,
    required String text,
    String whoTheyMet = '',
    String whatMakesItSpecial = '',
    List<String> photoIds = const [],
    List<String> tags = const [],
  }) async {
    final id = draftId ?? 'dr${_clock().microsecondsSinceEpoch}';
    final draft = StoryDraft(
      id: id,
      placeId: place.id,
      placeName: place.name,
      text: text.trim(),
      whoTheyMet: whoTheyMet.trim(),
      whatMakesItSpecial: whatMakesItSpecial.trim(),
      savedAgo: 'Saved just now',
      savedAt: _clock(),
      photoIds: List.unmodifiable(photoIds),
      tags: List.unmodifiable(cleanTags(tags)),
    );
    final i = _drafts.indexWhere((d) => d.id == id);
    if (i >= 0) {
      _drafts[i] = draft;
    } else {
      _drafts.insert(0, draft);
    }
    await _save();
    return id;
  }

  Future<void> discardDraft(String draftId) async {
    _drafts.removeWhere((d) => d.id == draftId);
    await _save();
  }

  // ----------------------------------------------------------------- support

  bool isSupported(String placeId) => _supported.contains(placeId);
  /// Supported places that still exist (old ids from the sample places
  /// are ignored).
  int get supportedCount => supportedPlaces.length;
  List<Place> get supportedPlaces =>
      places.where((p) => _supported.contains(p.id)).toList();

  /// When [placeId] was supported, or null (not supported, or supported
  /// before dates were saved).
  DateTime? supportedSince(String placeId) => _supportedAt[placeId];

  /// The Support tracker (plan B5): supported places grouped by the month
  /// they were supported, newest month first. Places supported before
  /// dates were saved come last, with no month.
  List<SupportMonth> get supportByMonth {
    final byMonth = <DateTime?, List<Place>>{};
    for (final p in supportedPlaces) {
      final at = _supportedAt[p.id];
      final month = at == null ? null : DateTime(at.year, at.month);
      byMonth.putIfAbsent(month, () => []).add(p);
    }
    final months = byMonth.keys.whereType<DateTime>().toList()..sort((a, b) => b.compareTo(a));
    DateTime since(Place p) => _supportedAt[p.id] ?? DateTime(0);
    return [
      for (final m in months)
        SupportMonth(month: m, places: byMonth[m]!..sort((a, b) => since(b).compareTo(since(a)))),
      if (byMonth.containsKey(null)) SupportMonth(month: null, places: byMonth[null]!),
    ];
  }

  /// Toggles Support (favorite). Returns points earned when supporting.
  Future<List<MissionReward>> toggleSupport(String placeId) async {
    var rewards = const <MissionReward>[];
    if (!_supported.remove(placeId)) {
      _supported.add(placeId);
      _supportedAt[placeId] = _clock();
      rewards = [..._progress('d3'), ..._progressTask(MissionTask.supportPlace)];
    } else {
      _supportedAt.remove(placeId);
    }
    _syncPublicProfile();
    return _onlyNew(rewards, await _save());
  }

  // ---------------------------------------------------------- public profile

  // Privacy switches (plan D4), from SettingsProvider through main.dart.
  bool? _profilePublic;
  bool _showSupported = false;

  // What was last saved to users/{uid}, so nothing is written twice.
  String? _publicSaved;

  /// Called from main.dart with the Privacy settings once they're loaded.
  /// Saves them to users/{uid}, where other users read them.
  void setPrivacy({required bool publicProfile, required bool showSupported}) {
    _profilePublic = publicProfile;
    _showSupported = showSupported;
    _syncPublicProfile();
  }

  Future<void> _syncPublicProfile() async {
    final uid = _uid;
    final isPublic = _profilePublic;
    if (uid == null || isPublic == null || !_activityLoaded) return;
    final ids = isPublic && _showSupported ? (supportedPlaces.map((p) => p.id).toList()..sort()) : null;
    final key = '$uid|$isPublic|${ids?.join(',')}';
    if (key == _publicSaved) return;
    _publicSaved = key;
    try {
      await _store.savePublicProfile(uid, isPublic: isPublic, supportedPlaceIds: ids);
    } catch (e) {
      debugPrint('Could not save the public profile: $e');
      if (_publicSaved == key) _publicSaved = null; // try again next time
    }
  }

  /// Another user's profile (null when it doesn't exist).
  Future<PublicProfile?> publicProfileOf(String uid) => _store.loadPublicProfile(uid);

  /// Takes a story an admin deleted out of the feed at once.
  void forgetStory(String storyId) {
    _communityStories = _communityStories.where((s) => s.id != storyId).toList();
    notifyListeners();
  }

  /// The stories [uid] posted, newest first.
  List<Story> storiesBy(String uid) =>
      _communityStories.where((s) => s.authorUid == uid).toList();

  // ---------------------------------------------------------------- check in

  bool checkedInToday(String placeId) => _lastCheckIn[placeId] == _dayKey(_clock());

  int checkInsFor(GemCategory category) => _checkInsByCategory[category] ?? 0;

  /// "I visited" on a place page. [userLocation] is the phone's position,
  /// or null if it isn't known. Checks in only within [visitRadiusKm] of
  /// the place (see [checkVisit]); otherwise nothing is recorded.
  Future<VisitResult> visitPlace(Place place, {required LatLng? userLocation}) async {
    final check = checkVisit(
      checkedInToday: checkedInToday(place.id),
      distanceKm: userLocation == null
          ? null
          : distanceBetweenKm(userLocation, LatLng(place.lat, place.lng)),
    );
    if (check != VisitCheck.ok) return VisitResult(check);
    final rewards = await checkIn(place);
    return VisitResult(check, rewards, await _confirmIfNew(place));
  }

  // ------------------------------------------------- suggest a place (F-11)

  /// Most places one user may suggest in a day (spam limit, checked here;
  /// the Firestore rules check the fields).
  static const maxSuggestionsPerDay = 3;

  /// A place with a similar name this close counts as a possible duplicate.
  static const duplicateRadiusKm = 0.1;

  /// Suggested places must be in the city the app covers (LA1 scope).
  static bool isInCity(double lat, double lng) =>
      lat >= 13.60 && lat <= 13.85 && lng >= 120.95 && lng <= 121.15;

  /// How many places [_uid] suggested today.
  int get suggestionsToday {
    final today = _dayKey(_clock());
    return _suggested
        .where((p) =>
            p.suggestedBy == _uid &&
            p.suggestedAt != null &&
            _dayKey(p.suggestedAt!) == today)
        .length;
  }

  static String _plain(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  /// A place already in the app within [duplicateRadiusKm] whose name
  /// contains [name], or the other way round. Null if there is none.
  Place? similarPlaceNear(String name, double lat, double lng) {
    final n = _plain(name);
    if (n.length < 3) return null;
    for (final p in places) {
      final other = _plain(p.name);
      if (other.isEmpty) continue;
      final close = distanceBetweenKm(LatLng(lat, lng), LatLng(p.lat, p.lng)) <= duplicateRadiusKm;
      if (close && (other.contains(n) || n.contains(other))) return p;
    }
    return null;
  }

  /// Saves a place the user suggested. Others see it once an admin approves
  /// it (admin interface); then it is
  /// marked "New" until [Place.confirmationsNeeded] other users check in.
  /// Throws [SuggestPlaceException] with a message for the user.
  Future<Place> suggestPlace({
    required String name,
    required GemCategory category,
    required String blurb,
    required double lat,
    required double lng,
  }) async {
    final uid = _uid;
    if (uid == null) throw const SuggestPlaceException('Log in to suggest a place.');
    if (_suspended) throw const SuggestPlaceException(suspendedMessage);
    final cleanName = name.trim();
    final cleanBlurb = blurb.trim();
    if (cleanName.length < 2 || cleanName.length > 60) {
      throw const SuggestPlaceException('Enter a name of 2 to 60 characters.');
    }
    if (cleanBlurb.isEmpty || cleanBlurb.length > 200) {
      throw const SuggestPlaceException('Say what makes it special, in up to 200 characters.');
    }
    if (!isInCity(lat, lng)) {
      throw const SuggestPlaceException('For now, places must be in Batangas City.');
    }
    if (suggestionsToday >= maxSuggestionsPerDay) {
      throw const SuggestPlaceException(
          'You can suggest up to $maxSuggestionsPerDay places a day. Try again tomorrow.');
    }
    try {
      final saved = await _store.suggestPlace(Place(
        id: '',
        name: cleanName,
        category: category,
        distanceKm: distanceFromCenterKm(lat, lng),
        storyCount: 0,
        blurb: cleanBlurb,
        lat: lat,
        lng: lng,
        suggestedBy: uid,
        suggestedAt: _clock(),
      ));
      // Shown right away, before Firestore sends the updated list.
      if (!_suggested.any((p) => p.id == saved.id)) {
        _suggested = [..._suggested, saved];
        notifyListeners();
      }
      return saved;
    } catch (e) {
      debugPrint('Could not suggest a place: $e');
      throw const SuggestPlaceException('Could not save the place. Check your connection and try again.');
    }
  }

  /// After a check-in at a "New" place someone else suggested, counts this
  /// user as one who confirmed it. Returns true if it did.
  Future<bool> _confirmIfNew(Place place) async {
    final uid = _uid;
    if (uid == null || !place.isNew || place.suggestedBy == uid || place.confirmedBy.contains(uid)) {
      return false;
    }
    try {
      await _store.confirmSuggestedPlace(place.id, uid);
      _suggested = [
        for (final p in _suggested) p.id == place.id ? p.withConfirmation(uid) : p,
      ];
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Could not confirm the place: $e');
      return false;
    }
  }

  /// Records a check-in, without a location check. Counts once per place
  /// per day. Used by [visitPlace] and by a solved Mystery Mission (which
  /// has its own, wider location check).
  Future<List<MissionReward>> checkIn(Place place) async {
    if (checkedInToday(place.id)) return const [];
    _lastCheckIn[place.id] = _dayKey(_clock());
    _checkInsByCategory[place.category] = checkInsFor(place.category) + 1;
    final rewards = <MissionReward>[];
    if (place.category == GemCategory.streetFood) rewards.addAll(_progress('d1'));
    if (place.category == GemCategory.smallBusiness) rewards.addAll(_progress('w1'));
    rewards
      ..addAll(_progressTask(MissionTask.checkInFor(place.category)))
      ..addAll(_progressTask(MissionTask.checkInAny));
    return _onlyNew(rewards, await _save());
  }

  // ---------------------------------------------------------------- missions

  /// Mission list with this user's progress for today / this week.
  List<Mission> get missions {
    _rollPeriods();
    return [
      for (final m in missionDefinitions)
        Mission(
          id: m.id,
          title: m.title,
          detail: m.detail,
          points: m.points,
          period: m.period,
          goal: m.goal,
          done: (m.period == MissionPeriod.daily ? _dailyProgress : _weeklyProgress)[m.id] ?? 0,
        ),
    ];
  }

  int get weeklyMissionsDone =>
      missions.where((m) => m.period == MissionPeriod.weekly && m.isComplete).length;
  int get weeklyMissionGoal =>
      missionDefinitions.where((m) => m.period == MissionPeriod.weekly).length;
  int get dailyMissionsDone =>
      missions.where((m) => m.period == MissionPeriod.daily && m.isComplete).length;

  /// Adds one step to every mission an admin added that counts [task].
  List<MissionReward> _progressTask(MissionTask task) => [
        for (final m in _config.customMissions)
          if (m.task == task) ..._progress(m.id),
      ];

  /// Adds one step to a mission. Awards its points when it reaches the goal.
  List<MissionReward> _progress(String missionId) {
    _rollPeriods();
    Mission? def;
    for (final m in missionDefinitions) {
      if (m.id == missionId) def = m;
    }
    if (def == null) return const [];
    final map = def.period == MissionPeriod.daily ? _dailyProgress : _weeklyProgress;
    final before = map[missionId] ?? 0;
    if (before >= def.goal) return const [];
    map[missionId] = before + 1;
    if (before + 1 < def.goal) return const [];

    _points += def.points;
    final key = def.period == MissionPeriod.daily ? _dailyKey : _weeklyKey;
    final completionId = '${def.id}_$key'; // e.g. d3_2026-12-09, w1_2026-12-07
    _pendingCompletions[completionId] = def.points;
    final rewards = [
      MissionReward(title: def.title, points: def.points, completionId: completionId),
    ];
    // Weekly w3: "Complete 5 daily missions".
    if (def.period == MissionPeriod.daily) rewards.addAll(_progress('w3'));
    return rewards;
  }

  /// Resets daily progress after midnight and weekly progress on Monday.
  void _rollPeriods() {
    final now = _clock();
    final day = _dayKey(now);
    if (_dailyKey != day) {
      _dailyKey = day;
      _dailyProgress.clear();
    }
    final week = _weekKey(now);
    if (_weeklyKey != week) {
      _weeklyKey = week;
      _weeklyProgress.clear();
    }
  }

  // ---------------------------------------------------------- mystery mission

  MissionClue? get currentClue =>
      missionClues.isEmpty ? null : missionClues[_clueIndex % missionClues.length];
  bool get mysteryAccepted => _mysteryAccepted;
  bool get mysteryDoneToday => _mysteryDoneDay == _dayKey(_clock());
  int get mysterySolved => _mysterySolved;

  /// The place the current clue points to, if it's known.
  Place? get currentCluePlace => placeById(currentClue?.placeId);

  /// Points for today's mystery: what was earned if it's solved today,
  /// otherwise what the current clue is worth.
  int get currentMysteryPoints {
    if (mysteryDoneToday) return _mysteryEarned;
    final place = currentCluePlace;
    return place == null ? defaultMysteryPoints : mysteryPointsFor(place.category);
  }

  Future<void> nextClue() async {
    if (_mysteryAccepted || missionClues.isEmpty) return;
    _clueIndex = (_clueIndex + 1) % missionClues.length;
    await _save();
  }

  Future<void> acceptMystery() async {
    if (mysteryDoneToday) return;
    _mysteryAccepted = true;
    _mysteryAcceptedDay = _dayKey(_clock());
    await _save();
  }

  Future<void> giveUpMystery() async {
    _mysteryAccepted = false;
    _mysteryAcceptedDay = '';
    await _save();
  }

  /// "I found it". [userLocation] is the phone's position, or null if it
  /// isn't known. Completes at the clue's place only if the mystery was
  /// accepted today and the phone is within the clue's radius; an expired
  /// mystery is cleared. Nothing is awarded unless the check is ok.
  Future<MysteryResult> completeMystery({required LatLng? userLocation}) async {
    final clue = currentClue;
    final place = currentCluePlace;
    final check = checkMystery(
      accepted: _mysteryAccepted && clue != null,
      acceptedDay: _mysteryAcceptedDay,
      today: _dayKey(_clock()),
      placeKnown: place != null,
      distanceKm: place == null || userLocation == null
          ? null
          : distanceBetweenKm(userLocation, LatLng(place.lat, place.lng)),
      radiusKm: clue?.radiusKm ?? 0,
    );
    if (check == MysteryCheck.expired) {
      _mysteryAccepted = false;
      _mysteryAcceptedDay = '';
      await _save();
    }
    if (check != MysteryCheck.ok) return MysteryResult(check);

    // Read before the clue moves on: the points come from the clue's place.
    final earned = currentMysteryPoints;
    final rewards = <MissionReward>[...await checkIn(place!)];
    _mysteryAccepted = false;
    _mysteryAcceptedDay = '';
    _mysteryDoneDay = _dayKey(_clock());
    _mysterySolved++;
    _mysteryEarned = earned;
    _points += earned;
    final completionId = 'mystery_$_mysteryDoneDay';
    _pendingCompletions[completionId] = earned;
    rewards.insert(
      0,
      MissionReward(title: 'Mystery Mission solved', points: earned, completionId: completionId),
    );
    if (missionClues.isNotEmpty) _clueIndex = (_clueIndex + 1) % missionClues.length;
    return MysteryResult(MysteryCheck.ok, _onlyNew(rewards, await _save()));
  }

  // ------------------------------------------------------------------ badges

  /// The current count a badge rule looks at.
  int _countFor(BadgeRule rule) {
    switch (rule) {
      case BadgeRule.storiesShared:
        return storiesSharedCount;
      case BadgeRule.streetFoodCheckIns:
        return checkInsFor(GemCategory.streetFood);
      case BadgeRule.placesSupported:
        return supportedCount;
      case BadgeRule.mysteriesSolved:
        return _mysterySolved;
      case BadgeRule.culturalCheckIns:
        return checkInsFor(GemCategory.cultural);
      case BadgeRule.points:
        return _points;
      case BadgeRule.smallBusinessCheckIns:
        return checkInsFor(GemCategory.smallBusiness);
      case BadgeRule.allCheckIns:
        return GemCategory.values.fold(0, (n, c) => n + checkInsFor(c));
    }
  }

  /// The badges: as an admin edited them, or the ones in the code.
  List<MissionBadge> get badgeDefinitions => _config.badges ?? _repo.badges();

  /// All badges with this user's state. A badge is unlocked if it was
  /// earned before (saved) or its rule is met right now.
  List<MissionBadge> get badges => [
        for (final b in badgeDefinitions)
          MissionBadge(
            id: b.id,
            name: b.name,
            icon: b.icon,
            rule: b.rule,
            minimum: b.minimum,
            howTo: b.howTo,
            unlocked: _earnedBadges.containsKey(b.id) || _countFor(b.rule) >= b.minimum,
            earnedAt: _earnedBadges[b.id] == null
                ? null
                : DateTime.fromMillisecondsSinceEpoch(_earnedBadges[b.id]!),
          ),
      ];

  int get badgesUnlocked => badges.where((b) => b.unlocked).length;

  /// Saves the time of every badge whose rule is met but that isn't
  /// recorded yet, so it stays earned when the count drops later.
  void _recordNewBadges() {
    final nowMs = _clock().millisecondsSinceEpoch;
    for (final b in badgeDefinitions) {
      if (!_earnedBadges.containsKey(b.id) && _countFor(b.rule) >= b.minimum) {
        _earnedBadges[b.id] = nowMs;
      }
    }
  }

  // ------------------------------------------------------------- persistence

  Map<String, dynamic> _toMap() => {
        'points': _points,
        'supported': _supported.toList(),
        'supportedAt': {
          for (final e in _supportedAt.entries) e.key: e.value.millisecondsSinceEpoch,
        },
        'lastCheckIn': Map<String, String>.from(_lastCheckIn),
        'checkInsByCategory': {
          for (final e in _checkInsByCategory.entries) e.key.name: e.value,
        },
        'daily': {'key': _dailyKey, 'progress': Map<String, int>.from(_dailyProgress)},
        'weekly': {'key': _weeklyKey, 'progress': Map<String, int>.from(_weeklyProgress)},
        'mystery': {
          'clueIndex': _clueIndex,
          'accepted': _mysteryAccepted,
          'acceptedDay': _mysteryAcceptedDay,
          'doneDay': _mysteryDoneDay,
          'solved': _mysterySolved,
          'earned': _mysteryEarned,
        },
        'drafts': [
          for (final d in _drafts)
            {
              'id': d.id,
              'placeId': d.placeId,
              'placeName': d.placeName,
              'text': d.text,
              'whoTheyMet': d.whoTheyMet,
              'whatMakesItSpecial': d.whatMakesItSpecial,
              'savedAt': d.savedAt?.millisecondsSinceEpoch,
              if (d.photoIds.isNotEmpty) 'photoIds': d.photoIds,
              if (d.tags.isNotEmpty) 'tags': d.tags,
            },
        ],
        'badges': Map<String, int>.from(_earnedBadges),
      };

  void _applyActivity(Map<String, dynamic> m) {
    _resetActivityOnly();
    _points = (m['points'] as num?)?.toInt() ?? 0;
    _supported.addAll(List<String>.from(m['supported'] as List? ?? const []));
    final at = Map<String, dynamic>.from(m['supportedAt'] as Map? ?? const {});
    for (final e in at.entries) {
      final ms = (e.value as num?)?.toInt();
      if (ms != null && _supported.contains(e.key)) {
        _supportedAt[e.key] = DateTime.fromMillisecondsSinceEpoch(ms);
      }
    }
    _lastCheckIn.addAll(Map<String, String>.from(m['lastCheckIn'] as Map? ?? const {}));
    final byCat = Map<String, dynamic>.from(m['checkInsByCategory'] as Map? ?? const {});
    for (final c in GemCategory.values) {
      final n = (byCat[c.name] as num?)?.toInt();
      if (n != null) _checkInsByCategory[c] = n;
    }
    final daily = Map<String, dynamic>.from(m['daily'] as Map? ?? const {});
    _dailyKey = daily['key'] as String? ?? '';
    _dailyProgress.addAll(_intMap(daily['progress']));
    final weekly = Map<String, dynamic>.from(m['weekly'] as Map? ?? const {});
    _weeklyKey = weekly['key'] as String? ?? '';
    _weeklyProgress.addAll(_intMap(weekly['progress']));
    final mystery = Map<String, dynamic>.from(m['mystery'] as Map? ?? const {});
    _clueIndex = (mystery['clueIndex'] as num?)?.toInt() ?? 0;
    _mysteryAccepted = mystery['accepted'] as bool? ?? false;
    _mysteryAcceptedDay = mystery['acceptedDay'] as String? ?? '';
    // Saves from before acceptedDay existed: count an open mystery as
    // accepted today, so the update doesn't expire it.
    if (_mysteryAccepted && _mysteryAcceptedDay.isEmpty) {
      _mysteryAcceptedDay = _dayKey(_clock());
    }
    _mysteryDoneDay = mystery['doneDay'] as String? ?? '';
    _mysterySolved = (mystery['solved'] as num?)?.toInt() ?? 0;
    // Saves from before points depended on the category had a fixed 80.
    _mysteryEarned = (mystery['earned'] as num?)?.toInt() ?? defaultMysteryPoints;
    _earnedBadges.addAll(_intMap(m['badges']));
    for (final raw in (m['drafts'] as List? ?? const [])) {
      final d = Map<String, dynamic>.from(raw as Map);
      final savedMs = (d['savedAt'] as num?)?.toInt();
      _drafts.add(StoryDraft(
        id: d['id'] as String? ?? 'dr${_drafts.length}',
        placeId: d['placeId'] as String?,
        placeName: d['placeName'] as String? ?? '',
        text: d['text'] as String? ?? '',
        whoTheyMet: d['whoTheyMet'] as String? ?? '',
        whatMakesItSpecial: d['whatMakesItSpecial'] as String? ?? '',
        savedAgo: 'Saved earlier',
        savedAt: savedMs == null ? null : DateTime.fromMillisecondsSinceEpoch(savedMs),
        photoIds: [for (final id in (d['photoIds'] as List? ?? const [])) if (id is String) id],
        tags: [for (final t in (d['tags'] as List? ?? const [])) if (t is String) t],
      ));
    }
    _rollPeriods();
  }

  void _resetActivityOnly() {
    final stories = _communityStories;
    _resetUserState();
    _communityStories = stories;
    _loading = true;
  }

  static Map<String, int> _intMap(Object? raw) {
    final m = Map<String, dynamic>.from(raw as Map? ?? const {});
    return {for (final e in m.entries) e.key: (e.value as num).toInt()};
  }

  /// Updates the screens first, then saves, sending any completed missions
  /// with it. Returns the completion ids that were already saved before
  /// (e.g. from another phone): their points are taken back here, and
  /// callers drop their rewards with [_onlyNew]. If saving fails the change
  /// stays on screen, the completions are sent again with the next save,
  /// and [syncError] explains it.
  Future<Set<String>> _save() async {
    _recordNewBadges();
    notifyListeners();
    final uid = _uid;
    if (uid == null) return const {};
    if (!_activityLoaded) {
      // Saving now would replace the user's real data with this
      // half-empty state. Ask them to reload first.
      _syncError = 'Your data has not loaded yet. Pull down to try again.';
      notifyListeners();
      return const {};
    }
    final sending = Map<String, int>.from(_pendingCompletions);
    _pendingCompletions.clear();
    try {
      final result = await _store.saveActivity(uid, _toMap(), completions: sending);
      if (uid != _uid) return const {}; // logged out meanwhile
      for (final id in result.alreadyDone) {
        _points -= sending[id] ?? 0;
      }
      if (_syncError != null || result.alreadyDone.isNotEmpty) {
        _syncError = null;
        notifyListeners();
      }
      return result.alreadyDone;
    } catch (e) {
      debugPrint('Could not save activity: $e');
      if (uid != _uid) return const {};
      _pendingCompletions.addAll(sending);
      _syncError = 'Could not save to the cloud. Check your connection.';
      notifyListeners();
      return const {};
    }
  }

  /// Leaves out rewards whose completion was already saved before.
  static List<MissionReward> _onlyNew(List<MissionReward> rewards, Set<String> alreadyDone) =>
      alreadyDone.isEmpty
          ? rewards
          : rewards.where((r) => !alreadyDone.contains(r.completionId)).toList();

  static String _dayKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// The Monday that starts this week.
  static String _weekKey(DateTime d) {
    final monday = DateTime(d.year, d.month, d.day).subtract(Duration(days: d.weekday - 1));
    return _dayKey(monday);
  }

  @override
  void dispose() {
    _stopWatchingOnline();
    _placesSub?.cancel();
    _suggestedSub?.cancel();
    super.dispose();
  }

  /// Uploads the places in SampleContentRepository to Firestore, replacing
  /// whatever is there (plan D1). Only an admin can, from Admin > Manage >
  /// Places, and the button shows only while Firestore has no places (a new
  /// Firebase project). After that, admins edit the places in the app, so
  /// the code's list never overwrites their changes.
  Future<void> uploadPlaces() => _store.replacePlaces(_repo.places());

  /// True while Firestore has no places and the app shows the code's list.
  bool get placesFromCode => _places.isEmpty;

  /// True when Firestore's places differ from the list in the code.
  bool placesDifferFromCode(List<Place> stored) {
    final code = _repo.places();
    if (stored.length != code.length) return true;
    final byId = {for (final p in stored) p.id: p};
    for (final p in code) {
      final s = byId[p.id];
      if (s == null ||
          s.name != p.name ||
          s.category != p.category ||
          s.blurb != p.blurb ||
          s.lat != p.lat ||
          s.lng != p.lng) {
        return true;
      }
    }
    return false;
  }

}

/// Why a suggested place was not saved, in words for the user.
class SuggestPlaceException implements Exception {
  const SuggestPlaceException(this.message);
  final String message;

  @override
  String toString() => message;
}
