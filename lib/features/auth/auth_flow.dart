import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../shared/repositories/auth_repository.dart';
import 'auth_shell.dart';
import 'session_controller.dart';

/// Where to go after signing in. Set by whoever triggered the prompt.
final postLoginRedirectProvider = NotifierProvider<_RedirectNotifier, String?>(_RedirectNotifier.new);

class _RedirectNotifier extends Notifier<String?> {
  @override
  String? build() => null;
  void set(String? path) => state = path;
}

/// Opens the sign-in flow for a guest who tapped something private.
/// Returns true once signed in; the caller can then continue the action.
Future<bool> requireSignIn(BuildContext context, WidgetRef ref, {String? reason, String? returnTo}) async {
  if (ref.read(sessionProvider).value != null) return true;
  final go = await showAppSheet<bool>(context, child: _SignInPrompt(reason: reason));
  if (go != true || !context.mounted) return false;
  ref.read(postLoginRedirectProvider.notifier).set(returnTo);
  await context.push('/auth');
  return ref.read(sessionProvider).value != null;
}

class _SignInPrompt extends StatelessWidget {
  const _SignInPrompt({this.reason});
  final String? reason;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Space.sm),
        Container(
          width: 64, height: 64,
          decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(20)),
          child: const Icon(LucideIcons.sparkles, color: Colors.white, size: 28),
        ),
        const SizedBox(height: Space.lg),
        Text('Join YanoClub', style: t.headlineSmall),
        const SizedBox(height: Space.sm),
        Text(reason ?? 'Sign in with your mobile number to collect points, stamps and rewards at your favourite shops.', style: t.bodyMedium?.copyWith(color: AppColors.slate500)),
        const SizedBox(height: Space.xxl),
        GradientButton(label: 'Continue with mobile number', icon: LucideIcons.smartphone, onPressed: () => Navigator.of(context).pop(true)),
        const SizedBox(height: Space.sm),
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Not now')),
      ],
    );
  }
}

// ── Phone → OTP → profile ──────────────────────────────────────────────────

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});
  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

enum _Step { phone, otp, profile, password }

class _AuthScreenState extends ConsumerState<AuthScreen> {
  _Step _step = _Step.phone;
  List<Country> _countries = Country.fallback;
  Country _country = Country.fallback.first;
  final _phone = TextEditingController();
  final _otp = TextEditingController();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _otpFocus = FocusNode();

  bool _busy = false;
  String? _error;
  OtpSendResult? _sent;
  String? _signupToken;
  int _resendIn = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    ref.read(authRepositoryProvider).countries().then((c) {
      if (mounted) {
        setState(() {
          _countries = c;
          _country = c.firstWhere((x) => x.dialCode == _country.dialCode, orElse: () => c.first);
        });
      }
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    _phone.dispose();
    _otp.dispose();
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _otpFocus.dispose();
    super.dispose();
  }

  String get _digits => _phone.text.replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp(r'^0+'), '');
  bool get _phoneValid => _digits.length == _country.length;

