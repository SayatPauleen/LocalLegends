import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/notification_provider.dart';
import '../providers/settings_provider.dart';
import '../theme/app_theme.dart';

/// Settings pages opened from Profile. Preferences and Privacy are saved
/// on the phone through [SettingsProvider] (LA2 F-10: device storage).
/// The switches are disabled for the moment it takes to load them.

class PreferencesScreen extends StatelessWidget {
  const PreferencesScreen({super.key});

  /// Saves a notification switch; turning one on asks for permission
  /// first if needed (browsers only show the prompt after a tap).
  static Future<void> _turn(BuildContext context, bool on, Future<void> Function(bool) save) async {
    await save(on);
    if (!on || !context.mounted) return;
    final notifications = context.read<NotificationProvider?>();
    if (notifications != null && notifications.allowed != true) {
      await notifications.requestPermission();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsProvider>();
    final notifications = context.watch<NotificationProvider?>();
    final ready = s.isLoaded;
    return Scaffold(
      appBar: AppBar(title: const Text('Preferences'), backgroundColor: Colors.transparent),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Daily mission reminders'),
            subtitle: const Text('A nudge at 9 AM when new daily missions are ready'),
            value: s.missionReminders,
            onChanged: ready ? (v) => _turn(context, v, s.setMissionReminders) : null,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Hidden gems nearby'),
            subtitle: const Text('Tell me when I’m close to a place, while the app is open'),
            value: s.nearbyAlerts,
            onChanged: ready ? (v) => _turn(context, v, s.setNearbyAlerts) : null,
          ),
          if (notifications?.allowed == false && (s.missionReminders || s.nearbyAlerts))
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.notifications_off_outlined, color: AppColors.terracotta),
              title: const Text('Notifications are blocked'),
              subtitle: const Text(
                  'Allow them to get reminders. If nothing happens, turn them on in your phone or browser settings.'),
              trailing: TextButton(
                onPressed: notifications!.requestPermission,
                child: const Text('Allow'),
              ),
            ),
          const SizedBox(height: 12),
          Text('Discovery radius: ${s.radiusKm.round()} km',
              style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.ink)),
          Slider(
            value: s.radiusKm,
            min: SettingsProvider.minRadiusKm,
            max: SettingsProvider.maxRadiusKm,
            divisions: 9,
            label: '${s.radiusKm.round()} km',
            activeColor: AppColors.terracotta,
            // Moves while dragging; saved once, when released.
            onChanged: ready ? s.previewRadiusKm : null,
            onChangeEnd: ready ? s.setRadiusKm : null,
          ),
          const SizedBox(height: 20),
          Text('Appearance',
              style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.ink)),
          const SizedBox(height: 8),
          // Saved for the whole phone, so it works before logging in too.
          SegmentedButton<ThemeMode>(
            segments: const [
              ButtonSegment(
                  value: ThemeMode.light, label: Text('Light'), icon: Icon(Icons.light_mode_outlined)),
              ButtonSegment(
                  value: ThemeMode.dark, label: Text('Dark'), icon: Icon(Icons.dark_mode_outlined)),
              ButtonSegment(
                  value: ThemeMode.system,
                  label: Text('System'),
                  icon: Icon(Icons.phone_android_outlined)),
            ],
            selected: {s.themeMode},
            showSelectedIcon: false,
            onSelectionChanged: (v) => s.setThemeMode(v.first),
          ),
        ],
      ),
    );
  }
}

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsProvider>();
    final ready = s.isLoaded;
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy'), backgroundColor: Colors.transparent),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Public profile'),
            subtitle: const Text('Others can open your profile from your stories'),
            value: s.publicProfile,
            onChanged: ready ? s.setPublicProfile : null,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Show places I support'),
            subtitle: const Text('Listed on your profile for others to see'),
            value: s.showSupported,
            // Only matters while the profile is public.
            onChanged: ready && s.publicProfile ? s.setShowSupported : null,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Attach location to my stories'),
            subtitle: const Text('Marks a story written at the place. Your position is never saved'),
            value: s.shareLocation,
            onChanged: ready ? s.setShareLocation : null,
          ),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.policy_outlined, color: AppColors.ink),
            title: const Text('Privacy policy'),
            subtitle: const Text('What we save and who can see it'),
            trailing: Icon(Icons.chevron_right, color: AppColors.muted),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const PrivacyPolicyScreen()),
            ),
          ),
        ],
      ),
    );
  }
}

/// When the Terms and the Privacy policy last changed. Update it with them.
const legalUpdated = 'December 12, 2026';

/// Terms and Conditions (Profile > Settings).
class TermsScreen extends StatelessWidget {
  const TermsScreen({super.key});

