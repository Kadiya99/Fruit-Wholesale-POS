import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/customer.dart';
import '../models/fruit_batch.dart';
import '../models/fruit_catalog_item.dart';
import '../models/labor_payment.dart';
import '../models/sale.dart';
import '../providers/app_state.dart';
import '../services/receipt_renderer.dart';
import '../services/thermal_printer_service.dart';
import '../widgets/license_gate.dart';
import '../widgets/receipt_preview_dialog.dart';
import 'non_stock_bill_screen.dart';

class PosBillingScreen extends StatefulWidget {
  const PosBillingScreen({super.key});

  @override
  State<PosBillingScreen> createState() => _PosBillingScreenState();
}

class _PosBillingScreenState extends State<PosBillingScreen> {
  static final _money = NumberFormat('#,##0.00');
  static final _dateTimeFmt = DateFormat('yyyy-MM-dd HH:mm');

  FruitBatch? _selectedBatch;
  Customer? _selectedCustomer;
  PaymentMode _paymentMode = PaymentMode.cash;
  bool _isCheque = false;
  bool _includePrevBalance = false;

  /// When a Boxes batch is selected: `true` = price per Box, `false` = price per KG
  bool _priceByBox = true;

  final _boxesCtrl = TextEditingController();
  final _weightCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _laborCtrl = TextEditingController();
  final _transportCtrl = TextEditingController();
  final _discountCtrl = TextEditingController();
  final _paidCtrl = TextEditingController();
  final _chequeNoCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  final List<SaleItem> _cart = [];
  bool _saving = false;

