import 'package:flutter/material.dart';

import '../controllers/monitor_controller.dart';
import '../models/pharma_models.dart';
import '../theme/app_theme.dart';
import 'badges.dart';
import 'productivity_chart_card.dart';

class OverviewQueueView extends StatefulWidget {
  const OverviewQueueView({
    super.key,
    required this.controller,
    required this.onOpenPickRun,
    required this.onFeedback,
  });

  final MonitorController controller;
  final ValueChanged<OrderRow> onOpenPickRun;
  final ValueChanged<String> onFeedback;

  @override
  State<OverviewQueueView> createState() => _OverviewQueueViewState();
}

class _OverviewQueueViewState extends State<OverviewQueueView> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final snap = c.snapshot;
    final kpis = snap.kpis;
    final q = _search.trim().toLowerCase();

    final filteredQueue = snap.orderQueue.where((o) {
      if (q.isEmpty) return true;
      return o.orderNumber.toLowerCase().contains(q) ||
          o.groupName.toLowerCase().contains(q) ||
          o.category.toLowerCase().contains(q) ||
          o.activePicker.toLowerCase().contains(q);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 5-Card Executive KPI Row
        LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints.maxWidth;
            final cols = w >= 1150 ? 5 : (w >= 720 ? 3 : 2);
            const gap = 12.0;
            final itemW = (w - gap * (cols - 1)) / cols;
            final cards = [
              _KpiTile(
                label: 'Open Orders',
                value: '${kpis.openOrders}',
                sub: 'Waiting in priority queue',
                icon: Icons.assignment_outlined,
                color: AppColors.accent,
              ),
              _KpiTile(
                label: 'Now Being Picked',
                value: '${kpis.ongoingOrders}',
                sub: snap.device.activePicker.isNotEmpty
                    ? 'Wristband: ${snap.device.activePicker}'
                    : 'Active floor pickers',
                icon: Icons.qr_code_scanner_rounded,
                color: AppColors.accent,
              ),
              _KpiTile(
                label: 'Completed Picks',
                value: '${kpis.completedOrders}',
                sub: 'Ready for dispatch / audit',
                icon: Icons.check_circle_outline_rounded,
                color: AppColors.success,
              ),
              _KpiTile(
                label: 'Products / Hour',
                value: '${kpis.avgUnitsPerHour}',
                sub: 'Current hr: ${kpis.currentHourUnits} units',
                icon: Icons.speed_rounded,
                color: AppColors.success,
              ),
              _KpiTile(
                label: 'Stock / Expiry Alerts',
                value: '${kpis.lowStockCount}',
                sub: '${kpis.emptyBinsFlagged} empty bin skips',
                icon: Icons.warning_amber_rounded,
                color: kpis.lowStockCount > 0
                    ? AppColors.warning
                    : AppColors.success,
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
        ),
        const SizedBox(height: 16),

        // Productivity Graph + Ongoing Picks Spotlight
        LayoutBuilder(
          builder: (context, constraints) {
            final chart = ProductivityChartCard(
              buckets: snap.productivity,
              avgPerHour: kpis.avgUnitsPerHour,
              totalToday: kpis.unitsPickedToday,
            );
            final ongoingCard = _OngoingSpotlightCard(
              ongoing: snap.ongoingOrders,
              onOpenPickRun: widget.onOpenPickRun,
              onStop: (o) async {
                final msg = await c.stopPicking(o.id, o.orderNumber);
                widget.onFeedback(msg);
              },
            );

            if (constraints.maxWidth >= 980) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 6, child: chart),
                  const SizedBox(width: 16),
                  Expanded(flex: 4, child: ongoingCard),
                ],
              );
            }
            return Column(
              children: [
                chart,
                const SizedBox(height: 16),
                ongoingCard,
              ],
            );
          },
        ),
        const SizedBox(height: 16),

        // Priority Order Queue Table Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.view_list_rounded,
                          color: AppColors.accent,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'Live Order Queue',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 10),
                        _ModeFilterChip(
                          label: 'All',
                          selected: c.modeFilter == null,
                          onTap: () => c.setModeFilter(null),
                        ),
                        const SizedBox(width: 6),
                        _ModeFilterChip(
                          label: 'Ambient',
                          selected: c.modeFilter == 'ambient',
                          onTap: () => c.setModeFilter('ambient'),
                        ),
                        const SizedBox(width: 6),
                        _ModeFilterChip(
                          label: 'Cool',
                          selected: c.modeFilter == 'cool',
                          onTap: () => c.setModeFilter('cool'),
                        ),
                      ],
                    ),
                    SizedBox(
                      width: 260,
                      child: TextField(
                        onChanged: (v) => setState(() => _search = v),
                        decoration: const InputDecoration(
                          hintText: 'Search RX-, group, category...',
                          prefixIcon: Icon(Icons.search_rounded, size: 17),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Divider(height: 1),
                const SizedBox(height: 12),
                if (filteredQueue.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: Center(
                      child: Text(
                        'No active orders in queue — place an order from /portal to see it arrive live.',
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                    ),
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: filteredQueue.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final o = filteredQueue[i];
                      return _OrderQueueRow(
                        order: o,
                        onPick: () => widget.onOpenPickRun(o),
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

class _KpiTile extends StatelessWidget {
  const _KpiTile({
    required this.label,
    required this.value,
    required this.sub,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final String sub;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                Icon(icon, size: 16, color: color),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
                fontFamily: 'monospace',
              ),
            ),
            const SizedBox(height: 4),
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
    );
  }
}

class _OngoingSpotlightCard extends StatelessWidget {
  const _OngoingSpotlightCard({
    required this.ongoing,
    required this.onOpenPickRun,
    required this.onStop,
  });

  final List<OrderRow> ongoing;
  final ValueChanged<OrderRow> onOpenPickRun;
  final ValueChanged<OrderRow> onStop;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(
                  Icons.directions_run_rounded,
                  color: AppColors.accent,
                  size: 20,
                ),
                SizedBox(width: 8),
                Text(
                  'Ongoing / Now Being Picked',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (ongoing.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 14),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.border),
                ),
                child: const Text(
                  'No order is actively being picked right now.\nTap an order on the ESP32 wristband or click Pick below.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                    height: 1.5,
                  ),
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: ongoing.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, idx) {
                  final o = ongoing[idx];
                  return Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.accent.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColors.accent.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              o.orderNumber,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                                color: AppColors.accent,
                              ),
                            ),
                            const SizedBox(width: 8),
                            CategoryPill(category: o.category),
                            const Spacer(),
                            Text(
                              '${o.pickedQty}/${o.totalQty} u',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Picker: ${o.activePicker.isEmpty ? "Active" : o.activePicker}  ·  Bin: ${o.bins.isEmpty ? "—" : o.bins.join(", ")}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: o.progress,
                            minHeight: 6,
                            backgroundColor: AppColors.background,
                            valueColor: const AlwaysStoppedAnimation(
                              AppColors.accent,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => onOpenPickRun(o),
                                child: const Text('Inspect / Pick'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.warning,
                              ),
                              onPressed: () => onStop(o),
                              child: const Text('Stop'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _OrderQueueRow extends StatelessWidget {
  const _OrderQueueRow({required this.order, required this.onPick});
  final OrderRow order;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: order.pickingActive
            ? AppColors.accent.withValues(alpha: 0.08)
            : AppColors.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: order.pickingActive
              ? AppColors.accent.withValues(alpha: 0.6)
              : AppColors.border,
        ),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                order.orderNumber,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              ModePill(mode: order.mode),
              Text(
                order.groupName,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              CategoryPill(category: order.category),
              if (order.pickingActive)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'PICKING · ${order.activePicker}',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: AppColors.accent,
                    ),
                  ),
                ),
              if (!order.pickingActive && order.cooldownRemainingSec > 0)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'COOLDOWN ${order.cooldownRemainingSec}s',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: AppColors.warning,
                    ),
                  ),
                ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${order.pickedQty}/${order.totalQty} units · ${order.itemCount} lines',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                formatClockTime(order.createdAtMs),
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(width: 12),
              FilledButton.icon(
                onPressed: onPick,
                icon: const Icon(Icons.qr_code_scanner_rounded, size: 15),
                label: Text(order.pickingActive ? 'Open' : 'Pick'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ModeFilterChip extends StatelessWidget {
  const _ModeFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.accent.withValues(alpha: 0.18)
              : AppColors.background,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? AppColors.accent : AppColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: selected ? AppColors.accent : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}
