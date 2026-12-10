import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/fruit_batch.dart';
import '../models/vendor.dart';
import '../models/vendor_settlement.dart';
import '../providers/app_state.dart';
import '../services/database_service.dart';
import '../services/pdf_report_service.dart';
import '../services/receipt_renderer.dart';
import '../widgets/license_gate.dart';
import '../widgets/receipt_preview_dialog.dart';
import 'fruit_list_screen.dart';

class VendorsScreen extends StatefulWidget {
  const VendorsScreen({super.key});

  @override
  State<VendorsScreen> createState() => _VendorsScreenState();
}

class _VendorsScreenState extends State<VendorsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  static final _money = NumberFormat('#,##0.00');
  static final _dateFmt = DateFormat('yyyy-MM-dd HH:mm');

  String _vendorSearch = '';
  String _stockSearch = '';

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _showVendorDialog({Vendor? existing}) async {
    final state = context.read<AppState>();
    final s = state.strings;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final areaCtrl = TextEditingController(text: existing?.area ?? '');

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? s.addVendor : s.editVendor),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: InputDecoration(labelText: s.name),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(labelText: s.phone),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: areaCtrl,
                decoration: InputDecoration(labelText: s.villageArea),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty) return;
              if (existing == null) {
                await state.addVendor(
                  name: nameCtrl.text,
                  phone: phoneCtrl.text,
                  area: areaCtrl.text,
                );
              } else {
                await state.updateVendor(existing.copyWith(
                  name: nameCtrl.text.trim(),
                  phone: phoneCtrl.text.trim(),
                  area: areaCtrl.text.trim(),
                ));
              }
              if (ctx.mounted) Navigator.pop(ctx, true);
            },
            child: Text(s.save),
          ),
        ],
      ),
    );

    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.t('වෙන්ඩර් සුරැකිණි', 'Vendor saved'))),
      );
    }
  }

  Future<void> _showStockInDialog({
    Vendor? preselectedVendor,
    FruitBatch? existingBatch,
  }) async {
    final state = context.read<AppState>();
    final s = state.strings;
    if (state.vendors.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(s.t('පළමුව වෙන්ඩර් කෙනෙකු ලියාපදිංචි කරන්න',
              'Please add a vendor first')),
        ),
      );
      return;
    }

    final isEdit = existingBatch != null;
    final batchCode =
        isEdit ? existingBatch.batchCode : await state.getNextBatchCode();
    if (!mounted) return;

    Vendor selectedVendor;
    if (isEdit) {
      final match = state.vendors.where((v) => v.id == existingBatch.vendorId);
      selectedVendor = match.isNotEmpty ? match.first : state.vendors.first;
    } else {
      selectedVendor = preselectedVendor ?? state.vendors.first;
    }

    StockUnit selectedUnit = isEdit ? existingBatch.stockUnit : StockUnit.kg;
    final batchCtrl = TextEditingController(text: batchCode);
    final fruitCtrl =
        TextEditingController(text: isEdit ? existingBatch.fruitName : '');
    final qtyCtrl = TextEditingController(
      text: isEdit
          ? (existingBatch.isBoxes
              ? existingBatch.remainingCrates.toString()
              : existingBatch.remainingWeightKg.toStringAsFixed(1))
          : '',
    );
    final notesCtrl =
        TextEditingController(text: isEdit ? existingBatch.notes : '');

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text(isEdit ? s.editStock : s.addBatch),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: selectedVendor.id,
                  decoration: InputDecoration(labelText: s.rcVendor),
                  items: state.vendors
                      .map((v) => DropdownMenuItem(
                            value: v.id,
                            child: Text(
                              v.displayNameWithArea,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ))
                      .toList(),
                  onChanged: (id) {
                    if (id == null) return;
                    setModalState(() {
                      selectedVendor =
                          state.vendors.firstWhere((v) => v.id == id);
                    });
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: batchCtrl,
                  decoration: InputDecoration(labelText: s.batchCode),
                ),
                const SizedBox(height: 10),
                Autocomplete<String>(
                  initialValue: TextEditingValue(text: fruitCtrl.text),
                  optionsBuilder: (val) {
                    final options = state.fruits.isNotEmpty
                        ? state.fruits.map((f) => f.name).toList()
                        : FruitBatch.commonFruitSuggestions;
                    if (val.text.isEmpty) {
                      return options;
                    }
                    return options.where((f) =>
                        f.toLowerCase().contains(val.text.toLowerCase()));
                  },
                  onSelected: (selection) {
                    fruitCtrl.text = selection;
                  },
                  fieldViewBuilder: (ctx, ctrl, focus, onSubmit) {
                    return TextField(
                      controller: ctrl,
                      focusNode: focus,
                      onChanged: (v) => fruitCtrl.text = v,
                      decoration: InputDecoration(
                        labelText: s.fruitType,
                        hintText: 'උදා: අඹ (කර්තකොලොම්බන්)',
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                Text(
                  s.stockUnitLabel,
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                const SizedBox(height: 6),
                SegmentedButton<StockUnit>(
                  segments: [
                    ButtonSegment(
                      value: StockUnit.kg,
                      label: Text(s.unitKg),
                      icon: const Icon(Icons.scale_outlined, size: 18),
                    ),
                    ButtonSegment(
                      value: StockUnit.boxes,
                      label: Text(s.unitBoxes),
                      icon: const Icon(Icons.inventory_2_outlined, size: 18),
                    ),
                  ],
                  selected: {selectedUnit},
                  onSelectionChanged: (sel) {
                    setModalState(() => selectedUnit = sel.first);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: qtyCtrl,
                  keyboardType: selectedUnit == StockUnit.boxes
                      ? TextInputType.number
                      : const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: selectedUnit == StockUnit.boxes
                        ? s.boxesQtyLabel
                        : '${s.quantityLabel} (Kg)',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  decoration: InputDecoration(labelText: s.notes),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: () async {
                final qty = double.tryParse(qtyCtrl.text.trim()) ?? 0;
                if (fruitCtrl.text.trim().isEmpty || qty <= 0) return;

                try {
                  if (isEdit) {
                    final isBoxes = selectedUnit == StockUnit.boxes;
                    final intQty = qty.round();
                    final updatedInitialKg = isBoxes
                        ? 0.0
                        : (qty > existingBatch.initialWeightKg
                            ? qty
                            : existingBatch.initialWeightKg);
                    final updatedInitialBoxes = isBoxes
                        ? (intQty > existingBatch.initialCrates
                            ? intQty
                            : existingBatch.initialCrates)
                        : 0;
                    await state.updateBatch(existingBatch.copyWith(
                      batchCode: batchCtrl.text.trim(),
                      vendorId: selectedVendor.id!,
                      fruitName: fruitCtrl.text.trim(),
                      stockUnit: selectedUnit,
                      initialWeightKg: updatedInitialKg,
                      remainingWeightKg: isBoxes ? 0.0 : qty,
                      initialCrates: updatedInitialBoxes,
                      remainingCrates: isBoxes ? intQty : 0,
                      notes: notesCtrl.text.trim(),
                      isClosed: false,
                    ));
                  } else {
                    await state.addBatch(
                      batchCode: batchCtrl.text,
                      vendorId: selectedVendor.id!,
                      fruitName: fruitCtrl.text,
                      stockUnit: selectedUnit,
                      quantity: qty,
                      notes: notesCtrl.text,
                    );
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                } catch (e) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      SnackBar(
                        content: Text('$e'),
                        backgroundColor: Colors.red.shade700,
                      ),
                    );
                  }
                }
              },
              child: Text(s.save),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showSettleVendorDialog(VendorUnsettledSummary summary) async {
    final state = context.read<AppState>();
    final s = state.strings;
    if (summary.unsettledItemCount == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(s.t('මෙම වෙන්ඩර් සඳහා පියවීමට විකුණුම් නොමැත',
              'No unsettled sales for this vendor')),
        ),
      );
      return;
    }

    final laborCtrl = TextEditingController(text: '0');
    final transportCtrl = TextEditingController(text: '0');
    final notesCtrl = TextEditingController();

    final settlement = await showDialog<VendorSettlement>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final labor = double.tryParse(laborCtrl.text.trim()) ?? 0.0;
          final transport = double.tryParse(transportCtrl.text.trim()) ?? 0.0;
          final net = (summary.unsettledPayable - labor - transport)
              .clamp(0.0, double.infinity);

          return AlertDialog(
            title: Text(
                '${s.settleVendorNow} — ${summary.vendor.displayNameWithArea}'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SettlementRow(
                    label: s.grossSales,
                    value:
                        '${s.currency} ${_money.format(summary.unsettledGrossSales)}',
                  ),
                  _SettlementRow(
                    label: s.rcCommission,
                    value:
                        '- ${s.currency} ${_money.format(summary.unsettledCommission)}',
                    color: Colors.red.shade700,
                  ),
                  _SettlementRow(
                    label: s.vendorPayable90,
                    value:
                        '${s.currency} ${_money.format(summary.unsettledPayable)}',
                    bold: true,
                  ),
                  const Divider(),
                  TextField(
                    controller: laborCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: s.laborFee,
                      prefixText: '${s.currency} ',
                    ),
                    onChanged: (_) => setModalState(() {}),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: transportCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: s.transportFee,
                      prefixText: '${s.currency} ',
                    ),
                    onChanged: (_) => setModalState(() {}),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: notesCtrl,
                    decoration: InputDecoration(labelText: s.notes),
                  ),
                  const Divider(),
                  _SettlementRow(
                    label: s.netPayable,
                    value: '${s.currency} ${_money.format(net)}',
                    bold: true,
                    color: Colors.green.shade800,
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(s.cancel),
              ),
              FilledButton.icon(
                icon: const Icon(Icons.check_circle_outline),
                label: Text(s.confirm),
                onPressed: () async {
                  final result = await state.settleVendor(
                    vendor: summary.vendor,
                    laborCharge: labor,
                    transportCharge: transport,
                    notes: notesCtrl.text.trim(),
                  );
                  if (ctx.mounted) Navigator.pop(ctx, result);
                },
              ),
            ],
          );
        },
      ),
    );

    if (settlement != null && mounted) {
      final rendered = await ReceiptRenderer.renderVendorSettlementReceipt(
        settlement: settlement,
        settings: state.settings,
        strings: s,
      );
      if (!mounted) return;
      await ReceiptPreviewDialog.show(
        context,
        rendered: rendered,
        title: settlement.settlementNo,
      );
    }
  }

  String _formatVendorRemainingStock(
      VendorUnsettledSummary sum, dynamic s) {
    final parts = <String>[];
    if (sum.remainingStockKg > 0.001) {
      parts.add('${sum.remainingStockKg.toStringAsFixed(1)} Kg');
    }
    if (sum.remainingStockBoxes > 0) {
      parts.add('${sum.remainingStockBoxes} ${s.unitBoxes}');
    }
    if (parts.isEmpty) {
      return '0';
    }
    return parts.join(' + ');
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final s = state.strings;

    final filteredVendors = state.vendorSummaries.where((sum) {
      if (_vendorSearch.trim().isEmpty) return true;
      final q = _vendorSearch.trim().toLowerCase();
      final v = sum.vendor;
      return v.name.toLowerCase().contains(q) ||
          v.area.toLowerCase().contains(q) ||
          v.phone.toLowerCase().contains(q);
    }).toList();

    final filteredBatches = state.availableBatches.where((b) {
      if (_stockSearch.trim().isEmpty) return true;
      final q = _stockSearch.trim().toLowerCase();
      return b.fruitName.toLowerCase().contains(q) ||
          b.batchCode.toLowerCase().contains(q) ||
          b.vendorName.toLowerCase().contains(q) ||
          b.vendorArea.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(s.vendorsTitle),
        bottom: TabBar(
          controller: _tabCtrl,
          tabs: [
            Tab(text: s.navVendors),
            Tab(text: s.vendorBatches),
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (state.isFreeTier) ...[
                    const Icon(Icons.lock_outline, size: 15),
                    const SizedBox(width: 4),
                  ],
                  Flexible(
                    child: Text(
                      s.settlementHistory,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: s.manageFruitList,
            icon: const Icon(Icons.eco_outlined),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const FruitListScreen()),
              );
            },
          ),
          IconButton(
            tooltip: s.addBatch,
            icon: const Icon(Icons.add_box_outlined),
            onPressed: () => _showStockInDialog(),
          ),
          IconButton(
            tooltip: s.addVendor,
            icon: const Icon(Icons.person_add_alt_1),
            onPressed: () => _showVendorDialog(),
          ),
        ],
      ),
      body: TabBarView(
        controller: _tabCtrl,
        children: [
          // Tab 1: Vendors & Unsettled Payables (with Search & Address in Brackets)
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
                child: TextField(
                  decoration: InputDecoration(
                    hintText: s.searchVendors,
                    prefixIcon: const Icon(Icons.search),
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _vendorSearch = v),
                ),
              ),
              Expanded(
                child: filteredVendors.isEmpty
                    ? Center(child: Text(s.noData))
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: filteredVendors.length,
                        itemBuilder: (ctx, i) {
                          final sum = filteredVendors[i];
                          final v = sum.vendor;
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              v.displayNameWithArea,
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleMedium
                                                  ?.copyWith(
                                                      fontWeight:
                                                          FontWeight.bold),
                                            ),
                                            if (v.phone.trim().isNotEmpty)
                                              Text(
                                                v.phone,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall,
                                              ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.edit_outlined),
                                        onPressed: () =>
                                            _showVendorDialog(existing: v),
                                      ),
                                    ],
                                  ),
                                  const Divider(),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        '${s.t("ඉතිරි තොග", "Stock")}: ${_formatVendorRemainingStock(sum, s)}',
                                      ),
                                      Text(
                                        '${s.netPayable}: ${s.currency} ${_money.format(sum.unsettledPayable)}',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: sum.unsettledPayable > 0
                                              ? Colors.green.shade700
                                              : Colors.grey,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          onPressed: () => _showStockInDialog(
                                              preselectedVendor: v),
                                          icon: const Icon(
                                              Icons.add_circle_outline),
                                          label: Text(s.stockIn),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: FilledButton.icon(
                                          onPressed: state.isFreeTier
                                              ? () =>
                                                  showFullAccessRequiredDialog(
                                                    context,
                                                    featureName:
                                                        s.vendorSettlement,
                                                  )
                                              : (sum.unsettledItemCount > 0
                                                  ? () =>
                                                      _showSettleVendorDialog(
                                                          sum)
                                                  : null),
                                          icon: Icon(
                                            state.isFreeTier
                                                ? Icons.lock_outline
                                                : Icons.payments_outlined,
                                          ),
                                          label: Text(s.vendorSettlement),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),

          // Tab 2: Active Vendor Stock (Boxes / KG, Edit Stock, Auto-removes sold-out batches)
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
                child: TextField(
                  decoration: InputDecoration(
                    hintText: s.search,
                    prefixIcon: const Icon(Icons.search),
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _stockSearch = v),
                ),
              ),
              Expanded(
                child: filteredBatches.isEmpty
                    ? Center(child: Text(s.noData))
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: filteredBatches.length,
                        itemBuilder: (ctx, i) {
                          final b = filteredBatches[i];
                          final ratio = b.initialQuantity > 0
                              ? (b.remainingQuantity / b.initialQuantity)
                                  .clamp(0.0, 1.0)
                              : 0.0;
                          final stockLabel = b.isBoxes
                              ? '${b.remainingCrates} / ${b.initialCrates} ${s.unitBoxes}'
                              : '${b.remainingWeightKg.toStringAsFixed(1)} / ${b.initialWeightKg.toStringAsFixed(1)} Kg';

                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: ListTile(
                              title: Text(
                                '${b.fruitName} — ${b.batchCode}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                      '${b.vendorDisplayName} • ${_dateFmt.format(b.receivedAt)}'),
                                  const SizedBox(height: 6),
                                  LinearProgressIndicator(value: ratio),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${s.t("ඉතිරි", "Remaining")}: $stockLabel',
                                  ),
                                ],
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: s.editStock,
                                    icon: const Icon(Icons.edit_outlined),
                                    onPressed: () => _showStockInDialog(
                                      existingBatch: b,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: s.t('තොගය වසන්න', 'Close Lot'),
                                    icon: const Icon(Icons.check_box_outlined),
                                    onPressed: () => state.closeBatch(b.id!),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),

          // Tab 3: Settlement History (Full Access Only)
          if (state.isFreeTier)
            FullAccessLockedView(
              featureTitle: s.settlementHistory,
              icon: Icons.receipt_long_outlined,
            )
          else
            FutureBuilder<List<VendorSettlement>>(
            future: DatabaseService.instance.getVendorSettlements(),
            builder: (ctx, snap) {
              if (!snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final settlements = snap.data!;
              if (settlements.isEmpty) {
                return Center(child: Text(s.noData));
              }
              return ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: settlements.length,
                itemBuilder: (ctx, i) {
                  final st = settlements[i];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      title: Text(
                        '${st.settlementNo} — ${st.vendorName}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        '${_dateFmt.format(st.settledAt)}\n${s.grossSales}: ${s.currency} ${_money.format(st.grossSales)} | ${s.rcCommission}: ${s.currency} ${_money.format(st.commissionAmount)}',
                      ),
                      isThreeLine: true,
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '${s.currency} ${_money.format(st.netPayable)}',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.green.shade700,
                            ),
                          ),
                          const Icon(Icons.print_outlined, size: 18),
                        ],
                      ),
                      onTap: () async {
                        final rendered = await ReceiptRenderer
                            .renderVendorSettlementReceipt(
                          settlement: st,
                          settings: state.settings,
                          strings: s,
                        );
                        if (!mounted) return;
                        await ReceiptPreviewDialog.show(
                          // ignore: use_build_context_synchronously
                          context,
                          rendered: rendered,
                          title: st.settlementNo,
                        );
                      },
                      onLongPress: () =>
                          PdfReportService.shareVendorSettlementPdf(
                        settlement: st,
                        settings: state.settings,
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showStockInDialog(),
        icon: const Icon(Icons.add),
        label: Text(s.stockIn),
      ),
    );
  }
}

class _SettlementRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;
  final Color? color;

  const _SettlementRow({
    required this.label,
    required this.value,
    this.bold = false,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontWeight: bold ? FontWeight.bold : FontWeight.normal,
      color: color,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: style),
          Text(value, style: style),
        ],
      ),
    );
  }
}
