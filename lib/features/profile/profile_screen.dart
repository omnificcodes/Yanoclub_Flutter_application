import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../auth/session_controller.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider).value;
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, 120),
        children: [
          if (session == null)
            SurfaceCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const IconBox(LucideIcons.circleUser, size: 52, color: AppColors.blueDeep),
                  const SizedBox(width: Space.md),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('You\'re browsing as a guest', style: t.titleMedium),
                    Text('Sign in to collect points and rewards.', style: t.bodySmall?.copyWith(color: AppColors.slate500)),
                  ])),
                ]),
                const SizedBox(height: Space.lg),
                GradientButton(label: 'Sign in or join YanoClub', icon: LucideIcons.smartphone, onPressed: () => context.push('/auth'), height: 48),
              ]),
            )
          else
            SurfaceCard(
              child: Row(children: [
                Avatar(url: session.avatar, name: session.name, size: 60, radius: 18),
                const SizedBox(width: Space.md),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(session.name, style: t.titleMedium),
                  Text(session.displayPhone, style: t.bodySmall?.copyWith(color: AppColors.slate500)),
                  if (session.email != null) Text(session.email!, style: t.bodySmall?.copyWith(color: AppColors.slate500), maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 6),
                  Pill(session.isMerchant ? 'Business account' : 'Member', color: AppColors.infoSoft, textColor: AppColors.blueDeep, icon: session.isMerchant ? LucideIcons.store : LucideIcons.badgeCheck, small: true),
                ])),
                if (!session.isMerchant) IconButton(onPressed: () => context.push('/me/edit'), icon: const Icon(LucideIcons.pencil, size: 18)),
              ]),
            ),
          const SizedBox(height: Space.lg),

          if (session != null && session.isMerchant)
            _Group(children: [
              _Row(icon: LucideIcons.store, title: 'Open POS', subtitle: session.merchant?.businessName, onTap: () => context.go('/merchant')),
            ]),
          if (session != null && session.isCustomer)
            _Group(children: [
              _Row(icon: LucideIcons.qrCode, title: 'My QR code', onTap: () => context.push('/me/qr')),
              _Row(icon: LucideIcons.history, title: 'Activity & history', onTap: () => context.push('/me/activity')),
              _Row(icon: LucideIcons.shoppingBag, title: 'Orders & bookings', onTap: () => context.push('/me/orders')),
              _Row(icon: LucideIcons.ticket, title: 'Vouchers & scratch cards', onTap: () => context.push('/me/vouchers')),
              _Row(icon: LucideIcons.stamp, title: 'Stamp cards', onTap: () => context.push('/me/stamps')),
            ]),
          const SizedBox(height: Space.lg),
          _Group(children: [
            _Row(icon: LucideIcons.mapPin, title: 'Location', subtitle: 'Only used while the app is open', onTap: () => context.go('/explore')),
            _Row(icon: LucideIcons.circleHelp, title: 'Help & support', onTap: () => _open(context, AppConfig.supportUrl)),
            _Row(icon: LucideIcons.fileText, title: 'Terms & conditions', onTap: () => _open(context, AppConfig.termsUrl)),
            _Row(icon: LucideIcons.shieldCheck, title: 'Privacy policy', onTap: () => _open(context, AppConfig.privacyUrl)),
          ]),
          if (session != null) ...[
            const SizedBox(height: Space.lg),
            _Group(children: [
              _Row(icon: LucideIcons.logOut, title: 'Sign out', color: AppColors.slate700, onTap: () => _signOut(context, ref)),
              if (!session.isMerchant) _Row(icon: LucideIcons.trash2, title: 'Delete my account', color: AppColors.danger, onTap: () => _deleteAccount(context, ref)),
            ]),
          ],
          const SizedBox(height: Space.xl),
          Center(child: Text('YanoClub · ${AppConfig.env}', style: t.bodySmall?.copyWith(color: AppColors.slate300))),
        ],
      ),
    );
  }

  Future<void> _open(BuildContext context, String url) async {
    if (!await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)) {
      if (context.mounted) showToast(context, 'Could not open link', error: true);
    }
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text('Your points stay safe on your account. Sign back in with your mobile number any time.'),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sign out'))],
      ),
    );
    if (ok != true) return;
    await ref.read(sessionProvider.notifier).signOut();
    if (context.mounted) context.go('/');
  }

  Future<void> _deleteAccount(BuildContext context, WidgetRef ref) async {
    final session = ref.read(sessionProvider).value;
    if (session?.phone == null || session?.countryCode == null) return;
    final proceed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete account?'),
        content: const Text('This permanently removes your YanoClub account and any points or vouchers on it. We\'ll send a code to your mobile number to confirm.'),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep my account')), FilledButton(style: FilledButton.styleFrom(backgroundColor: AppColors.danger), onPressed: () => Navigator.pop(c, true), child: const Text('Send code'))],
      ),
    );
    if (proceed != true || !context.mounted) return;
    try {
      await ref.read(authRepositoryProvider).sendOtp(countryCode: session!.countryCode!, phone: session.phone!);
    } on ApiException catch (e) {
      if (context.mounted) showToast(context, e.message, error: true);
      return;
    }
    if (!context.mounted) return;
    final otp = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Enter the code'),
        content: TextField(controller: otp, keyboardType: TextInputType.number, maxLength: 6, autofocus: true, decoration: const InputDecoration(hintText: '6-digit code')),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')), FilledButton(style: FilledButton.styleFrom(backgroundColor: AppColors.danger), onPressed: () => Navigator.pop(c, otp.text.trim()), child: const Text('Delete forever'))],
      ),
    );
    if (code == null || code.length != 6 || !context.mounted) return;
    try {
      await ref.read(authRepositoryProvider).deleteAccount(code);
      await ref.read(sessionProvider.notifier).signOut(remote: false);
      if (context.mounted) {
        showToast(context, 'Your account has been deleted.');
        context.go('/');
      }
    } on ApiException catch (e) {
      if (context.mounted) showToast(context, e.message, error: true);
    }
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => SurfaceCard(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: children));
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.title, this.subtitle, required this.onTap, this.color = AppColors.slate800});
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final Color color;
  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, size: 20, color: color),
      title: Text(title, style: TextStyle(fontWeight: FontWeight.w600, color: color)),
      subtitle: subtitle == null ? null : Text(subtitle!, style: const TextStyle(color: AppColors.slate500, fontSize: 12)),
      trailing: const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.slate400),
      onTap: () {
        Haptics.select();
        onTap();
      },
    );
  }
}
