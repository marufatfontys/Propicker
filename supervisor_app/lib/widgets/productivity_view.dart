import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../controllers/monitor_controller.dart';
import '../theme/app_theme.dart';
import 'productivity_chart_card.dart';

class ProductivityView extends StatelessWidget {
  const ProductivityView({
    super.key,
    required this.controller,
  });

  final MonitorController controller;

  @override
  Widget build(BuildContext context) {
    final snap = controller.snapshot;
    final kpis = snap.kpis;
    final buckets = snap.productivity;
    final maxUnits = buckets.isEmpty
        ? 10
        : math.max(1, buckets.map((b) => b.unitsPicked).reduce(math.max));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ProductivityChartCard(
          buckets: buckets,
          avgPerHour: kpis.avgUnitsPerHour,
          totalToday: kpis.unitsPickedToday,
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.schedule_rounded,
                      color: AppColors.accent,
                      size: 20,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Hourly Shift Throughput Breakdown',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  'Per-hour units confirmed, orders completed, and rejected/wrong scans across all pickers.',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 14),
                const Divider(height: 1),
                const SizedBox(height: 10),
                if (buckets.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        'No hourly throughput data recorded yet.',
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                    ),
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: buckets.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final idx = buckets.length - 1 - i; // Latest hour first
                      final b = buckets[idx];
                      final isCurrent = idx == buckets.length - 1;
                      final ratio = (b.unitsPicked / maxUnits).clamp(0.0, 1.0);
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: isCurrent
                              ? AppColors.accent.withValues(alpha: 0.06)
                              : AppColors.background,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isCurrent
                                ? AppColors.accent.withValues(alpha: 0.45)
                                : AppColors.border,
                          ),
                        ),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 72,
                              child: Row(
                                children: [
                                  Text(
                                    b.hourLabel,
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                      color: isCurrent
                                          ? AppColors.accentDark
                                          : AppColors.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: LinearProgressIndicator(
                                  value: b.unitsPicked == 0 ? 0.02 : ratio,
                                  minHeight: 8,
                                  backgroundColor: AppColors.border,
                                  valueColor: AlwaysStoppedAnimation(
                                    isCurrent
                                        ? AppColors.success
                                        : AppColors.accent,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            SizedBox(
                              width: 90,
                              child: Text(
                                '${b.unitsPicked} units',
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            SizedBox(
                              width: 96,
                              child: Text(
                                '${b.ordersCompleted} done',
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.success,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            SizedBox(
                              width: 92,
                              child: Text(
                                '${b.wrongScans} rejected',
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: b.wrongScans > 0
                                      ? AppColors.danger
                                      : AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
