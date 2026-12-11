import '../models/app_models.dart';

/// What happens when the user taps "I visited" on a place page.
/// Check-ins count for missions d1 and w1 and two badges, so the phone
/// must really be at the place (LA2 contract 9).
enum VisitCheck {
  /// Checked in: counts for missions and badges.
  ok,

  /// Already checked in at this place today.
  alreadyToday,

  /// The phone's position isn't known (location off, denied, or no fix yet).
  noLocation,

  /// Farther than [visitRadiusKm] from the place.
  tooFar,
}

/// How close the phone must be to the place to check in. 200 m allows for
/// GPS drift but still means being at the place.
const double visitRadiusKm = 0.2;

/// Decides the result of "I visited" from plain values, so it can be tested
/// without GPS. [distanceKm] is null when the phone's position isn't known.
VisitCheck checkVisit({
  required bool checkedInToday,
  required double? distanceKm,
  double radiusKm = visitRadiusKm,
}) {
  if (checkedInToday) return VisitCheck.alreadyToday;
  if (distanceKm == null) return VisitCheck.noLocation;
  if (distanceKm > radiusKm) return VisitCheck.tooFar;
  return VisitCheck.ok;
}

/// The message shown for each result that isn't [VisitCheck.ok].
String visitCheckMessage(VisitCheck check) {
  switch (check) {
    case VisitCheck.ok:
      return 'Checked in. Thanks for visiting!';
    case VisitCheck.alreadyToday:
      return 'You already checked in here today.';
    case VisitCheck.noLocation:
      return 'Turn on location so we can check that you are at the place.';
    case VisitCheck.tooFar:
      return 'You are too far from the place. Check in when you are there.';
  }
}

/// The result of "I visited": the check, and the points if it passed.
class VisitResult {
  const VisitResult(this.check, [this.rewards = const [], this.confirmedNewPlace = false]);

  final VisitCheck check;
  final List<MissionReward> rewards;

  /// True when this check-in confirmed a place another user suggested (F-11).
  final bool confirmedNewPlace;
}
