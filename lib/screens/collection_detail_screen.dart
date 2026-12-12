import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app_models.dart';
import '../models/dashboard_models.dart';
import '../providers/content_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/add_collection_photo_sheet.dart';
import '../widgets/stored_photo.dart';
import 'place_detail_screen.dart';
import '../models/admin_models.dart';
import '../widgets/review_widgets.dart';

/// One Neighborhood Transformation collection (M16): every year with its
/// photo and caption, oldest first, and "Add a photo". Opened by tapping a
/// card on the Collections tab.
///
/// Looks the collection up by id each time, so a photo added here shows
/// right away, and a collection that no longer exists shows
/// "Collection not found." instead of an error.
class CollectionDetailScreen extends StatelessWidget {
  const CollectionDetailScreen({super.key, required this.collectionId});

  final String collectionId;

  static Future<void> open(BuildContext context, String collectionId) => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => CollectionDetailScreen(collectionId: collectionId)));

  @override
  Widget build(BuildContext context) {
    final content = context.watch<ContentProvider>();
    final c = content.collectionById(collectionId);
    if (c == null) return const _NotFound();
    final place = c.placeId == null ? null : content.placeById(c.placeId);

    return Scaffold(
      appBar: AppBar(title: const Text('Collection')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          if (canPost(context)) showAddCollectionPhotoSheet(context, collectionId: c.id);
        },
        backgroundColor: AppColors.terracotta,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_a_photo_outlined),
        label: const Text('Add a photo'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 96),
        children: [
          Text(
            c.title,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.ink),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  c.kind.label,
                  style: TextStyle(fontSize: 12, color: AppColors.terracotta),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  c.timeline.length == 1
                      ? '1 era · ${c.rangeText}'
                      : '${c.timeline.length} eras · ${c.rangeText}',
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ),
            ],
          ),
          if (place != null) ...[
            const SizedBox(height: 10),
            Material(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              child: ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: AppColors.border),
                ),
                leading: Icon(place.category.icon, color: AppColors.terracotta),
                title: Text(place.name, style: TextStyle(color: AppColors.ink)),
                subtitle: const Text('View place'),
                trailing: Icon(Icons.chevron_right, color: AppColors.muted),
                onTap: () => PlaceDetailScreen.open(context, place),
              ),
            ),
          ],
          const SizedBox(height: 20),
          for (var i = 0; i < c.timeline.length; i++)
            _EraTile(
              entry: c.timeline[i],
              isLast: i == c.timeline.length - 1,
              collectionId: c.id,
              myUid: content.uid,
            ),
        ],
      ),
    );
  }
}

/// One year on the timeline: a dot and line on the left, the photo and
/// caption on the right.
class _EraTile extends StatelessWidget {
  const _EraTile({
    required this.entry,
    required this.isLast,
    required this.collectionId,
    this.myUid,
  });

  final TimelineEntry entry;
  final bool isLast;
  final String collectionId;
  final String? myUid;

  @override
  Widget build(BuildContext context) {
    final noPhoto = Container(
      color: AppColors.cream,
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.photo_outlined, color: AppColors.muted),
          const SizedBox(height: 4),
          Text('No photo yet', style: TextStyle(fontSize: 12, color: AppColors.muted)),
        ],
      ),
    );

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 24,
            child: Column(
              children: [
                const SizedBox(height: 4),
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(color: AppColors.teal, shape: BoxShape.circle),
                ),
                if (!isLast) Expanded(child: Container(width: 2, color: AppColors.border)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        entry.yearText,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                          color: AppColors.ink,
                        ),
                      ),
                      if (entry.pendingReview) ...[
                        const SizedBox(width: 8),
                        const InReviewChip(),
                      ],
                      const Spacer(),
                      // A photo a user added, published, by someone else.
                      if (entry.uploadedBy != null &&
                          entry.uploadedBy != myUid &&
                          entry.id != null &&
                          !entry.pendingReview)
                        IconButton(
                          tooltip: 'Report photo',
                          visualDensity: VisualDensity.compact,
                          icon: Icon(Icons.flag_outlined, size: 18, color: AppColors.muted),
                          onPressed: () => showReportDialog(
                            context,
                            kind: ReportKind.entry,
                            targetId: entry.id!,
                            collectionId: collectionId,
                            what: 'photo',
                            targetOwner: entry.uploadedBy,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox(
                      height: 200,
                      width: double.infinity,
                      child: entry.hasPhoto
                          ? EntryPhoto(entry: entry, placeholder: noPhoto)
                          : noPhoto,
                    ),
                  ),
                  if (entry.credit != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Photo: ${entry.credit}',
                      style: TextStyle(fontSize: 11, color: AppColors.muted),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(entry.caption, style: TextStyle(height: 1.4, color: AppColors.ink)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NotFound extends StatelessWidget {
  const _NotFound();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Collection')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.photo_library_outlined, size: 48, color: AppColors.muted),
              const SizedBox(height: 12),
              Text(
                'Collection not found.',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: AppColors.ink),
              ),
              const SizedBox(height: 4),
              Text('It may have been removed.', style: TextStyle(color: AppColors.muted)),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Back to Collections'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
