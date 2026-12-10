import 'package:flutter/material.dart';

import 'stored_photo.dart';

/// A story's photos (plan B4) in a row that scrolls sideways.
/// Shows nothing when the story has no photos.
class StoryPhotos extends StatelessWidget {
  const StoryPhotos({super.key, required this.photoIds, this.height = 180});

  final List<String> photoIds;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (photoIds.isEmpty) return const SizedBox.shrink();
    if (photoIds.length == 1) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: StoredPhoto(photoId: photoIds.first),
        ),
      );
    }
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: photoIds.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) => ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            width: height * 1.2,
            child: StoredPhoto(photoId: photoIds[i]),
          ),
        ),
      ),
    );
  }
}
