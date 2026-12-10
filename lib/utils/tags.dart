/// Story tags (plan D3), e.g. #budget or #familyowned.
///
/// Saved without "#", in lowercase, letters and numbers only, so
/// "#Family Owned" and "familyowned" are the same tag.
library;

const maxStoryTags = 5;
const minTagLength = 2;
const maxTagLength = 20;

/// Offered as chips in Write a Story; people can also type their own.
const suggestedTags = [
  'budget',
  'familyowned',
  'musttry',
  'heritage',
  'oldschool',
  'cozy',
  'latenight',
  'kidfriendly',
];

/// The saved form of [raw], or null if it isn't a usable tag.
String? normalizeTag(String raw) {
  final t = raw.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  if (t.length < minTagLength || t.length > maxTagLength) return null;
  return t;
}

/// Normalizes [raw], drops bad and repeated tags, and keeps at most
/// [maxStoryTags].
List<String> cleanTags(Iterable<String> raw) {
  final out = <String>[];
  for (final r in raw) {
    final t = normalizeTag(r);
    if (t != null && !out.contains(t)) out.add(t);
    if (out.length == maxStoryTags) break;
  }
  return out;
}
