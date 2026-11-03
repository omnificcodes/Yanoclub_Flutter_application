import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/states.dart';
import '../../shared/repositories/merchant_repository.dart';
import '../auth/session_controller.dart';
import 'merchant_providers.dart';
import 'tax_sheet.dart';

// ═══════════════════════════════════════════════════════════════════════════
// Profile settings — the web dashboard's "Profile Settings" tab.
// ═══════════════════════════════════════════════════════════════════════════

class ProfileSettingsScreen extends ConsumerWidget {
  const ProfileSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final details = ref.watch(merchantProfileDetailsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Profile settings')),
      body: details.when(
        loading: () => ListView(padding: const EdgeInsets.all(Space.page), children: const [SkeletonCard(height: 180), SizedBox(height: Space.lg), SkeletonCard(height: 260)]),
        error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(merchantProfileDetailsProvider)),
        data: (d) => _ProfileForm(initial: d),
      ),
    );
  }
}

const _days = [('mon', 'Monday'), ('tue', 'Tuesday'), ('wed', 'Wednesday'), ('thu', 'Thursday'), ('fri', 'Friday'), ('sat', 'Saturday'), ('sun', 'Sunday')];

class _DayHours {
  _DayHours({required this.closed, this.open, this.close});
  bool closed;
  TimeOfDay? open;
  TimeOfDay? close;
}

TimeOfDay? _parseTime(dynamic v) {
  final s = toStr(v);
  if (s == null || !s.contains(':')) return null;
  final parts = s.split(':');
  final h = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  if (h == null || m == null) return null;
  return TimeOfDay(hour: h, minute: m);
}

