import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controllers/dashboard_controller.dart';
import '../models/picker_models.dart';
import '../services/csv_export.dart';
import '../theme/app_theme.dart';

class AuditLogPanel extends StatefulWidget {
  const AuditLogPanel({
    super.key,
    required this.controller,
    required this.onFeedback,
  });

  final DashboardController controller;
  final ValueChanged<String> onFeedback;

  @override
  State<AuditLogPanel> createState() => _AuditLogPanelState();
}

class _AuditLogPanelState extends State<AuditLogPanel> {
  ScanEventType? _filter;

  Future<void> _exportCsv(List<ScanEvent> events) async {
    final csv = buildAuditLogCsv(events);
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    final filename = 'shift_audit_log_$stamp.csv';
    final downloaded = await downloadCsvFile(filename, csv);
    if (downloaded) {
      widget.onFeedback('Downloaded $filename (${events.length} rows).');
    } else {
      await Clipboard.setData(ClipboardData(text: csv));
      widget.onFeedback(
        'Copied CSV (${events.length} rows) to clipboard (direct download supported on Web).',
      );
    }
  }

  Future<void> _copyCsv(List<ScanEvent> events) async {
    final csv = buildAuditLogCsv(events);
    await Clipboard.setData(ClipboardData(text: csv));
    widget.onFeedback('Copied CSV (${events.length} rows) to clipboard.');
  }

  @override
  Widget build(BuildContext context) {
    final allEvents = widget.controller.state.events;
    final filtered = (_filter == null
            ? allEvents
            : allEvents.where((e) => e.type == _filter).toList())
        .reversed
        .toList();

    final pickedCount =
        allEvents.where((e) => e.type == ScanEventType.picked).length;
    final emptyCount =
        allEvents.where((e) => e.type == ScanEventType.emptyBin).length;
    final wrongCount =
        allEvents.where((e) => e.type == ScanEventType.wrongScan).length;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.receipt_long_outlined,
                      color: AppColors.accent,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'Shift Scan & Dead-Zone Audit Log',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: allEvents.isEmpty
                          ? null
                          : () => _exportCsv(allEvents),
                      icon: const Icon(Icons.download_rounded, size: 16),
                      label: const Text('Export CSV'),
                    ),
                    OutlinedButton.icon(
                      onPressed: allEvents.isEmpty
                          ? null
                          : () => _copyCsv(allEvents),
                      icon: const Icon(Icons.copy_rounded, size: 15),
                      label: const Text('Copy CSV'),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.danger,
                        side: BorderSide(
                          color: AppColors.danger.withValues(alpha: 0.45),
                        ),
                      ),
                      onPressed: widget.controller.isMutating ||
                              allEvents.isEmpty
                          ? null
                          : () async {
                              final msg = await widget.controller.clearLogs();
                              widget.onFeedback(msg);
                            },
                      icon: const Icon(Icons.delete_sweep_outlined, size: 16),
                      label: const Text('Clear Log'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _FilterPill(
                  label: 'ALL (${allEvents.length})',
                  selected: _filter == null,
                  color: AppColors.accent,
                  onTap: () => setState(() => _filter = null),
                ),
                _FilterPill(
                  label: 'PICKED ($pickedCount)',
                  selected: _filter == ScanEventType.picked,
                  color: AppColors.success,
                  onTap: () => setState(() => _filter = ScanEventType.picked),
                ),
                _FilterPill(
                  label: 'EMPTY_BIN ($emptyCount)',
                  selected: _filter == ScanEventType.emptyBin,
                  color: AppColors.warning,
                  onTap: () => setState(() => _filter = ScanEventType.emptyBin),
                ),
                _FilterPill(
                  label: 'WRONG_SCAN ($wrongCount)',
                  selected: _filter == ScanEventType.wrongScan,
                  color: AppColors.danger,
                  onTap: () => setState(() => _filter = ScanEventType.wrongScan),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 12),
            if (filtered.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: const Column(
                  children: [
                    Icon(
                      Icons.history_toggle_off_rounded,
                      size: 32,
                      color: AppColors.textSecondary,
                    ),
                    SizedBox(height: 8),
                    Text(
                      'No scan events recorded yet',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Scans and empty-bin flags logged to LittleFS appear here automatically when synced.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: filtered.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) => _AuditRow(event: filtered[index]),
              ),
          ],
        ),
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.18) : AppColors.background,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? color : AppColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: selected ? color : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _AuditRow extends StatelessWidget {
  const _AuditRow({required this.event});

  final ScanEvent event;

  Color _badgeColor(ScanEventType type) {
    switch (type) {
      case ScanEventType.picked:
        return AppColors.success;
      case ScanEventType.emptyBin:
        return AppColors.warning;
      case ScanEventType.wrongScan:
        return AppColors.danger;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _badgeColor(event.type);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: color.withValues(alpha: 0.6)),
                ),
                child: Text(
                  event.type.wireValue,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
              if (event.offline)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: AppColors.warning.withValues(alpha: 0.5),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.sd_storage_outlined,
                        size: 11,
                        color: AppColors.warning,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'CACHED IN DEAD ZONE',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppColors.warning,
                        ),
                      ),
                    ],
                  ),
                ),
              Text(
                event.formattedTimestamp,
                style: const TextStyle(
                  fontSize: 12,
                  fontFamily: 'monospace',
                  color: AppColors.textSecondary,
                ),
              ),
              Text(
                'Bin ${event.bin}',
                style: const TextStyle(
                  fontSize: 12,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w700,
                  color: AppColors.accent,
                ),
              ),
              if (event.barcode.isNotEmpty)
                Text(
                  'Code: ${event.barcode}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontFamily: 'monospace',
                    color: AppColors.textPrimary,
                  ),
                ),
            ],
          ),
          if (event.item.isNotEmpty || event.detail.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              [
                if (event.item.isNotEmpty) event.item,
                if (event.detail.isNotEmpty) event.detail,
              ].join(' — '),
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
