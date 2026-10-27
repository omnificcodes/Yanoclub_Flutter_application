import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yanoclub_flutter/features/discovery/geocoder.dart';
import 'package:yanoclub_flutter/features/discovery/location_controller.dart';

/// Scripted geolocation backend. Extending (not implementing) the platform
/// class passes the plugin token check, so `Geolocator.*` routes here.
class FakeGeo extends GeolocatorPlatform {
  LocationPermission permission = LocationPermission.whileInUse;
  bool serviceOn = true;
  bool lastKnownUnsupported = false; // the web behaviour
  Object? currentError;
  int currentCalls = 0;

  @override
  Future<LocationPermission> checkPermission() async => permission;
  @override
  Future<LocationPermission> requestPermission() async => permission;
  @override
  Future<bool> isLocationServiceEnabled() async => serviceOn;

  @override
  Future<Position?> getLastKnownPosition({bool forceLocationManager = false}) async {
    if (lastKnownUnsupported) throw UnsupportedError('getLastKnownPosition is not supported on the web');
    return null;
  }

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) async {
    currentCalls++;
    if (currentError != null) throw currentError!;
    return Position(latitude: 8.8932, longitude: 76.6141, timestamp: DateTime(2026), accuracy: 20, altitude: 0, altitudeAccuracy: 0, heading: 0, headingAccuracy: 0, speed: 0, speedAccuracy: 0);
  }
}

/// Scripted reverse geocoder: returns a name, or null when the service fails.
class FakeGeocoder implements Geocoder {
  String? name = 'Kundara, Kollam';
  int calls = 0;
  @override
  Future<String?> placeName(double lat, double lng) async {
    calls++;
    return name;
  }
}

void main() {
  late FakeGeo geo;
  late FakeGeocoder names;
  late ProviderContainer c;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    geo = FakeGeo()..permission = LocationPermission.denied; // nothing granted at launch
    GeolocatorPlatform.instance = geo;
    names = FakeGeocoder();
    c = ProviderContainer(overrides: [geocoderProvider.overrideWithValue(names)]);
    c.listen(locationProvider, (_, __) {});
  });
  tearDown(() => c.dispose());

  Future<void> settle() => Future.delayed(const Duration(milliseconds: 20));

  test('web: an unsupported last-known position still asks the browser and gets a fix', () async {
    await settle();
    geo
      ..lastKnownUnsupported = true
      ..permission = LocationPermission.whileInUse;
    final ok = await c.read(locationProvider.notifier).request();
    expect(ok, isTrue);
    expect(geo.currentCalls, greaterThanOrEqualTo(1));
    final s = c.read(locationProvider);
    expect(s.status, LocationStatus.granted);
    expect(s.latitude, 8.8932);
    await settle();
    expect(c.read(locationProvider).displayLabel, 'Kundara, Kollam'); // resolved place name
    expect(names.calls, greaterThanOrEqualTo(1));
  });

  test('a timeout is reported as unavailable (retryable), not as the user declining', () async {
    await settle();
    geo
      ..permission = LocationPermission.whileInUse
      ..currentError = TimeoutException('no fix');
    final ok = await c.read(locationProvider.notifier).request();
    expect(ok, isFalse);
    expect(c.read(locationProvider).status, LocationStatus.unavailable);
    expect(c.read(locationProvider).hasPoint, isFalse);

    // Signal comes back: the same button now works.
    geo.currentError = null;
    expect(await c.read(locationProvider.notifier).request(), isTrue);
    expect(c.read(locationProvider).status, LocationStatus.granted);
  });

  test('a real permission refusal stays "denied"', () async {
    await settle();
    geo.permission = LocationPermission.denied;
    expect(await c.read(locationProvider.notifier).request(), isFalse);
    expect(c.read(locationProvider).status, LocationStatus.denied);
    expect(geo.currentCalls, 0);
  });

  test('location services off is reported as serviceOff', () async {
    await settle();
    geo.serviceOn = false;
    expect(await c.read(locationProvider.notifier).request(), isFalse);
    expect(c.read(locationProvider).status, LocationStatus.serviceOff);
  });

  test('choosing current location replaces a previously picked manual area', () async {
    await settle();
    await c.read(locationProvider.notifier).useManual(ManualArea.presets.first);
    expect(c.read(locationProvider).isManual, isTrue);
    geo.permission = LocationPermission.whileInUse;
    expect(await c.read(locationProvider.notifier).request(), isTrue);
    final s = c.read(locationProvider);
    expect(s.isManual, isFalse);
    await settle();
    expect(c.read(locationProvider).displayLabel, 'Kundara, Kollam');
  });

  test('when the name lookup fails the label stays "Current location"', () async {
    await settle();
    names.name = null;
    geo.permission = LocationPermission.whileInUse;
    expect(await c.read(locationProvider.notifier).request(), isTrue);
    await settle();
    final s = c.read(locationProvider);
    expect(s.status, LocationStatus.granted);
    expect(s.label, isNull);
    expect(s.displayLabel, 'Current location');
  });

  test('place formatting: local area then city, no duplicates, sensible fallbacks', () {
    expect(NominatimGeocoder.formatPlace({'suburb': 'Kundara', 'city': 'Kollam', 'state': 'Kerala'}), 'Kundara, Kollam');
    expect(NominatimGeocoder.formatPlace({'town': 'Kottiyam', 'state_district': 'Kollam'}), 'Kottiyam, Kollam');
    expect(NominatimGeocoder.formatPlace({'city': 'Kochi'}), 'Kochi');
    expect(NominatimGeocoder.formatPlace({'town': 'Thrissur', 'city': 'Thrissur'}), 'Thrissur');
    expect(NominatimGeocoder.formatPlace({'state': 'Kerala'}), 'Kerala');
    expect(NominatimGeocoder.formatPlace({}), isNull);
  });
}