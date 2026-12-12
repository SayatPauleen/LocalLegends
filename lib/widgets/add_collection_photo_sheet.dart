import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../models/app_models.dart';
import '../providers/content_provider.dart';
import '../services/photo_service.dart';
import '../theme/app_theme.dart';
import 'reward_dialog.dart';
import 'review_widgets.dart';

/// Value in the collection menu that means "start a new collection".
const _newCollection = '__new__';

/// Opens the "Add a then or now photo" sheet (P11). Pass [collectionId] to
/// start with that collection picked. After saving it shows a message and
/// the "Mission completed" dialog for weekly mission w2.
Future<void> showAddCollectionPhotoSheet(BuildContext context, {String? collectionId}) async {
  if (!canPost(context)) return; // suspended
  final rewards = await showModalBottomSheet<List<MissionReward>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => AddCollectionPhotoSheet(collectionId: collectionId),
  );
  if (rewards == null || !context.mounted) return; // closed without saving
  showMessage(context, 'Photo added. Thanks for keeping local history alive!');
  await showRewards(context, rewards);
}

class AddCollectionPhotoSheet extends StatefulWidget {
  const AddCollectionPhotoSheet({super.key, this.collectionId});

  final String? collectionId;

  @override
  State<AddCollectionPhotoSheet> createState() => _AddCollectionPhotoSheetState();
}

class _AddCollectionPhotoSheetState extends State<AddCollectionPhotoSheet> {
  final _title = TextEditingController();
  final _year = TextEditingController();
  final _caption = TextEditingController();

  Uint8List? _photo;
  late String _collection;
  CollectionKind _kind = CollectionKind.town;
  bool _picking = false;
  bool _saving = false;
  String? _error;

  bool get _isNew => _collection == _newCollection;

  @override
  void initState() {
    super.initState();
    final all = context.read<ContentProvider>().collections;
    final wanted = widget.collectionId;
    if (wanted != null && all.any((c) => c.id == wanted)) {
      _collection = wanted;
    } else {
      _collection = all.isEmpty ? _newCollection : all.first.id;
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _year.dispose();
    _caption.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final bytes = await context.read<PhotoService>().pick(source);
      if (bytes != null && mounted) setState(() => _photo = bytes);
    } on PhotoTooLargeException catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } catch (e) {
      debugPrint('Could not pick a photo: $e');
      if (mounted) {
        setState(() => _error = 'Could not open the camera or gallery. Check the app permissions.');
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  /// Checks the form before anything is saved, so no photo is saved
  /// without its entry. Returns the error message, or null if it's ok.
  String? _check() {
    if (_photo == null) return 'Choose a photo first.';
    if (_isNew && _title.text.trim().isEmpty) return 'Give the new collection a name.';
    final year = int.tryParse(_year.text.trim());
    final thisYear = DateTime.now().year;
    if (year == null || year < ContentProvider.oldestCollectionYear || year > thisYear) {
      return 'Enter the year the photo was taken (${ContentProvider.oldestCollectionYear} to $thisYear).';
    }
    if (_caption.text.trim().isEmpty) return 'Write a short caption about this photo.';
    return null;
  }

  Future<void> _save() async {
    final problem = _check();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    final content = context.read<ContentProvider>();
    final photos = context.read<PhotoService>();
    final uid = content.uid;
    if (uid == null) {
      setState(() => _error = 'Log in first.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    String? photoId;
    try {
      photoId = await photos.save(_photo!, ownerUid: uid, usedFor: 'collection');
      final rewards = await content.addCollectionPhoto(
        collectionId: _isNew ? null : _collection,
        newTitle: _isNew ? _title.text : null,
        newKind: _isNew ? _kind : null,
        year: int.parse(_year.text.trim()),
        caption: _caption.text,
        photoId: photoId,
      );
      if (mounted) Navigator.pop(context, rewards);
    } on PhotoTooLargeException catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } on ArgumentError catch (e) {
      // Refused before the entry was written, so nothing uses the photo.
      if (photoId != null) photos.deleteUnused([photoId]);
      if (mounted) setState(() => _error = '${e.message}');
    } catch (e) {
      debugPrint('Could not save collection photo: $e');
      if (mounted) {
        setState(() => _error = 'Could not save the photo. Check your connection and try again.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = context.watch<ContentProvider>();
    final collections = content.collections;
    final w2Open = content.missions.any((m) => m.id == 'w2' && !m.isComplete);
    final busy = _saving || _picking;

    return Padding(
      // Moves the sheet up above the keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Add a then or now photo',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.ink),
            ),
            const SizedBox(height: 4),
            Text(
              w2Open
                  ? 'Show how this place looked in a certain year. Saving completes the weekly mission (+100 pts).'
                  : 'Show how this place looked in a certain year.',
              style: TextStyle(color: AppColors.muted, height: 1.4),
            ),
            const SizedBox(height: 16),

            // Photo preview
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Container(
                height: 190,
                color: AppColors.cream,
                child: _picking
                    ? const Center(child: CircularProgressIndicator())
                    : _photo == null
                        ? Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.add_photo_alternate_outlined,
                                  size: 40, color: AppColors.terracotta),
                              SizedBox(height: 6),
                              Text('No photo yet', style: TextStyle(color: AppColors.muted)),
                            ],
                          )
                        : Image.memory(_photo!, fit: BoxFit.cover),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : () => _pick(ImageSource.camera),
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: const Text('Camera'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : () => _pick(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(_photo == null ? 'Gallery' : 'Change'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Which collection
            DropdownMenu<String>(
              initialSelection: _collection,
              label: const Text('Collection'),
              expandedInsets: EdgeInsets.zero,
              enabled: !busy,
              onSelected: (v) {
                if (v != null) setState(() => _collection = v);
              },
              dropdownMenuEntries: [
                for (final c in collections)
                  DropdownMenuEntry(value: c.id, label: c.title),
                const DropdownMenuEntry(
                  value: _newCollection,
                  label: 'Start a new collection',
                  leadingIcon: Icon(Icons.add),
                ),
              ],
            ),
            if (_isNew) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _title,
                enabled: !busy,
                maxLength: ContentProvider.maxCollectionTitleLength,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Name of the new collection',
                  hintText: 'e.g. Calicanto Bridge',
                ),
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final k in CollectionKind.values)
                    ChoiceChip(
                      label: Text(k.label),
                      selected: _kind == k,
                      onSelected: busy ? null : (_) => setState(() => _kind = k),
                      selectedColor: AppColors.terracotta,
                      showCheckmark: false,
                      labelStyle: TextStyle(
                        color: _kind == k ? Colors.white : AppColors.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),

            // Year and caption
            TextField(
              controller: _year,
              enabled: !busy,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(4),
              ],
              decoration: const InputDecoration(
                labelText: 'Year the photo was taken',
                hintText: 'e.g. 1998',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _caption,
              enabled: !busy,
              maxLines: 3,
              maxLength: ContentProvider.maxCaptionLength,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Caption',
                hintText: 'What does this photo show?',
              ),
            ),

            if (_error != null) ...[
              const SizedBox(height: 4),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 12),
            FilledButton(
              onPressed: busy ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.terracotta,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Save photo'),
            ),
          ],
        ),
      ),
    );
  }
}