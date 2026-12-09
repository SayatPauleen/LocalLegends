import '../models/app_models.dart';

/// What happens when the user taps "I found it" on a Mystery Mission
/// (LA2 F-06, contract 9).
enum MysteryCheck {
  /// Completed: points, check-in, reward pop-up.
  ok,

  /// No mystery is accepted right now.
  notAccepted,

  /// Accepted on an earlier day: "Mission expired."
  expired,

  /// The clue's place isn't in the places list, so it can't be checked.
  unknownPlace,

  /// The phone's position isn't known (location off, denied, or no fix yet).
  noLocation,

  /// Farther than the clue's radius: "You are too far from the place."
  tooFar,
}

/// Decides the result of "I found it" from plain values, so it can be
/// tested without GPS. Day keys look like `2026-12-09`. [distanceKm] is
/// null when the phone's position or the clue's place isn't known.
MysteryCheck checkMystery({
  required bool accepted,
  required String acceptedDay,
  required String today,
  required bool placeKnown,
  required double? distanceKm,
  required double radiusKm,
}) {
  if (!accepted) return MysteryCheck.notAccepted;
  if (acceptedDay != today) return MysteryCheck.expired;
  if (!placeKnown) return MysteryCheck.unknownPlace;
  if (distanceKm == null) return MysteryCheck.noLocation;
  if (distanceKm > radiusKm) return MysteryCheck.tooFar;
  return MysteryCheck.ok;
}

/// The message shown for each result that isn't [MysteryCheck.ok].
String mysteryCheckMessage(MysteryCheck check) {
  switch (check) {
    case MysteryCheck.ok:
      return 'Mystery Mission solved!';
    case MysteryCheck.notAccepted:
      return 'Accept a Mystery Mission first.';
    case MysteryCheck.expired:
      return 'Mission expired.';
    case MysteryCheck.unknownPlace:
      return "This mystery's place isn't available right now. Try again later.";
    case MysteryCheck.noLocation:
      return 'Turn on location so we can check that you are at the place.';
    case MysteryCheck.tooFar:
      return 'You are too far from the place.';
  }
}

/// The result of "I found it": the check, and the points if it passed.
class MysteryResult {
  const MysteryResult(this.check, [this.rewards = const []]);

  final MysteryCheck check;
  final List<MissionReward> rewards;
}
