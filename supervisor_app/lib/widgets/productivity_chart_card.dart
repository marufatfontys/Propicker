import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/pharma_models.dart';
import '../theme/app_theme.dart';

class ProductivityChartCard extends StatelessWidget {
  const ProductivityChartCard({
    super.key,
    required this.buckets,
    required this.avgPerHour,
    required this.totalToday,
  });

  final List<HourlyProductivity> buckets;
  final int avgPerHour;
  final int totalToday;

  @override
  Widget build(BuildContext context) {
    final maxUnits = buckets.isEmpty
        ? 10
        : math.max(
            4,
            buckets.map((b) => b.unitsPicked).reduce(math.max),
          );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.bar_chart_rounded,
                      color: AppColors.accent,
                      size: 20,
                    ),
                    SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Picking Productivity (Products / Hour)',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Text(
                          'Live units confirmed per hour across wristband & web pickers',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    _MetricChip(
                      label: 'Avg $avgPerHour / hr',
                      color: AppColors.accent,
                    ),
                    _MetricChip(
                      label: 'Shift Total: $totalToday units',
                      color: AppColors.success,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 180,
              child: buckets.isEmpty
                  ? const Center(
                      child: Text(
                        'No picking throughput recorded yet',
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                    )
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: List.generate(buckets.length, (i) {
                        final b = buckets[i];
                        final isCurrent = i == buckets.length - 1;
                        final ratio = (b.unitsPicked / maxUnits).clamp(0.0, 1.0);
                        final barColor =
                            isCurrent ? AppColors.success : AppColors.accent;

                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 5),
                            child: Tooltip(
                              message:
                                  '${b.hourLabel}: ${b.unitsPicked} products picked'
                                  '${b.wrongScans > 0 ? ' · ${b.wrongScans} rejected' : ''}',
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Text(
                                    '${b.unitsPicked}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontFamily: 'monospace',
                                      fontWeight: FontWeight.w700,
                                      color: isCurrent
                                          ? AppColors.success
                                          : AppColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Expanded(
                                    child: Align(
                                      alignment: Alignment.bottomCenter,
                                      child: FractionallySizedBox(
                                        heightFactor:
                                            b.unitsPicked == 0 ? 0.04 : ratio,
                                        widthFactor: 0.72,
                                        child: Container(
                                          decoration: BoxDecoration(
                                            gradient: LinearGradient(
                                              begin: Alignment.topCenter,
                                              end: Alignment.bottomCenter,
                                              colors: [
                                                barColor,
                                                barColor.withValues(alpha: 0.35),
                                              ],
                                            ),
                                            borderRadius:
                                                const BorderRadius.vertical(
                                              top: Radius.circular(6),
                                            ),
                                            border: Border.all(
                                              color: barColor.withValues(
                                                alpha: 0.8,
                                              ),
                                              width: 1,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    b.hourLabel,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontFamily: 'monospace',
                                      fontWeight: isCurrent
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: isCurrent
                                          ? AppColors.accent
                                          : AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
