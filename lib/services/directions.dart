import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/app_models.dart';

/// Google Maps directions from the user's position to [place] (LA2 F-03).
/// The same link opens the Google Maps app on Android and iPhone, or
/// maps.google.com in a browser.
Uri directionsUri(Place place) => Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': '${place.lat},${place.lng}',
    });

/// Opens Google Maps with directions to [place]; says so if it can't.
Future<void> openDirections(BuildContext context, Place place) async {
  var opened = false;
  try {
    opened = await launchUrl(directionsUri(place), mode: LaunchMode.externalApplication);
  } catch (e) {
    debugPrint('Could not open directions: $e');
  }
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Could not open Google Maps.')));
  }
}
