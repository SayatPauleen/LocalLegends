import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/dashboard_models.dart';
import '../providers/content_provider.dart';
import '../providers/location_provider.dart';
import '../services/location_service.dart';
import '../theme/app_theme.dart';
import 'stored_photo.dart';
import 'review_widgets.dart';

/// One story in the feed. Shows the story text, the live distance to its
/// place, and "You support this" when you do,
/// never a star rating.
class StoryCard extends StatelessWidget {
  const StoryCard({super.key, required this.story, this.onTap});

  final Story story;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = context.watch<ContentProvider>();
    final place = content.placeForStory(story);
    // Live distance when GPS is known (plan D2); the place may be gone.
    final user = context.watch<LocationProvider?>()?.userLocation;
    final km = place == null ? story.distanceKm : liveDistanceKm(place, user);
    final supported = place != null && content.isSupported(place.id);
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.cream,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(story.category.icon, color: AppColors.terracotta),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          story.placeName,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${story.category.label} · ${km.toStringAsFixed(1)} km away',
                          style: TextStyle(fontSize: 12, color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (story.photoIds.isNotEmpty) ...[
                const SizedBox(height: 10),
                // The first photo; the story page shows all of them.
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    height: 150,
                    width: double.infinity,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        StoredPhoto(photoId: story.photoIds.first),
                        if (story.photoIds.length > 1)
                          Positioned(
                            right: 8,
                            bottom: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.black54,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '+${story.photoIds.length - 1}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Text(
                story.excerpt,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(height: 1.4, color: AppColors.ink),
              ),
              if (story.tags.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  story.tags.map((t) => '#$t').join('  '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.teal),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Text(
                    '${story.authorName} · ${story.postedAgo}',
                    style: TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                  // Written at the place (Privacy > Attach location).
                  if (story.onSite) ...[
                    const SizedBox(width: 4),
                    Tooltip(
                      message: 'Written at the place',
                      child: Icon(Icons.verified, size: 14, color: AppColors.teal),
                    ),
                  ],
                  const Spacer(),
                  if (story.pendingReview) ...[
                    const InReviewChip(),
                    if (supported) const SizedBox(width: 8),
                  ],
                  // Supports are private, so there is no total to show
                  // (it was always 0); just whether you support the place.
                  if (supported) ...[
                    Icon(Icons.volunteer_activism, size: 16, color: AppColors.teal),
                    const SizedBox(width: 4),
                    Text(
                      'You support this',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.teal,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
