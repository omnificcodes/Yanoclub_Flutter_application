import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Turns a GPS fix into a short place name ("Kundara, Kollam") for display.
/// Display only: discovery still sorts by the raw coordinates.
abstract class Geocoder {
  Future<String?> placeName(double lat, double lng);
}

/// OpenStreetMap Nominatim, which the project already uses for its business
/// directory. Public endpoint, no key; one lookup per fix, never in a loop.
class NominatimGeocoder implements Geocoder {
  NominatimGeocoder({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: 'https://nominatim.openstreetmap.org',
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 8),
              headers: {'Accept': 'application/json', 'User-Agent': 'YanoClub/1.0 (support@yanoclub.com)'},
            ));
  final Dio _dio;

  @override
  Future<String?> placeName(double lat, double lng) async {
    try {
      final r = await _dio.get('/reverse', queryParameters: {'lat': lat, 'lon': lng, 'format': 'jsonv2', 'zoom': 14, 'addressdetails': 1, 'accept-language': 'en'});
      final data = r.data;
      if (data is! Map) return null;
      final a = data['address'];
      if (a is! Map) return null;
      return formatPlace(a.map((k, v) => MapEntry(k.toString(), v?.toString())));
    } catch (_) {
      return null;
    }
  }

  /// "Area, City": the most local named part first, then the town/city.
  /// Exposed for tests.
  static String? formatPlace(Map<String, String?> a) {
    String? first(List<String> keys) {
      for (final k in keys) {
        final v = a[k]?.trim();
        if (v != null && v.isNotEmpty) return v;
      }
      return null;
    }

    final local = first(['neighbourhood', 'suburb', 'quarter', 'village', 'hamlet', 'town']);
    String? city;
    for (final k in ['city', 'town', 'municipality', 'county', 'state_district']) {
      final v = a[k]?.trim();
      if (v != null && v.isNotEmpty && v != local) {
        city = v;
        break;
      }
    }
    if (local == null && city == null) return first(['state', 'country']);
    if (local == null) return city;
    if (city == null) return local;
    return '$local, $city';
  }
}

final geocoderProvider = Provider<Geocoder>((_) => NominatimGeocoder());
