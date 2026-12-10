import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/settings_provider.dart';
import '../theme/app_theme.dart';

/// Settings pages opened from Profile. Preferences and Privacy are saved
/// on the phone through [SettingsProvider] (LA2 F-10: device storage).
/// The switches are disabled for the moment it takes to load them.

class PreferencesScreen extends StatelessWidget {
  const PreferencesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<SettingsProvider>();
    final ready = s.isLoaded;
    return Scaffold(
      appBar: AppBar(title: const Text('Preferences'), backgroundColor: Colors.transparent),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Daily mission reminders'),
            subtitle: const Text('A nudge when new daily missions are ready'),
            value: s.missionReminders,
            onChanged: ready ? s.setMissionReminders : null,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Hidden gems nearby'),
            subtitle: const Text('Tell me when I’m close to a featured place'),
            value: s.nearbyAlerts,
            onChanged: ready ? s.setNearbyAlerts : null,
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
            subtitle: const Text('Others can see your username and stories'),
            value: s.publicProfile,
            onChanged: ready ? s.setPublicProfile : null,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Show places I support'),
            value: s.showSupported,
            onChanged: ready ? s.setShowSupported : null,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Attach location to my stories'),
            subtitle: const Text('Only the place, never your live location'),
            value: s.shareLocation,
            onChanged: ready ? s.setShareLocation : null,
          ),
        ],
      ),
    );
  }
}

class TermsScreen extends StatelessWidget {
  const TermsScreen({super.key});

  static const _sections = [
    ('1. Using LocalLegends', '[Write who can use the app and the basic rules here.]'),
    ('2. Your stories and photos', '[Write who owns posted content and how it can be used.]'),
    ('3. Community guidelines', '[Write what is not allowed: false reviews, harassment, spam.]'),
    ('4. Points, missions and badges', '[Write that points have no cash value, etc.]'),
    ('5. Changes to these terms', '[Write how users will be told about changes.]'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Terms and Conditions'), backgroundColor: Colors.transparent),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          for (final (title, body) in _sections) ...[
            Text(title,
                style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink)),
            const SizedBox(height: 4),
            Text(body, style: TextStyle(color: AppColors.muted, height: 1.4)),
            const SizedBox(height: 16),
          ],
        ],
      ),
    );
  }
}
