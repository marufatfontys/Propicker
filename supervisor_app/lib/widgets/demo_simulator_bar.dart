import 'package:flutter/material.dart';

import '../controllers/dashboard_controller.dart';
import '../theme/app_theme.dart';

class DemoSimulatorBar extends StatelessWidget {
  const DemoSimulatorBar({
    super.key,
    required this.controller,
    required this.onFeedback,
  });

  final DashboardController controller;
  final ValueChanged<String> onFeedback;

  @override
  Widget build(BuildContext context) {
    final inDeadZone = controller.simulatedDeadZone;
    final buffered = controller.simulatedBufferedEvents;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: inDeadZone
            ? AppColors.warning.withValues(alpha: 0.12)
            : AppColors.accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: inDeadZone
              ? AppColors.warning.withValues(alpha: 0.6)
              : AppColors.accent.withValues(alpha: 0.35),
        ),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                inDeadZone ? Icons.wifi_off_rounded : Icons.watch_rounded,
                color: inDeadZone ? AppColors.warning : AppColors.accent,
                size: 20,
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Virtual Wristband Simulator (Demo Mode)',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    inDeadZone
                        ? 'Dead Zone active — $buffered event${buffered == 1 ? '' : 's'} queued in LittleFS until reconnect'
                        : 'Simulate GM65 auto-detected scans, empty-bin reports, or a Wi-Fi dead zone',
                    style: TextStyle(
                      fontSize: 12,
                      color: inDeadZone
                          ? AppColors.warning
                          : AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.success,
                  foregroundColor: AppColors.background,
                ),
                onPressed: () async {
                  final msg = await controller.simulateValidScan();
                  onFeedback(msg);
                },
                icon: const Icon(Icons.qr_code_2_rounded, size: 16),
                label: const Text('Valid Scan'),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                  side: BorderSide(
                    color: AppColors.danger.withValues(alpha: 0.6),
                  ),
                ),
                onPressed: () async {
                  final msg = await controller.simulateWrongScan();
                  onFeedback(msg);
                },
                icon: const Icon(Icons.error_outline_rounded, size: 16),
                label: const Text('Wrong Scan'),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.warning,
                  side: BorderSide(
                    color: AppColors.warning.withValues(alpha: 0.6),
                  ),
                ),
                onPressed: () async {
                  final msg = await controller.simulateEmptyBin();
                  onFeedback(msg);
                },
                icon: const Icon(Icons.inventory_2_outlined, size: 16),
                label: const Text('Empty Bin'),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor:
                      inDeadZone ? AppColors.warning : AppColors.surfaceElevated,
                  foregroundColor:
                      inDeadZone ? AppColors.background : AppColors.textPrimary,
                ),
                onPressed: () async {
                  final msg = await controller.toggleSimulatedDeadZone();
                  onFeedback(msg);
                },
                icon: Icon(
                  inDeadZone ? Icons.wifi_rounded : Icons.wifi_off_rounded,
                  size: 16,
                ),
                label: Text(
                  inDeadZone
                      ? 'Exit Dead Zone & Sync ($buffered)'
                      : 'Simulate Dead Zone',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
