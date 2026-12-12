import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../models/app_models.dart';
import '../models/dashboard_models.dart';
import '../providers/content_provider.dart';
import '../providers/location_provider.dart';
import '../providers/settings_provider.dart';
import '../services/location_service.dart';
import '../services/photo_service.dart';
import '../theme/app_theme.dart';
import '../widgets/reward_dialog.dart';
import '../widgets/stored_photo.dart';
import 'story_posted_screen.dart';
import '../utils/tags.dart';
import '../widgets/review_widgets.dart';

/// What the editor returns to the screen that opened it.
enum _StoryOutcome { posted, savedDraft, photoFailedDraft, discarded }

class _EditorResult {
  const _EditorResult(this.outcome, [this.rewards = const [], this.story]);
  final _StoryOutcome outcome;
  final List<MissionReward> rewards;

  /// The posted story (outcome posted).
  final Story? story;
}

/// Write a Story: place, story, "Who did you meet?", "What makes it special?",
/// with Post, Save Draft and Discard (with a confirmation).
class WriteStoryScreen extends StatefulWidget {
  const WriteStoryScreen({super.key, this.place, this.draft});

  final Place? place;
  final StoryDraft? draft;

  /// Opens the editor and, after posting, shows the points earned on the
  /// screen that opened it.
  static Future<void> open(BuildContext context, {Place? place, StoryDraft? draft}) async {
    if (!canPost(context)) return; // suspended
    final result = await Navigator.of(context).push<_EditorResult>(
      MaterialPageRoute(builder: (_) => WriteStoryScreen(place: place, draft: draft)),
    );
    if (result == null || !context.mounted) return;
    switch (result.outcome) {
      case _StoryOutcome.posted:
        final story = result.story;
        if (story == null) {
          showMessage(context, 'Story posted. Thanks for sharing!');
          await showRewards(context, result.rewards);
        } else {
          await StoryPostedScreen.open(context, story: story, rewards: result.rewards);
        }
      case _StoryOutcome.savedDraft:
        showMessage(context, 'Draft saved. Find it in Profile > Drafts.');
      case _StoryOutcome.photoFailedDraft:
        showMessage(context, 'Photo upload failed. Saved as draft.');
      case _StoryOutcome.discarded:
        showMessage(context, 'Story discarded.');
    }
  }

  @override
  State<WriteStoryScreen> createState() => _WriteStoryScreenState();
}

