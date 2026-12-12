import 'app_models.dart';
import 'dashboard_models.dart';

/// What a report is about.
enum ReportKind { story, entry, place }

/// Why a user reported something.
enum ReportReason {
  spam('Spam or nonsense'),
  offensive('Offensive or inappropriate'),
  wrong('Not real or wrong information'),
  other('Something else');

  const ReportReason(this.label);
  final String label;
}

/// A user's report of a story, a collection photo or a suggested place.
/// Saved in `reports/{kind}_{targetId}_{uid}`, so one user reports one
/// thing only once.
class Report {
  const Report({
    required this.id,
    required this.kind,
    required this.targetId,
    required this.reason,
    required this.reportedBy,
    this.collectionId,
    this.targetOwner,
    this.note = '',
    this.createdAt,
  });

  final String id;
  final ReportKind kind;

  /// The story, collection entry or suggested place id.
  final String targetId;

  /// For an entry: the collection it belongs to.
  final String? collectionId;

  /// Uid of who posted the reported thing, if known.
  final String? targetOwner;
  final ReportReason reason;
  final String note;
  final String reportedBy;
  final DateTime? createdAt;

  static String idFor(ReportKind kind, String targetId, String uid) =>
      '${kind.name}_${targetId}_$uid';
}

/// A message an admin shows on everyone's Home screen.
class Announcement {
  const Announcement({
    required this.id,
    required this.text,
    required this.active,
    this.createdAt,
  });

  final String id;
  final String text;
  final bool active;
  final DateTime? createdAt;
}

/// The words and points of a mission, as an admin changed them. What a
/// mission asks you to do stays in the code.
class MissionOverride {
  const MissionOverride({required this.title, required this.detail, required this.points});

  final String title;
  final String detail;
  final int points;
}

/// What a mission an admin added counts: one of the things the app
/// already tracks.
enum MissionTask {
  checkInStreetFood('Check in at a street food place'),
  checkInSmallBusiness('Check in at a small business'),
  checkInCultural('Check in at a cultural place'),
  checkInAny('Check in at any place'),
  shareStory('Share a story'),
  shareStoryWithPhoto('Share a story with a photo'),
  supportPlace('Support a place'),
  addCollectionPhoto('Add a photo to a collection');

  const MissionTask(this.label);
  final String label;

  /// The check-in task for a place of [category].
  static MissionTask checkInFor(GemCategory category) => switch (category) {
        GemCategory.streetFood => checkInStreetFood,
        GemCategory.smallBusiness => checkInSmallBusiness,
        GemCategory.cultural => checkInCultural,
      };
}

/// A mission an admin added (Admin > Manage > Missions). Its id starts
/// with "c_" so it never clashes with the missions in the code.
class CustomMission {
  const CustomMission({
    required this.id,
    required this.title,
    required this.detail,
    required this.points,
    required this.period,
    required this.task,
    this.goal = 1,
  });

  final String id;
  final String title;
  final String detail;
  final int points;
  final MissionPeriod period;
  final MissionTask task;

  /// How many times [task] must be done in the day or week.
  final int goal;

  Mission get asMission =>
      Mission(id: id, title: title, detail: detail, points: points, period: period, goal: goal);
}

/// App content admins can change without a new version of the app
/// (`appConfig/content`). Empty means: use what's in the code.
class AppConfig {
  const AppConfig({
    this.missions = const {},
    this.clues,
    this.customMissions = const [],
    this.badges,
  });

  /// Mission id -> new words and points.
  final Map<String, MissionOverride> missions;

  /// The Mystery Mission clues, or null to use the ones in the code.
  final List<MissionClue>? clues;

  /// Missions admins added, after the ones in the code.
  final List<CustomMission> customMissions;

  /// All badges as admins edited them (Admin > Manage > Badges), or null
  /// to use the ones in the code.
  final List<MissionBadge>? badges;

  AppConfig copyWith({
    Map<String, MissionOverride>? missions,
    List<MissionClue>? clues,
    bool resetClues = false,
    List<CustomMission>? customMissions,
    List<MissionBadge>? badges,
    bool resetBadges = false,
  }) =>
      AppConfig(
        missions: missions ?? this.missions,
        clues: resetClues ? null : (clues ?? this.clues),
        customMissions: customMissions ?? this.customMissions,
        badges: resetBadges ? null : (badges ?? this.badges),
      );

  static const empty = AppConfig();
}

/// One line of the admin activity log (`adminLog/{id}`).
class AdminLogEntry {
  const AdminLogEntry({
    required this.adminUid,
    required this.action,
    required this.target,
    this.detail = '',
    this.at,
  });

  final String adminUid;

  /// e.g. "Approved story", "Suspended user".
  final String action;

  /// What it was about, e.g. the place name or @username.
  final String target;
  final String detail;
  final DateTime? at;
}
