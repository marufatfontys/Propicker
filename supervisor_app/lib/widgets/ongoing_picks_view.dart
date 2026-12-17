import 'package:flutter/material.dart';

import '../controllers/monitor_controller.dart';
import '../models/pharma_models.dart';
import '../theme/app_theme.dart';
import 'badges.dart';

class OngoingPicksView extends StatelessWidget {
  const OngoingPicksView({
    super.key,
    required this.controller,
    required this.onOpenPickRun,
    required this.onFeedback,
  });

  final MonitorController controller;
  final ValueChanged<OrderRow> onOpenPickRun;
  final ValueChanged<String> onFeedback;

  @override
  Widget build(BuildContext context) {
    final snap = controller.snapshot;
    final dev = snap.device;
    final ongoing = snap.ongoingOrders;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Live ESP32 Wristband Telemetry Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Wrap(
              spacing: 24,
              runSpacing: 12,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.watch_rounded,
                      size: 28,
                      color: controller.wristbandSynced
                          ? AppColors.success
                          : AppColors.warning,
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'ESP32-S3 Wearable Scanner Live Session',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Text(
                          controller.wristbandSynced
                              ? 'Connected · Last heartbeat ${dev.lastSeenSecAgo ?? 0}s ago · STA ${dev.staIp.isEmpty ? dev.apIp : dev.staIp}'
                              : 'Offline / Dead Zone — Wristband caching scans locally in LittleFS',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  children: [
                    _TelemetryItem(
                      label: 'Logged-In Picker',
                      value: dev.activePicker.isEmpty ? 'Logged Out' : dev.activePicker,
                    ),
                    _TelemetryItem(
                      label: 'Zone Mode',
                      value: dev.activeMode.isEmpty
                          ? '—'
                          : dev.activeMode.toUpperCase(),
                    ),
                    _TelemetryItem(
                      label: 'Active Order',
                      value: dev.activeOrderNumber.isEmpty
                          ? 'In Queue'
                          : dev.activeOrderNumber,
                    ),
                    _TelemetryItem(
                      label: 'Last Scanned',
                      value: dev.lastScanned.isEmpty ? '—' : dev.lastScanned,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Ongoing Orders Grid
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.directions_run_rounded,
                      color: AppColors.accent,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Ongoing / Now Being Picked (${ongoing.length})',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (ongoing.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 36),
                    child: Center(
                      child: Text(
                        'No orders are currently being picked.',
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                    ),
                  )
                else
                  Wrap(
                    spacing: 14,
                    runSpacing: 14,
                    children: ongoing.map((o) {
                      return SizedBox(
                        width: 360,
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.background,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppColors.accent.withValues(alpha: 0.65),
                              width: 1.4,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: double.infinity,
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          o.orderNumber,
                                          style: const TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 18,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.accent,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        ModePill(mode: o.mode),
                                      ],
                                    ),
                                    CategoryPill(category: o.category),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'Picker: ${o.activePicker.isEmpty ? "Unassigned" : o.activePicker}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Packing Bin(s): ${o.bins.isEmpty ? "—" : o.bins.join(", ")}',
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '${o.pickedLines}/${o.itemCount} lines done',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                  Text(
                                    '${o.pickedQty} / ${o.totalQty} units',
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(999),
                                child: LinearProgressIndicator(
                                  value: o.progress,
                                  minHeight: 7,
                                  backgroundColor: AppColors.border,
                                  valueColor: const AlwaysStoppedAnimation(
                                    AppColors.accent,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  Expanded(
                                    child: FilledButton.icon(
                                      onPressed: () => onOpenPickRun(o),
                                      icon: const Icon(
                                        Icons.qr_code_scanner_rounded,
                                        size: 16,
                                      ),
                                      label: const Text('Open Pick Run'),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AppColors.warning,
                                    ),
                                    onPressed: () async {
                                      final msg = await controller.stopPicking(
                                        o.id,
                                        o.orderNumber,
                                      );
                                      onFeedback(msg);
                                    },
                                    child: const Text('Stop'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _TelemetryItem extends StatelessWidget {
  const _TelemetryItem({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              fontSize: 13,
              fontFamily: 'monospace',
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
