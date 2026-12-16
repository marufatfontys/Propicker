import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../controllers/monitor_controller.dart';
import '../models/pharma_models.dart';
import '../services/csv_export.dart';
import '../theme/app_theme.dart';
import 'badges.dart';

class CompletedAuditView extends StatefulWidget {
  const CompletedAuditView({
    super.key,
    required this.controller,
    required this.onFeedback,
  });

  final MonitorController controller;
  final ValueChanged<String> onFeedback;

  @override
  State<CompletedAuditView> createState() => _CompletedAuditViewState();
}

class _CompletedAuditViewState extends State<CompletedAuditView> {
  int? _expandedOrderId;
  String? _eventFilter;

  Future<void> _exportCsv(List<AuditEvent> events) async {
    final csv = buildAuditCsv(events);
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    final name = 'pharmapick_audit_$stamp.csv';
    final downloaded = await downloadCsvFile(name, csv);
    if (downloaded) {
      widget.onFeedback('Downloaded $name (${events.length} rows).');
    } else {
      await Clipboard.setData(ClipboardData(text: csv));
      widget.onFeedback('Copied CSV (${events.length} rows) to clipboard.');
    }
  }

  Color _eventColor(String type) {
    switch (type) {
      case 'PICKED':
      case 'ORDER_DONE':
        return AppColors.success;
      case 'EMPTY_BIN':
      case 'STOP_PICKING':
        return AppColors.warning;
      case 'WRONG_SCAN':
        return AppColors.danger;
      default:
        return AppColors.accent;
    }
  }

