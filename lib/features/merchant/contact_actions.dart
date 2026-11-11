import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/common.dart';

/// Call and WhatsApp buttons for a customer, shown wherever the shop lists customers.
///
/// Renders nothing when there is no number to reach. The number itself is never
/// printed here: lists keep showing it masked, the buttons hand it to the phone
/// or WhatsApp app.
class ContactActions extends StatelessWidget {
  const ContactActions({super.key, this.dial, this.phone, this.countryCode, this.size = 32, this.onDark = false});

  /// Full number with country code, digits only (what the sales list sends).
  final String? dial;

  /// Local number and country code, when the screen has them separately.
  final String? phone;
  final String? countryCode;

  /// Diameter of each round button.
  final double size;

  /// On a coloured or dark card: white, translucent buttons.
  final bool onDark;

  /// Digits to dial with the country code in front, or null when there is no usable number.
  /// A 10-digit number without a country code is taken as Indian, like the rest of the app.
  static String? digitsFor({String? dial, String? phone, String? countryCode}) {
    String only(String? v) => (v ?? '').replaceAll(RegExp(r'\D'), '');
    final full = only(dial);
    if (full.length >= 8) return full;
    final local = only(phone);
    if (local.length < 6) return null;
    final cc = only(countryCode);
    if (cc.isNotEmpty) return local.startsWith(cc) && local.length > 10 ? local : '$cc$local';
    return local.length == 10 ? '91$local' : local;
  }

  static Future<void> _open(BuildContext context, String url) async {
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication).catchError((_) => false);
    if (!ok && context.mounted) showToast(context, 'Could not open that on this device.', error: true);
  }

  @override
  Widget build(BuildContext context) {
    final digits = digitsFor(dial: dial, phone: phone, countryCode: countryCode);
    if (digits == null) return const SizedBox.shrink();
    return Row(mainAxisSize: MainAxisSize.min, children: [
      _button(context, LucideIcons.phone, AppColors.blueDeep, 'Call', 'tel:+$digits'),
      SizedBox(width: size * 0.22),
      _button(context, LucideIcons.messageCircle, AppColors.success, 'WhatsApp', 'https://wa.me/$digits'),
    ]);
  }

  Widget _button(BuildContext context, IconData icon, Color color, String label, String url) => Tooltip(
        message: label,
        child: Material(
          color: onDark ? Colors.white.withValues(alpha: 0.18) : color.withValues(alpha: 0.1),
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: ValueKey('contact-${label.toLowerCase()}'),
            onTap: () => _open(context, url),
            child: SizedBox(width: size, height: size, child: Icon(icon, size: size * 0.48, color: onDark ? Colors.white : color)),
          ),
        ),
      );
}