  void _startCountdown(int seconds) {
    _timer?.cancel();
    setState(() => _resendIn = seconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      if (_resendIn <= 1) {
        t.cancel();
        setState(() => _resendIn = 0);
      } else {
        setState(() => _resendIn--);
      }
    });
  }

  Future<void> _run(Future<void> Function() fn) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await fn();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
      if (e.isRateLimited && e.retryAfter != null) _startCountdown(e.retryAfter!);
    } catch (_) {
      if (mounted) setState(() => _error = 'Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendOtp() => _run(() async {
        final r = await ref.read(authRepositoryProvider).sendOtp(countryCode: _country.dialCode, phone: _digits);
        setState(() {
          _sent = r;
          _step = _Step.otp;
          _otp.clear();
        });
        _startCountdown(r.resendSeconds);
        Haptics.light();
        Future.delayed(const Duration(milliseconds: 300), () => _otpFocus.requestFocus());
      });

  Future<void> _verify() => _run(() async {
        final r = await ref.read(authRepositoryProvider).verifyOtp(countryCode: _country.dialCode, phone: _digits, otp: _otp.text.trim());
        if (r.requiresProfile) {
          setState(() {
            _signupToken = r.signupToken;
            _step = _Step.profile;
          });
          return;
        }
        await _finish(r);
      });

  Future<void> _complete() => _run(() async {
        final r = await ref.read(authRepositoryProvider).completeSignup(signupToken: _signupToken!, name: _name.text.trim(), email: _email.text.trim());
        await _finish(r);
      });

  Future<void> _passwordLogin() => _run(() async {
        final r = await ref.read(authRepositoryProvider).loginWithPassword(email: _email.text.trim(), password: _password.text);
        await _finish(r);
      });

  Future<void> _finish(OtpVerifyResult r) async {
    await ref.read(sessionProvider.notifier).establish(r.token!, r.session);
    Haptics.success();
    if (!mounted) return;
    final session = ref.read(sessionProvider).value;
    final redirect = ref.read(postLoginRedirectProvider);
    ref.read(postLoginRedirectProvider.notifier).set(null);
    // Always `go`: the router also redirects away from /auth when the session
    // changes, and a pop racing that redirect leaves a stale auth page on screen.
    if (session?.isMerchant == true) {
      context.go('/merchant');
    } else {
      context.go(redirect ?? '/');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return AuthShell(
      leadingIcon: _step == _Step.phone ? LucideIcons.x : LucideIcons.arrowLeft,
      onLeading: () {
        if (_step == _Step.otp || _step == _Step.password) {
          setState(() { _step = _Step.phone; _error = null; });
        } else if (_step == _Step.profile) {
          setState(() { _step = _Step.otp; _error = null; });
        } else if (context.canPop()) {
          context.pop();
        } else {
          context.go('/');
        }
      },
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        switchInCurve: Curves.easeOutCubic,
        transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0.04, 0), end: Offset.zero).animate(a), child: c)),
        child: KeyedSubtree(key: ValueKey(_step), child: switch (_step) {
          _Step.phone => _phoneStep(t),
          _Step.otp => _otpStep(t),
          _Step.profile => _profileStep(t),
          _Step.password => _passwordStep(t),
        }),
      ),
    );
  }

  Widget _errorBox() => _error == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: Space.lg),
          child: Container(
            padding: const EdgeInsets.all(Space.md),
            decoration: BoxDecoration(color: AppColors.dangerSoft, borderRadius: BorderRadius.circular(Radii.md)),
            child: Row(children: [
              const Icon(LucideIcons.circleAlert, color: AppColors.danger, size: 18),
              const SizedBox(width: Space.sm),
              Expanded(child: Text(_error!, style: const TextStyle(color: AppColors.slate800, fontWeight: FontWeight.w600, fontSize: 13.5))),
            ]),
          ),
        );

  Widget _phoneStep(TextTheme t) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Center(child: AuthMark()),
        const SizedBox(height: Space.xl),
        Text('Enter your mobile number', textAlign: TextAlign.center, style: t.headlineMedium?.copyWith(fontSize: 24)),
        const SizedBox(height: Space.sm),
        Text('We\'ll send a one-time code on WhatsApp or SMS.\nNo password needed.', textAlign: TextAlign.center, style: t.bodyMedium?.copyWith(color: AppColors.slate500, height: 1.45)),
        const SizedBox(height: Space.xl),
        _errorBox(),
        Row(
          children: [
            _CountryPicker(countries: _countries, selected: _country, onChanged: (c) => setState(() => _country = c)),
            const SizedBox(width: Space.sm),
            Expanded(
              child: TextField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                autofocus: true,
                textInputAction: TextInputAction.done,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(_country.length + 1)],
                style: t.titleMedium?.copyWith(fontSize: 18, letterSpacing: 0.5),
                decoration: const InputDecoration(hintText: 'Mobile number', prefixIcon: Icon(LucideIcons.smartphone, size: 20)),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _phoneValid ? _sendOtp() : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.xl),
        GradientButton(label: 'Send code', icon: LucideIcons.arrowRight, loading: _busy, onPressed: _phoneValid ? _sendOtp : null),
        const SizedBox(height: Space.lg),
        const OrDivider(),
        const SizedBox(height: Space.sm),
        AuthLink(icon: LucideIcons.mail, label: 'Sign in with email & password', onTap: () => setState(() { _step = _Step.password; _error = null; })),
        AuthLink(icon: LucideIcons.store, label: 'Register your business on YanoClub', onTap: () => context.push('/auth/register-business')),
        const SizedBox(height: Space.md),
        Text.rich(
          TextSpan(text: 'By continuing you agree to ', children: [
            TextSpan(text: 'YanoClub\'s Terms', style: TextStyle(color: AppColors.slate700, fontWeight: FontWeight.w600)),
            const TextSpan(text: ' and '),
            TextSpan(text: 'Privacy Policy', style: TextStyle(color: AppColors.slate700, fontWeight: FontWeight.w600)),
            const TextSpan(text: '.'),
          ]),
          textAlign: TextAlign.center,
          style: t.bodySmall?.copyWith(color: AppColors.slate400),
        ),
      ],
    );
  }

  Widget _otpStep(TextTheme t) {
    final sent = _sent;
    final via = [if (sent?.sentOnWhatsApp == true) 'WhatsApp', if (sent?.sentOnSms == true) 'SMS', if (sent?.sentOnEmail == true) 'email'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Center(child: AuthMark(size: 72)),
        const SizedBox(height: Space.lg),
        Text('Enter the 6-digit code', textAlign: TextAlign.center, style: t.headlineMedium?.copyWith(fontSize: 24)),
        const SizedBox(height: Space.sm),
        Text('Sent to ${sent?.masked ?? ''}${via.isEmpty ? '' : ' on ${via.join(' and ')}'}. It expires in ${sent?.expiryMinutes ?? 5} minutes.', style: t.bodyMedium?.copyWith(color: AppColors.slate500)),
        const SizedBox(height: Space.xxl),
        _errorBox(),
        OtpInput(controller: _otp, focusNode: _otpFocus, onCompleted: (_) => _busy ? null : _verify(), onChanged: () => setState(() {})),
        const SizedBox(height: Space.xl),
        GradientButton(label: 'Verify', icon: LucideIcons.shieldCheck, loading: _busy, onPressed: _otp.text.length == 6 ? _verify : null),
        const SizedBox(height: Space.lg),
        Center(
          child: _resendIn > 0
              ? Text('Resend code in ${_resendIn}s', style: t.bodySmall?.copyWith(color: AppColors.slate400))
              : TextButton(onPressed: _busy ? null : _sendOtp, child: const Text('Resend code')),
        ),
      ],
    );
  }

  Widget _profileStep(TextTheme t) {
    final ok = _name.text.trim().length >= 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Pill('Number verified', color: AppColors.successSoft, textColor: AppColors.success, icon: LucideIcons.badgeCheck),
        const SizedBox(height: Space.lg),
        Text('What should we call you?', style: t.headlineMedium),
        const SizedBox(height: Space.sm),
        Text('Shops will see this name when you earn rewards.', style: t.bodyMedium?.copyWith(color: AppColors.slate500)),
        const SizedBox(height: Space.xxl),
        _errorBox(),
        TextField(controller: _name, autofocus: true, textCapitalization: TextCapitalization.words, textInputAction: TextInputAction.next, decoration: const InputDecoration(hintText: 'Your name', prefixIcon: Icon(LucideIcons.user, size: 20)), onChanged: (_) => setState(() {})),
        const SizedBox(height: Space.md),
        TextField(controller: _email, keyboardType: TextInputType.emailAddress, textInputAction: TextInputAction.done, decoration: const InputDecoration(hintText: 'Email (optional)', prefixIcon: Icon(LucideIcons.mail, size: 20)), onSubmitted: (_) => ok ? _complete() : null),
        const SizedBox(height: Space.xl),
        GradientButton(label: 'Create my account', icon: LucideIcons.partyPopper, loading: _busy, onPressed: ok ? _complete : null),
      ],
    );
  }

  Widget _passwordStep(TextTheme t) {
    final ok = _email.text.contains('@') && _password.text.length >= 6;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Center(child: AuthMark(size: 72)),
        const SizedBox(height: Space.lg),
        Text('Business sign in', textAlign: TextAlign.center, style: t.headlineMedium?.copyWith(fontSize: 24)),
        const SizedBox(height: Space.sm),
        Text('Use the email and password from your YanoClub dashboard.', style: t.bodyMedium?.copyWith(color: AppColors.slate500)),
        const SizedBox(height: Space.xxl),
        _errorBox(),
        TextField(controller: _email, keyboardType: TextInputType.emailAddress, autofocus: true, textInputAction: TextInputAction.next, decoration: const InputDecoration(hintText: 'Email', prefixIcon: Icon(LucideIcons.mail, size: 20)), onChanged: (_) => setState(() {})),
        const SizedBox(height: Space.md),
        TextField(controller: _password, obscureText: true, textInputAction: TextInputAction.done, decoration: const InputDecoration(hintText: 'Password', prefixIcon: Icon(LucideIcons.lock, size: 20)), onChanged: (_) => setState(() {}), onSubmitted: (_) => ok ? _passwordLogin() : null),
        const SizedBox(height: Space.xl),
        GradientButton(label: 'Sign in', icon: LucideIcons.logOut, loading: _busy, onPressed: ok ? _passwordLogin : null),
      ],
    );
  }
}