  @override
  void dispose() {
    _boxesCtrl.dispose();
    _weightCtrl.dispose();
    _priceCtrl.dispose();
    _laborCtrl.dispose();
    _transportCtrl.dispose();
    _discountCtrl.dispose();
    _paidCtrl.dispose();
    _chequeNoCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  double get _cartItemsSubtotal =>
      _cart.fold<double>(0.0, (sum, item) => sum + item.lineTotal);

  int get _cartTotalBoxes =>
      _cart.fold<int>(0, (sum, item) => sum + item.crates);

  double get _laborCharge =>
      context.read<AppState>().isFullAccess
          ? (double.tryParse(_laborCtrl.text.trim()) ?? 0.0)
              .clamp(0.0, double.infinity)
          : 0.0;

  double get _transportCharge =>
      context.read<AppState>().isFullAccess
          ? (double.tryParse(_transportCtrl.text.trim()) ?? 0.0)
              .clamp(0.0, double.infinity)
          : 0.0;

  double get _discount {
    final gross = _cartItemsSubtotal + _laborCharge + _transportCharge;
    return (double.tryParse(_discountCtrl.text.trim()) ?? 0.0)
        .clamp(0.0, gross);
  }

  double get _grandTotal =>
      (_cartItemsSubtotal + _laborCharge + _transportCharge - _discount)
          .clamp(0.0, double.infinity);

  double _alreadyInCartWeight(int batchId) {
    return _cart
        .where((i) => i.batchId == batchId)
        .fold<double>(0.0, (s, i) => s + i.weightKg);
  }

  int _alreadyInCartBoxes(int batchId) {
    return _cart
        .where((i) => i.batchId == batchId)
        .fold<int>(0, (s, i) => s + i.crates);
  }

  /// Searchable Customer Picker modal. Returns `(cancelled, customer)`.
  Future<(bool, Customer?)> _showCustomerSearchPicker({
    required bool allowWalkIn,
    bool onlyWithBalance = false,
  }) async {
    final state = context.read<AppState>();
    final s = state.strings;
    final allCustomers = onlyWithBalance
        ? state.customers.where((c) => c.outstandingBalance > 0.01).toList()
        : state.customers;

    String query = '';
    const walkInSentinel = -1;

    final chosenId = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final filtered = allCustomers.where((c) {
            if (query.trim().isEmpty) return true;
            final q = query.trim().toLowerCase();
            return c.name.toLowerCase().contains(q) ||
                c.shopName.toLowerCase().contains(q) ||
                c.phone.toLowerCase().contains(q);
          }).toList();

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.72,
            maxChildSize: 0.92,
            builder: (ctx, scrollCtrl) => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        s.selectCustomer,
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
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
                  child: TextField(
                    autofocus: true,
                    decoration: InputDecoration(
                      hintText: s.searchCustomers,
                      prefixIcon: const Icon(Icons.search),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (v) => setModalState(() => query = v),
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView(
                    controller: scrollCtrl,
                    children: [
                      if (allowWalkIn && query.trim().isEmpty)
                        ListTile(
                          leading: const CircleAvatar(
                            child: Icon(Icons.person_outline),
                          ),
                          title: Text(s.walkInCustomer),
                          onTap: () => Navigator.pop(ctx, walkInSentinel),
                        ),
                      if (filtered.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(24),
                          child: Center(child: Text(s.noData)),
                        )
                      else
                        ...filtered.map((c) => ListTile(
                              leading: const CircleAvatar(
                                child: Icon(Icons.store_outlined),
                              ),
                              title: Text(
                                c.displayLabel,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(
                                '${c.phone}  •  ${s.t("ණය", "Bal")}: ${s.currency} ${_money.format(c.outstandingBalance)}',
                              ),
                              trailing: c.outstandingBalance > 0
                                  ? Text(
                                      '${s.currency} ${_money.format(c.outstandingBalance)}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: Colors.orange.shade800,
                                      ),
                                    )
                                  : null,
                              onTap: () => Navigator.pop(ctx, c.id),
                            )),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    if (chosenId == null) return (true, null);
    if (chosenId == walkInSentinel) return (false, null);
    final matches = state.customers.where((c) => c.id == chosenId);
    return (false, matches.isNotEmpty ? matches.first : null);
  }

  Future<void> _openLaborHistorySheet() async {
    final state = context.read<AppState>();
    final s = state.strings;
    final allPayments = state.recentLaborPayments;
    final now = DateTime.now();
    bool todayOnly = true;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final payments = todayOnly
              ? allPayments
                  .where((lp) =>
                      lp.paidAt.year == now.year &&
                      lp.paidAt.month == now.month &&
                      lp.paidAt.day == now.day)
                  .toList()
              : allPayments;
          final totalAmt =
              payments.fold<double>(0.0, (sum, lp) => sum + lp.amount);

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.70,
            maxChildSize: 0.92,
            builder: (ctx, scrollCtrl) => Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              '${s.laborHistory} (${payments.length})',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                          ),
                          Text(
                            '${s.currency} ${_money.format(totalAmt)}',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      SegmentedButton<bool>(
                        showSelectedIcon: false,
                        segments: [
                          ButtonSegment<bool>(
                            value: true,
                            label: Text(
                              s.t('අද ගෙවීම් (Today)', "Today's Payments"),
                            ),
                            icon: const Icon(Icons.today_outlined, size: 16),
                          ),
                          ButtonSegment<bool>(
                            value: false,
                            label: Text(
                              s.t('සියලු ඉතිහාසය (All)', 'All History'),
                            ),
                            icon: const Icon(Icons.history, size: 16),
                          ),
                        ],
                        selected: {todayOnly},
                        onSelectionChanged: (sel) =>
                            setSheetState(() => todayOnly = sel.first),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: payments.isEmpty
                      ? Center(child: Text(s.noData))
                      : ListView.builder(
                          controller: scrollCtrl,
                          padding: const EdgeInsets.all(12),
                          itemCount: payments.length,
                          itemBuilder: (_, i) {
                            final lp = payments[i];
                            return Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                leading: const CircleAvatar(
                                  child: Icon(Icons.engineering_outlined),
                                ),
                                title: Text(
                                  '${lp.voucherNo} • ${lp.workerName}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold),
                                ),
                                subtitle: Text(
                                  '${_dateTimeFmt.format(lp.paidAt)}${lp.notes.isNotEmpty ? '\n${lp.notes}' : ''}',
                                ),
                                trailing: Text(
                                  '${s.currency} ${_money.format(lp.amount)}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                                onTap: () async {
                                  Navigator.pop(ctx);
                                  final rendered = await ReceiptRenderer
                                      .renderLaborPaymentReceipt(
                                    payment: lp,
                                    settings: state.settings,
                                    strings: s,
                                  );
                                  if (!mounted) return;
                                  await ReceiptPreviewDialog.show(
                                    context,
                                    rendered: rendered,
                                    title: lp.voucherNo,
                                  );
                                },
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _openLaborPaymentDialog() async {
    final state = context.read<AppState>();
    final s = state.strings;
    final workerCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final notesCtrl = TextEditingController();

    final created = await showDialog<LaborPayment>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Expanded(child: Text(s.laborPayment)),
            TextButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                _openLaborHistorySheet();
              },
              icon: const Icon(Icons.history, size: 18),
              label: Text(s.history),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: workerCtrl,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: s.workerName,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: amountCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: s.amount,
                  prefixText: '${s.currency} ',
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: notesCtrl,
                decoration: InputDecoration(
                  labelText: s.notes,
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
              final amt = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
              if (workerCtrl.text.trim().isEmpty || amt <= 0) return;
              final payment = await state.recordLaborPayment(
                workerName: workerCtrl.text.trim(),
                amount: amt,
                notes: notesCtrl.text.trim(),
              );
              if (ctx.mounted) Navigator.pop(ctx, payment);
            },
            child: Text(s.save),
          ),
        ],
      ),
    );

    if (created != null && mounted) {
      final rendered = await ReceiptRenderer.renderLaborPaymentReceipt(
        payment: created,
        settings: state.settings,
        strings: s,
      );
      if (!mounted) return;
      await ReceiptPreviewDialog.show(
        context,
        rendered: rendered,
        title: created.voucherNo,
      );
    }
  }

  Future<void> _openExtraCreditPaidFlow() async {
    final state = context.read<AppState>();
    final s = state.strings;
    final (cancelled, customer) = await _showCustomerSearchPicker(
      allowWalkIn: false,
      onlyWithBalance: true,
    );
    if (cancelled || customer == null || !mounted) return;

    final amountCtrl = TextEditingController(
      text: customer.outstandingBalance.toStringAsFixed(2),
    );
    final notesCtrl = TextEditingController();

    final payment = await showDialog<CreditPayment>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${s.extraCreditPaid}\n${customer.displayLabel}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${s.outstandingBalance}: ${s.currency} ${_money.format(customer.outstandingBalance)}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: amountCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: s.paidAmount,
                  prefixText: '${s.currency} ',
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: notesCtrl,
                decoration: InputDecoration(
                  labelText: s.notes,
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
              final amt = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
              if (amt <= 0) return;
              final p = await state.recordCreditPayment(
                customer: customer,
                amount: amt,
                notes: notesCtrl.text.trim(),
              );
              if (ctx.mounted) Navigator.pop(ctx, p);
            },
            child: Text(s.confirm),
          ),
        ],
      ),
    );

    if (payment != null && mounted) {
      final rendered = await ReceiptRenderer.renderCreditPaymentReceipt(
        payment: payment,
        settings: state.settings,
        strings: s,
      );
      if (!mounted) return;
      await ReceiptPreviewDialog.show(
        context,
        rendered: rendered,
        title: payment.receiptNo,
      );
    }
  }

