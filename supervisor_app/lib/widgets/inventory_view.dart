import 'package:flutter/material.dart';

import '../controllers/monitor_controller.dart';
import '../theme/app_theme.dart';
import 'badges.dart';

class InventoryView extends StatefulWidget {
  const InventoryView({
    super.key,
    required this.controller,
    required this.onFeedback,
  });

  final MonitorController controller;
  final ValueChanged<String> onFeedback;

  @override
  State<InventoryView> createState() => _InventoryViewState();
}

class _InventoryViewState extends State<InventoryView> {
  String _search = '';
  bool _alertsOnly = false;

  @override
  Widget build(BuildContext context) {
    final snap = widget.controller.snapshot;
    final q = _search.trim().toLowerCase();

    final items = snap.inventory.where((p) {
      if (_alertsOnly && !p.isLowStock && !p.isExpired) return false;
      if (q.isEmpty) return true;
      return p.name.toLowerCase().contains(q) ||
          p.sku.toLowerCase().contains(q) ||
          p.locationBarcode.toLowerCase().contains(q);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Stock & Expiry Tracking Card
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
                          Icons.inventory_2_outlined,
                          color: AppColors.accent,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Medicine Stock & Expiry Tracking (${items.length})',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 10),
                        FilterChip(
                          label: const Text('Alerts Only'),
                          selected: _alertsOnly,
                          onSelected: (v) => setState(() => _alertsOnly = v),
                        ),
                      ],
                    ),
                    SizedBox(
                      width: 260,
                      child: TextField(
                        onChanged: (v) => setState(() => _search = v),
                        decoration: const InputDecoration(
                          hintText: 'Search SKU, medicine, location...',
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
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, idx) {
                    final p = items[idx];
                    final stockRatio = (p.stock / 50.0).clamp(0.0, 1.0);
                    final stockColor = p.isExpired
                        ? AppColors.danger
                        : (p.isLowStock ? AppColors.warning : AppColors.success);

                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: p.isExpired
                              ? AppColors.danger.withValues(alpha: 0.7)
                              : (p.isLowStock
                                  ? AppColors.warning.withValues(alpha: 0.65)
                                  : AppColors.border),
                        ),
                      ),
                      child: Wrap(
                        spacing: 14,
                        runSpacing: 10,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          SizedBox(
                            width: 390,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      p.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14,
                                      ),
                                    ),
                                    ModePill(
                                      mode: p.requiresColdChain
                                          ? 'cool'
                                          : 'ambient',
                                    ),
                                    if (p.isExpired)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.danger
                                              .withValues(alpha: 0.18),
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                        child: const Text(
                                          'EXPIRED',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.danger,
                                          ),
                                        ),
                                      ),
                                    if (p.isLowStock)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.warning
                                              .withValues(alpha: 0.18),
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                        child: const Text(
                                          'LOW STOCK',
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.warning,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${p.sku} · Loc ${p.locationBarcode} · Batch ${p.batchLot} · Exp ${p.expiryDate}',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 11,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 110,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      '${p.stock} units',
                                      style: TextStyle(
                                        fontFamily: 'monospace',
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14,
                                        color: stockColor,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(999),
                                      child: LinearProgressIndicator(
                                        value: stockRatio,
                                        minHeight: 5,
                                        backgroundColor: AppColors.surface,
                                        valueColor:
                                            AlwaysStoppedAnimation(stockColor),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 14),
                              OutlinedButton.icon(
                                onPressed: () async {
                                  final msg = await widget.controller
                                      .restockProduct(p.id, p.name, 25);
                                  widget.onFeedback(msg);
                                },
                                icon: const Icon(Icons.add_rounded, size: 15),
                                label: const Text('+25'),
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
        ),
        const SizedBox(height: 16),

        // Packing Bin Pool (20 totes + 2h Cooldown Release Override)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.all_inbox_outlined,
                      color: AppColors.accent,
                      size: 20,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Packing Bin Pool (2-Hour Post-Pick Cooldown)',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: snap.bins.map((b) {
                    final color = b.status == 'available'
                        ? AppColors.success
                        : (b.status == 'in_use'
                            ? AppColors.accent
                            : AppColors.warning);
                    return Container(
                      width: 230,
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: color.withValues(alpha: 0.55),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  b.qrCode,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                b.status.replaceAll('_', ' ').toUpperCase(),
                                style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                  color: color,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            b.status == 'in_use'
                                ? 'Held by ${b.orderNumber ?? ""}'
                                : (b.status == 'cooldown'
                                    ? 'Ready in ${b.cooldownMinsRemaining} min'
                                    : 'Ready for next order'),
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          if (b.status == 'cooldown') ...[
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton(
                                onPressed: () async {
                                  final msg = await widget.controller
                                      .releaseBin(b.qrCode);
                                  widget.onFeedback(msg);
                                },
                                child: const Text('Release Early'),
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
