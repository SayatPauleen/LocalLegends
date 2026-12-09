import 'package:flutter/material.dart';

import '../models/app_models.dart';
import '../theme/app_theme.dart';
import 'reward_dialog.dart';

const badgeIcons = <String, IconData>{
  'story': Icons.auto_stories_outlined,
  'food': Icons.ramen_dining_outlined,
  'support': Icons.volunteer_activism_outlined,
  'mystery': Icons.explore_outlined,
  'history': Icons.history_edu_outlined,
  'legend': Icons.workspace_premium_outlined,
};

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
          style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink),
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
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: on ? AppColors.cream : const Color(0xFFF1EDE7),
            child: Icon(
              on ? (badgeIcons[badge.icon] ?? Icons.star_outline) : Icons.lock_outline,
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
