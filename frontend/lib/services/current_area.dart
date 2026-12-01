import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';

import '../data/kerala_locations.dart';

/// The result of "Use current GPS location": the place to filter by
/// (an area or a district name from [keralaLocalities], or the town the
/// phone reported) and a message to show. [place] is null when it failed.
typedef CurrentArea = ({String? place, String message});

/// Older and English names people (and map services) still use.
const Map<String, String> _districtAliases = {
  'calicut': 'Kozhikode',
  'kozhikkode': 'Kozhikode',
  'cochin': 'Ernakulam',
  'kochi': 'Ernakulam',
  'trivandrum': 'Thiruvananthapuram',
  'trichur': 'Thrissur',
  'thrissivaperoor': 'Thrissur',
};

String _norm(String value) =>
    value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

bool _hasWords(String haystack, String needle) {
  final n = _norm(needle);
  if (n.isEmpty) return false;
  return ' ${_norm(haystack)} '.contains(' $n ');
}

/// Picks the best place in [keralaLocalities] for the address [parts]
/// (most specific first: sub-locality, locality, district, ...).
/// An area beats a district; returns null when nothing matches.
@visibleForTesting
String? matchKeralaPlace(List<String?> parts) {
  final texts = parts.whereType<String>().where((t) => t.trim().isNotEmpty);
  for (final text in texts) {
    for (final areas in keralaLocalities.values) {
      for (final area in areas) {
        if (_hasWords(text, area)) return area;
      }
    }
  }
  for (final text in texts) {
    for (final district in keralaLocalities.keys) {
      if (_hasWords(text, district)) return district;
    }
    for (final alias in _districtAliases.entries) {
      if (_hasWords(text, alias.key)) return alias.value;
    }
  }
  return null;
}

/// Asks for location permission, reads the phone's position (city-level
/// accuracy is enough), turns it into an address and matches it to
/// [keralaLocalities].
Future<CurrentArea> detectCurrentArea() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return (place: null, message: 'Turn on Location in your phone settings, then try again.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      return (place: null, message: 'Location permission was not given.');
    }
    if (permission == LocationPermission.deniedForever) {
      return (
        place: null,
        message: 'Location is blocked for PlotPost. Allow it in App settings to use this.',
      );
    }

    final position =
        await Geolocator.getLastKnownPosition() ??
        await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.low,
            timeLimit: Duration(seconds: 15),
          ),
        );

    if (kIsWeb) {
      // Browsers can give a position but can't turn it into a place name.
      return (place: null, message: 'Finding your area works in the phone app. Please pick it from the list.');
    }

    final marks = await Geocoding().placemarkFromCoordinates(
      position.latitude,
      position.longitude,
    );
    if (marks.isEmpty) {
      return (place: null, message: "Couldn't find your area. Please pick it from the list.");
    }
    final mark = marks.first;
    final match = matchKeralaPlace([
      mark.subLocality,
      mark.locality,
      mark.name,
      mark.street,
      mark.thoroughfare,
      mark.subAdministrativeArea,
      mark.administrativeArea,
    ]);
    if (match != null) {
      return (place: match, message: 'Showing listings in $match.');
    }
    // Outside the listed areas: filter by the town the phone reported.
    final town = [mark.locality, mark.subAdministrativeArea, mark.subLocality]
        .whereType<String>()
        .map((t) => t.trim())
        .firstWhere((t) => t.isNotEmpty, orElse: () => '');
    if (town.isNotEmpty) {
      return (place: town, message: 'Showing listings in $town.');
    }
    return (place: null, message: "Couldn't find your area. Please pick it from the list.");
  } catch (error) {
    debugPrint('Current location failed: $error');
    return (place: null, message: "Couldn't get your location. Please pick your area from the list.");
  }
}
