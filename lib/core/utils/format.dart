import 'package:intl/intl.dart';

class Fmt {
  Fmt._();

  /// "350 m", "1.2 km", "12 km". Null when the shop has no coordinates.
  static String? distance(double? km) {
    if (km == null || km.isNaN || km.isInfinite || km < 0) return null;
    if (km < 0.1) return 'Right here';
    if (km < 1) return '${(km * 1000).round()} m';
    if (km < 10) return '${km.toStringAsFixed(1)} km';
    return '${km.round()} km';
  }

  /// Indian digit grouping (12,34,567) — the platform's home market; the
  /// Gulf currencies it also serves read fine with the same grouping.
  static String group(num value, {int decimals = 0}) {
    final neg = value < 0;
    final fixed = value.abs().toStringAsFixed(decimals);
    final parts = fixed.split('.');
    var intPart = parts[0];
    if (intPart.length > 3) {
      final last3 = intPart.substring(intPart.length - 3);
      var rest = intPart.substring(0, intPart.length - 3);
      final chunks = <String>[];
      while (rest.length > 2) {
        chunks.insert(0, rest.substring(rest.length - 2));
        rest = rest.substring(0, rest.length - 2);
      }
      if (rest.isNotEmpty) chunks.insert(0, rest);
      intPart = '${chunks.join(',')},$last3';
    }
    final out = parts.length > 1 ? '$intPart.${parts[1]}' : intPart;
    return neg ? '-$out' : out;
  }

  /// "₹1,250" or "₹1,250.50". Currency symbol comes from the business setting.
  static String money(num? value, {String currency = '₹', bool compactDecimals = true}) {
    final v = (value ?? 0).toDouble();
    final whole = v == v.roundToDouble();
    final s = compactDecimals && whole ? group(v) : group(v, decimals: 2);
    final symbol = currency.trim().isEmpty ? '₹' : currency.trim();
    final needsSpace = symbol.length > 1 && RegExp(r'[A-Za-z]$').hasMatch(symbol);
    return needsSpace ? '$symbol $s' : '$symbol$s';
  }

  static String points(num? value) => group((value ?? 0).round());

  static final _date = DateFormat('d MMM yyyy');
  static final _dateTime = DateFormat('d MMM, h:mm a');
  static final _time = DateFormat('h:mm a');

  static String date(DateTime? d) => d == null ? '—' : _date.format(d.toLocal());
  static String dateTime(DateTime? d) => d == null ? '—' : _dateTime.format(d.toLocal());
  static String time(DateTime? d) => d == null ? '' : _time.format(d.toLocal());

  static String relative(DateTime? d) {
    if (d == null) return '';
    final now = DateTime.now();
    final diff = now.difference(d.toLocal());
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours} h ago';
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays} days ago';
    return _date.format(d.toLocal());
  }

  static DateTime? parseDate(dynamic v) {
    if (v == null) return null;
    if (v is DateTime) return v;
    final s = v.toString();
    final iso = DateTime.tryParse(s);
    if (iso != null) return iso;
    for (final f in ['d MMM yyyy', 'yyyy-MM-dd', 'dd-MM-yyyy']) {
      try {
        return DateFormat(f).parseStrict(s);
      } catch (_) {}
    }
    return null;
  }

  static String maskPhone(String? phone) {
    if (phone == null || phone.length < 4) return phone ?? '';
    return '••••${phone.substring(phone.length - 4)}';
  }

  static String initials(String? name) {
    final parts = (name ?? '').trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'Y';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  static String plural(int n, String one, [String? many]) => n == 1 ? '$n $one' : '$n ${many ?? '${one}s'}';
}

double? toDouble(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse(v.toString());
}

int toInt(dynamic v, [int fallback = 0]) {
  if (v == null) return fallback;
  if (v is int) return v;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString()) ?? double.tryParse(v.toString())?.toInt() ?? fallback;
}

bool toBool(dynamic v) => v == true || v == 1 || v == '1' || v == 'true' || v == 'success';

String? toStr(dynamic v) => v?.toString();

List<Map<String, dynamic>> listOfMaps(dynamic v) {
  if (v is List) return v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  if (v is Map) return v.values.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  return const [];
}

Map<String, dynamic> mapOf(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
