import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/activity_store.dart';
import '../models/admin_models.dart';
import '../providers/content_provider.dart';
import '../theme/app_theme.dart';

/// "In review": on your own posts until an admin approves them. Nobody
/// else sees them meanwhile.
class InReviewChip extends StatelessWidget {
  const InReviewChip({super.key});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Only you can see this until an admin approves it',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: AppColors.tealTint, borderRadius: BorderRadius.circular(10)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.hourglass_top, size: 12, color: AppColors.teal),
            const SizedBox(width: 3),
            Text('In review',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.teal)),
          ],
        ),
      ),
    );
  }
}

/// True if the user may post. A suspended user gets a message instead.
bool canPost(BuildContext context) {
  if (!context.read<ContentProvider>().isSuspended) return true;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(const SnackBar(content: Text(ContentProvider.suspendedMessage)));
  return false;
}

/// Asks why, then reports a story, collection photo or suggested place to
/// the admins.
Future<void> showReportDialog(
  BuildContext context, {
  required ReportKind kind,
  required String targetId,
  required String what,
  String? collectionId,
  String? targetOwner,
}) async {
  final content = context.read<ContentProvider>();
  final messenger = ScaffoldMessenger.of(context);
  final note = TextEditingController();
  ReportReason? reason;
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text('Report this $what?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('An admin will look at it. The person who posted it won\'t know who reported it.'),
              const SizedBox(height: 8),
              RadioGroup<ReportReason>(
                groupValue: reason,
                onChanged: (r) => setState(() => reason = r),
                child: Column(
                  children: [
                    for (final r in ReportReason.values)
                      RadioListTile<ReportReason>(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        value: r,
                        title: Text(r.label),
                      ),
                  ],
                ),
              ),
              TextField(
                controller: note,
                maxLength: 300,
                maxLines: 2,
                minLines: 1,
                decoration: const InputDecoration(labelText: 'More details (optional)'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: reason == null ? null : () => Navigator.pop(context, true),
            child: const Text('Report'),
          ),
        ],
      ),
    ),
  );
  if (ok != true || reason == null) return;
  String message;
  try {
    await content.report(
      kind: kind,
      targetId: targetId,
      reason: reason!,
      note: note.text.trim(),
      collectionId: collectionId,
      targetOwner: targetOwner,
    );
    message = 'Thanks. An admin will look at it.';
  } on AlreadyReportedException {
    message = 'You already reported this. An admin will look at it.';
  } catch (e) {
    debugPrint('Report failed: $e');
    message = 'Could not send the report. Check your connection.';
  }
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
