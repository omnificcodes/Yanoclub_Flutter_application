import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/motion.dart';
import '../../shared/repositories/auth_repository.dart';
import '../merchant/industry.dart';
import 'session_controller.dart';

/// Register a shop: pick the industry first (it personalises the POS), then
/// the account details. Uses the existing /api/signup owner contract.
class BusinessRegisterScreen extends ConsumerStatefulWidget {
  const BusinessRegisterScreen({super.key});
  @override
  ConsumerState<BusinessRegisterScreen> createState() => _BusinessRegisterScreenState();
}

class _BusinessRegisterScreenState extends ConsumerState<BusinessRegisterScreen> {
  int _step = 0;
  IndustryTheme? _industry;
  final _business = TextEditingController();
  final _owner = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  Country _country = Country.fallback.first;
  bool _busy = false;
  bool _showPassword = false;
  String? _error;
  Map<String, String> _fieldErrors = const {};

  @override
  void dispose() {
    for (final c in [_business, _owner, _email, _phone, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  String get _digits => _phone.text.replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp(r'^0+'), '');

  bool get _formOk => _business.text.trim().length >= 2 && _owner.text.trim().length >= 2 && _email.text.contains('@') && _digits.length == _country.length && _password.text.length >= 6 && _password.text.length <= 12;

  Future<void> _submit() async {
    setState(() { _busy = true; _error = null; _fieldErrors = const {}; });
    try {
      final auth = ref.read(authRepositoryProvider);
      final r = await auth.registerBusiness(
        businessName: _business.text.trim(),
        ownerName: _owner.text.trim(),
        email: _email.text.trim().toLowerCase(),
        phone: _digits,
        countryCode: _country.dialCode,
        password: _password.text,
      );
      await ref.read(sessionProvider.notifier).establish(r.token!, null);
      // Industry drives the POS personalisation; set it right after the account exists.
      if (_industry != null) {
        try {
          await ref.read(merchantRepositoryProvider)!.setIndustry(_industry!.slug);
          await ref.read(sessionProvider.notifier).refresh();
        } catch (_) {
          // Not fatal: can be changed from the Shop tab.
        }
      }
      Haptics.success();
      if (mounted) context.go('/merchant');
    } on ApiException catch (e) {
      setState(() {
        _error = e.message;
        _fieldErrors = {for (final k in (e.errors ?? {}).keys) k: e.errors![k]!.first};
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        leading: IconButton(icon: Icon(_step == 0 ? LucideIcons.x : LucideIcons.arrowLeft), onPressed: () => _step == 0 ? (context.canPop() ? context.pop() : context.go('/')) : setState(() => _step = 0)),
        title: Text(_step == 0 ? 'Register your business' : 'Your account'),
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 240),
        child: _step == 0 ? _industryStep(t) : _detailsStep(t),
      ),
    );
  }

  Widget _industryStep(TextTheme t) {
    final themes = IndustryTheme.all;
    return Column(
      key: const ValueKey(0),
      children: [
        Expanded(
          child: CustomScrollView(slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Space.page, Space.sm, Space.page, Space.lg),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('What kind of business is it?', style: t.headlineMedium),
                  const SizedBox(height: 6),
                  Text('We tailor your POS, stamp cards and starter campaigns to it. You can change this later.', style: t.bodyMedium?.copyWith(color: AppColors.slate500)),
                ]),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: Space.page),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 10, crossAxisSpacing: 10, mainAxisExtent: 104),
                delegate: SliverChildBuilderDelegate(
                  (_, i) {
                    final th = themes[i];
                    final selected = _industry?.slug == th.slug;
                    return FadeSlideIn(
                      index: i,
                      child: PressScale(
                        onTap: () {
                          Haptics.select();
                          setState(() => _industry = th);
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: selected ? th.accentSoft : Colors.white,
                            borderRadius: BorderRadius.circular(Radii.lg),
                            border: Border.all(color: selected ? th.accent : AppColors.hairline, width: selected ? 1.6 : 1),
                            boxShadow: Shadows.card,
                          ),
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Container(width: 40, height: 40, decoration: BoxDecoration(color: th.accentSoft, borderRadius: BorderRadius.circular(13)), child: Icon(th.icon, color: th.accent, size: 20)),
                            const SizedBox(height: 8),
                            Text(th.label, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: selected ? th.accent : AppColors.slate700, height: 1.15)),
                          ]),
                        ),
                      ),
                    );
                  },
                  childCount: themes.length,
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: Space.xl)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.page),
          child: GradientButton(label: _industry == null ? 'Choose an industry' : 'Continue as ${_industry!.label}', icon: LucideIcons.arrowRight, gradient: _industry?.gradient ?? AppColors.brandGradient, onPressed: _industry == null ? null : () => setState(() => _step = 1)),
        ),
      ],
    );
  }

  Widget _detailsStep(TextTheme t) {
    final th = _industry ?? IndustryTheme.of(null);
    InputDecoration dec(String label, IconData icon, {String? field, String? helper}) => InputDecoration(labelText: label, prefixIcon: Icon(icon, size: 20), errorText: field == null ? null : _fieldErrors[field], helperText: helper);
    return ListView(
      key: const ValueKey(1),
      padding: const EdgeInsets.all(Space.page),
      children: [
        Container(
          padding: const EdgeInsets.all(Space.md),
          decoration: BoxDecoration(color: th.accentSoft, borderRadius: BorderRadius.circular(Radii.md)),
          child: Row(children: [Icon(th.icon, color: th.accent, size: 20), const SizedBox(width: 10), Expanded(child: Text('${th.label} · ${th.tagline}', style: t.bodySmall?.copyWith(color: th.accent, fontWeight: FontWeight.w700)))]),
        ),
        const SizedBox(height: Space.lg),
        if (_error != null) Padding(padding: const EdgeInsets.only(bottom: Space.md), child: Container(padding: const EdgeInsets.all(Space.md), decoration: BoxDecoration(color: AppColors.dangerSoft, borderRadius: BorderRadius.circular(Radii.md)), child: Text(_error!, style: const TextStyle(color: AppColors.slate800, fontWeight: FontWeight.w600, fontSize: 13.5)))),
        TextField(controller: _business, textCapitalization: TextCapitalization.words, decoration: dec('Business name', LucideIcons.store, field: 'industry'), onChanged: (_) => setState(() {})),
        const SizedBox(height: Space.md),
        TextField(controller: _owner, textCapitalization: TextCapitalization.words, decoration: dec('Your name', LucideIcons.user, field: 'name'), onChanged: (_) => setState(() {})),
        const SizedBox(height: Space.md),
        TextField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: dec('Email', LucideIcons.mail, field: 'email', helper: 'Used to sign in to the web dashboard'), onChanged: (_) => setState(() {})),
        const SizedBox(height: Space.md),
        Row(children: [
          InkWell(
            borderRadius: BorderRadius.circular(Radii.md),
            onTap: () async {
              final c = await showAppSheet<Country>(context, child: Column(children: [for (final c in Country.fallback) ListTile(leading: Text(c.flag, style: const TextStyle(fontSize: 22)), title: Text(c.name), trailing: Text('+${c.dialCode}'), onTap: () => Navigator.pop(context, c))]));
              if (c != null) setState(() => _country = c);
            },
            child: Container(height: 56, padding: const EdgeInsets.symmetric(horizontal: 12), decoration: BoxDecoration(border: Border.all(color: AppColors.slate200), borderRadius: BorderRadius.circular(Radii.md)), child: Row(children: [Text(_country.flag, style: const TextStyle(fontSize: 20)), const SizedBox(width: 4), Text('+${_country.dialCode}', style: const TextStyle(fontWeight: FontWeight.w700))])),
          ),
          const SizedBox(width: Space.sm),
          Expanded(child: TextField(controller: _phone, keyboardType: TextInputType.phone, inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(_country.length + 1)], decoration: dec('Mobile number', LucideIcons.smartphone, field: 'phone'), onChanged: (_) => setState(() {}))),
        ]),
        const SizedBox(height: Space.md),
        TextField(
          controller: _password,
          obscureText: !_showPassword,
          decoration: dec('Password', LucideIcons.lock, field: 'password', helper: '6 to 12 characters').copyWith(suffixIcon: IconButton(icon: Icon(_showPassword ? LucideIcons.eyeOff : LucideIcons.eye, size: 18), onPressed: () => setState(() => _showPassword = !_showPassword))),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: Space.xl),
        GradientButton(label: 'Create my shop', icon: LucideIcons.partyPopper, loading: _busy, gradient: th.gradient, onPressed: _formOk ? _submit : null),
        const SizedBox(height: Space.md),
        Text('By continuing you agree to YanoClub\'s Terms and Privacy Policy. Your shop starts on the free plan.', textAlign: TextAlign.center, style: t.bodySmall?.copyWith(color: AppColors.slate400)),
      ],
    );
  }
}
