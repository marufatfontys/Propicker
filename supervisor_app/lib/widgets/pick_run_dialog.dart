import 'package:flutter/material.dart';

import '../controllers/monitor_controller.dart';
import '../models/pharma_models.dart';
import '../theme/app_theme.dart';
import '../utils/gs1_parser.dart';
import 'badges.dart';

/// Interactive Browser Pick Run (Bin QR Gate -> Location Scan -> SKU/GS1 Unit Scan)
/// Mirrors Retool PickRun.tsx while syncing with the same EduCloud SQLite order as the ESP32!
class PickRunDialog extends StatefulWidget {
  const PickRunDialog({
    super.key,
    required this.controller,
    required this.orderId,
    required this.onFeedback,
  });

  final MonitorController controller;
  final int orderId;
  final ValueChanged<String> onFeedback;

  @override
  State<PickRunDialog> createState() => _PickRunDialogState();
}

class _PickRunDialogState extends State<PickRunDialog> {
  PickRunState? _run;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  bool _locationVerified = false;
  String _verifiedLocation = '';
  bool _emptyArmed = false;

  final _binCtrl = TextEditingController();
  final _locCtrl = TextEditingController();
  final _unitCtrl = TextEditingController();
  final _addBinCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _binCtrl.dispose();
    _locCtrl.dispose();
    _unitCtrl.dispose();
    _addBinCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final fetched = await widget.controller.fetchPickRun(widget.orderId);
      if (!mounted) return;
      setState(() {
        _run = fetched;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load pick run: $e';
        _loading = false;
      });
    }
  }

  PickRunTask? get _currentTask {
    final tasks = _run?.tasks ?? const [];
    for (final t in tasks) {
      if (!t.isDone) return t;
    }
    return null;
  }

  Future<void> _submitBin() async {
    final code = _binCtrl.text.trim();
    if (code.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final res = await widget.controller.assignBin(widget.orderId, code);
    _binCtrl.clear();
    if (!mounted) return;
    if (res.ok) {
      await _load();
      setState(() => _busy = false);
    } else {
      setState(() {
        _error = res.message.isEmpty ? 'Bin assignment rejected.' : res.message;
        _busy = false;
      });
    }
  }

  void _verifyLocation() {
    final task = _currentTask;
    if (task == null) return;
    final scanned = _locCtrl.text.trim();
    if (scanned.isEmpty) return;
    if (scanned.toUpperCase() != task.locationBarcode.toUpperCase()) {
      setState(() {
        _error = Gs1Parser.looksLikeGs1(scanned)
            ? 'That is a medicine pack — scan location ${task.locationBarcode} first.'
            : 'Wrong location — go to ${task.locationBarcode}.';
      });
      _locCtrl.clear();
      return;
    }
    setState(() {
      _locationVerified = true;
      _verifiedLocation = scanned.toUpperCase();
      _error = null;
    });
    _locCtrl.clear();
  }

  Future<void> _submitUnit() async {
    final task = _currentTask;
    if (task == null) return;
    final raw = _unitCtrl.text.trim();
    if (raw.isEmpty) return;
    _unitCtrl.clear();

    final gs1 = Gs1Parser.looksLikeGs1(raw) ? Gs1Parser.parse(raw) : null;
    setState(() {
      _busy = true;
      _error = null;
    });

    final res = await widget.controller.confirmPick(
      taskId: task.id,
      scannedLocation: _verifiedLocation,
      scannedSku: raw,
      gtin: gs1?.gtin,
      batch: gs1?.batch,
      expiry: gs1?.expiry,
      serial: gs1?.serial,
    );
    if (!mounted) return;
    if (res.ok) {
      final done = (res.data?['taskDone'] as bool?) ?? false;
      final orderStatus = (res.data?['orderStatus'] as String?) ?? 'picking';
      if (done) {
        _locationVerified = false;
        _verifiedLocation = '';
        _emptyArmed = false;
      }
      if (orderStatus == 'completed') {
        widget.onFeedback('Order ${_run?.orderNumber ?? ""} completed!');
        Navigator.of(context).pop();
        return;
      }
      await _load();
      setState(() => _busy = false);
    } else {
      setState(() {
        _error = res.message.isEmpty ? 'Pick rejected.' : res.message;
        _busy = false;
      });
    }
  }

  Future<void> _skipLine() async {
    final task = _currentTask;
    if (task == null) return;
    if (!_emptyArmed) {
      setState(() => _emptyArmed = true);
      return;
    }
    setState(() {
      _busy = true;
      _emptyArmed = false;
    });
    final res = await widget.controller.skipTask(task.id);
    if (!mounted) return;
    if (res.ok) {
      _locationVerified = false;
      _verifiedLocation = '';
      if ((res.data?['orderStatus'] as String?) == 'completed') {
        widget.onFeedback('Order ${_run?.orderNumber ?? ""} completed (with short line).');
        Navigator.of(context).pop();
        return;
      }
      await _load();
    } else {
      setState(() => _error = res.message);
    }
    setState(() => _busy = false);
  }

  Future<void> _addExtraBin() async {
    final code = _addBinCtrl.text.trim();
    if (code.isEmpty) return;
    final res = await widget.controller.addBin(widget.orderId, code);
    _addBinCtrl.clear();
    if (!mounted) return;
    if (res.ok) {
      widget.onFeedback('Added bin $code to ${_run?.orderNumber ?? "order"}.');
      await _load();
    } else {
      setState(() => _error = res.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final run = _run;
    final task = _currentTask;
    final previewGs1 = Gs1Parser.looksLikeGs1(_unitCtrl.text)
        ? Gs1Parser.parse(_unitCtrl.text)
        : null;

    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: _loading || run == null
              ? const SizedBox(
                  height: 180,
                  child: Center(child: CircularProgressIndicator()),
                )
              : SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Dialog Header
                      Row(
                        children: [
                          Text(
                            run.orderNumber,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: AppColors.accent,
                            ),
                          ),
                          const SizedBox(width: 8),
                          CategoryPill(category: run.category),
                          const Spacer(),
                          IconButton(
                            onPressed: () => Navigator.of(context).pop(),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                      if (run.bins.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            'Bins: ${run.bins.join(", ")} · Picker: ${run.activePicker}',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      const Divider(),
                      const SizedBox(height: 12),

                      if (_error != null) ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.danger.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: AppColors.danger.withValues(alpha: 0.6),
                            ),
                          ),
                          child: Text(
                            _error!,
                            style: const TextStyle(
                              color: AppColors.danger,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],

                      if (!run.pickingActive) ...[
                        // Step 0: Packing Bin Gate
                        Text(
                          run.bins.isEmpty
                              ? 'Scan Packing Bin QR to Start'
                              : 'Scan Existing Order Bin to Resume',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          run.bins.isEmpty
                              ? 'Example: PCK-BIN-001 (from /labels.html)'
                              : 'Valid bins for this order: ${run.bins.join(", ")}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _binCtrl,
                          autofocus: true,
                          decoration: const InputDecoration(
                            labelText: 'Bin QR Code',
                            hintText: 'PCK-BIN-001',
                          ),
                          onSubmitted: (_) => _submitBin(),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: _busy ? null : _submitBin,
                            child: Text(
                              run.bins.isEmpty ? 'Claim Bin & Start Picking' : 'Resume Picking',
                            ),
                          ),
                        ),
                      ] else if (task == null) ...[
                        const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Text(
                              'All lines in this order are completed!',
                              style: TextStyle(
                                color: AppColors.success,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ] else ...[
                        // Active Line Card
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.background,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.accent),
                          ),
                          child: Column(
                            children: [
                              Text(
                                task.name,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                task.locationBarcode,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 28,
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.accent,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'SKU: ${task.sku} · GTIN: ${task.gtin} · Picked ${task.pickedQty}/${task.qty}',
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        if (!_locationVerified) ...[
                          TextField(
                            controller: _locCtrl,
                            autofocus: true,
                            decoration: InputDecoration(
                              labelText: 'Step 1: Scan Location Barcode',
                              hintText: task.locationBarcode,
                            ),
                            onSubmitted: (_) => _verifyLocation(),
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton(
                              onPressed: _verifyLocation,
                              child: const Text('Verify Location'),
                            ),
                          ),
                        ] else ...[
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.check_circle_rounded,
                                color: AppColors.success,
                                size: 16,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Location $_verifiedLocation verified — scan pack (${task.qty - task.pickedQty} left)',
                                style: const TextStyle(
                                  color: AppColors.success,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          if (previewGs1 != null) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: Gs1Parser.isExpired(previewGs1.expiry)
                                    ? AppColors.danger.withValues(alpha: 0.16)
                                    : AppColors.surfaceElevated,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'GS1 · ${previewGs1.batch} · exp ${previewGs1.expiry}${Gs1Parser.isExpired(previewGs1.expiry) ? " EXPIRED" : ""} · ${previewGs1.serial}',
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11,
                                  color: Gs1Parser.isExpired(previewGs1.expiry)
                                      ? AppColors.danger
                                      : AppColors.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                          TextField(
                            controller: _unitCtrl,
                            autofocus: true,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              labelText: 'Step 2: Scan Medicine Pack (GS1 DataMatrix or Plain SKU)',
                              hintText: task.sku,
                            ),
                            onSubmitted: (_) => _submitUnit(),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: FilledButton(
                                  onPressed: _busy ? null : _submitUnit,
                                  child: const Text('Confirm Unit'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton(
                                onPressed: () =>
                                    setState(() => _locationVerified = false),
                                child: const Text('Rescan Loc'),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 14),
                        const Divider(),
                        const SizedBox(height: 8),

                        // Bottom Run Actions: Box Empty (2-tap), Add Bin, Stop Picking
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          alignment: WrapAlignment.spaceBetween,
                          children: [
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: _emptyArmed
                                    ? AppColors.danger
                                    : AppColors.warning,
                              ),
                              onPressed: _busy ? null : _skipLine,
                              icon: const Icon(
                                Icons.inventory_2_outlined,
                                size: 15,
                              ),
                              label: Text(
                                _emptyArmed ? 'Confirm Box Empty?' : 'Box Empty',
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 135,
                                  child: TextField(
                                    controller: _addBinCtrl,
                                    decoration: const InputDecoration(
                                      hintText: 'Add bin QR',
                                      isDense: true,
                                    ),
                                    onSubmitted: (_) => _addExtraBin(),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                OutlinedButton(
                                  onPressed: _addExtraBin,
                                  child: const Text('+Bin'),
                                ),
                              ],
                            ),
                            OutlinedButton(
                              onPressed: () async {
                                final msg = await widget.controller.stopPicking(
                                  widget.orderId,
                                  run.orderNumber,
                                );
                                widget.onFeedback(msg);
                                if (context.mounted) Navigator.of(context).pop();
                              },
                              child: const Text('Stop Picking'),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
