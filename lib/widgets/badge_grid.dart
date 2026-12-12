import 'package:flutter/material.dart';

import '../models/app_models.dart';
import '../theme/app_theme.dart';
import 'reward_dialog.dart';

/// The icons a badge can have, with the name the admin sees when picking
/// one. "Miscellaneous" is for a badge none of the others fit.
const badgeIconChoices = <String, (IconData, String)>{
  'story': (Icons.auto_stories_outlined, 'Storyteller (book)'),
  'food': (Icons.ramen_dining_outlined, 'Street food (bowl)'),
  'coffee': (Icons.local_cafe_outlined, 'Café (cup)'),
  'bakery': (Icons.bakery_dining_outlined, 'Bakery (bread)'),
  'shop': (Icons.storefront_outlined, 'Small business (shop)'),
  'support': (Icons.volunteer_activism_outlined, 'Supporter (heart in hand)'),
  'mystery': (Icons.explore_outlined, 'Explorer (compass)'),
  'history': (Icons.history_edu_outlined, 'Historian (scroll)'),
  'church': (Icons.church_outlined, 'Heritage (church)'),
  'museum': (Icons.museum_outlined, 'Culture (museum)'),
  'camera': (Icons.photo_camera_outlined, 'Photographer (camera)'),
  'map': (Icons.map_outlined, 'Traveler (map)'),
  'walk': (Icons.directions_walk, 'Wanderer (walking)'),
  'pin': (Icons.place_outlined, 'Check-ins (pin)'),
  'people': (Icons.groups_outlined, 'Community (people)'),
  'festival': (Icons.celebration_outlined, 'Festival (confetti)'),
  'star': (Icons.star_outline, 'Star'),
  'trophy': (Icons.emoji_events_outlined, 'Champion (trophy)'),
  'legend': (Icons.workspace_premium_outlined, 'Legend (medal)'),
  'misc': (Icons.category_outlined, 'Miscellaneous'),
};

/// Icon for a badge's [key]; unknown keys get the Miscellaneous one.
IconData badgeIconFor(String key) => (badgeIconChoices[key] ?? badgeIconChoices['misc']!).$1;

/// "Badges · X of 6" and a 3-column grid, used on Missions and Profile.
/// Badges not earned yet show a lock. Tapping a badge says how to earn it.
class BadgeSection extends StatelessWidget {
  const BadgeSection({super.key, required this.badges});

  final List<MissionBadge> badges;

  @override
  Widget build(BuildContext context) {
    final unlocked = badges.where((b) => b.unlocked).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Badges · $unlocked of ${badges.length}',
          style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink),
        ),
        const SizedBox(height: 10),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1,
          children: [
            for (final b in badges)
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => showMessage(
                  context,
                  b.unlocked ? '${b.name}: unlocked! (${b.howTo})' : '${b.name}: ${b.howTo}',
                ),
                child: _BadgeTile(badge: b),
              ),
          ],
        ),
      ],
    );
  }
}

class _BadgeTile extends StatelessWidget {
  const _BadgeTile({required this.badge});

  final MissionBadge badge;

  @override
  Widget build(BuildContext context) {
    final on = badge.unlocked;
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: on ? AppColors.cream : AppColors.locked,
            child: Icon(
              on ? badgeIconFor(badge.icon) : Icons.lock_outline,
              color: on ? AppColors.terracotta : AppColors.muted,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            badge.name,
            textAlign: TextAlign.center,
            maxLines: 2,
            style: TextStyle(fontSize: 11, color: on ? AppColors.ink : AppColors.muted),
          ),
        ],
      ),
    );
  }
}
