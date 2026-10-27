import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'geocoder.dart';

/// `unavailable`: permission is fine but no fix arrived (timeout, no GPS signal,
/// browser could not resolve a position). Distinct from `denied` so the UI can
/// say "try again" instead of implying the user refused.
enum LocationStatus { unknown, asking, granted, denied, deniedForever, serviceOff, unavailable, manual }

class UserLocation {
  const UserLocation({required this.status, this.latitude, this.longitude, this.label, this.isManual = false, this.askedBefore = false});

  final LocationStatus status;
  final double? latitude;
  final double? longitude;

  /// Human label: "Current location" or the manual area name.
  final String? label;
  final bool isManual;
  final bool askedBefore;

  bool get hasPoint => latitude != null && longitude != null;
  String get displayLabel => label ?? (hasPoint ? 'Current location' : 'Set your location');

  UserLocation copyWith({LocationStatus? status, double? latitude, double? longitude, String? label, bool? isManual, bool? askedBefore, bool clearPoint = false}) => UserLocation(
        status: status ?? this.status,
        latitude: clearPoint ? null : (latitude ?? this.latitude),
        longitude: clearPoint ? null : (longitude ?? this.longitude),
        label: clearPoint ? null : (label ?? this.label),
        isManual: isManual ?? this.isManual,
        askedBefore: askedBefore ?? this.askedBefore,
      );
}

/// A few well-known areas for manual selection when location is declined.
/// Coordinates only; nothing personal. The backend sorts by whatever point we send.
class ManualArea {
  const ManualArea(this.name, this.lat, this.lng);
  final String name;
  final double lat;
  final double lng;

  static const presets = [
    ManualArea('Thiruvananthapuram', 8.5241, 76.9366),
    ManualArea('Kochi', 9.9312, 76.2673),
    ManualArea('Kozhikode', 11.2588, 75.7804),
    ManualArea('Thrissur', 10.5276, 76.2144),
    ManualArea('Kollam', 8.8932, 76.6141),
    ManualArea('Bengaluru', 12.9716, 77.5946),
    ManualArea('Chennai', 13.0827, 80.2707),
    ManualArea('Mumbai', 19.0760, 72.8777),
    ManualArea('Hyderabad', 17.3850, 78.4867),
    ManualArea('Delhi', 28.6139, 77.2090),
    ManualArea('Dubai', 25.2048, 55.2708),
    ManualArea('Abu Dhabi', 24.4539, 54.3773),
    ManualArea('Doha', 25.2854, 51.5310),
    ManualArea('Riyadh', 24.7136, 46.6753),
    ManualArea('Muscat', 23.5880, 58.3829),
  ];
}

/// Foreground-only location. Asks once, in context; remembers a manual area;
/// never nags someone who said no.
class LocationController extends Notifier<UserLocation> {
  static const _kAsked = 'yc.location.asked';
  static const _kManualName = 'yc.location.manual.name';
  static const _kManualLat = 'yc.location.manual.lat';
  static const _kManualLng = 'yc.location.manual.lng';

  @override
  UserLocation build() {
    _restore();
    return const UserLocation(status: LocationStatus.unknown);
  }

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final asked = prefs.getBool(_kAsked) ?? false;
      final name = prefs.getString(_kManualName);
      final lat = prefs.getDouble(_kManualLat);
      final lng = prefs.getDouble(_kManualLng);
      if (name != null && lat != null && lng != null) {
        state = UserLocation(status: LocationStatus.manual, latitude: lat, longitude: lng, label: name, isManual: true, askedBefore: asked);
        return;
      }
      state = state.copyWith(askedBefore: asked);
      // If the OS already granted permission earlier, use it silently.
      final perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.always || perm == LocationPermission.whileInUse) {
        await _locate();
      } else if (perm == LocationPermission.deniedForever) {
        state = state.copyWith(status: LocationStatus.deniedForever);
      } else if (asked) {
        state = state.copyWith(status: LocationStatus.denied);
      }
    } catch (_) {
      // Keep going as "unknown": discovery works without a point.
    }
  }

  /// Ask for permission (contextually, from a UI explanation) and locate.
  Future<bool> request() async {
    state = state.copyWith(status: LocationStatus.asking);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAsked, true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        state = state.copyWith(status: LocationStatus.serviceOff, askedBefore: true);
        return false;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.deniedForever) {
        state = state.copyWith(status: LocationStatus.deniedForever, askedBefore: true);
        return false;
      }
      if (perm == LocationPermission.denied || perm == LocationPermission.unableToDetermine) {
        state = state.copyWith(status: LocationStatus.denied, askedBefore: true);
        return false;
      }
      await prefs.remove(_kManualName);
      return await _locate();
    } catch (_) {
      state = state.copyWith(status: LocationStatus.denied, askedBefore: true);
      return false;
    }
  }

  Future<bool> _locate() async {
    try {
      // A cached fix paints instantly on phones. On the web this call is not
      // supported and throws; that must not abort the real request below.
      Position? pos;
      try {
        pos = await Geolocator.getLastKnownPosition();
      } catch (_) {}
      pos ??= await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 20)),
      );
      state = UserLocation(status: LocationStatus.granted, latitude: pos.latitude, longitude: pos.longitude, askedBefore: true);
      unawaited(_namePlace(pos.latitude, pos.longitude));
      // Refresh in the background for a better fix.
      unawaited(Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15))).then((p) {
        if (state.status != LocationStatus.granted) return;
        final moved = (p.latitude - (state.latitude ?? p.latitude)).abs() > 0.01 || (p.longitude - (state.longitude ?? p.longitude)).abs() > 0.01;
        state = state.copyWith(latitude: p.latitude, longitude: p.longitude);
        if (moved || state.label == null) unawaited(_namePlace(p.latitude, p.longitude));
      }).catchError((_) {}));
      return true;
    } on PermissionDeniedException {
      state = state.copyWith(status: LocationStatus.denied, askedBefore: true);
      return false;
    } on LocationServiceDisabledException {
      state = state.copyWith(status: LocationStatus.serviceOff, askedBefore: true);
      return false;
    } catch (_) {
      // Timeout or no signal: permission is still granted, so let them retry.
      state = state.copyWith(status: LocationStatus.unavailable, askedBefore: true);
      return false;
    }
  }

  /// Resolve a readable name for the fix. Display only; failures keep the
  /// generic "Current location" label.
  Future<void> _namePlace(double lat, double lng) async {
    final name = await ref.read(geocoderProvider).placeName(lat, lng);
    if (name == null || state.status != LocationStatus.granted || state.isManual) return;
    state = state.copyWith(label: name);
  }

  Future<void> useManual(ManualArea area) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kManualName, area.name);
    await prefs.setDouble(_kManualLat, area.lat);
    await prefs.setDouble(_kManualLng, area.lng);
    state = UserLocation(status: LocationStatus.manual, latitude: area.lat, longitude: area.lng, label: area.name, isManual: true, askedBefore: true);
  }

  Future<void> clearManual() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kManualName);
    state = UserLocation(status: LocationStatus.denied, askedBefore: state.askedBefore);
  }

  Future<void> openSettings() => Geolocator.openAppSettings();
}

final locationProvider = NotifierProvider<LocationController, UserLocation>(LocationController.new);
