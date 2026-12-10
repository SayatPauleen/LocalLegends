import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app_models.dart';
import '../models/dashboard_models.dart';
import '../providers/content_provider.dart';
import '../theme/app_theme.dart';
import 'place_detail_screen.dart';

const _monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// "December 2026".
String monthLabel(DateTime month) => '${_monthNames[month.month - 1]} ${month.year}';

/// Support tracker (M13): how many places you support, and how many you
/// started supporting each month. Opened from Profile.
class SupportTrackerScreen extends StatelessWidget {
  const SupportTrackerScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const SupportTrackerScreen()),
      );

  @override
  Widget build(BuildContext context) {
    final content = context.watch<ContentProvider>();
    final months = content.supportByMonth;
    final total = content.supportedCount;
    final most = months.fold<int>(0, (m, s) => s.places.length > m ? s.places.length : m);

    return Scaffold(
      appBar: AppBar(title: const Text('Support tracker')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppColors.teal,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                const Icon(Icons.volunteer_activism, color: Colors.white, size: 36),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$total',
                        style: const TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        total == 1 ? 'local place you support' : 'local places you support',
                        style: const TextStyle(color: Colors.white),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          if (months.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text(
                'You haven\'t supported any place yet. Tap Support on a place you love '
                'and it shows up here.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, height: 1.4),
              ),
            )
          else ...[
            const Text(
              'BY MONTH',
              style: TextStyle(fontSize: 12, letterSpacing: 0.8, color: AppColors.muted),
            ),
            const SizedBox(height: 8),
            for (final m in months) _MonthSection(month: m, most: most),
          ],
        ],
      ),
    );
  }
}

class _MonthSection extends StatelessWidget {
  const _MonthSection({required this.month, required this.most});

  final SupportMonth month;
  final int most;

  @override
  Widget build(BuildContext context) {
    final count = month.places.length;
    final label = month.month == null ? 'Earlier' : monthLabel(month.month!);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(label,
                    style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink)),
              ),
              Text(
                count == 1 ? '1 place' : '$count places',
                style: const TextStyle(color: AppColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: most == 0 ? 0 : count / most,
              minHeight: 8,
              backgroundColor: AppColors.cream,
              color: AppColors.teal,
            ),
          ),
          const SizedBox(height: 4),
          for (final p in month.places)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(p.category.icon, color: AppColors.terracotta),
              title: Text(p.name, style: const TextStyle(color: AppColors.ink)),
              subtitle: Text(p.category.label),
              trailing: const Icon(Icons.chevron_right, color: AppColors.muted),
              onTap: () => PlaceDetailScreen.open(context, p),
            ),
        ],
      ),
    );
  }
}
