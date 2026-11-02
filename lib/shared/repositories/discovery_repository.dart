import 'package:dio/dio.dart';

import '../../core/network/api_client.dart';
import '../../core/utils/format.dart';
import '../models/shop.dart';

class ShopQuery {
  const ShopQuery({this.q, this.category, this.lat, this.lng, this.radiusKm, this.sort, this.page = 1, this.perPage = 20});
  final String? q;
  final String? category;
  final double? lat;
  final double? lng;
  final double? radiusKm;
  final String? sort; // distance | newest | name
  final int page;
  final int perPage;

  Map<String, dynamic> toQuery() => {
        if (q != null && q!.trim().isNotEmpty) 'q': q!.trim(),
        if (category != null && category!.isNotEmpty) 'category': category,
        if (lat != null && lng != null) ...{'lat': lat, 'lng': lng},
        if (radiusKm != null) 'radius_km': radiusKm,
        if (sort != null) 'sort': sort,
        'page': page,
        'per_page': perPage,
      };

  ShopQuery copyWith({String? q, String? category, double? lat, double? lng, double? radiusKm, String? sort, int? page, bool clearCategory = false, bool clearLocation = false}) =>
      ShopQuery(
        q: q ?? this.q,
        category: clearCategory ? null : (category ?? this.category),
        lat: clearLocation ? null : (lat ?? this.lat),
        lng: clearLocation ? null : (lng ?? this.lng),
        radiusKm: radiusKm ?? this.radiusKm,
        sort: sort ?? this.sort,
        page: page ?? this.page,
        perPage: perPage,
      );
}

class Categories {
  const Categories({required this.shop, required this.offer});
  final List<ShopCategory> shop;
  final List<OfferCategory> offer;
}

class DiscoveryRepository {
  DiscoveryRepository(this._api);
  final ApiClient _api;

  /// Merchants, plus — when the caller has a point — nearby OpenStreetMap listings appended
  /// after them on page 1 (`source == 'osm'`, no rewards). Merchant ordering is untouched.
  Future<Paged<Shop>> shops(ShopQuery q, {CancelToken? cancelToken}) async {
    final hasPoint = q.lat != null && q.lng != null;
    final r = await _api.get('/public/shops', query: {...q.toQuery(), if (hasPoint) 'include_directory': 1}, cancelToken: cancelToken, noAuth: true);
    final meta = mapOf(r['meta']);
    final merchants = listOfMaps(r['data']).map(Shop.fromJson).toList();
    final directory = listOfMaps(r['directory']).map(Shop.fromJson).toList();
    // Interleave by distance so a listing 600 m away is not buried under merchants 200 km
    // away. Merchant order among themselves is unchanged; a merchant wins a tie.
    final items = [...merchants, ...directory];
    if (directory.isNotEmpty && (q.sort ?? 'distance') == 'distance') {
      items.sort((a, b) {
        final da = a.distanceKm, db = b.distanceKm;
        if (da == null && db == null) return 0;
        if (da == null) return 1;
        if (db == null) return -1;
        final c = da.compareTo(db);
        return c != 0 ? c : (a.isDirectory == b.isDirectory ? 0 : (a.isDirectory ? 1 : -1));
      });
    }
    return Paged(
      items: items,
      page: toInt(meta['current_page'], 1),
      lastPage: toInt(meta['last_page'], 1),
      total: toInt(meta['total']),
    );
  }

  /// One OpenStreetMap directory listing. A listing a merchant has since claimed comes back
  /// with `redirectToShopId`, so the UI can open the real shop page instead.
  Future<({Shop listing, int? redirectToShopId})> directoryListing(int id, {double? lat, double? lng}) async {
    final r = await _api.get('/public/directory/$id', query: {if (lat != null && lng != null) ...{'lat': lat, 'lng': lng}}, noAuth: true);
    final redirect = toStr(r['redirect_to']);
    final shopId = redirect == null ? null : int.tryParse(redirect.split('/').last);
    return (listing: Shop.fromJson(mapOf(r['data'])), redirectToShopId: shopId);
  }

  Future<ShopDetail> shop(int id, {double? lat, double? lng}) async {
    final r = await _api.get('/public/shops/$id', query: {if (lat != null && lng != null) ...{'lat': lat, 'lng': lng}}, noAuth: true);
    return ShopDetail.fromJson(mapOf(r['data']));
  }

  Future<Paged<Offer>> offers({String? q, int? categoryId, int? businessId, int page = 1, int perPage = 20, CancelToken? cancelToken}) async {
    final r = await _api.get('/public/offers', query: {
      if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
      if (categoryId != null) 'category_id': categoryId,
      if (businessId != null) 'business_id': businessId,
      'page': page,
      'per_page': perPage,
    }, cancelToken: cancelToken, noAuth: true);
    final meta = mapOf(r['meta']);
    return Paged(
      items: listOfMaps(r['data']).map(Offer.fromJson).toList(),
      page: toInt(meta['current_page'], 1),
      lastPage: toInt(meta['last_page'], 1),
      total: toInt(meta['total']),
    );
  }

  /// Registered YanoClub merchants only (no directory listings): the "Our partners"
  /// row on Home. Nearest first when a point is known, newest otherwise.
  Future<List<Shop>> partners({double? lat, double? lng, int perPage = 12}) async {
    final hasPoint = lat != null && lng != null;
    final q = ShopQuery(lat: lat, lng: lng, perPage: perPage, sort: hasPoint ? 'distance' : 'newest');
    final r = await _api.get('/public/shops', query: q.toQuery(), noAuth: true);
    return listOfMaps(r['data']).map(Shop.fromJson).where((s) => !s.isDirectory).toList();
  }

  /// Live home-screen banners in display order; empty when the admin has none.
  Future<List<AdBanner>> banners() async {
    final r = await _api.get('/public/banners', noAuth: true);
    return listOfMaps(r['data']).map(AdBanner.fromJson).where((b) => b.image.isNotEmpty).toList();
  }

  Future<Offer> offer(int id) async {
    final r = await _api.get('/public/offers/$id', noAuth: true);
    return Offer.fromJson(mapOf(r['data']));
  }

  Future<Categories> categories() async {
    final r = await _api.get('/public/categories', noAuth: true);
    final d = mapOf(r['data']);
    return Categories(
      shop: listOfMaps(d['shop_categories']).map(ShopCategory.fromJson).toList(),
      offer: listOfMaps(d['offer_categories']).map(OfferCategory.fromJson).toList(),
    );
  }
}