String _hhmm(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

class _ProfileForm extends ConsumerStatefulWidget {
  const _ProfileForm({required this.initial});
  final Map<String, dynamic> initial;

  @override
  ConsumerState<_ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends ConsumerState<_ProfileForm> {
  static const _textKeys = [
    'name', 'email', 'phone',
    'business_name', 'business_subtitle', 'tagline', 'bio', 'established_year', 'whatsapp_number',
    'address', 'google_map_link', 'latitude', 'longitude',
    'google_review_link', 'website', 'portfolio_url', 'instagram', 'facebook_url', 'x_url', 'linkedin_url',
  ];

  final _formKey = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _c;
  late Map<String, _DayHours> _hours;
  late Set<String> _amenities;
  late List<Map<String, dynamic>> _amenityOptions;
  late List<Map<String, dynamic>> _gallery;
  String? _logoUrl;
  String? _coverUrl;
  bool _saving = false;
  bool _uploading = false;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    final d = widget.initial;
    _c = {for (final k in _textKeys) k: TextEditingController(text: toStr(d[k]) ?? '')};
    _applyServerState(d);
  }

  void _applyServerState(Map<String, dynamic> d) {
    final h = mapOf(d['hours']);
    _hours = {
      for (final (key, _) in _days)
        key: () {
          final row = mapOf(h[key]);
          final closed = row.isEmpty || toBool(row['closed']);
          return _DayHours(closed: closed, open: _parseTime(row['open']), close: _parseTime(row['close']));
        }(),
    };
    _amenities = {...(d['amenities'] is List ? (d['amenities'] as List).map((e) => e.toString()) : const <String>[])};
    _amenityOptions = listOfMaps(d['amenity_options']);
    _gallery = listOfMaps(d['gallery']);
    _logoUrl = toStr(d['logo_url']);
    _coverUrl = toStr(d['cover_url']);
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  String? _val(String k) {
    final v = _c[k]!.text.trim();
    return v.isEmpty ? null : v;
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) {
      showToast(context, 'Please fix the highlighted fields.', error: true);
      return;
    }
    final fields = <String, dynamic>{
      for (final k in _textKeys) k: _val(k),
      'name': _c['name']!.text.trim(),
      'business_name': _c['business_name']!.text.trim(),
      'established_year': int.tryParse(_c['established_year']!.text.trim()),
      'latitude': double.tryParse(_c['latitude']!.text.trim()),
      'longitude': double.tryParse(_c['longitude']!.text.trim()),
      'hours': {
        for (final e in _hours.entries)
          e.key: e.value.closed || e.value.open == null || e.value.close == null
              ? {'closed': true}
              : {'closed': false, 'open': _hhmm(e.value.open!), 'close': _hhmm(e.value.close!)},
      },
      'amenities': _amenities.toList(),
    };
    setState(() => _saving = true);
    try {
      final fresh = await ref.read(merchantRepositoryProvider)!.updateProfileDetails(fields);
      ref.invalidate(merchantSettingsProvider);
      await ref.read(sessionProvider.notifier).refresh();
      if (!mounted) return;
      setState(() => _applyServerState(fresh));
      showToast(context, 'Profile saved');
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<ImageSource?> _askSource() => showAppSheet<ImageSource>(
        context,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SizedBox(height: Space.sm),
          ListTile(leading: const Icon(LucideIcons.camera, size: 20), title: const Text('Take a photo'), onTap: () => Navigator.pop(context, ImageSource.camera)),
          ListTile(leading: const Icon(LucideIcons.image, size: 20), title: const Text('Choose from gallery'), onTap: () => Navigator.pop(context, ImageSource.gallery)),
        ]),
      );

  Future<({String filename, List<int> bytes})?> _pickOne({double maxWidth = 1600}) async {
    final source = await _askSource();
    if (source == null) return null;
    try {
      final x = await ImagePicker().pickImage(source: source, maxWidth: maxWidth, imageQuality: 85);
      if (x == null) return null;
      return (filename: x.name, bytes: await x.readAsBytes());
    } catch (_) {
      if (mounted) showToast(context, 'Could not open the ${source == ImageSource.camera ? 'camera' : 'gallery'}.', error: true);
      return null;
    }
  }

  Future<void> _upload(Future<Map<String, dynamic>> Function(MerchantRepository r) call, String done) async {
    setState(() => _uploading = true);
    try {
      final fresh = await call(ref.read(merchantRepositoryProvider)!);
      await ref.read(sessionProvider.notifier).refresh();
      if (!mounted) return;
      setState(() {
        _logoUrl = toStr(fresh['logo_url']);
        _coverUrl = toStr(fresh['cover_url']);
        _gallery = listOfMaps(fresh['gallery']);
      });
      showToast(context, done);
    } on ApiException catch (e) {
      if (mounted) showToast(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _changeLogo() async {
    final f = await _pickOne(maxWidth: 800);
    if (f != null) await _upload((r) => r.uploadProfileImages(logo: f), 'Logo updated');
  }

  Future<void> _changeCover() async {
    final f = await _pickOne();
    if (f != null) await _upload((r) => r.uploadProfileImages(cover: f), 'Cover photo updated');
  }

  Future<void> _addGallery() async {
    final room = 8 - _gallery.length;
    if (room <= 0) return showToast(context, 'The gallery holds up to 8 photos. Remove one first.', error: true);
    try {
      final picked = await ImagePicker().pickMultiImage(maxWidth: 1600, imageQuality: 85, limit: room > 1 ? room : null);
      if (picked.isEmpty) return;
      final files = [for (final x in picked.take(room)) (filename: x.name, bytes: await x.readAsBytes())];
      await _upload((r) => r.uploadProfileImages(gallery: files), files.length == 1 ? 'Photo added' : '${files.length} photos added');
    } catch (_) {
      if (mounted) showToast(context, 'Could not open the gallery.', error: true);
    }
  }

  Future<void> _removeGallery(String path) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove this photo?'),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Remove'))],
      ),
    );
    if (ok != true) return;
    await _upload((r) => r.updateProfileDetails({'remove_gallery': [path]}), 'Photo removed');
  }

  Future<void> _useMyLocation() async {
    setState(() => _locating = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) throw 'Turn on location services first.';
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever || perm == LocationPermission.unableToDetermine) {
        throw 'Location permission is needed to pin your shop.';
      }
      final p = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)));
      setState(() {
        _c['latitude']!.text = p.latitude.toStringAsFixed(6);
        _c['longitude']!.text = p.longitude.toStringAsFixed(6);
      });
      if (mounted) showToast(context, 'Location filled in. Tap Save to keep it.');
    } catch (e) {
      if (mounted) showToast(context, e is String ? e : 'Could not get your location.', error: true);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _pickTime(String day, bool isOpen) async {
    final h = _hours[day]!;
    final t = await showTimePicker(context: context, initialTime: (isOpen ? h.open : h.close) ?? (isOpen ? const TimeOfDay(hour: 9, minute: 0) : const TimeOfDay(hour: 21, minute: 0)));
    if (t == null) return;
    setState(() => isOpen ? h.open = t : h.close = t);
  }

  void _copyMondayToAll() {
    final mon = _hours['mon']!;
    setState(() {
      for (final (key, _) in _days.skip(1)) {
        _hours[key] = _DayHours(closed: mon.closed, open: mon.open, close: mon.close);
      }
    });
  }

  Widget _field(String key, String label, {String? hint, IconData? icon, int maxLines = 1, int? maxLength, TextInputType? keyboard, List<TextInputFormatter>? formatters, String? Function(String?)? validator}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: TextFormField(
        controller: _c[key],
        maxLines: maxLines,
        minLines: 1,
        maxLength: maxLength,
        keyboardType: keyboard ?? (maxLines > 1 ? TextInputType.multiline : null),
        inputFormatters: formatters,
        validator: validator,
        decoration: InputDecoration(labelText: label, hintText: hint, prefixIcon: icon == null ? null : Icon(icon, size: 18), counterText: ''),
      ),
    );
  }

  Widget _section(String title, String? subtitle, List<Widget> children) => Padding(
        padding: const EdgeInsets.only(bottom: Space.lg),
        child: SurfaceCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            if (subtitle != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(subtitle, style: const TextStyle(color: AppColors.slate500, fontSize: 12))),
            const SizedBox(height: Space.md),
            ...children,
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    String? required(String? v) => (v == null || v.trim().isEmpty) ? 'Required' : null;
    final url = TextInputType.url;
    final year = DateTime.now().year;

    return Form(
      key: _formKey,
      child: Stack(children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, 120),
          children: [
            // ── Photos ──
            _section('Logo & cover photo', 'Shown on your shop page in the customer app', [
              GestureDetector(
                onTap: _uploading ? null : _changeCover,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(Radii.md),
                  child: Stack(children: [
                    AspectRatio(
                      aspectRatio: 16 / 7,
                      child: _coverUrl == null
                          ? Container(color: AppColors.slate100, child: const Center(child: Icon(LucideIcons.imagePlus, color: AppColors.slate400)))
                          : NetImage(url: _coverUrl, width: double.infinity, height: double.infinity, radius: 0),
                    ),
                    Positioned(right: 8, bottom: 8, child: Pill('Change cover', icon: LucideIcons.camera, small: true, color: Colors.white, textColor: AppColors.slate700)),
                  ]),
                ),
              ),
              const SizedBox(height: Space.md),
              Row(children: [
                GestureDetector(onTap: _uploading ? null : _changeLogo, child: Avatar(url: _logoUrl, name: _c['business_name']!.text, size: 64, radius: 18)),
                const SizedBox(width: Space.md),
                Expanded(child: OutlinedButton.icon(onPressed: _uploading ? null : _changeLogo, icon: const Icon(LucideIcons.upload, size: 16), label: const Text('Change logo'))),
              ]),
              if (_uploading) const Padding(padding: EdgeInsets.only(top: Space.md), child: LinearProgressIndicator(minHeight: 3)),
            ]),

            // ── Owner ──
            _section('Your details', 'Your login name, email and phone', [
              _field('name', 'Your name', icon: LucideIcons.user, validator: required),
              _field('email', 'Email', icon: LucideIcons.mail, keyboard: TextInputType.emailAddress, validator: (v) {
                final s = v?.trim() ?? '';
                return s.isEmpty || RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(s) ? null : 'Enter a valid email';
              }),
              _field('phone', 'Phone', icon: LucideIcons.phone, keyboard: TextInputType.phone, maxLength: 20),
            ]),

            // ── Business ──
            _section('Business', null, [
              _field('business_name', 'Business name', icon: LucideIcons.store, validator: required),
              _field('business_subtitle', 'Subtitle', hint: 'e.g. Coffee & cake', icon: LucideIcons.type),
              _field('tagline', 'Tagline', hint: 'e.g. Fresh bakes every morning since 2012', icon: LucideIcons.quote, maxLength: 120),
              _field('bio', 'About your business', icon: LucideIcons.fileText, maxLines: 4),
              Row(children: [
                Expanded(
                  child: _field('established_year', 'Since (year)', icon: LucideIcons.calendar, keyboard: TextInputType.number, formatters: [FilteringTextInputFormatter.digitsOnly], maxLength: 4, validator: (v) {
                    final s = v?.trim() ?? '';
                    if (s.isEmpty) return null;
                    final y = int.tryParse(s);
                    return y == null || y < 1900 || y > year ? '1900–$year' : null;
                  }),
                ),
                const SizedBox(width: Space.md),
                Expanded(child: _field('whatsapp_number', 'WhatsApp', hint: '91XXXXXXXXXX', icon: LucideIcons.messageCircle, keyboard: TextInputType.phone, maxLength: 30)),
              ]),
            ]),

            // ── Location ──
            _section('Location', 'Customers use this to find and navigate to you', [
              _field('address', 'Address', icon: LucideIcons.mapPin, maxLines: 3),
              _field('google_map_link', 'Google Maps link', icon: LucideIcons.map, keyboard: url),
              Row(children: [
                Expanded(child: _field('latitude', 'Latitude', keyboard: const TextInputType.numberWithOptions(decimal: true, signed: true), validator: (v) => _coord(v, 90))),
                const SizedBox(width: Space.md),
                Expanded(child: _field('longitude', 'Longitude', keyboard: const TextInputType.numberWithOptions(decimal: true, signed: true), validator: (v) => _coord(v, 180))),
              ]),
              OutlinedButton.icon(
                onPressed: _locating ? null : _useMyLocation,
                icon: _locating ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(LucideIcons.locateFixed, size: 16),
                label: const Text("I'm at my shop: use my location"),
              ),
            ]),

            // ── Hours ──
            _section('Opening hours', 'The app shows "Open now" or "Closed" from these times', [
              for (final (key, label) in _days) _hoursRow(key, label),
              Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: _copyMondayToAll, icon: const Icon(LucideIcons.copy, size: 16), label: const Text('Copy Monday to all days'))),
            ]),

            // ── Amenities ──
            _section('Amenities', null, [
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final o in _amenityOptions)
                  FilterChip(
                    label: Text(toStr(o['label']) ?? ''),
                    selected: _amenities.contains(toStr(o['key'])),
                    onSelected: (v) => setState(() => v ? _amenities.add(toStr(o['key'])!) : _amenities.remove(toStr(o['key']))),
                  ),
              ]),
            ]),

            // ── Gallery ──
            _section('Photo gallery', 'Up to 8 photos of your shop, products or team', [
              GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                children: [
                  for (final g in _gallery)
                    Stack(children: [
                      Positioned.fill(child: NetImage(url: toStr(g['url']), width: double.infinity, height: double.infinity, radius: Radii.sm)),
                      Positioned(
                        top: 4,
                        right: 4,
                        child: InkWell(
                          onTap: _uploading ? null : () => _removeGallery(toStr(g['path']) ?? ''),
                          child: Container(padding: const EdgeInsets.all(4), decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle), child: const Icon(LucideIcons.x, size: 14, color: Colors.white)),
                        ),
                      ),
                    ]),
                  if (_gallery.length < 8)
                    InkWell(
                      borderRadius: BorderRadius.circular(Radii.sm),
                      onTap: _uploading ? null : _addGallery,
                      child: Container(
                        decoration: BoxDecoration(color: AppColors.slate50, borderRadius: BorderRadius.circular(Radii.sm), border: Border.all(color: AppColors.slate200)),
                        child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(LucideIcons.imagePlus, color: AppColors.slate500), SizedBox(height: 4), Text('Add', style: TextStyle(fontSize: 12, color: AppColors.slate500))]),
                      ),
                    ),
                ],
              ),
            ]),

            // ── Links ──
            _section('Links & social', null, [
              _field('google_review_link', 'Google review link', icon: LucideIcons.star, keyboard: url),
              _field('website', 'Website', icon: LucideIcons.globe, keyboard: url),
              _field('portfolio_url', 'Portfolio', icon: LucideIcons.briefcase, keyboard: url),
              _field('instagram', 'Instagram', icon: LucideIcons.camera, keyboard: url),
              _field('facebook_url', 'Facebook', icon: LucideIcons.thumbsUp, keyboard: url),
              _field('x_url', 'X (Twitter)', icon: LucideIcons.atSign, keyboard: url),
              _field('linkedin_url', 'LinkedIn', icon: LucideIcons.link, keyboard: url),
            ]),
          ],
        ),
        Positioned(
          left: Space.page,
          right: Space.page,
          bottom: Space.lg,
          child: SafeArea(top: false, child: GradientButton(label: 'Save profile', icon: LucideIcons.check, loading: _saving, onPressed: _saving ? null : _save)),
        ),
      ]),
    );
  }

  String? _coord(String? v, double limit) {
    final s = v?.trim() ?? '';
    if (s.isEmpty) return null;
    final n = double.tryParse(s);
    return n == null || n.abs() > limit ? 'Invalid' : null;
  }

  Widget _hoursRow(String key, String label) {
    final h = _hours[key]!;
    final style = TextButton.styleFrom(minimumSize: const Size(0, 36), padding: const EdgeInsets.symmetric(horizontal: 8));
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(children: [
        SizedBox(width: 92, child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600))),
        Switch(
          value: !h.closed,
          onChanged: (open) => setState(() {
            h.closed = !open;
            if (open) {
              h.open ??= const TimeOfDay(hour: 9, minute: 0);
              h.close ??= const TimeOfDay(hour: 21, minute: 0);
            }
          }),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: h.closed
              ? const Text('Closed', style: TextStyle(color: AppColors.slate400))
              : Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                  TextButton(style: style, onPressed: () => _pickTime(key, true), child: Text(h.open == null ? 'Open' : h.open!.format(context))),
                  const Text('–'),
                  TextButton(style: style, onPressed: () => _pickTime(key, false), child: Text(h.close == null ? 'Close' : h.close!.format(context))),
                ]),
        ),
      ]),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// System settings — the web dashboard's "System settings" tab.