class _CountryPicker extends StatelessWidget {
  const _CountryPicker({required this.countries, required this.selected, required this.onChanged});
  final List<Country> countries;
  final Country selected;
  final ValueChanged<Country> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(Radii.md),
      onTap: () async {
        final c = await showAppSheet<Country>(
          context,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(padding: const EdgeInsets.symmetric(vertical: Space.md), child: Text('Country', style: Theme.of(context).textTheme.titleLarge)),
              for (final c in countries)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Text(c.flag, style: const TextStyle(fontSize: 24)),
                  title: Text(c.name),
                  trailing: Text('+${c.dialCode}', style: const TextStyle(color: AppColors.slate500, fontWeight: FontWeight.w700)),
                  selected: c.dialCode == selected.dialCode,
                  onTap: () => Navigator.pop(context, c),
                ),
            ],
          ),
        );
        if (c != null) onChanged(c);
      },
      child: Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(border: Border.all(color: AppColors.slate200), borderRadius: BorderRadius.circular(Radii.md), color: Colors.white),
        child: Row(children: [
          Text(selected.flag, style: const TextStyle(fontSize: 20)),
          const SizedBox(width: 6),
          Text('+${selected.dialCode}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const Icon(LucideIcons.chevronDown, size: 16, color: AppColors.slate500),
        ]),
      ),
    );
  }
}

