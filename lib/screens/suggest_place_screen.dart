import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../config/map_config.dart';
import '../data/sample_content_repository.dart' show cityCenterLat, cityCenterLng;
import '../models/app_models.dart';
import '../models/dashboard_models.dart';
import '../providers/content_provider.dart';
import '../providers/location_provider.dart';
import '../theme/app_theme.dart';
import 'place_detail_screen.dart';
import '../widgets/review_widgets.dart';

/// "Suggest a place" (F-11): a user adds a hidden gem that isn't in the app
/// yet. Once an admin approves it, it shows for everyone, marked "New", until
/// [Place.confirmationsNeeded] other users check in there.
class SuggestPlaceScreen extends StatefulWidget {
  const SuggestPlaceScreen({super.key, this.initialName = ''});

  /// Filled in from the Explore search when it found nothing.
  final String initialName;

  static Future<void> open(BuildContext context, {String initialName = ''}) async {
    if (!canPost(context)) return; // suspended
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => SuggestPlaceScreen(initialName: initialName)),
    );
  }

  @override
  State<SuggestPlaceScreen> createState() => _SuggestPlaceScreenState();
}

class _SuggestPlaceScreenState extends State<SuggestPlaceScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  final _blurb = TextEditingController();
  final _map = MapController();

  GemCategory? _category;
  LatLng? _pin;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.initialName.trim());
    // Start the pin where the user is, if the phone knows.
    _pin = context.read<LocationProvider>().userLocation;
  }

  @override
  void dispose() {
    _name.dispose();
    _blurb.dispose();
    _map.dispose();
    super.dispose();
  }

  void _useMyLocation() {
    final loc = context.read<LocationProvider>();
    final user = loc.userLocation;
    if (user == null) {
      loc.start();
      _showMessage('Finding your location. Try again in a moment, or tap the map.');
      return;
    }
    setState(() => _pin = user);
    try {
      _map.move(user, 17);
    } catch (_) {}
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _submit() async {
    setState(() => _error = null);
    if (!_formKey.currentState!.validate()) return;
    if (_category == null) {
      setState(() => _error = 'Choose a category.');
      return;
    }
    final pin = _pin;
    if (pin == null) {
      setState(() => _error = 'Tap the map to show where the place is.');
      return;
    }
    if (!ContentProvider.isInCity(pin.latitude, pin.longitude)) {
      setState(() => _error = 'For now, places must be in Batangas City.');
      return;
    }

    final content = context.read<ContentProvider>();
    final similar = content.similarPlaceNear(_name.text, pin.latitude, pin.longitude);
    if (similar != null) {
      final go = await _askAboutDuplicate(similar);
      if (!mounted || go != true) return;
    }

    setState(() => _saving = true);
    try {
      final saved = await content.suggestPlace(
        name: _name.text,
        category: _category!,
        blurb: _blurb.text,
        lat: pin.latitude,
        lng: pin.longitude,
      );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(SnackBar(
        content: Text('Thanks! An admin will check ${saved.name}, then it shows for everyone.'),
      ));
    } on SuggestPlaceException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Returns true to save anyway.
  Future<bool?> _askAboutDuplicate(Place similar) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Is it already here?'),
        content: Text(
          '${similar.name} is less than 100 m away. '
          'If it is the same place, write a story about it instead.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop(false);
              PlaceDetailScreen.open(context, similar);
            },
            child: const Text('Open it'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Suggest anyway'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pin = _pin;
    return Scaffold(
      appBar: AppBar(title: const Text('Suggest a place')),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              Text(
                'Know a hidden gem that isn\'t here yet?',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.ink),
              ),
              const SizedBox(height: 6),
              Text(
                'An admin checks it first, then it shows for everyone, marked New. When '
                '${Place.confirmationsNeeded} other people check in there, it becomes a regular place.',
                style: TextStyle(color: AppColors.muted, height: 1.4),
              ),
              const SizedBox(height: 20),
              TextFormField(
                key: const ValueKey('suggest_name'),
                controller: _name,
                maxLength: 60,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Name of the place',
                  hintText: 'e.g. Mang Ben\'s Goto',
                ),
                validator: (v) => (v ?? '').trim().length < 2 ? 'Enter the name of the place.' : null,
              ),
              const SizedBox(height: 8),
              Text('Category', style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.ink)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in GemCategory.values)
                    ChoiceChip(
                      label: Text(c.label),
                      avatar: Icon(c.icon, size: 18),
                      selected: _category == c,
                      onSelected: (_) => setState(() {
                        _category = c;
                        _error = null;
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const ValueKey('suggest_blurb'),
                controller: _blurb,
                maxLength: 200,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'What makes it special?',
                  hintText: 'The lola who cooks it, the recipe, the memory...',
                ),
                validator: (v) => (v ?? '').trim().isEmpty ? 'Say what makes it special.' : null,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text('Where is it?',
                        style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.ink)),
                  ),
                  TextButton.icon(
                    onPressed: _useMyLocation,
                    icon: const Icon(Icons.my_location, size: 18),
                    label: const Text('Use my location'),
                  ),
                ],
              ),
              Text(
                pin == null ? 'Tap the map to drop a pin.' : 'Tap the map to move the pin.',
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: SizedBox(
                  height: 240,
                  child: FlutterMap(
                    mapController: _map,
                    options: MapOptions(
                      initialCenter: pin ?? const LatLng(cityCenterLat, cityCenterLng),
                      initialZoom: pin == null ? 14 : 17,
                      minZoom: 11,
                      maxZoom: 19,
                      interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                      ),
                      onTap: (_, point) => setState(() {
                        _pin = point;
                        _error = null;
                      }),
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: MapConfig.hasKey
                            ? MapConfig.tileUrl
                            : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.example.local_legends',
                      ),
                      if (pin != null)
                        MarkerLayer(markers: [
                          Marker(
                            point: pin,
                            width: 44,
                            height: 44,
                            alignment: Alignment.topCenter,
                            child: Icon(Icons.location_on, size: 44, color: AppColors.terracotta),
                          ),
                        ]),
                      const RichAttributionWidget(
                        alignment: AttributionAlignment.bottomLeft,
                        attributions: [
                          TextSourceAttribution('© MapTiler'),
                          TextSourceAttribution('© OpenStreetMap contributors'),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(color: AppColors.errorText)),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _saving ? null : _submit,
                child: _saving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                      )
                    : const Text('Suggest this place'),
              ),
              const SizedBox(height: 10),
              Text(
                'Please suggest only real places. Our team removes fake or repeated ones.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