// ═══════════════════════════════════════════════════════════════════════════

class SystemSettingsScreen extends ConsumerWidget {
  const SystemSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(merchantSettingsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('System settings')),
      body: RefreshIndicator(
        color: AppColors.blue,
        onRefresh: () async => ref.invalidate(merchantSettingsProvider),
        child: settings.when(
          loading: () => ListView(padding: const EdgeInsets.all(Space.page), children: const [SkeletonCard(height: 120), SizedBox(height: Space.lg), SkeletonCard(height: 220)]),
          error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(merchantSettingsProvider)),
          data: (s) => _SystemSettingsBody(s: s),
        ),
      ),
    );
  }
}

class _SystemSettingsBody extends ConsumerWidget {
  const _SystemSettingsBody({required this.s});
  final Map<String, dynamic> s;

  MerchantRepository _repo(WidgetRef ref) => ref.read(merchantRepositoryProvider)!;

  Future<void> _run(BuildContext context, WidgetRef ref, Future<void> Function() call, String done, {bool refreshSession = false}) async {
    try {
      await call();
      ref.invalidate(merchantSettingsProvider);
      if (refreshSession) await ref.read(sessionProvider.notifier).refresh();
      if (context.mounted) showToast(context, done);
    } on ApiException catch (e) {
      if (context.mounted) showToast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currency = toStr(s['currency']);
    final cur = currency ?? '₹';
    final reward = mapOf(s['reward']);
    final pv = toInt(reward['point_value'], 1) < 1 ? 1 : toInt(reward['point_value'], 1);
    final vpp = toDouble(reward['value_per_point']) ?? 0;
    final redeem = mapOf(s['redeem_rules']);
    final minPts = toInt(redeem['minimum_redeem_points']);
    final maxPts = redeem['maximum_redeem_points_per_bill'] == null ? null : toInt(redeem['maximum_redeem_points_per_bill']);
    final maxPct = toDouble(redeem['redeem_percentage_limit']);
    final notif = mapOf(s['notifications']);
    final seg = mapOf(s['customer_segments']);
    final reviewPts = toInt(s['google_review_point']);
    final tax = toDouble(s['tax']) ?? 0;

    String num0(double v) => v % 1 == 0 ? v.toInt().toString() : v.toString();
    final redeemParts = [
      minPts > 0 ? 'Min $minPts pts' : 'No minimum',
      if (maxPts != null) 'max $maxPts pts/bill',
      if (maxPct != null) 'up to ${num0(maxPct)}% of bill',
    ];
    final segSet = seg.values.where((v) => v != null).length;

    Widget tile({required IconData icon, required String title, required String subtitle, VoidCallback? onTap, Widget? trailing, Color? iconColor}) => ListTile(
          leading: Icon(icon, size: 20, color: iconColor),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(subtitle, style: const TextStyle(color: AppColors.slate500, fontSize: 12)),
          trailing: trailing ?? (onTap == null ? null : const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.slate400)),
          onTap: onTap,
        );

    Widget toggle({required IconData icon, required String title, required String subtitle, required bool value, required ValueChanged<bool> onChanged}) => SwitchListTile(
          secondary: Icon(icon, size: 20),
          value: value,
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(subtitle, style: const TextStyle(color: AppColors.slate500, fontSize: 12)),
          onChanged: onChanged,
        );

    // Transparent Material so list rows paint their ink on the card, not behind it.
    Widget card(List<Widget> children) => SurfaceCard(padding: const EdgeInsets.symmetric(vertical: 4), child: Material(type: MaterialType.transparency, child: Column(children: children)));

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, 120),
      children: [
        const SectionHeader(title: 'Visibility', padding: EdgeInsets.only(top: Space.md, bottom: Space.md)),
        card([
          toggle(
            icon: LucideIcons.store,
            title: 'Listed in the customer app',
            subtitle: 'Shoppers nearby can discover your shop',
            value: toBool(s['is_public'] ?? true),
            onChanged: (v) => _run(context, ref, () => _repo(ref).setPublicListing(v), v ? 'Your shop is now visible to customers.' : 'Your shop is hidden from discovery.'),
          ),
        ]),

        const SectionHeader(title: 'Points & money', padding: EdgeInsets.only(top: Space.xl, bottom: Space.md)),
        card([
          tile(
            icon: LucideIcons.banknote,
            title: 'Currency',
            subtitle: currency == null ? 'Not set · tap to choose' : '$currency · locked once set (contact support to change)',
            onTap: currency == null ? () => _pickCurrency(context, ref) : null,
            trailing: currency == null ? null : const Icon(LucideIcons.lock, size: 16, color: AppColors.slate400),
          ),
          tile(
            icon: LucideIcons.coins,
            title: 'Point value',
            subtitle: '$pv point${pv == 1 ? '' : 's'} = ${Fmt.money(vpp * pv, currency: cur, compactDecimals: false)}',
            onTap: () => _editPointValue(context, ref, pv, vpp, cur),
          ),
          tile(
            icon: LucideIcons.ticketCheck,
            title: 'Redeem rules',
            subtitle: redeemParts.join(' · '),
            onTap: () => _editRedeemRules(context, ref, minPts, maxPts, maxPct),
          ),
          tile(
            icon: LucideIcons.percent,
            title: 'Tax on bills',
            subtitle: tax <= 0 ? 'Off · bills are recorded as entered' : '${num0(tax)}% added on itemised bills',
            onTap: () => showTaxSheet(context, ref, current: toDouble(s['tax']), currentLines: listOfMaps(s['tax_lines']).map(TaxLine.fromJson).toList()),
          ),
          tile(
            icon: LucideIcons.star,
            title: 'Google review points',
            subtitle: reviewPts > 0 ? '$reviewPts points for a Google review' : 'Off · no points for reviews',
            onTap: () => _editGoogleReview(context, ref, reviewPts),
          ),
        ]),

        const SectionHeader(title: 'Customers', padding: EdgeInsets.only(top: Space.xl, bottom: Space.md)),
        card([
          tile(
            icon: LucideIcons.chartPie,
            title: 'Customer segments',
            subtitle: segSet == 0 ? 'Using defaults · tap to set your thresholds' : 'High/low value, repeat and inactive thresholds',
            onTap: () => _editSegments(context, ref, seg, cur),
          ),
        ]),

        const SectionHeader(title: 'Notifications', padding: EdgeInsets.only(top: Space.xl, bottom: Space.md)),
        card([
          toggle(
            icon: LucideIcons.messageSquare,
            title: 'SMS to customers',
            subtitle: 'Uses SMS credits',
            value: toBool(notif['sms_enabled'] ?? true),
            onChanged: (v) => _run(context, ref, () => _repo(ref).setNotification('sms', v), 'SMS notifications ${v ? 'on' : 'off'}'),
          ),
          toggle(
            icon: LucideIcons.mail,
            title: 'Email to customers',
            subtitle: 'Uses email credits',
            value: toBool(notif['email_enabled'] ?? true),
            onChanged: (v) => _run(context, ref, () => _repo(ref).setNotification('email', v), 'Email notifications ${v ? 'on' : 'off'}'),
          ),
          toggle(
            icon: LucideIcons.messageCircle,
            title: 'WhatsApp to customers',
            subtitle: 'Uses WhatsApp credits',
            value: toBool(notif['whatsapp_enabled'] ?? true),
            onChanged: (v) => _run(context, ref, () => _repo(ref).setNotification('whatsapp', v), 'WhatsApp notifications ${v ? 'on' : 'off'}'),
          ),
          toggle(
            icon: LucideIcons.fileChartColumn,
            title: 'Daily report',
            subtitle: 'A summary of the day sent to you',
            value: toBool(s['daily_report_enabled']),
            onChanged: (v) => _run(context, ref, () => _repo(ref).setDailyReport(v), 'Daily report ${v ? 'on' : 'off'}'),
          ),
        ]),
      ],
    );
  }

  Future<void> _pickCurrency(BuildContext context, WidgetRef ref) async {
    List<Map<String, dynamic>> list;
    try {
      list = await _repo(ref).currencies();
    } on ApiException catch (e) {
      if (context.mounted) showToast(context, e.message, error: true);
      return;
    }
    if (!context.mounted) return;
    final picked = await showAppSheet<String>(
      context,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.only(top: Space.sm, bottom: Space.xs), child: Text('Currency', style: Theme.of(context).textTheme.headlineSmall)),
        const Text('This cannot be changed later from the app.', style: TextStyle(color: AppColors.slate500)),
        const SizedBox(height: Space.sm),
        for (final c in list)
          ListTile(
            title: Text(toStr(c['code']) ?? ''),
            trailing: Text(toStr(c['symbol']) ?? '', style: const TextStyle(fontWeight: FontWeight.w700)),
            onTap: () => Navigator.pop(context, toStr(c['symbol']) ?? toStr(c['code'])),
          ),
      ]),
    );
    if (picked == null || !context.mounted) return;
    await _run(context, ref, () => _repo(ref).setCurrency(picked), 'Currency set to $picked', refreshSession: true);
  }

  Future<void> _editPointValue(BuildContext context, WidgetRef ref, int pv, double vpp, String currency) async {
    final worth = vpp * pv;
    final values = await _numberSheet(context, title: 'Point value', subtitle: 'What points are worth when redeemed. Example: 100 points = ₹10.', fields: [
      _NumField('points', 'Points', '$pv', decimal: false, required: true),
      _NumField('worth', 'Worth ($currency)', worth % 1 == 0 ? worth.toInt().toString() : worth.toStringAsFixed(2), required: true),
    ]);
    if (values == null || !context.mounted) return;
    final p = values['points']!.toInt();
    final v = values['worth']!.toDouble();
    if (p < 1 || v < 0.01) return showToast(context, 'Enter at least 1 point and a value above 0.', error: true);
    await _run(context, ref, () => _repo(ref).updateRewardSettings(pointValue: p, valuePerPoint: v), 'Point value updated', refreshSession: true);
  }

  Future<void> _editRedeemRules(BuildContext context, WidgetRef ref, int minPts, int? maxPts, double? maxPct) async {
    final values = await _numberSheet(context, title: 'Redeem rules', subtitle: 'Limits on how customers spend points at the counter. Leave a limit empty for no limit.', fields: [
      _NumField('min', 'Minimum points to redeem', '$minPts', decimal: false, required: true),
      _NumField('max', 'Max points per bill', maxPts?.toString() ?? '', decimal: false),
      _NumField('pct', 'Max % of the bill paid with points', maxPct == null ? '' : (maxPct % 1 == 0 ? maxPct.toInt().toString() : '$maxPct')),
    ]);
    if (values == null || !context.mounted) return;
    final pct = values['pct'];
    if (pct != null && pct > 100) return showToast(context, 'The percentage can be at most 100.', error: true);
    final max = values['max']?.toInt();
    await _run(
      context,
      ref,
      () => _repo(ref).updateRedeemRules(minimumPoints: values['min']!.toInt(), maxPointsPerBill: max == null || max < 1 ? null : max, maxPercentOfBill: pct?.toDouble()),
      'Redeem rules updated',
    );
  }

  Future<void> _editGoogleReview(BuildContext context, WidgetRef ref, int current) async {
    final values = await _numberSheet(context, title: 'Google review points', subtitle: 'Points a customer gets for leaving a Google review. 0 turns it off.', fields: [
      _NumField('pts', 'Points', '$current', decimal: false, required: true),
    ]);
    if (values == null || !context.mounted) return;
    await _run(context, ref, () => _repo(ref).setGoogleReviewPoints(values['pts']!.toInt()), 'Google review points updated');
  }

  Future<void> _editSegments(BuildContext context, WidgetRef ref, Map<String, dynamic> seg, String currency) async {
    String v(String k) => seg[k] == null ? '' : toStr(seg[k])!.replaceAll(RegExp(r'\.0+$'), '');
    final values = await _numberSheet(context, title: 'Customer segments', subtitle: 'How customers are grouped in reports and campaigns.', fields: [
      _NumField('high_value_spent', 'High-value customer spend ($currency)', v('high_value_spent')),
      _NumField('low_value_spent', 'Low-value customer spend ($currency)', v('low_value_spent')),
      _NumField('high_repeat_purchases', 'High repeat purchases', v('high_repeat_purchases'), decimal: false),
      _NumField('low_repeat_purchases', 'Low repeat purchases', v('low_repeat_purchases'), decimal: false),
      _NumField('inactive_months', 'Inactive after (months)', v('inactive_months'), decimal: false),
    ]);
    if (values == null || !context.mounted) return;
    final months = values['inactive_months'];
    if (months != null && months < 1) return showToast(context, 'Inactive months must be at least 1.', error: true);
    await _run(context, ref, () => _repo(ref).updateCustomerSegments(values), 'Customer segments updated');
  }
}

