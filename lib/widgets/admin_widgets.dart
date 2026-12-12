import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Small pieces shared by the admin screens.

/// Runs an admin action and says how it went. Returns true if it worked.
Future<bool> adminAct(BuildContext context, Future<void> Function() action, String done) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await action();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(done)));
    return true;
  } catch (e) {
    debugPrint('Admin action failed: $e');
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('That didn\'t work. Check your connection.')));
    return false;
  }
}

/// Asks before something that can't be undone.
Future<bool> adminConfirm(BuildContext context, String title, String body, String action) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(context, true), child: Text(action)),
      ],
    ),
  );
  return ok == true;
}

String adminDate(DateTime? d) {
  if (d == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

String adminDateTime(DateTime? d) {
  if (d == null) return 'just now';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${adminDate(d)} ${two(d.hour)}:${two(d.minute)}';
}

/// The app's theme makes filled buttons full width; these sit in a row.
final adminRowButton = FilledButton.styleFrom(minimumSize: const Size(0, 44));

/// A grey message where a list is empty.
class AdminEmpty extends StatelessWidget {
  const AdminEmpty(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(32),
        child: Text(text, textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
      );
}

/// A bordered card.
class AdminCard extends StatelessWidget {
  const AdminCard({super.key, required this.child, this.padding = const EdgeInsets.all(14)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: child,
      );
}

/// A row of actions under a card; wraps on narrow phones.
class AdminActions extends StatelessWidget {
  const AdminActions({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 6,
          runSpacing: 4,
          children: children,
        ),
      );
}

/// A red text button for removing.
class AdminDangerButton extends StatelessWidget {
  const AdminDangerButton({super.key, required this.label, required this.onPressed, this.icon});

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final style = TextButton.styleFrom(foregroundColor: AppColors.errorText);
    return icon == null
        ? TextButton(style: style, onPressed: onPressed, child: Text(label))
        : TextButton.icon(
            style: style, onPressed: onPressed, icon: Icon(icon, size: 18), label: Text(label));
  }
}