  void _addItemToCart() {
    final state = context.read<AppState>();
    final s = state.strings;
    final batch = _selectedBatch;
    if (batch == null) {
      _showSnack(s.selectBatch, isError: true);
      return;
    }

    final price = double.tryParse(_priceCtrl.text.trim()) ?? 0.0;
    if (price <= 0) {
      _showSnack(
        s.t('කරුණාකර වලංගු මිලක් ඇතුළත් කරන්න', 'Please enter a valid price'),
        isError: true,
      );
      return;
    }

    final rate = batch.isPurchased ? 0.0 : (state.settings.commissionPercent / 100.0);

    if (batch.isBoxes) {
      final boxes = int.tryParse(_boxesCtrl.text.trim()) ?? 0;
      if (boxes <= 0) {
        _showSnack(
          s.t('කරුණාකර වලංගු පෙට්ටි ගණනක් ඇතුළත් කරන්න',
              'Please enter a valid box count'),
          isError: true,
        );
        return;
      }

      final availableBoxes =
          batch.remainingCrates - _alreadyInCartBoxes(batch.id!);
      if (boxes > availableBoxes) {
        _showSnack(
          '${s.insufficientStock} ($availableBoxes ${s.unitBoxes})',
          isError: true,
        );
        return;
      }

      final weight = double.tryParse(_weightCtrl.text.trim()) ?? 0.0;
      if (!_priceByBox && weight <= 0) {
        _showSnack(
          s.t('1kg මිලට ගණනය කිරීමට බර (Kg) ඇතුළත් කරන්න',
              'Please enter Weight (Kg) when pricing per KG'),
          isError: true,
        );
        return;
      }

      final lineTotal = _priceByBox ? (boxes * price) : (weight * price);
      final commission = batch.isPurchased
          ? 0.0
          : double.parse((lineTotal * rate).toStringAsFixed(2));
      final vendorShare = batch.isPurchased
          ? 0.0
          : double.parse((lineTotal - commission).toStringAsFixed(2));

      setState(() {
        _cart.add(SaleItem(
          batchId: batch.id!,
          batchCode: batch.batchCode,
          vendorId: batch.vendorId,
          vendorName: batch.sourceDisplayName,
          fruitName: batch.fruitName,
          weightKg: weight,
          crates: boxes,
          pricedByBox: _priceByBox,
          unitPrice: price,
          lineTotal: double.parse(lineTotal.toStringAsFixed(2)),
          commissionAmount: commission,
          vendorAmount: vendorShare,
        ));
        _boxesCtrl.clear();
        _weightCtrl.clear();
        _priceCtrl.clear();
      });
    } else {
      final weight = double.tryParse(_weightCtrl.text.trim()) ?? 0.0;
      if (weight <= 0) {
        _showSnack(
          s.t('කරුණාකර වලංගු බරක් ඇතුළත් කරන්න', 'Please enter a valid weight'),
          isError: true,
        );
        return;
      }

      final available =
          batch.remainingWeightKg - _alreadyInCartWeight(batch.id!);
      if (weight > available + 0.001) {
        _showSnack(
          '${s.insufficientStock} (${available.toStringAsFixed(2)} Kg)',
          isError: true,
        );
        return;
      }

      final lineTotal = weight * price;
      final commission = batch.isPurchased
          ? 0.0
          : double.parse((lineTotal * rate).toStringAsFixed(2));
      final vendorShare = batch.isPurchased
          ? 0.0
          : double.parse((lineTotal - commission).toStringAsFixed(2));

      setState(() {
        _cart.add(SaleItem(
          batchId: batch.id!,
          batchCode: batch.batchCode,
          vendorId: batch.vendorId,
          vendorName: batch.sourceDisplayName,
          fruitName: batch.fruitName,
          weightKg: weight,
          crates: 0,
          pricedByBox: false,
          unitPrice: price,
          lineTotal: double.parse(lineTotal.toStringAsFixed(2)),
          commissionAmount: commission,
          vendorAmount: vendorShare,
        ));
        _weightCtrl.clear();
        _priceCtrl.clear();
      });
    }
  }