class _WriteStoryScreenState extends State<WriteStoryScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _story;
  late final TextEditingController _met;
  late final TextEditingController _special;
  Place? _place;
  String? _draftId;
  bool _busy = false;
  bool _placeMissing = false;

  /// Photos already saved in photos/{id} (from the draft, or saved while
  /// posting), and photos picked but not saved yet.
  final List<String> _savedPhotoIds = [];

  /// Saved photos the user removed. Deleted once the story or draft is
  /// saved without them (the old draft may still point to them until then).
  final List<String> _removedPhotoIds = [];
  final List<Uint8List> _newPhotos = [];
  bool _picking = false;

  /// Tags for the story (plan D3), saved without "#".
  final List<String> _tags = [];
  final _newTag = TextEditingController();

  int get _photoCount => _savedPhotoIds.length + _newPhotos.length;

  /// Deletes photos nothing points to anymore, so they don't use up the
  /// free plan's storage. Doesn't wait: the editor is closing.
  void _deleteUnused(Iterable<String> ids) {
    final list = [...ids];
    if (list.isEmpty) return;
    context.read<PhotoService>().deleteUnused(list);
  }

  @override
  void initState() {
    super.initState();
    final d = widget.draft;
    _draftId = d?.id;
    _savedPhotoIds.addAll(d?.photoIds ?? const []);
    _tags.addAll(d?.tags ?? const []);
    _story = TextEditingController(text: d?.text ?? '');
    _met = TextEditingController(text: d?.whoTheyMet ?? '');
    _special = TextEditingController(text: d?.whatMakesItSpecial ?? '');
    final content = context.read<ContentProvider>();
    _place = widget.place ?? content.placeById(d?.placeId);
    if (_place == null && d != null) {
      for (final p in content.places) {
        if (p.name == d.placeName) _place = p;
      }
    }
  }

  @override
  void dispose() {
    _story.dispose();
    _met.dispose();
    _special.dispose();
    _newTag.dispose();
    super.dispose();
  }

  void _toggleTag(String tag) {
    setState(() {
      if (!_tags.remove(tag) && _tags.length < maxStoryTags) _tags.add(tag);
    });
  }

  /// Adds the tag typed in "Add your own tag".
  void _addTypedTag() {
    final tag = normalizeTag(_newTag.text);
    if (tag == null) {
      showMessage(context, 'A tag needs $minTagLength to $maxTagLength letters or numbers.');
      return;
    }
    if (_tags.length >= maxStoryTags && !_tags.contains(tag)) {
      showMessage(context, 'A story can have up to $maxStoryTags tags.');
      return;
    }
    setState(() {
      if (!_tags.contains(tag)) _tags.add(tag);
      _newTag.clear();
    });
  }

  bool get _hasText =>
      _story.text.trim().isNotEmpty ||
      _met.text.trim().isNotEmpty ||
      _special.text.trim().isNotEmpty ||
      _photoCount > 0;

  /// Camera or gallery, then Pauleen's PhotoService shrinks the photo.
  Future<void> _addPhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    setState(() => _picking = true);
    try {
      final bytes = await context.read<PhotoService>().pick(source);
      if (bytes != null && mounted) setState(() => _newPhotos.add(bytes));
    } on PhotoTooLargeException catch (e) {
      if (mounted) showMessage(context, e.toString());
    } catch (e) {
      debugPrint('Could not pick a photo: $e');
      if (mounted) {
        showMessage(context, 'Could not open the camera or gallery. Check the app permissions.');
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  /// Saves the picked photos. Returns false if any of them failed; the ones
  /// that worked are kept in [_savedPhotoIds] either way.
  Future<bool> _saveNewPhotos() async {
    if (_newPhotos.isEmpty) return true;
    final uid = context.read<ContentProvider>().uid;
    if (uid == null) return false;
    final photos = context.read<PhotoService>();
    var allSaved = true;
    for (final bytes in [..._newPhotos]) {
      try {
        final id = await photos.save(bytes, ownerUid: uid, usedFor: 'story');
        _savedPhotoIds.add(id);
        _newPhotos.remove(bytes);
      } catch (e) {
        debugPrint('Could not save a story photo: $e');
        allSaved = false;
      }
    }
    return allSaved;
  }

  /// Keeps the story as a draft when a photo could not be saved.
  Future<void> _keepAsDraft(Place place) async {
    try {
      await context.read<ContentProvider>().saveDraft(
            draftId: _draftId,
            place: place,
            text: _story.text,
            whoTheyMet: _met.text,
            whatMakesItSpecial: _special.text,
            photoIds: _savedPhotoIds,
            tags: _tags,
          );
      if (!mounted) return;
      _deleteUnused(_removedPhotoIds);
      Navigator.of(context).pop(const _EditorResult(_StoryOutcome.photoFailedDraft));
    } catch (e) {
      debugPrint('Could not save draft: $e');
      if (mounted) {
        setState(() => _busy = false);
        showMessage(context, 'Could not save your story. Check your connection and try again.');
      }
    }
  }

  Future<void> _pickPlace() async {
    // Nearest first, with the live distance from GPS when it's known.
    final user = context.read<LocationProvider>().userLocation;
    double km(Place p) => liveDistanceKm(p, user);
    final places = [...context.read<ContentProvider>().places]
      ..sort((a, b) => km(a).compareTo(km(b)));
    final picked = await showModalBottomSheet<Place>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('Which place is your story about?',
                  style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink)),
            ),
            for (final p in places)
              ListTile(
                leading: Icon(p.category.icon, color: AppColors.terracotta),
                title: Text(p.name),
                subtitle: Text('${p.category.label} · ${km(p).toStringAsFixed(1)} km'),
                trailing: p.id == _place?.id ? Icon(Icons.check, color: AppColors.teal) : null,
                onTap: () => Navigator.pop(ctx, p),
              ),
          ],
        ),
      ),
    );
    if (picked != null) {
      setState(() {
        _place = picked;
        _placeMissing = false;
      });
    }
  }

  Future<void> _post() async {
    final place = _place;
    setState(() => _placeMissing = place == null);
    final valid = _formKey.currentState!.validate();
    if (place == null || !valid) return;

    setState(() => _busy = true);
    if (!await _saveNewPhotos()) {
      if (mounted) await _keepAsDraft(place);
      return;
    }
    if (!mounted) return;
    try {
      final rewards = await context.read<ContentProvider>().publishStory(
            place: place,
            text: _story.text,
            whoTheyMet: _met.text,
            whatMakesItSpecial: _special.text,
            fromDraftId: _draftId,
            photoIds: _savedPhotoIds,
            tags: _tags,
            postedFrom: context.read<SettingsProvider?>()?.shareLocation == true
                ? context.read<LocationProvider?>()?.userLocation
                : null,
          );
      if (!mounted) return;
      _deleteUnused(_removedPhotoIds);
      final posted = context.read<ContentProvider>().myStories.firstOrNull;
      Navigator.of(context).pop(_EditorResult(_StoryOutcome.posted, rewards, posted));
    } catch (e) {
      debugPrint('Could not post story: $e');
      if (mounted) {
        setState(() => _busy = false);
        showMessage(context, 'Could not post your story. Check your connection and try again.');
      }
    }
  }

  Future<void> _saveDraft() async {
    final place = _place;
    if (place == null) {
      setState(() => _placeMissing = true);
      return;
    }
    if (!_hasText) {
      showMessage(context, 'Write something first, then save it as a draft.');
      return;
    }
    setState(() => _busy = true);
    if (!await _saveNewPhotos()) {
      if (mounted) await _keepAsDraft(place);
      return;
    }
    if (!mounted) return;
    await context.read<ContentProvider>().saveDraft(
          draftId: _draftId,
          place: place,
          text: _story.text,
          whoTheyMet: _met.text,
          whatMakesItSpecial: _special.text,
          photoIds: _savedPhotoIds,
          tags: _tags,
        );
    if (!mounted) return;
    _deleteUnused(_removedPhotoIds);
    Navigator.of(context).pop(const _EditorResult(_StoryOutcome.savedDraft));
  }

  Future<void> _discard() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard this story?'),
        content: Text(_draftId == null
            ? 'What you wrote will be lost.'
            : 'The saved draft will be deleted too.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep writing')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Discard')),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final id = _draftId;
    if (id != null) await context.read<ContentProvider>().discardDraft(id);
    if (!mounted) return;
    // Nothing points to these photos anymore.
    _deleteUnused([..._savedPhotoIds, ..._removedPhotoIds]);
    Navigator.of(context).pop(const _EditorResult(_StoryOutcome.discarded));
  }

  /// Back button with unsaved text: same choice as Discard.
  Future<void> _onBack() async {
    if (_busy) return;
    if (!_hasText) {
      Navigator.of(context).pop();
      return;
    }
    await _discard();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(_draftId == null ? 'Write a Story' : 'Edit draft')),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              Text('Place', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink)),
              const SizedBox(height: 6),
              Material(
                color: AppColors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: _placeMissing ? Colors.red : AppColors.border),
                ),
                child: ListTile(
                  onTap: _busy ? null : _pickPlace,
                  leading: Icon(_place?.category.icon ?? Icons.place_outlined,
                      color: AppColors.terracotta),
                  title: Text(_place?.name ?? 'Choose a place'),
                  subtitle: _place == null ? null : Text(_place!.category.label),
                  trailing: const Icon(Icons.expand_more),
                ),
              ),
              if (_placeMissing)
                const Padding(
                  padding: EdgeInsets.only(top: 6, left: 12),
                  child: Text('Choose the place your story is about.',
                      style: TextStyle(color: Colors.red, fontSize: 12)),
                ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _story,
                enabled: !_busy,
                minLines: 5,
                maxLines: 10,
                maxLength: ContentProvider.maxStoryLength,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Your story',
                  hintText: 'What happened? What did it feel like to be there?',
                  alignLabelWithHint: true,
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Tell us a little about your visit.' : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _met,
                enabled: !_busy,
                maxLength: 200,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Who did you meet? (optional)',
                  hintText: 'The owner, a vendor, a regular...',
                ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _special,
                enabled: !_busy,
                maxLength: 200,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'What makes it special? (optional)',
                ),
              ),
              const SizedBox(height: 12),
              _PhotoRow(
                savedIds: _savedPhotoIds,
                newPhotos: _newPhotos,
                picking: _picking,
                enabled: !_busy && !_picking,
                onAdd: _photoCount < ContentProvider.maxStoryPhotos ? _addPhoto : null,
                onRemoveSaved: (id) => setState(() {
                  _savedPhotoIds.remove(id);
                  _removedPhotoIds.add(id);
                }),
                onRemoveNew: (bytes) => setState(() => _newPhotos.remove(bytes)),
              ),
              const SizedBox(height: 16),
              Text(
                'Tags (${_tags.length} of $maxStoryTags, optional)',
                style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink),
              ),
              const SizedBox(height: 4),
              Text(
                'Help others find this place, e.g. #budget.',
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  // Suggested tags first, then the ones typed in.
                  for (final t in {...suggestedTags, ..._tags})
                    FilterChip(
                      label: Text('#$t'),
                      selected: _tags.contains(t),
                      showCheckmark: false,
                      selectedColor: AppColors.tealTint,
                      side: BorderSide(
                          color: _tags.contains(t) ? AppColors.teal : AppColors.border),
                      onSelected: _busy ? null : (_) => _toggleTag(t),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _newTag,
                enabled: !_busy && _tags.length < maxStoryTags,
                maxLength: maxTagLength + 1,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _addTypedTag(),
                decoration: InputDecoration(
                  labelText: 'Add your own tag',
                  prefixText: '#',
                  counterText: '',
                  suffixIcon: IconButton(
                    tooltip: 'Add tag',
                    icon: const Icon(Icons.add),
                    onPressed: _busy ? null : _addTypedTag,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _busy ? null : _post,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(double.infinity, 50),
                  backgroundColor: AppColors.terracotta,
                ),
                child: _busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('Post'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _busy ? null : _saveDraft,
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
                      child: const Text('Save draft'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextButton(
                      onPressed: _busy ? null : _discard,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 46),
                        foregroundColor: AppColors.muted,
                      ),
                      child: const Text('Discard'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Photos (up to 5)": thumbnails with a remove button, then an Add tile.
class _PhotoRow extends StatelessWidget {
  const _PhotoRow({
    required this.savedIds,
    required this.newPhotos,
    required this.picking,
    required this.enabled,
    required this.onAdd,
    required this.onRemoveSaved,
    required this.onRemoveNew,
  });

  final List<String> savedIds;
  final List<Uint8List> newPhotos;
  final bool picking;
  final bool enabled;
  final VoidCallback? onAdd;
  final ValueChanged<String> onRemoveSaved;
  final ValueChanged<Uint8List> onRemoveNew;

  static const double _size = 84;

  Widget _thumb(Widget image, VoidCallback onRemove) {
    return Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(width: _size, height: _size, child: image),
        ),
        Positioned(
          top: 2,
          right: 2,
          child: Material(
            color: Colors.black54,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: enabled ? onRemove : null,
              child: const Padding(
                padding: EdgeInsets.all(3),
                child: Icon(Icons.close, size: 16, color: Colors.white),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = savedIds.length + newPhotos.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Photos ($count of ${ContentProvider.maxStoryPhotos}, optional)',
          style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: _size,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final id in savedIds) ...[
                _thumb(StoredPhoto(photoId: id), () => onRemoveSaved(id)),
                const SizedBox(width: 8),
              ],
              for (final bytes in newPhotos) ...[
                _thumb(Image.memory(bytes, fit: BoxFit.cover), () => onRemoveNew(bytes)),
                const SizedBox(width: 8),
              ],
              if (onAdd != null)
                Material(
                  color: AppColors.cream,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    onTap: enabled ? onAdd : null,
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: _size,
                      height: _size,
                      child: picking
                          ? const Center(
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                            )
                          : Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.add_a_photo_outlined, color: AppColors.terracotta),
                                SizedBox(height: 4),
                                Text('Add photo',
                                    style: TextStyle(fontSize: 12, color: AppColors.muted)),
                              ],
                            ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
