import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app_models.dart';
import '../providers/content_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/add_collection_photo_sheet.dart';
import '../widgets/stored_photo.dart';
import '../widgets/offline_banner.dart';
import 'collection_detail_screen.dart';

/// Collections tab: Neighborhood Transformation timelines showing how a
/// business, town or city changed over the years.
class CollectionsScreen extends StatefulWidget {
  const CollectionsScreen({super.key});

  @override
  State<CollectionsScreen> createState() => _CollectionsScreenState();
}

class _CollectionsScreenState extends State<CollectionsScreen> {
  CollectionKind? _filter; // null means "All"

  @override
  Widget build(BuildContext context) {
    final all = context.watch<ContentProvider>().collections;
    final items = _filter == null ? all : all.where((c) => c.kind == _filter).toList();

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Collections',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.ink),
                ),
              ),
              IconButton.filled(
                tooltip: 'Add a photo or start a collection',
                style: IconButton.styleFrom(backgroundColor: AppColors.terracotta),
                onPressed: () => showAddCollectionPhotoSheet(context),
                icon: const Icon(Icons.add, color: Colors.white),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'How our businesses, towns and cities changed over time, told in photos by the community.',
            style: TextStyle(color: AppColors.muted, height: 1.4),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              _chip(null, 'All'),
              for (final k in CollectionKind.values) _chip(k, k.label),
            ],
          ),
          const OfflineBanner(padding: EdgeInsets.only(top: 12)),
          const SizedBox(height: 16),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Column(
                children: [
                  Text(
                    _filter == null
                        ? 'No collections yet. Add the first then-and-now photo of a place you know.'
                        : 'No ${_filter!.label.toLowerCase()} collections yet. Start one with a photo.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted, height: 1.4),
                  ),
                  TextButton(
                    onPressed: () => showAddCollectionPhotoSheet(context),
                    child: const Text('Add a photo'),
                  ),
                ],
              ),
            ),
          for (final c in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: _CollectionCard(key: ValueKey(c.id), collection: c),
            ),
        ],
      ),
    );
  }

  Widget _chip(CollectionKind? kind, String label) {
    final selected = _filter == kind;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _filter = kind),
      selectedColor: AppColors.terracotta,
      labelStyle: TextStyle(
        color: selected ? Colors.white : AppColors.ink,
        fontWeight: FontWeight.w600,
      ),
      showCheckmark: false,
      backgroundColor: AppColors.surface,
      side: BorderSide(color: selected ? AppColors.terracotta : AppColors.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    );
  }
}

class _CollectionCard extends StatefulWidget {
  const _CollectionCard({super.key, required this.collection});

  final TransformationCollection collection;

  @override
  State<_CollectionCard> createState() => _CollectionCardState();
}

class _CollectionCardState extends State<_CollectionCard> {
  late int _era = widget.collection.timeline.length - 1;

  @override
  Widget build(BuildContext context) {
    final c = widget.collection;
    // The list can change (samples -> Firestore), so keep _era in range.
    if (_era >= c.timeline.length) _era = c.timeline.length - 1;
    final then = c.timeline.first;
    final now = c.timeline[_era];

    // Tapping the card (outside the slider and button) opens its page.
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => CollectionDetailScreen.open(context, c.id),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _PhotoBox(label: 'Then', year: then.year, photoId: then.photoId),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _PhotoBox(
                      label: 'Era',
                      year: now.year,
                      photoId: now.photoId,
                      highlight: true,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      c.title,
                      style: TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 15, color: AppColors.ink),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.cream,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(c.kind.label,
                        style: TextStyle(fontSize: 12, color: AppColors.terracotta)),
                  ),
                ],
              ),
              Text(
                '${c.timeline.length} eras · ${c.fromYear}–${c.toYear}',
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              // A slider needs at least 2 years (a new collection may have 1).
              if (c.timeline.length > 1)
                Slider(
                  value: _era.toDouble(),
                  min: 0,
                  max: (c.timeline.length - 1).toDouble(),
                  divisions: c.timeline.length - 1,
                  label: '${now.year}',
                  activeColor: AppColors.terracotta,
                  inactiveColor: AppColors.border,
                  onChanged: (v) => setState(() => _era = v.round()),
                ),
              Text(
                '${now.year}: ${now.caption}',
                style: TextStyle(height: 1.4, color: AppColors.ink),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => showAddCollectionPhotoSheet(context, collectionId: c.id),
                  icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                  label: const Text('Add a photo'),
                  style: TextButton.styleFrom(foregroundColor: AppColors.terracotta),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A then/now photo. Looks like the old grey box until the entry has a photo.
class _PhotoBox extends StatelessWidget {
  const _PhotoBox({
    required this.label,
    required this.year,
    this.photoId,
    this.highlight = false,
  });

  final String label;
  final int year;
  final String? photoId;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final emptyBox = Container(
      color: highlight ? AppColors.tealTint : AppColors.cream,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.photo_outlined, color: highlight ? AppColors.teal : AppColors.terracotta),
          const SizedBox(height: 4),
          Text('$label · $year', style: TextStyle(fontSize: 12, color: AppColors.muted)),
        ],
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: 110,
        child: photoId == null
            // No photo yet: same look as before.
            ? emptyBox
            // Photo: show it with the label on top.
            : Stack(
                fit: StackFit.expand,
                children: [
                  StoredPhoto(photoId: photoId, placeholder: emptyBox),
                  Positioned(
                    left: 6,
                    bottom: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '$label · $year',
                        style: const TextStyle(fontSize: 11, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}