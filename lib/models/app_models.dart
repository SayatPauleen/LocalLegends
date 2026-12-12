import 'dashboard_models.dart';

/// A hidden gem shown in Explore. "Support" works like a favorite.
class Place {
  const Place({
    required this.id,
    required this.name,
    required this.category,
    required this.distanceKm,
    required this.storyCount,
    required this.blurb,
    required this.lat,
    required this.lng,
    this.suggestedBy,
    this.suggestedAt,
    this.confirmedBy = const [],
    this.pendingReview = false,
  });

  final String id;
  final String name;
  final GemCategory category;
  final double distanceKm;
  final int storyCount;
  final String blurb;
  final double lat;
  final double lng;

  /// Uid of the user who suggested this place (F-11), or null for the
  /// places the team added.
  final String? suggestedBy;
  final DateTime? suggestedAt;

  /// True while an admin hasn't approved this suggested place yet. Until
  /// then only the user who suggested it (and admins) can see it.
  final bool pendingReview;

  /// Uids of other users who checked in at this suggested place.
  final List<String> confirmedBy;

  /// How many other users must check in before a suggested place stops
  /// being "New".
  static const confirmationsNeeded = 2;

  bool get isSuggested => suggestedBy != null;

  /// A suggested place that not enough people have confirmed yet.
  bool get isNew => isSuggested && confirmedBy.length < confirmationsNeeded;

  Place withConfirmation(String uid) => Place(
        id: id,
        name: name,
        category: category,
        distanceKm: distanceKm,
        storyCount: storyCount,
        blurb: blurb,
        lat: lat,
        lng: lng,
        suggestedBy: suggestedBy,
        suggestedAt: suggestedAt,
        confirmedBy: confirmedBy.contains(uid) ? confirmedBy : [...confirmedBy, uid],
        pendingReview: pendingReview,
      );
}

/// Ids of suggested places start with this, so a story about one is never
/// taken for a story about a removed sample place.
const suggestedPlaceIdPrefix = 'sug_';

bool isSuggestedPlaceId(String? id) => id != null && id.startsWith(suggestedPlaceIdPrefix);
enum MissionPeriod { daily, weekly }

/// A daily or weekly mission that earns points (revision 2).
class Mission {
  const Mission({
    required this.id,
    required this.title,
    required this.detail,
    required this.points,
    required this.period,
    this.done = 0,
    this.goal = 1,
  });

  final String id;
  final String title;
  final String detail;
  final int points;
  final MissionPeriod period;
  final int done;
  final int goal;

  double get progress => goal == 0 ? 0 : (done / goal).clamp(0.0, 1.0);
  bool get isComplete => done >= goal;
}

/// What a badge counts to decide if it is earned.
enum BadgeRule {
  storiesShared,
  streetFoodCheckIns,
  placesSupported,
  mysteriesSolved,
  culturalCheckIns,
  points,
  smallBusinessCheckIns,
  allCheckIns;

  /// What it counts, for the admin's badge editor.
  String get label => switch (this) {
        storiesShared => 'Stories shared',
        streetFoodCheckIns => 'Street food check-ins',
        placesSupported => 'Places supported',
        mysteriesSolved => 'Mystery Missions solved',
        culturalCheckIns => 'Cultural place check-ins',
        points => 'Points',
        smallBusinessCheckIns => 'Small business check-ins',
        allCheckIns => 'Check-ins at any place',
      };

  /// A "how to earn it" text, e.g. "Share 3 stories".
  String howTo(int n) => switch (this) {
        storiesShared => n == 1 ? 'Share your first story' : 'Share $n stories',
        streetFoodCheckIns => 'Check in at $n street food places',
        placesSupported => 'Support $n places',
        mysteriesSolved => n == 1 ? 'Solve a Mystery Mission' : 'Solve $n Mystery Missions',
        culturalCheckIns => 'Check in at $n cultural places',
        points => 'Earn $n points',
        smallBusinessCheckIns => 'Check in at $n small businesses',
        allCheckIns => 'Check in at $n places',
      };
}

/// Named MissionBadge because Flutter already has a Badge widget.
///
/// A badge is earned when the count for its [rule] reaches [minimum].
/// Once earned it stays earned ([earnedAt] is saved), even if the count
/// drops later, for example after un-supporting a place.
class MissionBadge {
  const MissionBadge({
    required this.id,
    required this.name,
    required this.icon,
    required this.rule,
    required this.minimum,
    this.howTo = '',
    this.unlocked = false,
    this.earnedAt,
  });