  Future<void> _submitSale({required bool printDirectly}) async {
    final state = context.read<AppState>();
    final s = state.strings;

    if (_cart.isEmpty) {
      _showSnack(
        s.t('බිලට අයිතම එක් කරන්න', 'Add at least one item to the bill'),
        isError: true,
      );
      return;
    }

    if ((_paymentMode == PaymentMode.credit ||
            _paymentMode == PaymentMode.partial) &&
        _selectedCustomer == null) {
      _showSnack(
        s.t('ණය බිලක් සඳහා ගැනුම්කරු තෝරන්න',
            'Please select a customer for Credit / Partial payment'),
        isError: true,
      );
      return;
    }

    if (_paymentMode == PaymentMode.bank && !state.isFullAccess) {
      await showFullAccessRequiredDialog(
        context,
        featureName: s.bankPayment,
      );
      return;
    }

    final total = _grandTotal;
    double paid = total;
    if (_paymentMode == PaymentMode.credit) {
      paid = 0.0;
    } else if (_paymentMode == PaymentMode.partial) {
      paid = double.tryParse(_paidCtrl.text.trim()) ?? -1;
      if (paid < 0 || paid >= total) {
        _showSnack(
          s.t('වලංගු ගෙවූ මුදලක් ඇතුළත් කරන්න (මුළු මුදලට වඩා අඩු)',
              'Enter a valid paid amount less than the grand total'),
          isError: true,
        );
        return;
      }
    }

    setState(() => _saving = true);
    try {
      final savedSale = await state.completeSale(
        customer: _selectedCustomer,
        walkInName: s.walkInCustomer,
        paymentMode: _paymentMode,
        items: List<SaleItem>.from(_cart),
        paidAmount: paid,
        isCheque: _paymentMode == PaymentMode.credit && _isCheque,
        chequeNo: _chequeNoCtrl.text.trim(),
        includePreviousBalance: _includePrevBalance,
        laborCharge: _laborCharge,
        transportCharge: _transportCharge,
        discount: _discount,
        notes: _notesCtrl.text.trim(),
      );

      final renderedCustomer = await ReceiptRenderer.renderSaleReceipt(
        sale: savedSale,
        settings: state.settings,
        strings: s,
        isShopCopy: false,
      );
      final RenderedReceipt? renderedShop = savedSale.isCheque
          ? await ReceiptRenderer.renderSaleReceipt(
              sale: savedSale,
              settings: state.settings,
              strings: s,
              isShopCopy: true,
            )
          : null;

      if (printDirectly) {
        try {
          await ThermalPrinterService().printUsingSettings(
            settings: state.settings,
            escPosBytes: renderedCustomer.escPosBytes,
          );
          if (renderedShop != null) {
            await Future<void>.delayed(const Duration(milliseconds: 600));
            await ThermalPrinterService().printUsingSettings(
              settings: state.settings,
              escPosBytes: renderedShop.escPosBytes,
            );
          }
          _showSnack(
            renderedShop != null
                ? s.t(
                    'චෙක්පත් බිල්පත් 2ම (පාරිභෝගික + ආයතන) මුද්‍රණය කරන ලදී (${savedSale.invoiceNo})',
                    'Saved & printed 2 Cheque copies: Customer + Shop (${savedSale.invoiceNo})',
                  )
                : s.t('බිල සුරැක මුද්‍රණය කරන ලදී (${savedSale.invoiceNo})',
                    'Saved & printed (${savedSale.invoiceNo})'),
          );
        } catch (printErr) {
          if (mounted) {
            _showSnack(
              s.t('බිල සුරැකිණි, නමුත් ප්‍රින්ටරයට සම්බන්ධ විය නොහැක: $printErr',
                  'Saved bill, printer error: $printErr'),
              isError: true,
            );
            await ReceiptPreviewDialog.show(
              context,
              rendered: renderedCustomer,
              title: renderedShop != null
                  ? '${savedSale.invoiceNo} — ${s.customerCopy}'
                  : savedSale.invoiceNo,
            );
            if (renderedShop != null && mounted) {
              await ReceiptPreviewDialog.show(
                context,
                rendered: renderedShop,
                title: '${savedSale.invoiceNo} — ${s.shopCopy}',
              );
            }
          }
        }
      } else {
        if (mounted) {
          await ReceiptPreviewDialog.show(
            context,
            rendered: renderedCustomer,
            title: renderedShop != null
                ? '${savedSale.invoiceNo} — ${s.customerCopy}'
                : savedSale.invoiceNo,
          );
          if (renderedShop != null && mounted) {
            await ReceiptPreviewDialog.show(
              context,
              rendered: renderedShop,
              title: '${savedSale.invoiceNo} — ${s.shopCopy}',
            );
          }
        }
      }

      if (!mounted) return;
      setState(() {
        _cart.clear();
        _selectedBatch = null;
        _selectedCustomer = null;
        _paymentMode = PaymentMode.cash;
        _isCheque = false;
        _includePrevBalance = false;
        _laborCtrl.clear();
        _transportCtrl.clear();
        _discountCtrl.clear();
        _paidCtrl.clear();
        _chequeNoCtrl.clear();
        _notesCtrl.clear();
        _saving = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showSnack('$e', isError: true);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? Colors.red.shade700 : Colors.green.shade700,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final s = state.strings;
    final lang = state.settings.language;
    final batches = state.availableBatches;
    final customers = state.customers;

    if (_selectedBatch != null) {
      final match = batches.where((b) => b.id == _selectedBatch!.id);
      _selectedBatch = match.isNotEmpty ? match.first : null;
    }
    if (_selectedCustomer != null) {
      final match = customers.where((c) => c.id == _selectedCustomer!.id);
      _selectedCustomer = match.isNotEmpty ? match.first : null;
    }

    final isBoxesBatch = _selectedBatch?.isBoxes ?? false;
    final liveBoxes = int.tryParse(_boxesCtrl.text.trim()) ?? 0;
    final liveWeight = double.tryParse(_weightCtrl.text.trim()) ?? 0.0;
    final livePrice = double.tryParse(_priceCtrl.text.trim()) ?? 0.0;
    final liveTotal = isBoxesBatch
        ? (_priceByBox ? (liveBoxes * livePrice) : (liveWeight * livePrice))
        : (liveWeight * livePrice);

    final grandTotal = _grandTotal;
    final double balanceDue;
    if (_paymentMode == PaymentMode.cash ||
        _paymentMode == PaymentMode.bank) {
      balanceDue = 0.0;
    } else if (_paymentMode == PaymentMode.credit) {
      balanceDue = grandTotal;
    } else {
      final p = double.tryParse(_paidCtrl.text.trim()) ?? 0.0;
      balanceDue = (grandTotal - p).clamp(0.0, grandTotal);
    }

    final limitExceeded = _selectedCustomer != null &&
        _selectedCustomer!.creditLimit > 0 &&
        (_selectedCustomer!.outstandingBalance + balanceDue) >
            _selectedCustomer!.creditLimit;

    return Scaffold(
      appBar: AppBar(
        title: Text(s.posTitle),
        actions: [
          TextButton.icon(
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const NonStockBillScreen(),
                ),
              );
            },
            icon: const Icon(Icons.note_add_outlined, size: 18),
            label: Text(s.t('තොග රහිත බිල', 'Non-Stock')),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          // Quick Inline Actions (Labor Payment & Settle Credit) — Full Access Only
          if (state.isFullAccess) ...[
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: _openLaborPaymentDialog,
                    icon: const Icon(Icons.engineering_outlined),
                    label: Text(s.laborPayment),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: _openExtraCreditPaidFlow,
                    icon: const Icon(Icons.payments_outlined),
                    label: Text(s.settleCredit),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],

          // 1. Batch & Item Entry Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    s.selectBatch,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 10),
                  if (batches.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .secondaryContainer
                            .withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        s.t('සක්‍රීය තොග නොමැත. පළමුව වෙන්ඩර් කොටසින් බඩු භාරගැනීම (Stock In) සිදු කරන්න.',
                            'No available batches. Add Stock In from the Vendors tab first.'),
                      ),
                    )
                  else
                    DropdownButtonFormField<int>(
                      key: ValueKey(_selectedBatch?.id),
                      isExpanded: true,
                      initialValue: _selectedBatch?.id,
                      decoration: InputDecoration(
                        labelText: s.selectBatch,
                        border: const OutlineInputBorder(),
                        prefixIcon: const Icon(Icons.inventory_2_outlined),
                      ),
                      items: batches.map((b) {
                        final fruitLabel =
                            FruitCatalogItem.resolveForLanguage(b.fruitName, lang);
                        final remLabel = b.isBoxes
                            ? '${b.remainingCrates - _alreadyInCartBoxes(b.id!)} ${s.unitBoxes}'
                            : '${(b.remainingWeightKg - _alreadyInCartWeight(b.id!)).toStringAsFixed(1)} Kg';
                        final srcTag = b.isPurchased ? '[${s.purchasedStock}] ' : '';
                        return DropdownMenuItem<int>(
                          value: b.id,
                          child: Text(
                            '$srcTag$fruitLabel • ${b.batchCode} (${b.sourceDisplayName}) — $remLabel',
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }).toList(),
                      onChanged: (id) {
                        setState(() {
                          _selectedBatch =
                              batches.firstWhere((b) => b.id == id);
                          _boxesCtrl.clear();
                          _weightCtrl.clear();
                          _priceCtrl.clear();
                          _priceByBox = true;
                        });
                      },
                    ),
                  if (_selectedBatch != null) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Chip(
                          avatar: const Icon(Icons.person_outline, size: 16),
                          label: Text(_selectedBatch!.vendorDisplayName),
                        ),
                        Chip(
                          avatar: Icon(
                            isBoxesBatch
                                ? Icons.inventory_2_outlined
                                : Icons.scale_outlined,
                            size: 16,
                          ),
                          label: Text(
                            isBoxesBatch
                                ? '${s.t("ඉතිරි", "Remaining")}: ${_selectedBatch!.remainingCrates - _alreadyInCartBoxes(_selectedBatch!.id!)} ${s.unitBoxes}'
                                : '${s.remainingWeight}: ${(_selectedBatch!.remainingWeightKg - _alreadyInCartWeight(_selectedBatch!.id!)).toStringAsFixed(2)} Kg',
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  if (isBoxesBatch) ...[
                    Text(
                      s.priceBasis,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                    const SizedBox(height: 6),
                    SegmentedButton<bool>(
                      segments: [
                        ButtonSegment(
                          value: true,
                          label: Text(s.priceByBox),
                          icon: const Icon(Icons.inventory_2_outlined, size: 18),
                        ),
                        ButtonSegment(
                          value: false,
                          label: Text(s.priceByKg),
                          icon: const Icon(Icons.scale_outlined, size: 18),
                        ),
                      ],
                      selected: {_priceByBox},
                      onSelectionChanged: (sel) {
                        setState(() => _priceByBox = sel.first);
                      },
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _boxesCtrl,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: s.boxesQtyLabel,
                              border: const OutlineInputBorder(),
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _weightCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: InputDecoration(
                              labelText: _priceByBox
                                  ? s.optionalWeightKg
                                  : s.weightKg,
                              border: const OutlineInputBorder(),
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _priceCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: _priceByBox ? s.pricePerBox : s.unitPrice,
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ] else ...[
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _weightCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: InputDecoration(
                              labelText: s.weightKg,
                              border: const OutlineInputBorder(),
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _priceCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: InputDecoration(
                              labelText: s.unitPrice,
                              border: const OutlineInputBorder(),
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${s.total}: ${s.currency} ${_money.format(liveTotal)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: batches.isEmpty ? null : _addItemToCart,
                        icon: const Icon(Icons.add_shopping_cart),
                        label: Text(s.addToBill),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // 2. Bill Items Cart
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${s.billItems} (${_cart.length})',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          if (_cartTotalBoxes > 0)
                            Text(
                              '${s.rcBoxesPurchased}: $_cartTotalBoxes',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                        ],
                      ),
                      Text(
                        '${s.currency} ${_money.format(_cartItemsSubtotal)}',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                      ),
                    ],
                  ),
                  const Divider(),
                  if (_cart.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Center(
                        child: Text(
                          s.t('බිලට අයිතම කිසිවක් එක් කර නැත',
                              'No items added yet'),
                          style: TextStyle(color: Colors.grey.shade600),
                        ),
                      ),
                    )
                  else
                    ...List.generate(_cart.length, (idx) {
                      final item = _cart[idx];
                      final fruitLabel = FruitCatalogItem.resolveForLanguage(
                          item.fruitName, lang);
                      final qtyParts = <String>[];
                      if (item.crates > 0) {
                        qtyParts.add('${item.crates} ${s.unitBoxes}');
                      }
                      if (item.weightKg > 0.001) {
                        qtyParts.add('${item.weightKg.toStringAsFixed(2)} Kg');
                      }
                      final rateUnit = item.pricedByBox ? '/Box' : '/Kg';
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          fruitLabel,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '${item.batchCode} (${item.vendorName})\n${qtyParts.join(' • ')} × ${s.currency} ${item.unitPrice.toStringAsFixed(2)}$rateUnit',
                        ),
                        isThreeLine: true,
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${s.currency} ${_money.format(item.lineTotal)}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline,
                                  color: Colors.red),
                              onPressed: () {
                                setState(() => _cart.removeAt(idx));
                              },
                            ),
                          ],
                        ),
                      );
                    }),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // 3. Additional Charges (Full Access Only) + Payment & Searchable Customer Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (state.isFullAccess) ...[
                    Text(
                      s.additionalCharges,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _laborCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: InputDecoration(
                              labelText: s.laborFee,
                              prefixText: '${s.currency} ',
                              border: const OutlineInputBorder(),
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _transportCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: InputDecoration(
                              labelText: s.transportFee,
                              prefixText: '${s.currency} ',
                              border: const OutlineInputBorder(),
                            ),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                  ],
                  // Discount field (available for all POS billing)
                  TextField(
                    controller: _discountCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: s.discount,
                      prefixText: '- ${s.currency} ',
                      prefixIcon: const Icon(Icons.discount_outlined),
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  if (_laborCharge > 0 ||
                      _transportCharge > 0 ||
                      _discount > 0) ...[
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          s.rcGrandTotal,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          '${s.currency} ${_money.format(grandTotal)}',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 17,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ],
                  const Divider(height: 24),
                  Text(
                    s.paymentMode,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<PaymentMode>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(
                        value: PaymentMode.cash,
                        label: Text(s.t('Cash', 'Cash')),
                        icon: const Icon(Icons.payments_outlined, size: 16),
                      ),
                      ButtonSegment(
                        value: PaymentMode.bank,
                        label: Text(s.t('Bank', 'Bank')),
                        icon: Icon(
                          state.isFullAccess
                              ? Icons.account_balance_outlined
                              : Icons.lock_outline,
                          size: 16,
                        ),
                      ),
                      ButtonSegment(
                        value: PaymentMode.credit,
                        label: Text(s.t('Credit', 'Credit')),
                        icon: const Icon(Icons.credit_score_outlined, size: 16),
                      ),
                      ButtonSegment(
                        value: PaymentMode.partial,
                        label: Text(s.t('Partial', 'Partial')),
                        icon: const Icon(Icons.pie_chart_outline, size: 16),
                      ),
                    ],
                    selected: {_paymentMode},
                    onSelectionChanged: (val) {
                      final next = val.first;
                      if (next == PaymentMode.bank && !state.isFullAccess) {
                        showFullAccessRequiredDialog(
                          context,
                          featureName: s.bankPayment,
                        );
                        return;
                      }
                      setState(() {
                        _paymentMode = next;
                        if (next != PaymentMode.credit) {
                          _isCheque = false;
                        }
                      });
                    },
                  ),
                  if (_paymentMode == PaymentMode.credit) ...[
                    const SizedBox(height: 8),
                    Container(
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .secondaryContainer
                            .withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        children: [
                          SwitchListTile(
                            dense: true,
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 10),
                            secondary:
                                const Icon(Icons.request_quote_outlined),
                            title: Text(
                              s.chequePayment,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              s.chequePaymentHint,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            value: _isCheque,
                            onChanged: (v) => setState(() => _isCheque = v),
                          ),
                          if (_isCheque)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                              child: TextField(
                                controller: _chequeNoCtrl,
                                decoration: InputDecoration(
                                  labelText: s.chequeNoLabel,
                                  prefixIcon: const Icon(Icons.numbers),
                                  border: const OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  if (_paymentMode == PaymentMode.bank) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .primaryContainer
                            .withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.account_balance_outlined,
                            size: 16,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              state.settings.hasBankDetails
                                  ? '${state.settings.bankName} • ${state.settings.bankAccountNumber}'
                                  : s.t(
                                      'බැංකු ගෙවීම තෝරා ඇත (සැකසුම් වල බැංකු විස්තර එක් කළ හැක).',
                                      'Bank payment selected (configure Bank Details in Settings to print on bills).',
                                    ),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),

                  // Searchable Customer Selector
                  InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () async {
                      final (cancelled, picked) = await _showCustomerSearchPicker(
                        allowWalkIn: true,
                      );
                      if (!cancelled && mounted) {
                        setState(() {
                          _selectedCustomer = picked;
                          if (picked == null || picked.outstandingBalance <= 0.001) {
                            _includePrevBalance = false;
                          }
                        });
                      }
                    },
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: s.selectCustomer,
                        border: const OutlineInputBorder(),
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: _selectedCustomer != null
                            ? IconButton(
                                icon: const Icon(Icons.clear),
                                onPressed: () => setState(() {
                                  _selectedCustomer = null;
                                  _includePrevBalance = false;
                                }),
                              )
                            : const Icon(Icons.arrow_drop_down),
                      ),
                      child: Text(
                        _selectedCustomer == null
                            ? s.walkInCustomer
                            : '${_selectedCustomer!.displayLabel} — ${s.t("ණය", "Bal")}: ${s.currency} ${_money.format(_selectedCustomer!.outstandingBalance)}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  if (_selectedCustomer != null &&
                      _selectedCustomer!.outstandingBalance > 0.001) ...[
                    const SizedBox(height: 8),
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.amber.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Colors.amber.shade700.withValues(alpha: 0.4),
                        ),
                      ),
                      child: CheckboxListTile(
                        dense: true,
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 10),
                        title: Text(
                          s.includePrevCreditOnBill,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '${s.previousCreditBalance}: ${s.currency} ${_money.format(_selectedCustomer!.outstandingBalance)}  •  ${s.totalOutstandingWithBill}: ${s.currency} ${_money.format(_selectedCustomer!.outstandingBalance + balanceDue)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        value: _includePrevBalance,
                        onChanged: (v) =>
                            setState(() => _includePrevBalance = v ?? false),
                      ),
                    ),
                  ],

                  if (_paymentMode == PaymentMode.partial) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: _paidCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: s.paidAmount,
                        border: const OutlineInputBorder(),
                        prefixText: '${s.currency} ',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ],
                  if (balanceDue > 0) ...[
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          s.balanceDue,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          '${s.currency} ${_money.format(balanceDue)}',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: Colors.orange.shade700,
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (limitExceeded) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.red.shade400),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.warning_amber_rounded,
                              color: Colors.red.shade700),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              s.creditLimitWarning,
                              style: TextStyle(
                                color: Colors.red.shade700,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: _notesCtrl,
                    decoration: InputDecoration(
                      labelText: s.notes,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _saving
                              ? null
                              : () => _submitSale(printDirectly: false),
                          icon: const Icon(Icons.receipt_long),
                          label: Text(s.completeBill),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _saving
                              ? null
                              : () => _submitSale(printDirectly: true),
                          icon: _saving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.print),
                          label: Text(s.completeAndPrint),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