  static const sections = [
    (
      'About LocalLegends',
      'LocalLegends is a student project made for a university course (CS 413). It helps '
          'you find and support small local businesses, street food, and cultural places '
          'through stories, missions, and neighborhood photos. It is not a commercial '
          'service, and it may change or stop working when the course ends.',
    ),
    (
      '1. Your account',
      'Use your real email address and a password only you know. You are responsible for '
          'what is posted from your account. Your username and display name must not '
          'pretend to be someone else or a business you do not run.',
    ),
    (
      '2. Your stories and photos',
      'What you post stays yours. By posting a story, a photo, or a Neighborhood Collection '
          'photo, you let LocalLegends show it to other users inside the app. Only post photos '
          'you took yourself or have permission to share, and avoid showing people\'s faces '
          'or private homes without their permission.',
    ),
    (
      '3. Community guidelines',
      'Share honest stories about places you really visited. Do not post false or paid '
          'reviews, insults, harassment, hate, spam, or anything illegal or unsafe. Be kind '
          'to the owners and workers you write about: they are your neighbors. Stories that '
          'break these rules may be removed.',
    ),
    (
      '4. Points, missions and badges',
      'Points, levels, missions and badges are for fun only. They have no money value and '
          'cannot be exchanged for anything. Missions that ask you to visit a place check '
          'your location, so complete them in person. Points earned by tricking the app may '
          'be removed.',
    ),
    (
      '5. Places and directions',
      'Place details, distances and opening information may be incomplete or out of date. '
          'Directions open Google Maps. Check that a place is open and safe to visit, and '
          'take care of yourself while exploring.',
    ),
    (
      '6. Changes to these terms',
      'If these terms change, the new version will be shown here with a new date. Using the '
          'app after a change means you accept the new terms.',
    ),
  ];

  @override
  Widget build(BuildContext context) =>
      const LegalPage(title: 'Terms and Conditions', sections: sections);
}

/// Privacy policy: what the app saves, who can see it, and how location
/// is used. Opened from Profile > Settings > Privacy.
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static const sections = [
    (
      'What we save',
      'When you sign up: your email address, username and display name. While you use the '
          'app: your points, missions, badges, the places you support and when, the days you '
          'checked in, your drafts, and the stories and photos you post. These are saved in '
          'Google Firebase, which runs the app\'s login and database.',
    ),
    (
      'Who can see it',
      'Other signed-in users can see your display name, your username, and the stories and '
          'photos you post, and your profile page (unless you turn off Public profile in '
          'Settings > Privacy). The places you support are listed there only if you turn on '
          '"Show places I support". Your points, missions, badges, check-ins and '
          'drafts are private: only you can see them. Because you can log in with your '
          'username, the app can look up the email address that belongs to a username, so '
          'someone who knows your username could find your email address.',
    ),
    (
      'Your location',
      'The app uses your location on your phone to show distances, to sort places near you, '
          'and to check that you are really at a place for "I visited" and the Mystery '
          'Mission. Your live location is never saved or shared. A story only shows the place '
          'it is about; with "Attach location to my stories" on, it also says if it was '
          'written at the place, but not where you were. '
          'You can turn location off at any time in your phone\'s settings; the '
          'app still works, but distances are estimates and location missions cannot be '
          'completed.',
    ),
    (
      'Review and reports',
      'New stories, collection photos and suggested places are checked by a LocalLegends '
          'admin before other users can see them; until then only you and the admins can. '
          'Users can report a story, photo or place. Admins see the report, who posted it and '
          'who reported it, and can remove the post or suspend an account that breaks the '
          'Terms. Admin actions are recorded in a log.',
    ),
    (
      'Settings on your phone',
      'Preferences such as the discovery radius and the light or dark theme are saved only '
          'on your phone.',
    ),
    (
      'Other services',
      'Maps are loaded from MapTiler or OpenStreetMap, which see the map area you view. '
          'Tapping Directions opens Google Maps. These services have their own privacy '
          'policies.',
    ),
    (
      'Photos you remove',
      'A photo you remove before posting, or one in a draft you discard, is deleted from '
          'the database.',
    ),
    (
      'Removing your data',
      'To change your name, use Edit profile. To have a story or your whole account and its '
          'data deleted, contact the LocalLegends team. We do not sell your data or use it '
          'for ads.',
    ),
    (
      'Changes to this policy',
      'If this policy changes, the new version will be shown here with a new date.',
    ),
  ];

  @override
  Widget build(BuildContext context) =>
      const LegalPage(title: 'Privacy policy', sections: sections);
}

/// A page of titled sections (Terms, Privacy policy).
class LegalPage extends StatelessWidget {
  const LegalPage({super.key, required this.title, required this.sections});

  final String title;
  final List<(String, String)> sections;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title), backgroundColor: Colors.transparent),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text('Last updated $legalUpdated',
              style: TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 16),
          for (final (heading, body) in sections) ...[
            Text(heading, style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink)),
            const SizedBox(height: 4),
            Text(body, style: TextStyle(color: AppColors.muted, height: 1.45)),
            const SizedBox(height: 16),
          ],
        ],
      ),
    );
  }
}
