import '../models/dashboard_models.dart';

/// Made-up sample data so the dashboard runs before Firestore is set up.
/// Later, replace load() with Firestore queries (stories near the user via
/// GeoFlutterFire2, the user's mission progress and support history).
class SampleDashboardRepository {
  DashboardData load() {
    return const DashboardData(
      storiesShared: 4,
      placesSupported: 12,
      missionsCompletedThisWeek: 3,
      weeklyMissionGoal: 5,
      missionClues: [
        MissionClue(
          clue: 'Head to the old market downtown, where vendors have sold kakanin and Batangueño meals for generations.',
          radiusKm: 0.3,
          placeId: 'p1', // street food
        ),
        MissionClue(
          clue: 'Find the coffee shop whose name asks a question.',
          radiusKm: 0.3,
          placeId: 'p2', // small business
        ),
        MissionClue(
          clue: 'Visit the church whose story goes back to Spanish colonial times.',
          radiusKm: 0.3,
          placeId: 'p4', // cultural
        ),
      ],
      // The sample stories were removed with the real places (plan D1):
      // the feed now shows only stories people posted.
      stories: [],
    );
  }
}
