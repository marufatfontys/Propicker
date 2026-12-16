import 'package:flutter/material.dart';

import '../models/picker_models.dart';
import '../theme/app_theme.dart';

class KpiGrid extends StatelessWidget {
  const KpiGrid({
    super.key,
    required this.state,
  });

  final ScannerState state;

  @override
  Widget build(BuildContext context) {
    final pct = (state.waveProgress * 100).round();
    final activeTask = state.currentTask;
    final emptyBins = state.emptyBinsCount;
    final lastCode = state.lastScanned.isEmpty ? '—' : state.lastScanned;

    final cards = [
      _KpiCard(
        title: 'Wave Progress',
        value: '$pct%',
        subtitle:
            '${state.totalPickedQty} / ${state.totalRequiredQty} units • ${state.completedTasksCount}/${state.tasks.length} bins done',
        icon: Icons.trending_up_rounded,
        accentColor: pct == 100 && state.tasks.isNotEmpty
            ? AppColors.success
            : AppColors.accent,
        progress: state.waveProgress,
      ),
      _KpiCard(
        title: 'Active Bin',
        value: activeTask?.bin ?? 'NONE',
        subtitle: activeTask != null
            ? '${activeTask.item} (${activeTask.barcode})'
            : 'Load or add tasks to start wave',
        icon: Icons.location_on_outlined,
        accentColor: AppColors.accent,
        monospaceValue: true,
      ),
      _KpiCard(
        title: 'Empty Bins Flagged',
        value: '$emptyBins',
        subtitle: emptyBins > 0
            ? 'Replenishment needed on $emptyBins bin${emptyBins == 1 ? '' : 's'}'
            : 'All active bins stocked',
        icon: Icons.warning_amber_rounded,
        accentColor: emptyBins > 0 ? AppColors.warning : AppColors.success,
      ),
      _KpiCard(
        title: 'Last Scanned Code',
        value: lastCode,
        subtitle: state.wrongScansCount > 0
            ? '${state.wrongScansCount} wrong scan${state.wrongScansCount == 1 ? '' : 's'} logged this shift'
            : 'GM65 Auto-Sensing + ~T. backup ready',
        icon: Icons.barcode_reader,
        accentColor: AppColors.accent,
        monospaceValue: true,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final crossAxisCount = width >= 1100
            ? 4
            : width >= 620
                ? 2
                : 1;
        const spacing = 14.0;
        final itemWidth =
            (width - spacing * (crossAxisCount - 1)) / crossAxisCount;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: cards
              .map(
                (card) => SizedBox(
                  width: itemWidth,
                  child: card,
                ),
              )
              .toList(),
        );
      },
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    this.progress,
    this.monospaceValue = false,
  });

  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color accentColor;
  final double? progress;
  final bool monospaceValue;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                    letterSpacing: 0.3,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, size: 16, color: accentColor),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
                fontFamily: monospaceValue ? 'monospace' : null,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
            if (progress != null) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 6,
                  backgroundColor: AppColors.background,
                  valueColor: AlwaysStoppedAnimation<Color>(accentColor),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
