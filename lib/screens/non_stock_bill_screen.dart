import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/non_stock_bill_record.dart';
import '../providers/app_state.dart';
import '../services/receipt_renderer.dart';
import '../widgets/receipt_preview_dialog.dart';

class _EditableRow {
  final TextEditingController itemCtrl;
  final TextEditingController qtyCtrl;
  final TextEditingController priceCtrl;
  final TextEditingController boxCtrl;

  _EditableRow({
    String item = '',
    String qty = '1',
    String price = '',
    String box = '0',
  })  : itemCtrl = TextEditingController(text: item),
        qtyCtrl = TextEditingController(text: qty),
        priceCtrl = TextEditingController(text: price),
        boxCtrl = TextEditingController(text: box);

  double get qty => double.tryParse(qtyCtrl.text.trim()) ?? 0.0;
  double get price => double.tryParse(priceCtrl.text.trim()) ?? 0.0;
  int get boxes => int.tryParse(boxCtrl.text.trim()) ?? 0;
  double get lineTotal => qty * price;

  void dispose() {
    itemCtrl.dispose();
    qtyCtrl.dispose();
    priceCtrl.dispose();
    boxCtrl.dispose();
  }
}

/// Non-Stock Quick Bill printer (v1.1.5):
/// Prints clean thermal bills with editable Item Name, Quantity, Price, and Box Count
/// WITHOUT an invoice number and WITHOUT affecting stock or sales records.
class NonStockBillScreen extends StatefulWidget {
  const NonStockBillScreen({super.key});

  @override
  State<NonStockBillScreen> createState() => _NonStockBillScreenState();
}

class _NonStockBillScreenState extends State<NonStockBillScreen> {
  static final _money = NumberFormat('#,##0.00');
  static final _dtFmt = DateFormat('yyyy-MM-dd HH:mm');
  static final _dateFmt = DateFormat('yyyy-MM-dd');
  final _customerCtrl = TextEditingController();
  final List<_EditableRow> _rows = [_EditableRow()];

