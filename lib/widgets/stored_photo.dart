import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app_models.dart';
import '../services/photo_service.dart';
import '../theme/app_theme.dart';

/// Shows a photo saved with [PhotoService].
/// With no [photoId] (sample data, or no photo yet) it shows [placeholder]
/// and never touches Firebase, so widget tests keep working.
class StoredPhoto extends StatefulWidget {
  const StoredPhoto({
    super.key,
    required this.photoId,
    this.fit = BoxFit.cover,
    this.placeholder,
  });

  final String? photoId;
  final BoxFit fit;
  final Widget? placeholder;

  @override
  State<StoredPhoto> createState() => _StoredPhotoState();
}

class _StoredPhotoState extends State<StoredPhoto> {
  Future<Uint8List?>? _future;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _future ??= _start();
  }

  @override
  void didUpdateWidget(StoredPhoto old) {
    super.didUpdateWidget(old);
    if (old.photoId != widget.photoId) _future = _start();
  }

  Future<Uint8List?>? _start() {
    final id = widget.photoId;
    if (id == null || id.isEmpty) return null;
    return context.read<PhotoService>().load(id);
  }

  Widget get _placeholder =>
      widget.placeholder ??
      Container(
        color: AppColors.cream,
        alignment: Alignment.center,
        child: Icon(Icons.photo_outlined, color: AppColors.muted),
      );

  @override
  Widget build(BuildContext context) {
    final future = _future;
    if (future == null) return _placeholder;
    return FutureBuilder<Uint8List?>(
      future: future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return Container(
            color: AppColors.cream,
            alignment: Alignment.center,
            child: const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }
        final bytes = snap.data;
        final id = widget.photoId;
        if (bytes == null && id != null && context.read<PhotoService>().isInReview(id)) {
          return const PhotoInReview();
        }
        if (snap.hasError || bytes == null) return _placeholder;
        return Image.memory(bytes, fit: widget.fit, gaplessPlayback: true);
      },
    );
  }
}
/// The photo of a timeline year: bundled with the app (built-in
/// collections) or saved by a user in Firestore.
class EntryPhoto extends StatelessWidget {
  const EntryPhoto({super.key, required this.entry, required this.placeholder});

  final TimelineEntry entry;
  final Widget placeholder;

  @override
  Widget build(BuildContext context) {
    final asset = entry.asset;
    if (asset != null) {
      return Image.asset(
        asset,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stack) => placeholder,
      );
    }
    return StoredPhoto(photoId: entry.photoId, placeholder: placeholder);
  }
}

/// Shown instead of someone else's photo that an admin hasn't approved yet.
class PhotoInReview extends StatelessWidget {
  const PhotoInReview({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.cream,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(6),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.hourglass_top, color: AppColors.muted),
            const SizedBox(height: 4),
            Text('Photo in review', style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ],
        ),
      ),
    );
  }
}
