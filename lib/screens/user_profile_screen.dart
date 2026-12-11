import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app_models.dart';
import '../providers/content_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/story_card.dart';
import 'place_detail_screen.dart';
import 'story_detail_screen.dart';

/// Another user's profile, opened by tapping the author of a story
/// (plan D4). Shows what their Privacy switches allow: nothing but the
/// name when the profile is private, and their supported places only when
/// they chose to show them.
class UserProfileScreen extends StatefulWidget {
  const UserProfileScreen({super.key, required this.uid, required this.name});

  final String uid;

  /// The name on the story, shown while the profile loads.
  final String name;

  static Future<void> open(BuildContext context, {required String uid, required String name}) =>
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => UserProfileScreen(uid: uid, name: name)),
      );

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen> {
  late Future<PublicProfile?> _profile;

  @override
  void initState() {
    super.initState();
    _profile = context.read<ContentProvider>().publicProfileOf(widget.uid);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Profile'), backgroundColor: Colors.transparent),
      body: FutureBuilder<PublicProfile?>(
        future: _profile,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return _Message('Could not load this profile. Check your connection.');
          }
          return _Body(uid: widget.uid, fallbackName: widget.name, profile: snap.data);
        },
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.uid, required this.fallbackName, required this.profile});

  final String uid;
  final String fallbackName;
  final PublicProfile? profile;

  @override
  Widget build(BuildContext context) {
    final content = context.watch<ContentProvider>();
    final p = profile;
    final isMe = uid == content.uid;
    final name = (p == null || p.displayName.trim().isEmpty) ? fallbackName : p.displayName.trim();
    final handle = (p == null || p.username.isEmpty) ? '' : '@${p.username}';
    final isPublic = p?.isPublic ?? true;
    final stories = content.storiesBy(uid);
    final supportedIds = p?.supportedPlaceIds;
    final supported = supportedIds == null
        ? null
        : content.places.where((pl) => supportedIds.contains(pl.id)).toList();
    final initial = name.replaceAll('@', '').isEmpty ? '?' : name.replaceAll('@', '')[0].toUpperCase();

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        if (isMe) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.tealTint,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'This is how others see your profile. Change it in Profile > Privacy.',
              style: TextStyle(fontSize: 13, color: AppColors.ink),
            ),
          ),
          const SizedBox(height: 16),
        ],
        Row(
          children: [
            CircleAvatar(
              radius: 30,
              backgroundColor: AppColors.teal,
              child: Text(
                initial,
                style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.ink)),
                  if (handle.isNotEmpty)
                    Text(handle, style: TextStyle(fontSize: 13, color: AppColors.muted)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        if (!isPublic)
          Row(
            children: [
              Icon(Icons.lock_outline, color: AppColors.muted),
              const SizedBox(width: 8),
              Expanded(
                child: Text('This profile is private.', style: TextStyle(color: AppColors.muted)),
              ),
            ],
          )
        else ...[
          _Heading('PLACES THEY SUPPORT'),
          if (supported == null)
            _Note('Hidden by ${isMe ? 'you' : 'this user'}.')
          else if (supported.isEmpty)
            _Note('No supported places yet.')
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final place in supported)
                  ActionChip(
                    avatar: Icon(Icons.volunteer_activism, size: 16, color: AppColors.teal),
                    label: Text(place.name),
                    onPressed: () => PlaceDetailScreen.open(context, place),
                  ),
              ],
            ),
          const SizedBox(height: 20),
          _Heading('STORIES (${stories.length})'),
          if (stories.isEmpty)
            _Note('No stories yet.')
          else
            for (final s in stories)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: StoryCard(story: s, onTap: () => StoryDetailScreen.open(context, s)),
              ),
        ],
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text,
            style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 1, color: AppColors.muted)),
      );
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Text(text, style: TextStyle(fontSize: 13, color: AppColors.muted));
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(text, textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
        ),
      );
}
