import 'package:flutter/material.dart';

import '../models/app_models.dart';
import '../models/dashboard_models.dart';
import '../theme/app_theme.dart';
import 'story_detail_screen.dart';

/// "Story posted" (plan D3): shown after posting, with the points earned
/// and buttons to see the story or go back.
class StoryPostedScreen extends StatelessWidget {
  const StoryPostedScreen({super.key, required this.story, this.rewards = const []});

  final Story story;
  final List<MissionReward> rewards;

  static Future<void> open(
    BuildContext context, {
    required Story story,
    List<MissionReward> rewards = const [],
  }) =>
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => StoryPostedScreen(story: story, rewards: rewards)),
      );

  @override
  Widget build(BuildContext context) {
    final total = rewards.fold<int>(0, (sum, r) => sum + r.points);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
          child: Column(
            children: [
              const Spacer(),
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(color: AppColors.tealTint, shape: BoxShape.circle),
                child: Icon(Icons.check_rounded, size: 52, color: AppColors.teal),
              ),
              const SizedBox(height: 20),
              Text(
                'Story posted!',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.ink),
              ),
              const SizedBox(height: 8),
              Text(
                'Thanks for sharing ${story.placeName}. Your story helps others find it.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, height: 1.4),
              ),
              if (story.tags.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  story.tags.map((t) => '#$t').join('  '),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.teal, fontWeight: FontWeight.w600),
                ),
              ],
              if (rewards.isNotEmpty) ...[
                const SizedBox(height: 24),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    children: [
                      Text(
                        '+$total pts',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: AppColors.terracotta,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final r in rewards)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Row(
                            children: [
                              Icon(Icons.check_circle, size: 18, color: AppColors.teal),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(r.title, style: TextStyle(color: AppColors.ink)),
                              ),
                              Text('+${r.points}',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w700, color: AppColors.ink)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
              const Spacer(),
              FilledButton(
                onPressed: () => Navigator.of(context).pushReplacement(
                  MaterialPageRoute(builder: (_) => StoryDetailScreen(story: story)),
                ),
                child: const Text('See my story'),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Done'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