/// Six boxes backed by one invisible text field, so OS SMS autofill works.
class OtpInput extends StatelessWidget {
  const OtpInput({super.key, required this.controller, required this.focusNode, required this.onCompleted, required this.onChanged, this.length = 6});
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onCompleted;
  final VoidCallback onChanged;
  final int length;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        GestureDetector(
          onTap: () => focusNode.requestFocus(),
          child: AnimatedBuilder(
            animation: Listenable.merge([controller, focusNode]),
            builder: (_, __) {
              final text = controller.text;
              return Row(
                children: List.generate(length, (i) {
                  final filled = i < text.length;
                  final active = focusNode.hasFocus && i == text.length;
                  return Expanded(
                    child: Container(
                      margin: EdgeInsets.only(right: i == length - 1 ? 0 : 8),
                      height: 58,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(Radii.md),
                        border: Border.all(color: active ? AppColors.blue : (filled ? AppColors.slate300 : AppColors.slate200), width: active ? 1.8 : 1),
                      ),
                      child: Text(filled ? text[i] : '', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: 1)),
                    ),
                  );
                }),
              );
            },
          ),
        ),
        Opacity(
          opacity: 0,
          child: SizedBox(
            height: 58,
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(length)],
              onChanged: (v) {
                onChanged();
                if (v.length == length) onCompleted(v);
              },
              showCursor: false,
              enableInteractiveSelection: false,
            ),
          ),
        ),
      ],
    );
  }
}