class _NumField {
  const _NumField(this.key, this.label, this.initial, {this.decimal = true, this.required = false});
  final String key;
  final String label;
  final String initial;
  final bool decimal;
  final bool required;
}

/// Bottom sheet with a few number fields. Returns key → value (null when left empty), or null when dismissed.
Future<Map<String, num?>?> _numberSheet(BuildContext context, {required String title, required String subtitle, required List<_NumField> fields}) async {
  final controllers = {for (final f in fields) f.key: TextEditingController(text: f.initial)};
  num? parse(_NumField f) {
    final t = controllers[f.key]!.text.trim();
    if (t.isEmpty) return null;
    return f.decimal ? double.tryParse(t) : int.tryParse(t);
  }

  final ok = await showAppSheet<bool>(
    context,
    child: StatefulBuilder(builder: (ctx, setS) {
      final valid = fields.every((f) {
        final t = controllers[f.key]!.text.trim();
        if (t.isEmpty) return !f.required;
        return parse(f) != null;
      });
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.only(top: Space.sm, bottom: Space.xs), child: Text(title, style: Theme.of(ctx).textTheme.headlineSmall)),
        Text(subtitle, style: const TextStyle(color: AppColors.slate500)),
        const SizedBox(height: Space.lg),
        for (final f in fields)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.md),
            child: TextField(
              controller: controllers[f.key],
              keyboardType: TextInputType.numberWithOptions(decimal: f.decimal),
              inputFormatters: [f.decimal ? FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')) : FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(labelText: f.label),
              onChanged: (_) => setS(() {}),
            ),
          ),
        const SizedBox(height: Space.sm),
        GradientButton(label: 'Save', onPressed: valid ? () => Navigator.pop(ctx, true) : null),
      ]);
    }),
  );
  final result = ok == true ? {for (final f in fields) f.key: parse(f)} : null;
  for (final c in controllers.values) {
    c.dispose();
  }
  return result;
}
