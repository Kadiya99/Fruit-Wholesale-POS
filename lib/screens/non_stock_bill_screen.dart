import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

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

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final s = state.strings;

    return Scaffold(
      appBar: AppBar(
        title: Text(s.nonStockBillTitle),
        actions: [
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
