import 'package:flutter/material.dart';

import '../controllers/dashboard_controller.dart';
import '../models/picker_models.dart';
import '../theme/app_theme.dart';

class PickWavePanel extends StatelessWidget {
  const PickWavePanel({
    super.key,
    required this.controller,
    required this.onFeedback,
  });

  final DashboardController controller;
  final ValueChanged<String> onFeedback;

  Future<void> _showAddTaskDialog(BuildContext context) async {
    final formKey = GlobalKey<FormState>();
    final binCtrl = TextEditingController();
    final itemCtrl = TextEditingController();
    final barcodeCtrl = TextEditingController();
    final qtyCtrl = TextEditingController(text: '1');

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Add Pick Task'),
          content: SizedBox(
            width: 380,
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: binCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Bin Location',
                      hintText: 'e.g. A-03-07',
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Enter a bin code' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: itemCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Item Name',
                      hintText: 'e.g. Optical Limit Switch',
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Enter an item name' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: barcodeCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Barcode / QR Value',
                      hintText: 'e.g. SKU-6021',
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Enter the expected barcode or QR text'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: qtyCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Quantity Required',
                    ),
                    validator: (v) {
                      final parsed = int.tryParse(v?.trim() ?? '');
                      if (parsed == null || parsed < 1) {
                        return 'Enter a whole number >= 1';
                      }
                      return null;
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState?.validate() ?? false) {
                  Navigator.of(dialogContext).pop(true);
                }
              },
              child: const Text('Push to Wristband'),
            ),
          ],
        );
      },
    );

    if (result == true) {
      final msg = await controller.addTask(
        bin: binCtrl.text,
        item: itemCtrl.text,
        barcode: barcodeCtrl.text,
        qtyReq: int.tryParse(qtyCtrl.text.trim()) ?? 1,
      );
      onFeedback(msg);
    }

    binCtrl.dispose();
    itemCtrl.dispose();
    barcodeCtrl.dispose();
    qtyCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tasks = controller.state.tasks;
    final activeTaskId = controller.state.currentTask?.id;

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
                      Icons.assignment_outlined,
                      color: AppColors.accent,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'Active Pick Wave',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Text(
                        '${tasks.length} tasks',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: controller.isMutating
                          ? null
                          : () => _showAddTaskDialog(context),
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('Add Task'),
                    ),
                    OutlinedButton.icon(
                      onPressed: controller.isMutating
                          ? null
                          : () async {
                              final msg = await controller.loadDemoWave();
                              onFeedback(msg);
                            },
                      icon: const Icon(Icons.auto_awesome_outlined, size: 16),
                      label: const Text('Load Demo Wave'),
                    ),
                    OutlinedButton.icon(
                      onPressed: controller.isMutating || tasks.isEmpty
                          ? null
                          : () async {
                              final msg = await controller.resetWave();
                              onFeedback(msg);
                            },
                      icon: const Icon(Icons.restart_alt_rounded, size: 16),
                      label: const Text('Reset Wave'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Divider(height: 1),
            const SizedBox(height: 12),
            if (tasks.isEmpty)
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
                      Icons.inbox_outlined,
                      size: 32,
                      color: AppColors.textSecondary,
                    ),
                    SizedBox(height: 8),
                    Text(
                      'No pick tasks loaded yet',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Add a task or click Load Demo Wave to push /tasks.txt to the wristband.',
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
                itemCount: tasks.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final task = tasks[index];
                  final isActive = task.id == activeTaskId;
                  return _TaskRow(
                    task: task,
                    isActive: isActive,
                    onDelete: controller.isMutating
                        ? null
                        : () async {
                            final msg = await controller.deleteTask(task.id);
                            onFeedback(msg);
                          },
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({
    required this.task,
    required this.isActive,
    required this.onDelete,
  });

  final PickTask task;
  final bool isActive;
  final VoidCallback? onDelete;

  Color _statusColor(TaskStatus status) {
    switch (status) {
      case TaskStatus.done:
        return AppColors.success;
      case TaskStatus.empty:
        return AppColors.warning;
      case TaskStatus.pending:
        return AppColors.accent;
    }
  }

  @override
  Widget build(BuildContext context) {
    final statusColor = _statusColor(task.status);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isActive
            ? AppColors.accent.withValues(alpha: 0.08)
            : AppColors.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isActive ? AppColors.accent : AppColors.border,
          width: isActive ? 1.4 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  task.bin,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: AppColors.accent,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            task.item,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        if (isActive) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.accent,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'ACTIVE',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: AppColors.background,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${task.id}  •  QR/Barcode: ${task.barcode}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontFamily: 'monospace',
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: statusColor.withValues(alpha: 0.6)),
                ),
                child: Text(
                  task.status.wireValue,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Delete task',
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                color: AppColors.textSecondary,
                onPressed: onDelete,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: task.progress,
                    minHeight: 5,
                    backgroundColor: AppColors.surface,
                    valueColor: AlwaysStoppedAnimation<Color>(statusColor),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '${task.qtyPicked} / ${task.qtyReq}',
                style: const TextStyle(
                  fontSize: 12,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
