import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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
        child: const Icon(Icons.photo_outlined, color: AppColors.muted),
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
        if (snap.hasError || bytes == null) return _placeholder;
        return Image.memory(bytes, fit: widget.fit, gaplessPlayback: true);
      },
    );
  }
}