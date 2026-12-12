import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app_models.dart';
import '../models/dashboard_models.dart';
import '../providers/content_provider.dart';
import '../providers/location_provider.dart';
import '../services/directions.dart';
import '../services/location_service.dart';
import '../services/visit_check.dart';
import '../theme/app_theme.dart';
import '../widgets/place_picker.dart';
import '../widgets/reward_dialog.dart';
import '../widgets/story_card.dart';
import 'story_detail_screen.dart';
import 'write_story_screen.dart';
import '../models/admin_models.dart';
import '../widgets/review_widgets.dart';

/// Shop / place page: details, Support (favorite), Check in, Write a Story,
/// and every story about this place.
class PlaceDetailScreen extends StatelessWidget {
  const PlaceDetailScreen({super.key, required this.place});

  final Place place;

  static Future<void> open(BuildContext context, Place place) {
    return Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PlaceDetailScreen(place: place)),
    );
  }

  /// "I visited": checks in only if the phone is at the place (see
  /// [checkVisit]); otherwise says why not.
  Future<void> _checkIn(BuildContext context) async {
    final content = context.read<ContentProvider>();
    final location = context.read<LocationProvider>();
    if (location.status != LocationStatus.granted) {
      // Asks again, and picks up a change the user made in Settings.
      await location.start();
      if (!context.mounted) return;
    }
    final latest = content.placeById(place.id) ?? place;
    final result = await content.visitPlace(latest, userLocation: location.userLocation);
    if (!context.mounted) return;

    if (result.check == VisitCheck.ok) {
      if (result.confirmedNewPlace) {
        showMessage(context, 'Checked in. Thanks for confirming ${place.name} is real!');
      }
      if (result.rewards.isEmpty) {
        if (!result.confirmedNewPlace) {
          showMessage(context, 'Checked in at ${place.name}. Thanks for visiting!');
        }
      } else {
        await showRewards(context, result.rewards);
      }
    } else if (result.check == VisitCheck.noLocation &&
        location.status != LocationStatus.granted) {
      await askToTurnOnLocation(context, location);
    } else {
      showMessage(
        context,
        result.check == VisitCheck.noLocation
            ? 'Still finding your location. Try again in a moment.'
            : visitCheckMessage(result.check),
      );
    }
  }

  Future<void> _toggleSupport(BuildContext context) async {
    final content = context.read<ContentProvider>();
    final rewards = await content.toggleSupport(place.id);
    if (!context.mounted) return;
    if (rewards.isNotEmpty) await showRewards(context, rewards);
  }

  @override
  Widget build(BuildContext context) {
    final content = context.watch<ContentProvider>();
    // The latest copy, so a new confirmation shows at once.
    final place = content.placeById(this.place.id) ?? this.place;
    final supported = content.isSupported(place.id);
    final checkedIn = content.checkedInToday(place.id);
    final stories = content.storiesForPlace(place);

    return Scaffold(
      appBar: AppBar(
        title: Text(place.name, overflow: TextOverflow.ellipsis),
        actions: [
          // A place someone else suggested can be reported.
          if (place.suggestedBy != null && place.suggestedBy != content.uid && !place.pendingReview)
            IconButton(
              tooltip: 'Report place',
              icon: const Icon(Icons.flag_outlined),
              onPressed: () => showReportDialog(
                context,
                kind: ReportKind.place,
                targetId: place.id,
                what: 'place',
                targetOwner: place.suggestedBy,
              ),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Container(
            height: 170,
            decoration: BoxDecoration(
              color: AppColors.cream,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Icon(place.category.icon, size: 64, color: AppColors.terracotta),
          ),
          const SizedBox(height: 16),
          Text(
            place.name,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.ink),
          ),
          const SizedBox(height: 4),
          Text(
            '${place.category.label} · '
            '${liveDistanceKm(place, context.watch<LocationProvider>().userLocation).toStringAsFixed(1)} km away',
            style: TextStyle(color: AppColors.muted),
          ),
          if (place.isNew) ...[
            const SizedBox(height: 12),
            _NewPlaceNote(place: place, yours: place.suggestedBy == content.uid),
          ],
          const SizedBox(height: 12),
          Text(place.blurb, style: TextStyle(height: 1.4, color: AppColors.ink)),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: supported
                    ? FilledButton.icon(
                        onPressed: () => _toggleSupport(context),
                        icon: const Icon(Icons.favorite, size: 18),
                        label: const Text('Supported'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 46),
                          backgroundColor: AppColors.teal,
                        ),
                      )
                    : OutlinedButton.icon(
                        onPressed: () => _toggleSupport(context),
                        icon: const Icon(Icons.favorite_border, size: 18),
                        label: const Text('Support'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 46),
                          foregroundColor: AppColors.teal,
                          side: BorderSide(color: AppColors.teal),
                        ),
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: checkedIn ? null : () => _checkIn(context),
                  icon: Icon(checkedIn ? Icons.check_circle : Icons.where_to_vote_outlined, size: 18),
                  label: Text(checkedIn ? 'Visited today' : 'I visited'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 46),
                    foregroundColor: AppColors.terracotta,
                    side: BorderSide(color: AppColors.terracotta),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => openDirections(context, place),
            icon: const Icon(Icons.directions, size: 18),
            label: const Text('Directions'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 46),
              foregroundColor: AppColors.teal,
              side: BorderSide(color: AppColors.teal),
            ),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: () => WriteStoryScreen.open(context, place: place),
            icon: const Icon(Icons.edit_note),
            label: const Text('Write a Story'),
            style: FilledButton.styleFrom(
              minimumSize: const Size(double.infinity, 48),
              backgroundColor: AppColors.terracotta,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            stories.isEmpty ? 'Stories' : 'Stories (${stories.length})',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.ink),
          ),
          const SizedBox(height: 10),
          if (stories.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text(
                'No stories yet. Be the first to tell what makes this place special.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted),
              ),
            )
          else
            for (final s in stories)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: StoryCard(
                  story: s,
                  onTap: () => StoryDetailScreen.open(context, s, fromPlacePage: true),
                ),
              ),
        ],
      ),
    );
  }
}

/// Says that a user suggested this place and how many visitors confirmed it.
class _NewPlaceNote extends StatelessWidget {
  const _NewPlaceNote({required this.place, required this.yours});

  final Place place;
  final bool yours;

  @override
  Widget build(BuildContext context) {
    final n = place.confirmedBy.length;
    final need = Place.confirmationsNeeded;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.tealTint,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.fiber_new_outlined, color: AppColors.teal),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              place.pendingReview
                  ? 'You suggested this place. An admin checks it before others can see it.'
                  : yours
                  ? 'You suggested this place. Confirmed by $n of $need visitors so far.'
                  : 'A member suggested this place. Confirmed by $n of $need visitors. '
                      'Tap "I visited" when you are there to confirm it.',
              style: TextStyle(fontSize: 13, height: 1.4, color: AppColors.ink),
            ),
          ),
        ],
      ),
    );
  }
}