  @override
  void dispose() {
    _customerCtrl.dispose();
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  double get _grandTotal => _rows.fold(0.0, (sum, r) => sum + r.lineTotal);
  int get _totalBoxes => _rows.fold(0, (sum, r) => sum + r.boxes);

  Future<void> _previewAndPrint() async {
    final state = context.read<AppState>();
    final s = state.strings;
    final items = <NonStockBillItem>[];
    for (final r in _rows) {
      final name = r.itemCtrl.text.trim();
      if (name.isEmpty || r.qty <= 0 || r.price <= 0) continue;
      items.add(NonStockBillItem(
        itemName: name,
        quantity: r.qty,
        unitPrice: r.price,
        boxes: r.boxes,
      ));
    }
    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(s.t(
            'අවම වශයෙන් එක් වලංගු අයිතමයක්වත් ඇතුළත් කරන්න',
            'Enter at least one valid item with quantity and price',
          )),
        ),
      );
      return;
    }

    // Save to Non-Stock Bills history (does NOT affect sales, stock, or invoice numbers)
    final totalAmt = items.fold<double>(0.0, (sum, i) => sum + i.lineTotal);
    final totalBx = items.fold<int>(0, (sum, i) => sum + i.boxes);
    await state.saveNonStockBill(NonStockBillRecord(
      customerName: _customerCtrl.text.trim(),
      items: items,
      totalAmount: double.parse(totalAmt.toStringAsFixed(2)),
      totalBoxes: totalBx,
      createdAt: DateTime.now(),
    ));

    final rendered = await ReceiptRenderer.renderNonStockBillReceipt(
      items: items,
      settings: state.settings,
      strings: s,
      customerName: _customerCtrl.text.trim(),
    );
    if (!mounted) return;
    await ReceiptPreviewDialog.show(
      context,
      rendered: rendered,
      title: s.nonStockBillTitle,
    );
  }

  Future<void> _openHistorySheet() async {
    final state = context.read<AppState>();
    final s = state.strings;
    DateTime? selectedDate;
    List<NonStockBillRecord> records = await state.getNonStockBills();
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.78,
          maxChildSize: 0.94,
          builder: (ctx, scrollCtrl) => Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 12, 8),
                child: Row(
                  children: [
                    const Icon(Icons.history),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s.t('තොග-රහිත බිල්පත් ඉතිහාසය', 'Non-Stock Bills History'),
                        style: Theme.of(ctx)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: selectedDate ?? DateTime.now(),
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null) {
                            final loaded =
                                await state.getNonStockBills(date: picked);
                            if (ctx.mounted) {
                              setSheet(() {
                                selectedDate = picked;
                                records = loaded;
                              });
                            }
                          }
                        },
                        icon: const Icon(Icons.calendar_today, size: 16),
                        label: Text(
                          selectedDate == null
                              ? s.t('දිනය තෝරන්න (සියලු දින)', 'Select Date (All Dates)')
                              : '${s.date}: ${_dateFmt.format(selectedDate!)}',
                        ),
                      ),
                    ),
                    if (selectedDate != null) ...[
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () async {
                          final loaded = await state.getNonStockBills();
                          if (ctx.mounted) {
                            setSheet(() {
                              selectedDate = null;
                              records = loaded;
                            });
                          }
                        },
                        child: Text(s.t('සියල්ල', 'All')),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: records.isEmpty
                    ? Center(child: Text(s.noData))
                    : ListView.builder(
                        controller: scrollCtrl,
                        padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
                        itemCount: records.length,
                        itemBuilder: (_, i) {
                          final rec = records[i];
                          final cust = rec.customerName.trim().isNotEmpty
                              ? rec.customerName.trim()
                              : s.walkInCustomer;
                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              leading: const CircleAvatar(
                                child: Icon(Icons.receipt_outlined),
                              ),
                              title: Text(
                                '$cust • ${s.currency} ${_money.format(rec.totalAmount)}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold),
                              ),
                              subtitle: Text(
                                '${_dtFmt.format(rec.createdAt)} • ${rec.items.length} ${s.t("අයිතම", "items")}${rec.totalBoxes > 0 ? ' • ${rec.totalBoxes} ${s.unitBoxes}' : ''}',
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: s.previewReceipt,
                                    icon: const Icon(Icons.print_outlined),
                                    onPressed: () async {
                                      final rendered = await ReceiptRenderer
                                          .renderNonStockBillReceipt(
                                        items: rec.items,
                                        settings: state.settings,
                                        strings: s,
                                        customerName: rec.customerName,
                                      );
                                      if (!ctx.mounted) return;
                                      await ReceiptPreviewDialog.show(
                                        ctx,
                                        rendered: rendered,
                                        title: s.nonStockBillTitle,
                                      );
                                    },
                                  ),
                                  IconButton(
                                    tooltip: s.t('ඉතිහාසයෙන් ඉවත් කරන්න',
                                        'Remove from History'),
                                    icon: Icon(
                                      Icons.delete_outline,
                                      color: Colors.red.shade700,
                                    ),
                                    onPressed: () async {
                                      if (rec.id == null) return;
                                      final confirm = await showDialog<bool>(
                                        context: ctx,
                                        builder: (c2) => AlertDialog(
                                          title: Text(s.t(
                                            'ඉතිහාසයෙන් ඉවත් කරන්නද?',
                                            'Remove from History?',
                                          )),
                                          content: Text(s.t(
                                            'මෙම තොග-රහිත බිල ඉතිහාසයෙන් මකා දමන්නද?',
                                            'Delete this Non-Stock Bill from history?',
                                          )),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(c2, false),
                                              child: Text(s.cancel),
                                            ),
                                            FilledButton(
                                              style: FilledButton.styleFrom(
                                                backgroundColor:
                                                    Colors.red.shade700,
                                              ),
                                              onPressed: () =>
                                                  Navigator.pop(c2, true),
                                              child: Text(
                                                s.t('ඉවත් කරන්න', 'Remove'),
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                      if (confirm == true) {
                                        await state.deleteNonStockBill(rec.id!);
                                        final refreshed =
                                            await state.getNonStockBills(
                                                date: selectedDate);
                                        if (ctx.mounted) {
                                          setSheet(() => records = refreshed);
                                        }
                                      }
                                    },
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
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final s = state.strings;

    return Scaffold(
      appBar: AppBar(
        title: Text(s.nonStockBillTitle),
        actions: [
          TextButton.icon(
            onPressed: _openHistorySheet,
            icon: const Icon(Icons.history, size: 18),
            label: Text(s.history),
          ),
          TextButton.icon(
            onPressed: () {
              setState(() {
                for (final r in _rows) {
                  r.dispose();
                }
                _rows
                  ..clear()
                  ..add(_EditableRow());
                _customerCtrl.clear();
              });
            },
            icon: const Icon(Icons.clear_all, size: 18),
            label: Text(s.t('හිස් කරන්න', 'Clear')),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Card(
            color: Theme.of(context)
                .colorScheme
                .secondaryContainer
                .withValues(alpha: 0.45),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  const Icon(Icons.info_outline, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      s.nonStockBillHint,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _customerCtrl,
            decoration: InputDecoration(
              labelText: s.t('ගැනුම්කරු නම (විකල්ප)', 'Customer Name (Optional)'),
              border: const OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 12),
          for (int i = 0; i < _rows.length; i++)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Text(
                          '#${i + 1}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _rows[i].itemCtrl,
                            decoration: InputDecoration(
                              labelText: s.rcItem,
                              isDense: true,
                              border: const OutlineInputBorder(),
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        if (_rows.length > 1)
                          IconButton(
                            icon: Icon(
                              Icons.delete_outline,
                              color: Colors.red.shade700,
                            ),
                            onPressed: () {
                              setState(() {
                                _rows[i].dispose();
                                _rows.removeAt(i);
                              });
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _rows[i].qtyCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: InputDecoration(
                              labelText: s.quantityLabel,
                              isDense: true,
                              border: const OutlineInputBorder(),
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: TextField(
                            controller: _rows[i].priceCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: InputDecoration(
                              labelText: s.rcPrice,
                              isDense: true,
                              border: const OutlineInputBorder(),
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: TextField(
                            controller: _rows[i].boxCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: s.unitBoxes,
                              isDense: true,
                              border: const OutlineInputBorder(),
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Text(
                        '${s.rcTotal}: ${s.currency} ${_money.format(_rows[i].lineTotal)}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          OutlinedButton.icon(
            onPressed: () => setState(() => _rows.add(_EditableRow())),
            icon: const Icon(Icons.add),
            label: Text(s.t('තවත් අයිතමයක් එක් කරන්න', 'Add Another Item')),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.rcGrandTotal,
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                      if (_totalBoxes > 0)
                        Text(
                          '${s.unitBoxes}: $_totalBoxes',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                    ],
                  ),
                  Text(
                    '${s.currency} ${_money.format(_grandTotal)}',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _previewAndPrint,
            icon: const Icon(Icons.print_outlined),
            label: Text('${s.previewReceipt} / ${s.printReceipt}'),
          ),
        ],
      ),
    );
  }
}