  @override
  Widget build(BuildContext context) {
    final completed = widget.controller.snapshot.completedOrders;
    final allEvents = widget.controller.snapshot.events;
    final filteredEvents = (_eventFilter == null
            ? allEvents
            : allEvents.where((e) => e.type == _eventFilter).toList())
        .reversed
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Completed Picks + GS1 Serialized Pack Recall Audit
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.check_circle_outline_rounded,
                      color: AppColors.success,
                      size: 20,
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Completed Picks & GS1 Recall Audit Trail',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            'Click any serialized order to expand its recorded GS1 pack serials, batches, and expiry dates',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Divider(height: 1),
                const SizedBox(height: 12),
                if (completed.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: Center(
                      child: Text(
                        'No completed picks yet.',
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                    ),
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: completed.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, idx) {
                      final o = completed[idx];
                      final expanded = _expandedOrderId == o.id;
                      return Container(
                        decoration: BoxDecoration(
                          color: AppColors.background,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: expanded
                                ? AppColors.accent
                                : AppColors.border,
                          ),
                        ),
                        child: Column(
                          children: [
                            InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: o.packs.isEmpty
                                  ? null
                                  : () => setState(
                                        () => _expandedOrderId =
                                            expanded ? null : o.id,
                                      ),
                              child: Padding(
                                padding: const EdgeInsets.all(13),
                                child: Wrap(
                                  spacing: 12,
                                  runSpacing: 8,
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          o.orderNumber,
                                          style: const TextStyle(
                                            fontFamily: 'monospace',
                                            fontWeight: FontWeight.w800,
                                            fontSize: 15,
                                          ),
                                        ),
                                        ModePill(mode: o.mode),
                                        CategoryPill(category: o.category),
                                        Text(
                                          'Bin: ${o.bins.isEmpty ? (o.pickBin ?? "—") : o.bins.join(", ")}',
                                          style: const TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 12,
                                            color: AppColors.textSecondary,
                                          ),
                                        ),
                                        if (o.picker.isNotEmpty)
                                          Text(
                                            '· ${o.picker}',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: AppColors.textSecondary,
                                            ),
                                          ),
                                      ],
                                    ),
                                    Wrap(
                                      spacing: 12,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          'Picked ${o.pickedQty}/${o.totalQty}',
                                          style: const TextStyle(
                                            fontFamily: 'monospace',
                                            fontWeight: FontWeight.w700,
                                            fontSize: 12,
                                            color: AppColors.success,
                                          ),
                                        ),
                                        if (o.notPickedQty > 0)
                                          Text(
                                            'Short: ${o.notPickedQty}',
                                            style: const TextStyle(
                                              fontFamily: 'monospace',
                                              fontWeight: FontWeight.w700,
                                              fontSize: 12,
                                              color: AppColors.danger,
                                            ),
                                          ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.accent
                                                .withValues(alpha: 0.14),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            '${o.packs.length} GS1 packs${o.packs.isNotEmpty ? (expanded ? " ▲" : " ▼") : ""}',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.accent,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          formatClockTime(o.completedAtMs),
                                          style: const TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 11,
                                            color: AppColors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (expanded && o.packs.isNotEmpty)
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(12),
                                decoration: const BoxDecoration(
                                  border: Border(
                                    top: BorderSide(color: AppColors.border),
                                  ),
                                ),
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: o.packs.map((p) {
                                    return Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.surface,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: AppColors.border,
                                        ),
                                      ),
                                      child: Text(
                                        '${p.serial} · ${p.batch} · exp ${p.expiry}',
                                        style: const TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 11,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Shift Scan & Dead-Zone Audit Log
        Card(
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
                    const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.receipt_long_outlined,
                          color: AppColors.accent,
                          size: 20,
                        ),
                        SizedBox(width: 8),
                        Text(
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
                      children: [
                        FilledButton.icon(
                          onPressed: allEvents.isEmpty
                              ? null
                              : () => _exportCsv(allEvents),
                          icon: const Icon(Icons.download_rounded, size: 15),
                          label: const Text('Export CSV'),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.danger,
                          ),
                          onPressed: allEvents.isEmpty
                              ? null
                              : () async {
                                  final msg =
                                      await widget.controller.clearLogs();
                                  widget.onFeedback(msg);
                                },
                          icon: const Icon(
                            Icons.delete_sweep_outlined,
                            size: 15,
                          ),
                          label: const Text('Clear Log'),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final type in [
                      null,
                      'PICKED',
                      'EMPTY_BIN',
                      'WRONG_SCAN',
                      'BIN_CLAIMED',
                      'LOGIN',
                    ])
                      ChoiceChip(
                        label: Text(type ?? 'ALL (${allEvents.length})'),
                        selected: _eventFilter == type,
                        onSelected: (_) => setState(() => _eventFilter = type),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(height: 1),
                const SizedBox(height: 12),
                if (filteredEvents.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text(
                        'No scan events match this filter.',
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                    ),
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: filteredEvents.length.clamp(0, 60),
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, idx) {
                      final ev = filteredEvents[idx];
                      final color = _eventColor(ev.type);
                      return Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: AppColors.background,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: color.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(5),
                                    border: Border.all(
                                      color: color.withValues(alpha: 0.6),
                                    ),
                                  ),
                                  child: Text(
                                    ev.type,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: color,
                                    ),
                                  ),
                                ),
                                if (ev.offline)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.warning
                                          .withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    child: const Text(
                                      'CACHED IN DEAD ZONE',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.warning,
                                      ),
                                    ),
                                  ),
                                Text(
                                  ev.formattedTimestamp,
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 11,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                                if (ev.orderNumber.isNotEmpty)
                                  Text(
                                    ev.orderNumber,
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12,
                                      color: AppColors.accent,
                                    ),
                                  ),
                                if (ev.picker.isNotEmpty)
                                  Text(
                                    ev.picker,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                Text(
                                  'Loc ${ev.bin}',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 11,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                            if (ev.item.isNotEmpty || ev.detail.isNotEmpty) ...[
                              const SizedBox(height: 5),
                              Text(
                                [
                                  if (ev.item.isNotEmpty) ev.item,
                                  if (ev.detail.isNotEmpty) ev.detail,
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
                    },
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
