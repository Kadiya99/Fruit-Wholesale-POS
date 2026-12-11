import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/fruit_catalog_item.dart';
import '../models/sale.dart';
import '../models/sale_return.dart';
import '../providers/app_state.dart';
import '../services/database_service.dart';
import '../services/receipt_renderer.dart';
import '../widgets/receipt_preview_dialog.dart';

class ReturnsScreen extends StatefulWidget {
  final Sale? initialSale;

  const ReturnsScreen({super.key, this.initialSale});

  @override
  State<ReturnsScreen> createState() => _ReturnsScreenState();
}

class _ReturnsScreenState extends State<ReturnsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  static final _money = NumberFormat('#,##0.00');
  static final _dateFmt = DateFormat('yyyy-MM-dd HH:mm');

  Sale? _selectedSale;
  Map<int, double> _returnedWeights = {};
  Map<int, int> _returnedCrates = {};

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    _selectedSale = widget.initialSale;
    if (_selectedSale != null) {
      _loadReturnedQuantities(_selectedSale!);
    }
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadReturnedQuantities(Sale sale) async {
    final wMap = <int, double>{};
    final cMap = <int, int>{};
    for (final item in sale.items) {
      if (item.id != null) {
        wMap[item.id!] =
            await DatabaseService.instance.getReturnedWeightForItem(item.id!);
        cMap[item.id!] =
            await DatabaseService.instance.getReturnedCratesForItem(item.id!);
      }
    }
    if (!mounted) return;
    setState(() {
      _returnedWeights = wMap;
      _returnedCrates = cMap;
    });
  }

  Future<void> _openReturnItemDialog(Sale sale, SaleItem item) async {
    final state = context.read<AppState>();
    final s = state.strings;
    final isPricedByBox = item.pricedByBox;
    final hasBoxes = item.crates > 0;
    final alreadyReturnedKg = _returnedWeights[item.id] ?? 0.0;
    final alreadyReturnedBoxes = _returnedCrates[item.id] ?? 0;

    final maxReturnable = isPricedByBox
        ? (item.crates - alreadyReturnedBoxes).clamp(0, item.crates).toDouble()
        : (item.weightKg - alreadyReturnedKg).clamp(0.0, item.weightKg);
    final maxReturnableBoxes =
        (item.crates - alreadyReturnedBoxes).clamp(0, item.crates);

    if (maxReturnable <= 0.001) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(s.t('මෙම අයිතමය සම්පූර්ණයෙන්ම ආපසු භාරගෙන ඇත',
              'This item has already been fully returned')),
        ),
      );
      return;
    }

    final qtyCtrl = TextEditingController(
      text: isPricedByBox
          ? maxReturnable.round().toString()
          : maxReturnable.toStringAsFixed(2),
    );
    final boxesCtrl = TextEditingController(
      text: (!isPricedByBox && hasBoxes) ? maxReturnableBoxes.toString() : '0',
    );
    final reasonCtrl = TextEditingController();
    final canReduceCredit = sale.customerId != null;
    ReturnRefundMode refundMode = canReduceCredit && sale.balanceAmount > 0
        ? ReturnRefundMode.reduceCredit
        : ReturnRefundMode.cash;
    bool restockBatch = true;

    final createdReturn = await showDialog<SaleReturn>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final qty = double.tryParse(qtyCtrl.text.trim()) ?? 0.0;
          final refundAmt = qty * item.unitPrice;
          final maxText = isPricedByBox
              ? '${maxReturnable.round()} ${s.unitBoxes}'
              : '${maxReturnable.toStringAsFixed(2)} Kg';
          final fruitLabel = FruitCatalogItem.resolveForLanguage(
              item.fruitName, state.settings.language);
          return AlertDialog(
            title: Text('${s.returnItem}\n$fruitLabel'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${sale.invoiceNo} • ${item.batchCode}\n${s.t("ආපසු ගත හැකි උපරිම ප්‍රමාණය", "Max returnable")}: $maxText',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: qtyCtrl,
                    keyboardType: isPricedByBox
                        ? TextInputType.number
                        : const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText:
                          isPricedByBox ? s.returnCrates : s.returnWeightKg,
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (_) => setModalState(() {}),
                  ),
                  if (!isPricedByBox && hasBoxes) ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: boxesCtrl,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: s.returnCrates,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Text(
                    '${s.rcRefundAmount}: ${s.currency} ${_money.format(refundAmt)}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: Colors.red.shade700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<ReturnRefundMode>(
                    isExpanded: true,
                    initialValue: refundMode,
                    decoration: InputDecoration(
                      labelText: s.refundMode,
                      border: const OutlineInputBorder(),
                    ),
                    items: [
                      DropdownMenuItem(
                        value: ReturnRefundMode.cash,
                        child: Text(s.refundCash),
                      ),
                      if (canReduceCredit)
                        DropdownMenuItem(
                          value: ReturnRefundMode.reduceCredit,
                          child: Text(s.refundReduceCredit),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) setModalState(() => refundMode = v);
                    },
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(s.restockBatch),
                    value: restockBatch,
                    onChanged: (v) => setModalState(() => restockBatch = v),
                  ),
                  TextField(
                    controller: reasonCtrl,
                    decoration: InputDecoration(
                      labelText: s.returnReason,
                      border: const OutlineInputBorder(),
                    ),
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
                  final val = double.tryParse(qtyCtrl.text.trim()) ?? 0.0;
                  if (val <= 0 || val > maxReturnable + 0.001) {
                    return;
                  }
                  try {
                    final boxesVal = isPricedByBox
                        ? val.round()
                        : (int.tryParse(boxesCtrl.text.trim()) ?? 0)
                            .clamp(0, maxReturnableBoxes);
                    final result = await state.createSaleReturn(
                      sale: sale,
                      item: item,
                      weightKg: isPricedByBox ? 0.0 : val,
                      crates: boxesVal,
                      refundMode: refundMode,
                      restockBatch: restockBatch,
                      reason: reasonCtrl.text.trim(),
                    );
                    if (ctx.mounted) Navigator.pop(ctx, result);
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
                child: Text(s.confirm),
              ),
            ],
          );
        },
      ),
    );

    if (createdReturn != null && mounted) {
      await _loadReturnedQuantities(sale);
      final rendered = await ReceiptRenderer.renderReturnReceipt(
        saleReturn: createdReturn,
        settings: state.settings,
        strings: s,
      );
      if (!mounted) return;
      await ReceiptPreviewDialog.show(
        context,
        rendered: rendered,
        title: createdReturn.returnNo,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final s = state.strings;
    final sales = state.allRecentSales;

    if (_selectedSale != null) {
      final match = sales.where((e) => e.id == _selectedSale!.id);
      if (match.isNotEmpty) {
        _selectedSale = match.first;
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(s.returnsTitle),
        bottom: TabBar(
          controller: _tabCtrl,
          tabs: [
            Tab(text: s.returnItem),
            Tab(text: '${s.returnHistory} (${state.recentReturns.length})'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabCtrl,
        children: [
          ListView(
            padding: const EdgeInsets.all(14),
            children: [
              if (sales.isEmpty)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(s.noData),
                  ),
                )
              else ...[
                DropdownButtonFormField<int>(
                  key: ValueKey(_selectedSale?.id),
                  isExpanded: true,
                  initialValue: _selectedSale?.id,
                  decoration: InputDecoration(
                    labelText: s.selectBillToReturn,
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.receipt_long_outlined),
                  ),
                  items: sales
                      .map((sale) => DropdownMenuItem<int>(
                            value: sale.id,
                            child: Text(
                              '${sale.invoiceNo} • ${sale.customerName} (${s.currency} ${_money.format(sale.totalAmount)})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ))
                      .toList(),
                  onChanged: (id) {
                    if (id == null) return;
                    final sale = sales.firstWhere((e) => e.id == id);
                    setState(() => _selectedSale = sale);
                    _loadReturnedQuantities(sale);
                  },
                ),
                const SizedBox(height: 14),
                if (_selectedSale != null) ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_selectedSale!.invoiceNo} — ${_selectedSale!.customerName}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          Text(_dateFmt.format(_selectedSale!.createdAt)),
                          const Divider(),
                          ..._selectedSale!.items.map((item) {
                            final isPricedByBox = item.pricedByBox;
                            final returnedKg = _returnedWeights[item.id] ?? 0.0;
                            final returnedBoxes =
                                _returnedCrates[item.id] ?? 0;
                            final canReturn = isPricedByBox
                                ? (item.crates - returnedBoxes) > 0
                                : (item.weightKg - returnedKg) > 0.001;
                            final qtyParts = <String>[];
                            if (item.crates > 0) {
                              qtyParts.add('${item.crates} ${s.unitBoxes}');
                            }
                            if (item.weightKg > 0.001) {
                              qtyParts
                                  .add('${item.weightKg.toStringAsFixed(2)} Kg');
                            }
                            final qtyDesc = qtyParts.join(' • ');
                            final retDesc = isPricedByBox
                                ? (returnedBoxes > 0
                                    ? '\n${s.t("ආපසු භාරගත්", "Returned")}: $returnedBoxes ${s.unitBoxes}'
                                    : '')
                                : (returnedKg > 0
                                    ? '\n${s.t("ආපසු භාරගත්", "Returned")}: ${returnedKg.toStringAsFixed(2)} Kg'
                                    : '');
                            final fruitLabel =
                                FruitCatalogItem.resolveForLanguage(
                                    item.fruitName, state.settings.language);

                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                '$fruitLabel (${item.batchCode})',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(
                                '$qtyDesc × ${s.currency} ${item.unitPrice.toStringAsFixed(2)}$retDesc',
                              ),
                              trailing: FilledButton.tonalIcon(
                                onPressed: canReturn
                                    ? () => _openReturnItemDialog(
                                        _selectedSale!, item)
                                    : null,
                                icon: const Icon(Icons.assignment_return,
                                    size: 18),
                                label: Text(s.t('ආපසු', 'Return')),
                              ),
                            );
                          }),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),

          // Tab 2: Return History
          state.recentReturns.isEmpty
              ? Center(child: Text(s.noData))
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: state.recentReturns.length,
                  itemBuilder: (ctx, i) {
                    final r = state.recentReturns[i];
                    final qtyStr = (r.weightKg <= 0.001 && r.crates > 0)
                        ? '${r.crates} ${s.unitBoxes}'
                        : '${r.weightKg.toStringAsFixed(2)} Kg';
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Colors.red.withValues(alpha: 0.14),
                          child: Icon(Icons.assignment_return,
                              color: Colors.red.shade700),
                        ),
                        title: Text(
                          '${r.returnNo} (${r.invoiceNo}) • ${r.fruitName}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          '${r.customerName} • $qtyStr • ${_dateFmt.format(r.createdAt)}'
                          '${r.reason.isNotEmpty ? '\n${r.reason}' : ''}',
                        ),
                        isThreeLine: r.reason.isNotEmpty,
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '${s.currency} ${_money.format(r.returnAmount)}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Colors.red.shade700,
                              ),
                            ),
                            const Icon(Icons.print_outlined, size: 18),
                          ],
                        ),
                        onTap: () async {
                          final rendered =
                              await ReceiptRenderer.renderReturnReceipt(
                            saleReturn: r,
                            settings: state.settings,
                            strings: s,
                          );
                          if (!mounted) return;
                          await ReceiptPreviewDialog.show(
                            // ignore: use_build_context_synchronously
                            context,
                            rendered: rendered,
                            title: r.returnNo,
                          );
                        },
                      ),
                    );
                  },
                ),
        ],
      ),
    );
  }
}
