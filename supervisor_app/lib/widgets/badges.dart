import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class CategoryPill extends StatelessWidget {
  const CategoryPill({super.key, required this.category});
  final String category;

  Color _color() {
    switch (category.toLowerCase()) {
      case 'standard':
      case 'schotpoort':
        return AppColors.success;
      case 'herhaal':
        return AppColors.warning;
      case 'd2p':
        return AppColors.accent;
      default:
        return AppColors.textSecondary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _color();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Text(
        category.toUpperCase(),
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: color,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class ModePill extends StatelessWidget {
  const ModePill({super.key, required this.mode});
  final String mode;

  @override
  Widget build(BuildContext context) {
    final isCool = mode == 'cool';
    final color = isCool ? AppColors.accent : AppColors.warning;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isCool ? Icons.ac_unit_rounded : Icons.wb_sunny_outlined,
            size: 11,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            isCool ? 'COOL' : 'AMBIENT',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

String formatClockTime(int epochMs) {
  if (epochMs <= 0) return '—';
  final dt = DateTime.fromMillisecondsSinceEpoch(epochMs);
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  return '$hh:$mm';
}
