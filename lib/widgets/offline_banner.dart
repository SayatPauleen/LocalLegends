import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/content_provider.dart';
import '../theme/app_theme.dart';

/// "Offline: showing saved data." (plan C4). Shows only while the phone
/// can't reach Firestore; it goes away by itself when the connection is
/// back. Used on Home, Explore and Collections.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key, this.padding = EdgeInsets.zero});

  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final offline = context.select<ContentProvider, bool>((c) => c.isOffline);
    if (!offline) return const SizedBox.shrink();
    return Padding(
      padding: padding,
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Icon(Icons.wifi_off_rounded, size: 18, color: AppColors.muted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Offline: showing saved data. Some changes will wait until you are back online.',
                  style: TextStyle(fontSize: 12, color: AppColors.ink, height: 1.3),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
