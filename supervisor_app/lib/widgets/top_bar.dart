import 'package:flutter/material.dart';

import '../controllers/dashboard_controller.dart';
import '../theme/app_theme.dart';

class SupervisorTopBar extends StatefulWidget {
  const SupervisorTopBar({
    super.key,
    required this.controller,
  });

  final DashboardController controller;

  @override
  State<SupervisorTopBar> createState() => _SupervisorTopBarState();
}

class _SupervisorTopBarState extends State<SupervisorTopBar> {
  late final TextEditingController _urlController;

  @override
  void initState() {
    super.initState();
    _urlController = TextEditingController(text: widget.controller.baseUrl);
  }

  @override
  void didUpdateWidget(covariant SupervisorTopBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_urlController.text != widget.controller.baseUrl &&
        !FocusScope.of(context).hasFocus) {
      _urlController.text = widget.controller.baseUrl;
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  void _applyUrl() {
    widget.controller.updateBaseUrl(_urlController.text);
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final synced = c.isConnected;
    final statusColor = synced ? AppColors.success : AppColors.warning;
    final statusText = synced
        ? 'SCANNER SYNCED'
        : (c.simulatedBufferedEvents > 0
            ? 'DEAD ZONE — CACHING LOCALLY (${c.simulatedBufferedEvents})'
            : 'DEAD ZONE — CACHING LOCALLY');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Wrap(
        spacing: 16,
        runSpacing: 12,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // Brand & Status Pill
          Wrap(
            spacing: 14,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.accent.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColors.accent.withValues(alpha: 0.4),
                      ),
                    ),
                    child: const Icon(
                      Icons.qr_code_scanner_rounded,
                      color: AppColors.accent,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Picker Supervisor',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                          letterSpacing: -0.3,
                        ),
                      ),
                      Text(
                        'Wearable Warehouse Scanner Console',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              _ConnectionStatusPill(
                label: statusText,
                color: statusColor,
                synced: synced,
                lastSyncedAt: c.lastSyncedAt,
              ),
            ],
          ),

          // Endpoint Input + Demo Mode Toggle
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 245,
                child: TextField(
                  controller: _urlController,
                  enabled: !c.demoMode,
                  style: const TextStyle(
                    fontSize: 13,
                    fontFamily: 'monospace',
                    color: AppColors.textPrimary,
                  ),
                  decoration: InputDecoration(
                    labelText: c.demoMode
                        ? 'Base URL (Demo Mode Active)'
                        : (c.isCloudBackend
                            ? 'EduCloud Server URL'
                            : 'Server / Wristband URL'),
                    isDense: true,
                    prefixIcon: const Icon(
                      Icons.wifi_tethering_rounded,
                      size: 16,
                      color: AppColors.accent,
                    ),
                  ),
                  onSubmitted: (_) => _applyUrl(),
                ),
              ),
              if (!c.demoMode)
                OutlinedButton.icon(
                  onPressed: _applyUrl,
                  icon: const Icon(Icons.sync_rounded, size: 16),
                  label: const Text('Apply'),
                ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: c.demoMode
                      ? AppColors.accent.withValues(alpha: 0.14)
                      : AppColors.background,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: c.demoMode ? AppColors.accent : AppColors.border,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.science_outlined,
                      size: 16,
                      color: c.demoMode
                          ? AppColors.accent
                          : AppColors.textSecondary,
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'Demo / Mock Mode',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Switch(
                      value: c.demoMode,
                      activeThumbColor: AppColors.background,
                      activeTrackColor: AppColors.accent,
                      onChanged: (val) => c.setDemoMode(val),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ConnectionStatusPill extends StatelessWidget {
  const _ConnectionStatusPill({
    required this.label,
    required this.color,
    required this.synced,
    required this.lastSyncedAt,
  });

  final String label;
  final Color color;
  final bool synced;
  final DateTime? lastSyncedAt;

  String _formatLastSync(DateTime dt) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final ss = dt.second.toString().padLeft(2, '0');
    return '$hh:$mm:$ss';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.6)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.6),
                  blurRadius: 6,
                  spreadRadius: 1,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
              letterSpacing: 0.4,
            ),
          ),
          if (synced && lastSyncedAt != null) ...[
            const SizedBox(width: 8),
            Text(
              '• ${_formatLastSync(lastSyncedAt!)}',
              style: const TextStyle(
                fontSize: 11,
                fontFamily: 'monospace',
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
