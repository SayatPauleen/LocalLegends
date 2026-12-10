import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app_models.dart';
import '../models/dashboard_models.dart';
import '../providers/content_provider.dart';
import '../providers/location_provider.dart';
import '../services/location_service.dart';
import '../services/mystery_check.dart';
import '../theme/app_theme.dart';
import 'reward_dialog.dart';

/// Bottom sheet listing places, nearest first. Returns the one tapped.
Future<Place?> pickPlace(BuildContext context, {required String title}) {
  final places = [...context.read<ContentProvider>().places]
    ..sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
  return showModalBottomSheet<Place>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink),
            ),
          ),
          for (final p in places)
            ListTile(
              leading: Icon(p.category.icon, color: AppColors.terracotta),
              title: Text(p.name),
              subtitle: Text('${p.category.label} · ${p.distanceKm.toStringAsFixed(1)} km away'),
              onTap: () => Navigator.pop(ctx, p),
            ),
        ],
      ),
    ),
  );
}

/// "I found it" for the Mystery Mission, used on Home and Missions.
/// Completes at the clue's place if the phone is close enough (see
/// [checkMystery]); otherwise says why not.
Future<void> finishMysteryMission(BuildContext context) async {
  final content = context.read<ContentProvider>();
  final location = context.read<LocationProvider>();
  if (location.status != LocationStatus.granted) {
    // Asks again, and picks up a change the user made in Settings.
    await location.start();
    if (!context.mounted) return;
  }
  final result = await content.completeMystery(userLocation: location.userLocation);
  if (!context.mounted) return;

  if (result.check == MysteryCheck.ok) {
    await showRewards(context, result.rewards);
  } else if (result.check == MysteryCheck.noLocation &&
      location.status != LocationStatus.granted) {
    await askToTurnOnLocation(context, location);
  } else {
    final text = result.check == MysteryCheck.noLocation
        ? 'Still finding your location. Try again in a moment.'
        : mysteryCheckMessage(result.check);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }
}

/// "Location is off" dialog with an Open settings button. Used by the
/// Mystery Mission and by "I visited" on a place page.
Future<void> askToTurnOnLocation(BuildContext context, LocationProvider location) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.location_off_outlined, color: AppColors.terracotta, size: 40),
      title: const Text('Location is off'),
      content: Text(mysteryCheckMessage(MysteryCheck.noLocation)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Not now')),
        FilledButton(
          onPressed: () {
            Navigator.pop(ctx);
            location.openSettings();
          },
          child: const Text('Open settings'),
        ),
      ],
    ),
  );
}
