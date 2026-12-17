import 'package:flutter/material.dart';

import '../models/app_user.dart';
import '../utils/theme.dart';

class UserAvatar extends StatelessWidget {
  final String name;
  final double radius;
  final Color? color;
  const UserAvatar({super.key, required this.name, this.radius = 22, this.color});

  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: radius,
        backgroundColor: (color ?? AppColors.secondary).withValues(alpha: 0.25),
        child: Text(
          AppUser.initialsOf(name),
          style: TextStyle(
            color: color ?? AppColors.secondary,
            fontWeight: FontWeight.bold,
            fontSize: radius * 0.75,
          ),
        ),
      );
}

/// Wraps [avatar] in a [Hero] so it flies smoothly to the next screen.
/// Both screens must use the same [tag]; with no tag the avatar is shown as is.
Widget heroAvatar(String? tag, Widget avatar) =>
    tag == null ? avatar : Hero(tag: tag, child: Material(type: MaterialType.transparency, child: avatar));

class VerifiedBadge extends StatelessWidget {
  final String via;
  const VerifiedBadge({super.key, this.via = ''});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: AppColors.safe.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.verified, size: 14, color: AppColors.safe),
          SizedBox(width: 4),
          Text(
            via.isEmpty ? 'Verified' : 'Verified ($via)',
            style: TextStyle(color: AppColors.safe, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ]),
      );
}

class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 10),
        child: Row(children: [
          Expanded(
            child: Text(text,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700)),
          ),
          ?trailing,
        ]),
      );
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  /// Optional picture or animation shown instead of [icon].
  final Widget? graphic;
  const EmptyState({
    super.key,
    this.graphic,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            graphic ?? Icon(icon, size: 56, color: AppColors.muted),
            const SizedBox(height: 16),
            Text(title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text(message, textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
            if (action != null) ...[const SizedBox(height: 20), action!],
          ]),
        ),
      );
}

class StatusChip extends StatelessWidget {
  final String label;
  final Color color;

  /// Use a solid light background when shown on the olive AppBar.
  final bool onDark;
  const StatusChip(this.label, this.color, {super.key, this.onDark = false});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: onDark ? AppColors.cream : color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(label,
            style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
      );

  /// Chip for a walk session / live-track status.
  factory StatusChip.forStatus(String status, {bool onDark = false}) {
    final chip = _chipFor(status);
    return StatusChip(chip.label, chip.color, onDark: onDark);
  }

  static StatusChip _chipFor(String status) {
    switch (status) {
      case 'proposed':
        return StatusChip('REQUESTED', AppColors.secondary);
      case 'matched':
        return StatusChip('MATCHED', AppColors.primary);
      case 'active':
      case 'walking':
        return StatusChip('WALKING', AppColors.primary);
      case 'completed':
      case 'arrived':
      case 'safe':
        return StatusChip('ARRIVED SAFELY', AppColors.safe);
      case 'sos':
        return StatusChip('SOS', AppColors.danger);
      case 'overdue':
        return StatusChip('OVERDUE', AppColors.danger);
      default:
        return StatusChip(status.toUpperCase(), AppColors.muted);
    }
  }
}

/// Shows a modal spinner while [task] runs and reports errors as a snackbar.
Future<T?> runWithProgress<T>(BuildContext context, Future<T> Function() task) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(
      canPop: false,
      child: Center(child: CircularProgressIndicator()),
    ),
  );
  try {
    return await task();
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.toString())));
    return null;
  } finally {
    navigator.pop();
  }
}

void showSnack(BuildContext context, String message) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
