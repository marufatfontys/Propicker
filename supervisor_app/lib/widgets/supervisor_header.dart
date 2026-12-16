import 'package:flutter/material.dart';

import '../controllers/monitor_controller.dart';
import '../services/web_links.dart';
import '../theme/app_theme.dart';

class SupervisorHeader extends StatefulWidget {
  const SupervisorHeader({
    super.key,
    required this.controller,
  });

  final MonitorController controller;

  @override
  State<SupervisorHeader> createState() => _SupervisorHeaderState();
}

class _SupervisorHeaderState extends State<SupervisorHeader> {
  late final TextEditingController _urlCtrl;

  @override
  void initState() {
    super.initState();
    _urlCtrl = TextEditingController(text: widget.controller.baseUrl);
  }

  @override
  void didUpdateWidget(covariant SupervisorHeader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_urlCtrl.text != widget.controller.baseUrl &&
        !FocusScope.of(context).hasFocus) {
      _urlCtrl.text = widget.controller.baseUrl;
    }
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final dev = c.snapshot.device;
    final synced = c.wristbandSynced;
    final statusColor = synced ? AppColors.success : AppColors.warning;

    final String statusText;
    if (synced) {
      final pickerPart = dev.activePicker.isNotEmpty
          ? ' · ${dev.activePicker}${dev.activeMode.isNotEmpty ? ' (${dev.activeMode.toUpperCase()})' : ''}'
          : '';
      statusText = 'WRISTBAND SYNCED$pickerPart';
    } else if (c.simulatedBuffered > 0) {
      statusText = 'DEAD ZONE — CACHING LOCALLY (${c.simulatedBuffered})';
    } else {
      statusText = 'DEAD ZONE — CACHING LOCALLY';
    }

    final kpis = c.snapshot.kpis;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Wrap(
              spacing: 14,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                // Brand + Wristband Live Pill
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: AppColors.accent.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: AppColors.accent.withValues(alpha: 0.45),
                            ),
                          ),
                          child: const Icon(
                            Icons.local_pharmacy_rounded,
                            color: AppColors.accent,
                            size: 21,
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'PharmaPick Supervisor',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            Text(
                              'Warehouse Order Monitoring & ESP32-S3 Control',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: statusColor.withValues(alpha: 0.6),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: statusColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Text(
                            statusText,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: statusColor,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                // Quick Links (Order Portal & Labels) + URL + Demo Toggle
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () =>
                          openExternalPath('${c.baseUrl}/portal'),
                      icon: const Icon(Icons.shopping_cart_outlined, size: 15),
                      label: const Text('Client Order Portal'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () =>
                          openExternalPath('${c.baseUrl}/labels.html'),
                      icon: const Icon(Icons.qr_code_2_rounded, size: 15),
                      label: const Text('Scan Labels'),
                    ),
                    SizedBox(
                      width: 220,
                      child: TextField(
                        controller: _urlCtrl,
                        enabled: !c.demoMode,
                        style: const TextStyle(
                          fontSize: 12,
                          fontFamily: 'monospace',
                          color: AppColors.textPrimary,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'EduCloud Server URL',
                          isDense: true,
                        ),
                        onSubmitted: (v) => c.updateBaseUrl(v),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: c.demoMode
                            ? AppColors.accent.withValues(alpha: 0.14)
                            : AppColors.background,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color:
                              c.demoMode ? AppColors.accent : AppColors.border,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Demo',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Switch(
                            value: c.demoMode,
                            activeThumbColor: AppColors.background,
                            activeTrackColor: AppColors.accent,
                            onChanged: (v) => c.setDemoMode(v),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Main Navigation Tabs
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            decoration: const BoxDecoration(
              color: AppColors.background,
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _NavTab(
                  icon: Icons.dashboard_outlined,
                  label: 'Order Queue & Overview',
                  badge: '${kpis.openOrders + kpis.ongoingOrders}',
                  selected: c.selectedTab == 0,
                  onTap: () => c.setTab(0),
                ),
                _NavTab(
                  icon: Icons.directions_run_rounded,
                  label: 'Ongoing / Now Picking',
                  badge: '${kpis.ongoingOrders}',
                  badgeColor: kpis.ongoingOrders > 0 ? AppColors.accent : null,
                  selected: c.selectedTab == 1,
                  onTap: () => c.setTab(1),
                ),
                _NavTab(
                  icon: Icons.check_circle_outline_rounded,
                  label: 'Completed & Audit Log',
                  badge: '${kpis.completedOrders}',
                  badgeColor: AppColors.success,
                  selected: c.selectedTab == 2,
                  onTap: () => c.setTab(2),
                ),
                _NavTab(
                  icon: Icons.inventory_2_outlined,
                  label: 'Stock & Packing Bins',
                  badge: kpis.lowStockCount > 0
                      ? '${kpis.lowStockCount} alerts'
                      : '${c.snapshot.inventory.length}',
                  badgeColor:
                      kpis.lowStockCount > 0 ? AppColors.warning : null,
                  selected: c.selectedTab == 3,
                  onTap: () => c.setTab(3),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NavTab extends StatelessWidget {
  const _NavTab({
    required this.icon,
    required this.label,
    required this.badge,
    required this.selected,
    required this.onTap,
    this.badgeColor,
  });

  final IconData icon;
  final String label;
  final String badge;
  final bool selected;
  final VoidCallback onTap;
  final Color? badgeColor;

  @override
  Widget build(BuildContext context) {
    final activeColor = AppColors.accent;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? activeColor.withValues(alpha: 0.16)
              : AppColors.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? activeColor : AppColors.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? activeColor : AppColors.textSecondary,
            ),
            const SizedBox(width: 7),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: selected ? AppColors.textPrimary : AppColors.textSecondary,
              ),
            ),
            const SizedBox(width: 7),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: (badgeColor ?? AppColors.border).withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                badge,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: badgeColor ?? AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
