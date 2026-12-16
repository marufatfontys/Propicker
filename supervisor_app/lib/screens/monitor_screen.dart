import 'package:flutter/material.dart';

import '../controllers/monitor_controller.dart';
import '../models/pharma_models.dart';
import '../theme/app_theme.dart';
import '../widgets/completed_audit_view.dart';
import '../widgets/inventory_view.dart';
import '../widgets/ongoing_picks_view.dart';
import '../widgets/overview_queue_view.dart';
import '../widgets/pick_run_dialog.dart';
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
                          IndexedStack(
                            index: _controller.selectedTab,
                            children: [
                              OverviewQueueView(
                                controller: _controller,
                                onOpenPickRun: _openPickRun,
                                onFeedback: _showSnack,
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
                  foregroundColor: AppColors.background,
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
                      dead ? AppColors.background : AppColors.textPrimary,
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