  final String id;
  final String name;
  final String icon; // key into badgeIcons in widgets/badge_grid.dart
  final BadgeRule rule;
  final int minimum;

  /// How to unlock it, shown when the badge is tapped.
  final String howTo;
  final bool unlocked;
  final DateTime? earnedAt;
}

enum CollectionKind { business, town, city }

extension CollectionKindLabel on CollectionKind {
  String get label {
    switch (this) {
      case CollectionKind.business:
        return 'Business';
      case CollectionKind.town:
        return 'Town';
      case CollectionKind.city:
        return 'City';
    }
  }
}

/// One photo in a Neighborhood Transformation timeline.
class TimelineEntry {
  const TimelineEntry({
    required this.year,
    required this.caption,
    this.id,
    this.photoId,
    this.asset,
    this.credit,
    this.label,
    this.uploadedBy,
    this.pendingReview = false,
  });

  final int year;
  final String caption;

  /// Who added this year (null for built-in entries).
  final String? uploadedBy;

  /// True while an admin hasn't approved it. Only the uploader (and
  /// admins) see it until then.
  final bool pendingReview;

  /// The entry's Firestore id (null for built-in entries).
  final String? id;

  /// Id of the photo in `photos/{photoId}` (null = no photo yet).
  final String? photoId;

  /// A photo bundled with the app (built-in collections), e.g.
  /// `assets/collections/capitol_1914.jpg`.
  final String? asset;

  /// Where a bundled photo comes from, shown under it.
  final String? credit;

  /// Shown instead of the year when the exact year isn't known (built-in
  /// entries only), e.g. "For decades". [year] still sets the order.
  final String? label;

  /// The year, or [label] when there is one.
  String get yearText => label ?? '$year';

  bool get hasPhoto => photoId != null || asset != null;
}

/// Ids of the collections that come with the app start with this.
const builtInCollectionPrefix = 'bc_';

/// Historical transformation of a business, town or city.
class TransformationCollection {
  const TransformationCollection({
    required this.id,
    required this.title,
    required this.kind,
    required this.timeline,
    this.placeId,
  });

  final String id;
  final String title;
  final CollectionKind kind;
  final List<TimelineEntry> timeline;

  /// The place this collection is about, if any (e.g. p1).
  final String? placeId;

  int get fromYear => timeline.first.year;
  int get toYear => timeline.last.year;

  /// "1998–2024", or the labels of undated first/last entries.
  String get rangeText => timeline.length == 1
      ? timeline.first.yearText
      : '${timeline.first.yearText}–${timeline.last.yearText}';
}

/// A story the user started but did not post. Can be continued or discarded.
class StoryDraft {
  const StoryDraft({
    required this.id,
    required this.placeName,
    required this.text,
    required this.savedAgo,
    this.placeId,
    this.whoTheyMet = '',
    this.whatMakesItSpecial = '',
    this.savedAt,
    this.photoIds = const [],
    this.tags = const [],
  });

  final String id;
  final String placeName;
  final String text;
  final String savedAgo;
  final String? placeId;
  final String whoTheyMet;
  final String whatMakesItSpecial;
  final DateTime? savedAt;

  /// Photos already saved for this draft (ids in photos/{id}).
  final List<String> photoIds;

  /// Tags chosen so far (see utils/tags.dart).
  final List<String> tags;
}

/// Points earned from one action, shown in the "Mission completed" dialog.
class MissionReward {
  const MissionReward({required this.title, required this.points, this.completionId});

  final String title;
  final int points;

  /// The saved completion this reward belongs to, e.g. `d3_2026-12-09`.
  final String? completionId;
}
/// One month in the Support tracker: the places supported that month.
/// [month] is null for places supported before dates were saved.
class SupportMonth {
  const SupportMonth({required this.month, required this.places});

  final DateTime? month;
  final List<Place> places;
}

/// What other users see on someone's profile (plan D4, Privacy switches).
/// Read from users/{uid}, which every signed-in user can read.
class PublicProfile {
  const PublicProfile({
    required this.uid,
    required this.username,
    required this.displayName,
    required this.isPublic,
    this.supportedPlaceIds,
  });

  final String uid;
  final String username;
  final String displayName;

  /// False when the user turned off Privacy > Public profile.
  final bool isPublic;

  /// The places the user supports, or null when they keep them hidden
  /// (Privacy > Show places I support).
  final List<String>? supportedPlaceIds;
}
