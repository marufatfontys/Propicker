import 'package:flutter/material.dart';

import '../controllers/monitor_controller.dart';
import '../models/pharma_models.dart';
import '../theme/app_theme.dart';
import '../widgets/completed_audit_view.dart';
import '../widgets/inventory_view.dart';
import '../widgets/ongoing_picks_view.dart';
import '../widgets/overview_queue_view.dart';
import '../widgets/pick_run_dialog.dart';
import '../widgets/productivity_view.dart';
import '../widgets/supervisor_header.dart';

class MonitorScreen extends StatefulWidget {
  const MonitorScreen({super.key, this.controller});
  final MonitorController? controller;

  @override
  State<MonitorScreen> createState() => _MonitorScreenState();
}

class _MonitorScreenState extends State<MonitorScreen> {
  late final MonitorController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? MonitorController();
  }

  @override
  void dispose() {
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  void _showSnack(String message) {
    if (!mounted || message.isEmpty) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), duration: const Duration(seconds: 3)),
      );
  }

  Future<void> _openPickRun(OrderRow order) async {
    if (_controller.demoMode) {
      _showSnack(
        'Switch Demo Mode OFF to run live Pick Runs against EduCloud SQLite (or use the Demo simulator bar above).',
      );
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (_) => PickRunDialog(
        controller: _controller,
        orderId: order.id,
        onFeedback: _showSnack,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        return Scaffold(
          body: Column(
            children: [
              SupervisorHeader(controller: _controller),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1440),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_controller.syncNotice != null) ...[
                            _Banner(
                              text: _controller.syncNotice!,
                              color: AppColors.success,
                              icon: Icons.cloud_done_outlined,
                              onClose: _controller.dismissSyncNotice,
                            ),
                            const SizedBox(height: 12),
                          ],
                          if (_controller.demoMode) ...[
                            _DemoStrip(
                              controller: _controller,
                              onFeedback: _showSnack,
                            ),
                            const SizedBox(height: 14),
                          ] else if (!_controller.serverReachable) ...[
                            _Banner(
                              text:
                                  'Cannot reach ${_controller.baseUrl}/api/monitor — check your EduCloud Cloudflare Tunnel URL or toggle Demo Mode.',
                              color: AppColors.warning,
                              icon: Icons.wifi_off_rounded,
                            ),
                            const SizedBox(height: 12),
                          ],
                          _KpiNavGrid(controller: _controller),
                          const SizedBox(height: 18),
                          IndexedStack(
                            index: _controller.selectedTab.clamp(0, 4),
                            children: [
                              OverviewQueueView(
                                controller: _controller,
                                onOpenPickRun: _openPickRun,
                              ),
                              OngoingPicksView(
                                controller: _controller,
                                onOpenPickRun: _openPickRun,
                                onFeedback: _showSnack,
                              ),
                              CompletedAuditView(
                                controller: _controller,
                                onFeedback: _showSnack,
                              ),
                              ProductivityView(
                                controller: _controller,
                              ),
                              InventoryView(
                                controller: _controller,
                                onFeedback: _showSnack,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DemoStrip extends StatelessWidget {
  const _DemoStrip({
    required this.controller,
    required this.onFeedback,
  });

  final MonitorController controller;
  final ValueChanged<String> onFeedback;

  @override
  Widget build(BuildContext context) {
    final dead = controller.simulatedDeadZone;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: (dead ? AppColors.warning : AppColors.accent)
            .withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: (dead ? AppColors.warning : AppColors.accent)
              .withValues(alpha: 0.55),
        ),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            dead
                ? 'Demo Simulator: Wi-Fi Dead Zone Active (${controller.simulatedBuffered} events buffered)'
                : 'Demo Simulator Active — previewing PharmaPick Supervisor Monitoring offline',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          Wrap(
            spacing: 8,
            children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.success,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async =>
                    onFeedback(await controller.demoSimulatePick()),
                icon: const Icon(Icons.qr_code_2_rounded, size: 15),
                label: const Text('+1 Pick'),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                ),
                onPressed: () async =>
                    onFeedback(await controller.demoSimulateExpired()),
                icon: const Icon(Icons.error_outline_rounded, size: 15),
                label: const Text('Expired Pack'),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor:
                      dead ? AppColors.warning : AppColors.surfaceElevated,
                  foregroundColor:
                      dead ? Colors.white : AppColors.textPrimary,
                ),
                onPressed: () async =>
                    onFeedback(await controller.demoToggleDeadZone()),
                icon: Icon(
                  dead ? Icons.wifi_rounded : Icons.wifi_off_rounded,
                  size: 15,
                ),
                label: Text(
                  dead
                      ? 'Exit Dead Zone (${controller.simulatedBuffered})'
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

class _Banner extends StatelessWidget {
  const _Banner({
    required this.text,
    required this.color,
    required this.icon,
    this.onClose,
  });

  final String text;
  final Color color;
  final IconData icon;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
            ),
          ),
          if (onClose != null)
            IconButton(
              icon: const Icon(Icons.close_rounded, size: 16),
              onPressed: onClose,
            ),
        ],
      ),
    );
  }
}

class _KpiNavGrid extends StatelessWidget {
  const _KpiNavGrid({required this.controller});
  final MonitorController controller;

  @override
  Widget build(BuildContext context) {
    final snap = controller.snapshot;
    final kpis = snap.kpis;
    final selected = controller.selectedTab.clamp(0, 4);
    final freeBins = snap.bins.where((b) => b.status == 'available').length;

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final cols = w >= 1080 ? 5 : (w >= 680 ? 3 : 2);
        const gap = 12.0;
        final itemW = (w - gap * (cols - 1)) / cols;

        final cards = [
          _ClickableKpiCard(
            label: 'Open Orders',
            value: '${kpis.openOrders}',
            sub: 'Waiting in priority queue',
            icon: Icons.assignment_outlined,
            color: AppColors.accent,
            selected: selected == 0,
            onTap: () => controller.setTab(0),
          ),
          _ClickableKpiCard(
            label: 'Now Being Picked',
            value: '${kpis.ongoingOrders}',
            sub: snap.device.activePicker.isNotEmpty
                ? 'Wristband: ${snap.device.activePicker}'
                : 'Active floor pickers',
            icon: Icons.qr_code_scanner_rounded,
            color: AppColors.accent,
            selected: selected == 1,
            onTap: () => controller.setTab(1),
          ),
          _ClickableKpiCard(
            label: 'Completed Picks',
            value: '${kpis.completedOrders}',
            sub: 'Recall trail & audit log',
            icon: Icons.check_circle_outline_rounded,
            color: AppColors.success,
            selected: selected == 2,
            onTap: () => controller.setTab(2),
          ),
          _ClickableKpiCard(
            label: 'Products / Hour',
            value: '${kpis.avgUnitsPerHour}',
            sub: 'Current hr: ${kpis.currentHourUnits} units',
            icon: Icons.speed_rounded,
            color: AppColors.success,
            selected: selected == 3,
            onTap: () => controller.setTab(3),
          ),
          _ClickableKpiCard(
            label: 'Stock / Expiry',
            value: '${kpis.lowStockCount}',
            sub: snap.bins.isEmpty
                ? '${kpis.emptyBinsFlagged} empty bin skips'
                : '${kpis.emptyBinsFlagged} empty · $freeBins/${snap.bins.length} bins free',
            icon: Icons.inventory_2_outlined,
            color: kpis.lowStockCount > 0
                ? AppColors.warning
                : AppColors.success,
            selected: selected == 4,
            onTap: () => controller.setTab(4),
          ),
        ];

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: cards
              .map((card) => SizedBox(width: itemW, child: card))
              .toList(),
        );
      },
    );
  }
}

class _ClickableKpiCard extends StatelessWidget {
  const _ClickableKpiCard({
    required this.label,
    required this.value,
    required this.sub,
    required this.icon,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String value;
  final String sub;
  final IconData icon;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bgColor = selected
        ? Color.alphaBlend(color.withValues(alpha: 0.07), AppColors.surface)
        : AppColors.surface;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? color : AppColors.border,
            width: selected ? 2 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: selected
                  ? color.withValues(alpha: 0.14)
                  : const Color(0x0A0F172A),
              blurRadius: selected ? 14 : 6,
              offset: Offset(0, selected ? 4 : 2),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            hoverColor: color.withValues(alpha: 0.05),
            splashColor: color.withValues(alpha: 0.12),
            child: Padding(
              padding: const EdgeInsets.all(15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          label,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: selected ? color : AppColors.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: selected ? 0.18 : 0.10),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(icon, size: 16, color: color),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        value,
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                          fontFamily: 'monospace',
                          height: 1.0,
                        ),
                      ),
                      const Spacer(),
                      if (selected)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'ACTIVE',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                              color: color,
                            ),
                          ),
                        )
                      else
                        Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 12,
                          color: AppColors.textSecondary.withValues(alpha: 0.55),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
