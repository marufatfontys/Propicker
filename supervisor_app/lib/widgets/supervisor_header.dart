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

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1440),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Wrap(
              spacing: 14,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                // Brand + Live Wristband Status Pill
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
                            color: const Color(0xFFE0F2FE),
                            borderRadius: BorderRadius.circular(10),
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
                                fontWeight: FontWeight.w800,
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
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: statusColor.withValues(alpha: 0.45),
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
                      onPressed: () => openExternalPath('${c.baseUrl}/portal'),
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
                            ? AppColors.accent.withValues(alpha: 0.1)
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
                            activeThumbColor: Colors.white,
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
        ),
      ),
    );
  }
}
