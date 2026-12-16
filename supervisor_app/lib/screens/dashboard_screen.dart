import 'package:flutter/material.dart';

import '../controllers/dashboard_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/audit_log_panel.dart';
import '../widgets/demo_simulator_bar.dart';
import '../widgets/kpi_grid.dart';
import '../widgets/pick_wave_panel.dart';
import '../widgets/top_bar.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    this.controller,
  });

  final DashboardController? controller;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late final DashboardController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? DashboardController();
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 3),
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
              SupervisorTopBar(controller: _controller),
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
                            _InfoBanner(
                              message: _controller.syncNotice!,
                              color: AppColors.success,
                              icon: Icons.cloud_done_outlined,
                              onDismiss: _controller.dismissSyncNotice,
                            ),
                            const SizedBox(height: 14),
                          ],
                          if (!_controller.isConnected &&
                              !_controller.demoMode) ...[
                            _InfoBanner(
                              message: _controller.isCloudBackend
                                  ? 'EduCloud server online (${_controller.baseUrl}) — waiting for ESP32-S3 wristband heartbeat. '
                                      'Configure your hotspot & Tunnel URL at http://192.168.4.1/ (SoftAP "ProGlove-Picker"). '
                                      'Wave changes saved here will auto-sync when the wristband reconnects.'
                                  : 'Polling ${_controller.baseUrl}/api/state every 2s. '
                                      'Point to your EduCloud Cloudflare Tunnel URL, connect to SoftAP "ProGlove-Picker" (192.168.4.1), or toggle Demo / Mock Mode.',
                              color: AppColors.warning,
                              icon: Icons.wifi_find_rounded,
                            ),
                            const SizedBox(height: 14),
                          ],
                          if (_controller.demoMode) ...[
                            DemoSimulatorBar(
                              controller: _controller,
                              onFeedback: _showSnack,
                            ),
                            const SizedBox(height: 16),
                          ],
                          KpiGrid(state: _controller.state),
                          const SizedBox(height: 18),
                          LayoutBuilder(
                            builder: (context, constraints) {
                              if (constraints.maxWidth >= 980) {
                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      flex: 6,
                                      child: PickWavePanel(
                                        controller: _controller,
                                        onFeedback: _showSnack,
                                      ),
                                    ),
                                    const SizedBox(width: 18),
                                    Expanded(
                                      flex: 5,
                                      child: AuditLogPanel(
                                        controller: _controller,
                                        onFeedback: _showSnack,
                                      ),
                                    ),
                                  ],
                                );
                              }
                              return Column(
                                children: [
                                  PickWavePanel(
                                    controller: _controller,
                                    onFeedback: _showSnack,
                                  ),
                                  const SizedBox(height: 18),
                                  AuditLogPanel(
                                    controller: _controller,
                                    onFeedback: _showSnack,
                                  ),
                                ],
                              );
                            },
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

class _InfoBanner extends StatelessWidget {
  const _InfoBanner({
    required this.message,
    required this.color,
    required this.icon,
    this.onDismiss,
  });

  final String message;
  final Color color;
  final IconData icon;
  final VoidCallback? onDismiss;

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
              message,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          if (onDismiss != null)
            IconButton(
              icon: const Icon(Icons.close_rounded, size: 16),
              color: AppColors.textSecondary,
              onPressed: onDismiss,
            ),
        ],
      ),
    );
  }
}
