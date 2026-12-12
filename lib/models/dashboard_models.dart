import 'package:flutter/material.dart';

/// The three kinds of hidden gems shown in the filter chips.
enum GemCategory { streetFood, smallBusiness, cultural }

extension GemCategoryInfo on GemCategory {
  String get label {
    switch (this) {
      case GemCategory.streetFood:
        return 'Street food';
      case GemCategory.smallBusiness:
        return 'Small business';
      case GemCategory.cultural:
        return 'Cultural';
    }
  }

  IconData get icon {
    switch (this) {
      case GemCategory.streetFood:
        return Icons.ramen_dining_outlined;
      case GemCategory.smallBusiness:
        return Icons.storefront_outlined;
      case GemCategory.cultural:
        return Icons.account_balance_outlined;
    }
  }
}

/// A story-based review (F-03). No star rating on purpose.
///
/// The optional fields are filled for stories written in the app
/// (saved in Firestore). Sample stories leave them empty.
class Story {
  const Story({
    required this.id,
    required this.placeName,
    required this.category,
    required this.authorName,
    required this.excerpt,
    required this.distanceKm,
    required this.supportCount,
    required this.postedAgo,
    this.placeId,
    this.authorUid,
    this.whoTheyMet,
    this.whatMakesItSpecial,
    this.createdAt,
    this.photoIds = const [],
    this.tags = const [],
    this.onSite = false,
    this.pendingReview = false,
  });

  final String id;
  final String placeName;
  final GemCategory category;
  final String authorName;

  /// The story text. Cards show the first 3 lines, the detail page all of it.
  final String excerpt;
  final double distanceKm;
  final int supportCount;
  final String postedAgo;

  final String? placeId;
  final String? authorUid;
  final String? whoTheyMet;
  final String? whatMakesItSpecial;
  final DateTime? createdAt;

  /// Ids of the story's photos in photos/{id} (see PhotoService), at most 5.
  final List<String> photoIds;

  /// Tags without "#", e.g. ["budget", "familyowned"] (see utils/tags.dart).
  final List<String> tags;

  /// True when the author posted it at the place (Privacy > Attach
  /// location, plan D4). Only this yes/no is saved, never a position.
  final bool onSite;

  /// True while an admin hasn't approved the story. Only its author (and
  /// admins) see it until then.
  final bool pendingReview;
}

/// A Mystery Mission clue (F-07). [placeId] is the place the clue points
/// to; its category sets the points (see ContentProvider.mysteryPointsFor).
class MissionClue {
  const MissionClue({required this.clue, required this.radiusKm, this.placeId});

  final String clue;
  final double radiusKm;
  final String? placeId;
}

/// Sample dashboard content: community stories and mystery clues.
class DashboardData {
  const DashboardData({
    required this.stories,
    required this.missionClues,
    required this.missionsCompletedThisWeek,
    required this.weeklyMissionGoal,
    required this.storiesShared,
    required this.placesSupported,
  });

  final List<Story> stories;
  final List<MissionClue> missionClues;
  final int missionsCompletedThisWeek;
  final int weeklyMissionGoal;
  final int storiesShared;
  final int placesSupported;
}
