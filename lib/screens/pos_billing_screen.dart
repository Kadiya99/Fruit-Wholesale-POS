import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/customer.dart';
import '../models/fruit_batch.dart';
import '../models/fruit_catalog_item.dart';
import '../models/labor_payment.dart';
import '../models/sale.dart';
import '../models/vendor.dart';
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

  String? _selectedVendorSource;
  FruitBatch? _selectedBatch;
  Customer? _selectedCustomer;
  String? _tempCustomerName; // Temporary customer for this bill only (not saved to DB)
  PaymentMode _paymentMode = PaymentMode.cash;
  bool _isCheque = false;
  bool _includePrevBalance = false;

  /// When a Boxes batch is selected: `false` = price per KG (default), `true` = price per Box
  bool _priceByBox = false;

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

  /// Quick dialog inside POS Billing to add either a Temporary Customer (this bill only)
  /// or a Permanent Customer (saved to Customers database).
  Future<({Customer? permanent, String? temporaryName})?>
      _showQuickAddCustomerDialog() async {
    final state = context.read<AppState>();
    final s = state.strings;
    bool isPermanent = false;
    final nameCtrl = TextEditingController();
    final shopCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final limitCtrl = TextEditingController(text: '0');
    String? err;

    final result = await showDialog<({Customer? permanent, String? temporaryName})>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.person_add_alt_1),
              const SizedBox(width: 8),
              Expanded(
                child: Text(s.t('නව ගැනුම්කරුවෙක් එක් කරන්න', 'Add New Customer')),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(
                      value: false,
                      icon: const Icon(Icons.bolt_outlined, size: 16),
                      label: Text(
                        s.t('තාවකාලික (මෙම බිලට)', 'Temporary'),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    ButtonSegment(
                      value: true,
                      icon: const Icon(Icons.save_outlined, size: 16),
                      label: Text(
                        s.t('ස්ථිර (සුරකින්න)', 'Permanent'),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                  selected: {isPermanent},
                  onSelectionChanged: (sel) {
                    setDlg(() {
                      isPermanent = sel.first;
                      err = null;
                    });
                  },
                ),
                const SizedBox(height: 8),
                Text(
                  isPermanent
                      ? s.t(
                          'ගැනුම්කරු ස්ථිරවම දත්ත ගබඩාවට සුරැකෙන අතර ණය ගනුදෙනු සඳහා භාවිතා කළ හැක.',
                          'Saves permanently to Customers list (supports Credit & Partial bills).',
                        )
                      : s.t(
                          'මෙම බිලට පමණක් නම මුද්‍රණය වේ. ගැනුම්කරු ලැයිස්තුවට සුරැකෙන්නේ නැත.',
                          'Used ONLY for this bill. Will not be saved to your Customers list.',
                        ),
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: s.name,
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: '${s.phone} (${s.t("විකල්ප", "Optional")})',
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                if (isPermanent) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: shopCtrl,
                    decoration: InputDecoration(
                      labelText: s.shopName,
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: limitCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: s.creditLimit,
                      prefixText: '${s.currency} ',
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ],
                if (err != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    err!,
                    style: TextStyle(
                      color: Colors.red.shade700,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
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
                final nm = nameCtrl.text.trim();
                if (nm.isEmpty) {
                  setDlg(() => err = s.t(
                      'කරුණාකර ගැනුම්කරුගේ නම ඇතුළත් කරන්න',
                      'Please enter customer name.'));
                  return;
                }
                if (isPermanent) {
                  final lim = double.tryParse(limitCtrl.text.trim()) ?? 0.0;
                  final created = await state.addCustomer(
                    name: nm,
                    phone: phoneCtrl.text.trim(),
                    shopName: shopCtrl.text.trim(),
                    creditLimit: lim,
                  );
                  if (ctx.mounted) {
                    Navigator.pop(ctx, (permanent: created, temporaryName: null));
                  }
                } else {
                  final ph = phoneCtrl.text.trim();
                  final displayTemp = ph.isNotEmpty ? '$nm ($ph)' : nm;
                  Navigator.pop(
                    ctx,
                    (permanent: null, temporaryName: displayTemp),
                  );
                }
              },
              child: Text(
                isPermanent
                    ? s.t('සුරැක තෝරන්න', 'Save & Select')
                    : s.t('මෙම බිලට යොදන්න', 'Use for This Bill'),
              ),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    shopCtrl.dispose();
    phoneCtrl.dispose();
    limitCtrl.dispose();
    return result;
  }

  /// Searchable Customer Picker modal. Returns `(cancelled, customer)`.
  Future<(bool, Customer?)> _showCustomerSearchPicker({
    required bool allowWalkIn,
    bool onlyWithBalance = false,
    bool allowQuickAdd = false,
  }) async {
    // Dismiss any previously focused field keyboard so the customer list is immediately selectable!
    FocusScope.of(context).unfocus();
    final state = context.read<AppState>();
    final s = state.strings;
    final allCustomers = onlyWithBalance
        ? state.customers.where((c) => c.outstandingBalance > 0.01).toList()
        : state.customers;

    String query = '';
    const walkInSentinel = -1;
    const addNewSentinel = -2;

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

          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: DraggableScrollableSheet(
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
                          onlyWithBalance
                              ? s.t('ණය පියවීම — ණය ඇති ගැනුම්කරුවන්',
                                  'Settle Credit — Outstanding Customers')
                              : s.selectCustomer,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (allowQuickAdd)
                              FilledButton.tonalIcon(
                                onPressed: () =>
                                    Navigator.pop(ctx, addNewSentinel),
                                icon: const Icon(Icons.person_add_alt_1, size: 18),
                                label: Text(
                                  s.t('+ නව ගැනුම්කරු', '+ Add New'),
                                ),
                              ),
                            IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: () => Navigator.pop(ctx),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TextField(
                      autofocus: false,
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
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      children: [
                        if (allowQuickAdd)
                          ListTile(
                            leading: CircleAvatar(
                              backgroundColor: Theme.of(ctx)
                                  .colorScheme
                                  .primaryContainer,
                              child: Icon(
                                Icons.person_add_alt_1,
                                color: Theme.of(ctx).colorScheme.primary,
                              ),
                            ),
                            title: Text(
                              s.t('+ නව ගැනුම්කරුවෙක් එක් කරන්න (තාවකාලික / ස්ථිර)',
                                  '+ Add New Customer (Temporary or Permanent)'),
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Theme.of(ctx).colorScheme.primary,
                              ),
                            ),
                            onTap: () => Navigator.pop(ctx, addNewSentinel),
                          ),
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
            ),
          );
        },
      ),
    );

    if (chosenId == null) return (true, null);
    if (chosenId == addNewSentinel) {
      final quick = await _showQuickAddCustomerDialog();
      if (quick == null) return (true, null);
      if (quick.permanent != null) {
        if (mounted) setState(() => _tempCustomerName = null);
        return (false, quick.permanent);
      }
      if (quick.temporaryName != null && quick.temporaryName!.isNotEmpty) {
        if (mounted) {
          setState(() {
            _selectedCustomer = null;
            _tempCustomerName = quick.temporaryName;
            _includePrevBalance = false;
          });
        }
        return (true, null); // handled directly via _tempCustomerName
      }
      return (true, null);
    }
    if (chosenId == walkInSentinel) {
      if (mounted) setState(() => _tempCustomerName = null);
      return (false, null);
    }
    if (mounted) setState(() => _tempCustomerName = null);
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
                                  '${lp.voucherNo} [${lp.isBank ? "BANK" : "CASH"}] • ${lp.workerName}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold),
                                ),
                                subtitle: Text(
                                  '${_dateTimeFmt.format(lp.paidAt)}${lp.isVendorLabor ? ' • ${s.t("වෙන්ඩර් කම්කරු", "Vendor Labor")}' : lp.isVendorOtherCharge ? ' • ${s.t("වෙන්ඩර් වෙනත් ගාස්තු", "Vendor Charge")}' : lp.isVendorSettlement ? ' • ${s.t("වෙන්ඩර් පියවීම", "Vendor Settlement")}' : ''}${lp.notes.isNotEmpty ? '\n${lp.notes}' : ''}',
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
    final vendorsWithStock = state.vendorsWithStocks;
    String category = vendorsWithStock.isNotEmpty ? 'vendor_labor' : 'other';
    Vendor? selectedVendor =
        vendorsWithStock.isNotEmpty ? vendorsWithStock.first : null;
    String payMethod = 'cash';
    final workerCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    final notesCtrl = TextEditingController();

    final created = await showDialog<LaborPayment>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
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
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(
                      value: 'vendor_labor',
                      label: Text(
                        s.t('වෙන්ඩර් කම්කරු', 'Vendors Labor'),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    ButtonSegment(
                      value: 'other',
                      label: Text(
                        s.t('වෙනත්', 'Others'),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                  selected: {category},
                  onSelectionChanged: (sel) =>
                      setDlg(() => category = sel.first),
                ),
                const SizedBox(height: 10),
                if (category == 'vendor_labor') ...[
                  if (vendorsWithStock.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.orange.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        s.t(
                          'තොග ඇති වෙන්ඩර්වරුන් නොමැත. පළමුව බඩු භාරගැනීම (Stock In) සිදු කරන්න.',
                          'No vendors with stocks found. Add Stock In first.',
                        ),
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    )
                  else ...[
                    DropdownButtonFormField<int>(
                      isExpanded: true,
                      initialValue: selectedVendor?.id,
                      decoration: InputDecoration(
                        labelText: s.t(
                          'වෙන්ඩර් තෝරන්න (තොග ඇති අය)',
                          'Select Vendor (With Stocks)',
                        ),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: vendorsWithStock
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
                        setDlg(() {
                          selectedVendor = vendorsWithStock
                              .firstWhere((v) => v.id == id);
                        });
                      },
                    ),
                    const SizedBox(height: 6),
                    Text(
                      s.t(
                        'මෙම කම්කරු ගාස්තුව වෙන්ඩර් ගිණුම් පියවීමට (Vendor Settlement) ස්වයංක්‍රීයව එක් වේ.',
                        'Automatically added to this vendor\'s Vendor Settlement.',
                      ),
                      style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                            color: Colors.indigo.shade700,
                          ),
                    ),
                  ],
                ] else ...[
                  TextField(
                    controller: workerCtrl,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: s.workerName,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(
                      value: 'cash',
                      icon: const Icon(Icons.payments_outlined, size: 16),
                      label: Text(s.cash),
                    ),
                    ButtonSegment(
                      value: 'bank',
                      icon: const Icon(Icons.account_balance_outlined, size: 16),
                      label: Text(s.bank),
                    ),
                  ],
                  selected: {payMethod},
                  onSelectionChanged: (sel) =>
                      setDlg(() => payMethod = sel.first),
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
                if (amt <= 0) return;
                if (category == 'vendor_labor') {
                  if (selectedVendor == null) return;
                  final payment = await state.recordLaborPayment(
                    workerName:
                        '${s.t("වෙන්ඩර් කම්කරු", "Vendor Labor")}: ${selectedVendor!.name}',
                    amount: amt,
                    paymentMethod: payMethod,
                    category: 'vendor_labor',
                    vendorId: selectedVendor!.id,
                    vendorName: selectedVendor!.name,
                    notes: notesCtrl.text.trim(),
                  );
                  if (ctx.mounted) Navigator.pop(ctx, payment);
                } else {
                  if (workerCtrl.text.trim().isEmpty) return;
                  final payment = await state.recordLaborPayment(
                    workerName: workerCtrl.text.trim(),
                    amount: amt,
                    paymentMethod: payMethod,
                    category: 'other',
                    notes: notesCtrl.text.trim(),
                  );
                  if (ctx.mounted) Navigator.pop(ctx, payment);
                }
              },
              child: Text(s.save),
            ),
          ],
        ),
      ),
    );

    if (created != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.t(
              'ගෙවීම සුරකින ලදී (${created.voucherNo}). මුද්‍රණය කිරීමට ඉතිහාසය විවෘත කරන්න.',
              'Payment saved (${created.voucherNo}). Open History to print.',
            ),
          ),
          action: SnackBarAction(
            label: s.history,
            onPressed: _openLaborHistorySheet,
          ),
        ),
      );
    }
  }

  Future<void> _openExtraCreditPaidFlow() async {
    final state = context.read<AppState>();
    final s = state.strings;
    final hasDebtors =
        state.customers.any((c) => c.outstandingBalance > 0.01);
    if (!hasDebtors) {
      _showSnack(
        s.t(
          'හිඟ ණය ඇති ගැනුම්කරුවන් නොමැත.',
          'No customers with an outstanding balance.',
        ),
      );
      return;
    }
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
      final effectiveWalkIn = (_tempCustomerName != null &&
              _tempCustomerName!.trim().isNotEmpty)
          ? _tempCustomerName!.trim()
          : s.walkInCustomer;
      final savedSale = await state.completeSale(
        customer: _selectedCustomer,
        walkInName: effectiveWalkIn,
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
        _tempCustomerName = null;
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

  Future<void> _openSimpleBatchPickerPopup(
    Map<String, List<FruitBatch>> vendorGroups,
  ) async {
    final state = context.read<AppState>();
    final s = state.strings;
    final lang = state.settings.language;
    if (vendorGroups.isEmpty) {
      _showSnack(
        s.t('සක්‍රීය තොග නොමැත. පළමුව වෙන්ඩර් කොටසින් Stock In එක් කරන්න.',
            'No available stock batches. Add Stock In from Vendors first.'),
        isError: true,
      );
      return;
    }

    String? chosenVendor = _selectedVendorSource;
    if (chosenVendor != null && !vendorGroups.containsKey(chosenVendor)) {
      chosenVendor = null;
    }

    final picked = await showDialog<FruitBatch>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          final vBatches = chosenVendor != null
              ? (vendorGroups[chosenVendor!] ?? const <FruitBatch>[])
              : const <FruitBatch>[];
          return AlertDialog(
            title: Row(
              children: [
                if (chosenVendor != null)
                  IconButton(
                    icon: const Icon(Icons.arrow_back),
                    onPressed: () => setDlgState(() => chosenVendor = null),
                  ),
                Expanded(
                  child: Text(
                    chosenVendor == null
                        ? s.t('වෙන්ඩර් තෝරන්න', 'Select Vendor')
                        : '$chosenVendor — ${s.t("පළතුරු වර්ගය තෝරන්න", "Select Fruit Type")}',
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: chosenVendor == null
                    ? Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: vendorGroups.entries.map((entry) {
                          final vendorLabel = entry.key;
                          final list = entry.value;
                          final singleFruit = list.length == 1
                              ? FruitCatalogItem.resolveForLanguage(
                                  list.first.fruitName,
                                  lang,
                                )
                              : null;
                          return InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () {
                              if (list.length == 1) {
                                Navigator.pop(ctx, list.first);
                              } else {
                                setDlgState(() => chosenVendor = vendorLabel);
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: Theme.of(ctx)
                                    .colorScheme
                                    .primaryContainer
                                    .withValues(alpha: 0.45),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: Theme.of(ctx)
                                      .colorScheme
                                      .primary
                                      .withValues(alpha: 0.4),
                                ),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.storefront_outlined,
                                        size: 18,
                                        color:
                                            Theme.of(ctx).colorScheme.primary,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        vendorLabel,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 15,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    singleFruit ??
                                        '${list.length} ${s.t("තොග වර්ග", "stock types")}',
                                    style: Theme.of(ctx).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      )
                    : Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: vBatches.map((b) {
                          final fruitLabel =
                              FruitCatalogItem.resolveForLanguage(
                            b.fruitName,
                            lang,
                          );
                          final remLabel = b.isBoxes
                              ? '${b.remainingCrates - _alreadyInCartBoxes(b.id!)} ${s.unitBoxes}'
                              : '${(b.remainingWeightKg - _alreadyInCartWeight(b.id!)).toStringAsFixed(1)} Kg';
                          return InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => Navigator.pop(ctx, b),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: Theme.of(ctx)
                                    .colorScheme
                                    .secondaryContainer
                                    .withValues(alpha: 0.5),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: Theme.of(ctx).colorScheme.primary,
                                ),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    fruitLabel,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${b.batchCode} • $remLabel',
                                    style: Theme.of(ctx).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
              ),
            ),
          );
        },
      ),
    );

    if (picked != null && mounted) {
      setState(() {
        _selectedVendorSource = picked.sourceDisplayName;
        _selectedBatch = picked;
        _boxesCtrl.clear();
        _weightCtrl.clear();
        _priceCtrl.clear();
        _priceByBox = false; // Default to KG in Simple Mode
      });
    }
  }

  Future<void> _openAdditionalChargesPopup() async {
    final state = context.read<AppState>();
    final s = state.strings;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.tune_outlined),
              const SizedBox(width: 8),
              Expanded(child: Text(s.additionalCharges)),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (state.isFullAccess) ...[
                  TextField(
                    controller: _laborCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: s.laborFee,
                      prefixText: '${s.currency} ',
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (_) {
                      setDlgState(() {});
                      setState(() {});
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _transportCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: s.transportFee,
                      prefixText: '${s.currency} ',
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (_) {
                      setDlgState(() {});
                      setState(() {});
                    },
                  ),
                  const SizedBox(height: 10),
                ],
                TextField(
                  controller: _discountCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: s.discount,
                    prefixText: '${s.currency} ',
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (_) {
                    setDlgState(() {});
                    setState(() {});
                  },
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(ctx)
                        .colorScheme
                        .primaryContainer
                        .withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        s.rcGrandTotal,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        '${s.currency} ${_money.format(_grandTotal)}',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: Theme.of(ctx).colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                _laborCtrl.clear();
                _transportCtrl.clear();
                _discountCtrl.clear();
                setState(() {});
                Navigator.pop(ctx);
              },
              child: Text(s.t('මකන්න', 'Clear')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(s.confirm),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openPayNowPopup() async {
    final state = context.read<AppState>();
    final s = state.strings;
    if (_cart.isEmpty) {
      _showSnack(
        s.t('බිලට අයිතම එක් කරන්න', 'Add at least one item to the bill first'),
        isError: true,
      );
      return;
    }

    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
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

          Widget modeTile(
            PaymentMode mode,
            String label,
            IconData icon, {
            bool locked = false,
          }) {
            final selected = _paymentMode == mode;
            return InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                if (locked) {
                  showFullAccessRequiredDialog(
                    ctx,
                    featureName: s.bankPayment,
                  );
                  return;
                }
                setDlgState(() {
                  _paymentMode = mode;
                  if (mode != PaymentMode.credit) _isCheque = false;
                });
                setState(() {});
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
                decoration: BoxDecoration(
                  color: selected
                      ? Theme.of(ctx).colorScheme.primary
                      : Theme.of(ctx).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: selected
                        ? Theme.of(ctx).colorScheme.primary
                        : Theme.of(ctx).colorScheme.outlineVariant,
                    width: selected ? 2 : 1,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      locked ? Icons.lock_outline : icon,
                      color: selected
                          ? Colors.white
                          : Theme.of(ctx).colorScheme.primary,
                      size: 24,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      locked ? '$label (Pro)' : label,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13.5,
                        color: selected ? Colors.white : null,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          return AlertDialog(
            title: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(s.t('දැන් ගෙවන්න (Pay Now)', 'Pay Now')),
                Text(
                  '${s.currency} ${_money.format(grandTotal)}',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 17,
                    color: Theme.of(ctx).colorScheme.primary,
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 4 Payment Mode Tiles (2x2 Grid)
                    Text(
                      s.paymentMode,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: modeTile(
                            PaymentMode.cash,
                            s.t('මුදල් (Cash)', 'Cash'),
                            Icons.payments_outlined,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: modeTile(
                            PaymentMode.bank,
                            s.t('බැංකු (Bank)', 'Bank'),
                            Icons.account_balance_outlined,
                            locked: !state.isFullAccess,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: modeTile(
                            PaymentMode.credit,
                            s.t('ණය (Credit)', 'Credit'),
                            Icons.credit_score_outlined,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: modeTile(
                            PaymentMode.partial,
                            s.t('අර්ධ (Partial)', 'Partial'),
                            Icons.pie_chart_outline,
                          ),
                        ),
                      ],
                    ),
                    if (_paymentMode == PaymentMode.credit) ...[
                      const SizedBox(height: 10),
                      SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        secondary: Icon(
                          state.isFullAccess
                              ? Icons.request_quote_outlined
                              : Icons.lock_outline,
                        ),
                        title: Text(
                          state.isFullAccess
                              ? s.chequePayment
                              : '${s.chequePayment} (Pro)',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        value: state.isFullAccess && _isCheque,
                        onChanged: (v) {
                          if (!state.isFullAccess) {
                            showFullAccessRequiredDialog(
                              ctx,
                              featureName: s.chequePayment,
                            );
                            return;
                          }
                          setDlgState(() => _isCheque = v);
                          setState(() {});
                        },
                      ),
                      if (state.isFullAccess && _isCheque)
                        TextField(
                          controller: _chequeNoCtrl,
                          decoration: InputDecoration(
                            labelText: s.chequeNoLabel,
                            border: const OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                    ],
                    const SizedBox(height: 12),

                    // Select Customer
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () async {
                        final (cancelled, picked) =
                            await _showCustomerSearchPicker(
                          allowWalkIn: true,
                          allowQuickAdd: true,
                        );
                        if (!cancelled && mounted) {
                          setDlgState(() {
                            _selectedCustomer = picked;
                            if (picked != null) _tempCustomerName = null;
                            if (picked == null ||
                                picked.outstandingBalance <= 0.001) {
                              _includePrevBalance = false;
                            }
                          });
                          setState(() {});
                        }
                      },
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: s.selectCustomer,
                          border: const OutlineInputBorder(),
                          prefixIcon: const Icon(Icons.person_search_outlined),
                          suffixIcon: const Icon(Icons.arrow_drop_down),
                        ),
                        child: Text(
                          _selectedCustomer != null
                              ? '${_selectedCustomer!.displayLabel} (${s.currency} ${_money.format(_selectedCustomer!.outstandingBalance)})'
                              : (_tempCustomerName != null &&
                                      _tempCustomerName!.trim().isNotEmpty)
                                  ? '[TEMP] ${_tempCustomerName!}'
                                  : s.walkInCustomer,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    if (_selectedCustomer != null &&
                        _selectedCustomer!.outstandingBalance > 0.001) ...[
                      const SizedBox(height: 6),
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(s.includePrevCreditOnBill),
                        value: _includePrevBalance,
                        onChanged: (v) {
                          setDlgState(() => _includePrevBalance = v ?? false);
                          setState(() {});
                        },
                      ),
                    ],
                    if (_paymentMode == PaymentMode.partial) ...[
                      const SizedBox(height: 10),
                      TextField(
                        controller: _paidCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText: s.paidAmount,
                          prefixText: '${s.currency} ',
                          border: const OutlineInputBorder(),
                        ),
                        onChanged: (_) {
                          setDlgState(() {});
                          setState(() {});
                        },
                      ),
                    ],
                    if (balanceDue > 0) ...[
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(s.balanceDue,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                          Text(
                            '${s.currency} ${_money.format(balanceDue)}',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.orange.shade800,
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 10),
                    TextField(
                      controller: _notesCtrl,
                      decoration: InputDecoration(
                        labelText: s.notes,
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(s.cancel),
              ),
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(ctx, 'preview'),
                icon: const Icon(Icons.receipt_long, size: 18),
                label: Text(s.completeBill),
              ),
              FilledButton.icon(
                onPressed: () => Navigator.pop(ctx, 'print'),
                icon: const Icon(Icons.print, size: 18),
                label: Text(s.completeAndPrint),
              ),
            ],
          );
        },
      ),
    );

    if (action == 'preview') {
      await _submitSale(printDirectly: false);
    } else if (action == 'print') {
      await _submitSale(printDirectly: true);
    }
  }

  Widget _buildPosTopActionButtons(AppState state, AppStrings s) {
    Widget actionTile({
      required VoidCallback onPressed,
      required IconData icon,
      required String label,
    }) {
      return Expanded(
        child: FilledButton.tonal(
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          ),
          onPressed: onPressed,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 19),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Row(
      children: [
        actionTile(
          onPressed: () {
            if (!state.isFullAccess) {
              showFullAccessRequiredDialog(
                context,
                featureName: s.laborPayment,
              );
              return;
            }
            _openLaborPaymentDialog();
          },
          icon: state.isFullAccess
              ? Icons.engineering_outlined
              : Icons.lock_outline,
          label: s.laborPayment,
        ),
        const SizedBox(width: 8),
        actionTile(
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const NonStockBillScreen(),
              ),
            );
          },
          icon: Icons.receipt_outlined,
          label: s.t('තොග-රහිත බිල්', 'Non-Stock Bills'),
        ),
        const SizedBox(width: 8),
        actionTile(
          onPressed: _openExtraCreditPaidFlow,
          icon: Icons.payments_outlined,
          label: s.settleCredit,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final s = state.strings;
    final lang = state.settings.language;
    final batches = state.availableBatches;
    final customers = state.customers;

    final pendingPosAction = state.consumePendingPosAction();
    if (pendingPosAction == 'other_payments') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openLaborPaymentDialog();
      });
    } else if (pendingPosAction == 'settle_credit') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openExtraCreditPaidFlow();
      });
    }

    if (_selectedBatch != null) {
      final match = batches.where((b) => b.id == _selectedBatch!.id);
      _selectedBatch = match.isNotEmpty ? match.first : null;
    }
    // Auto-select automatically when there is only ONE active stock batch in total
    if (batches.length == 1 && _selectedBatch?.id != batches.first.id) {
      _selectedBatch = batches.first;
      _selectedVendorSource = batches.first.sourceDisplayName;
    }
    // Group available batches by Vendor / Source for 2-step Tile selection
    final vendorGroups = <String, List<FruitBatch>>{};
    for (final b in batches) {
      final key = b.sourceDisplayName;
      vendorGroups.putIfAbsent(key, () => []).add(b);
    }
    if (_selectedVendorSource != null &&
        !vendorGroups.containsKey(_selectedVendorSource)) {
      _selectedVendorSource = null;
    }
    if (_selectedVendorSource == null && _selectedBatch != null) {
      _selectedVendorSource = _selectedBatch!.sourceDisplayName;
    }
    final activeVendorBatches = _selectedVendorSource != null
        ? (vendorGroups[_selectedVendorSource!] ?? const <FruitBatch>[])
        : const <FruitBatch>[];
    if (_selectedVendorSource != null &&
        activeVendorBatches.length == 1 &&
        _selectedBatch?.id != activeVendorBatches.first.id) {
      _selectedBatch = activeVendorBatches.first;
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

    final isSimpleMode = state.settings.simplePosMode;

    return Scaffold(
      appBar: AppBar(
        title: Text(s.posTitle),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
            child: ActionChip(
              avatar: Icon(
                isSimpleMode ? Icons.bolt : Icons.view_agenda_outlined,
                size: 16,
              ),
              label: Text(
                isSimpleMode
                    ? s.t('සරල', 'Simple')
                    : s.t('සාමාන්‍ය', 'Classic'),
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
              onPressed: () {
                setState(() => _priceByBox = false);
                state.updateSettings(
                  state.settings.copyWith(simplePosMode: !isSimpleMode),
                );
              },
            ),
          ),
        ],
      ),
      body: isSimpleMode
          ? ListView(
              padding: const EdgeInsets.all(14),
              children: [
                _buildPosTopActionButtons(state, s),
                const SizedBox(height: 12),
                // Simple Mode: Batch Picker Popup Button + Price By (Default KG) + Qty/Price
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () =>
                              _openSimpleBatchPickerPopup(vendorGroups),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .primaryContainer
                                  .withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: Theme.of(context).colorScheme.primary,
                                width: 1.5,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.inventory_2_outlined,
                                  color: Theme.of(context).colorScheme.primary,
                                  size: 28,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _selectedBatch == null
                                            ? s.t('තොගය තෝරන්න (Select Batch)',
                                                'Tap to Select Batch (Vendor → Fruit)')
                                            : FruitCatalogItem
                                                .resolveForLanguage(
                                                _selectedBatch!.fruitName,
                                                lang,
                                              ),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        _selectedBatch == null
                                            ? '${vendorGroups.length} ${s.t("වෙන්ඩර්වරුන් සක්‍රීයයි", "vendors with active stock")}'
                                            : '${_selectedBatch!.vendorDisplayName} • ${_selectedBatch!.batchCode} • ${isBoxesBatch ? '${_selectedBatch!.remainingCrates - _alreadyInCartBoxes(_selectedBatch!.id!)} ${s.unitBoxes}' : '${(_selectedBatch!.remainingWeightKg - _alreadyInCartWeight(_selectedBatch!.id!)).toStringAsFixed(1)} Kg'}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                                const Icon(Icons.chevron_right),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        // Price By selector (Default KG!)
                        Text(
                          s.priceBasis,
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        const SizedBox(height: 6),
                        SegmentedButton<bool>(
                          segments: [
                            ButtonSegment(
                              value: false,
                              label: Text(s.priceByKg),
                              icon: const Icon(Icons.scale_outlined, size: 18),
                            ),
                            ButtonSegment(
                              value: true,
                              enabled: isBoxesBatch,
                              label: Text(s.priceByBox),
                              icon: const Icon(Icons.inventory_2_outlined,
                                  size: 18),
                            ),
                          ],
                          selected: {isBoxesBatch ? _priceByBox : false},
                          onSelectionChanged: (sel) {
                            if (!isBoxesBatch && sel.first) return;
                            setState(() => _priceByBox = sel.first);
                          },
                        ),
                        const SizedBox(height: 12),
                        if (isBoxesBatch) ...[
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
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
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
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: InputDecoration(
                              labelText:
                                  _priceByBox ? s.pricePerBox : s.unitPrice,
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
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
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
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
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
                          children: [
                            Expanded(
                              child: Text(
                                '${s.total}: ${s.currency} ${_money.format(liveTotal)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            FilledButton.icon(
                              onPressed:
                                  batches.isEmpty ? null : _addItemToCart,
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

                // Cart Items Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${s.billItems} (${_cart.length})',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            Text(
                              '${s.currency} ${_money.format(_cartItemsSubtotal)}',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleLarge
                                  ?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color:
                                        Theme.of(context).colorScheme.primary,
                                  ),
                            ),
                          ],
                        ),
                        const Divider(),
                        if (_cart.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 14),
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
                            final fruitLabel =
                                FruitCatalogItem.resolveForLanguage(
                                    item.fruitName, lang);
                            final qtyParts = <String>[];
                            if (item.crates > 0) {
                              qtyParts.add('${item.crates} ${s.unitBoxes}');
                            }
                            if (item.weightKg > 0.001) {
                              qtyParts
                                  .add('${item.weightKg.toStringAsFixed(2)} Kg');
                            }
                            final rateUnit = item.pricedByBox ? '/Box' : '/Kg';
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(fruitLabel,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600)),
                              subtitle: Text(
                                '${item.batchCode} (${item.vendorName})\n${qtyParts.join(' • ')} × ${s.currency} ${item.unitPrice.toStringAsFixed(2)}$rateUnit',
                              ),
                              isThreeLine: true,
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '${s.currency} ${_money.format(item.lineTotal)}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline,
                                        color: Colors.red),
                                    onPressed: () =>
                                        setState(() => _cart.removeAt(idx)),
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

                // Simple Mode Checkout Actions: Additional Charges Popup + Pay Now Popup
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: _openAdditionalChargesPopup,
                        icon: const Icon(Icons.tune_outlined),
                        label: Text(
                          (_laborCharge > 0 ||
                                  _transportCharge > 0 ||
                                  _discount > 0)
                              ? '${s.additionalCharges} ✓'
                              : s.additionalCharges,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed:
                            (_cart.isEmpty || _saving) ? null : _openPayNowPopup,
                        icon: const Icon(Icons.payment_outlined),
                        label: Text(
                          '${s.t("දැන් ගෙවන්න", "Pay Now")} • ${s.currency} ${_money.format(grandTotal)}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
              ],
            )
          : ListView(
        padding: const EdgeInsets.all(14),
        children: [
          // Quick Inline Actions (Other Payments / Non-Stock Bills / Settle Credit)
          _buildPosTopActionButtons(state, s),
          const SizedBox(height: 12),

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
                  else ...[
                    // Step 1: Vendor Tiles
                    Text(
                      '1. ${s.t("වෙන්ඩර් තෝරන්න", "Select Vendor")}',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: vendorGroups.entries.map((entry) {
                        final vendorLabel = entry.key;
                        final vBatches = entry.value;
                        final selected = _selectedVendorSource == vendorLabel;
                        final singleFruit = vBatches.length == 1
                            ? FruitCatalogItem.resolveForLanguage(
                                vBatches.first.fruitName,
                                lang,
                              )
                            : null;
                        return InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () {
                            setState(() {
                              _selectedVendorSource = vendorLabel;
                              _boxesCtrl.clear();
                              _weightCtrl.clear();
                              _priceCtrl.clear();
                              _priceByBox = false;
                              // If vendor only has 1 stock type, auto-select it immediately!
                              if (vBatches.length == 1) {
                                _selectedBatch = vBatches.first;
                              } else {
                                _selectedBatch = null;
                              }
                            });
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerHighest
                                      .withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: selected
                                    ? Theme.of(context).colorScheme.primary
                                    : Theme.of(context)
                                        .colorScheme
                                        .outlineVariant,
                                width: selected ? 1.8 : 1,
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.storefront_outlined,
                                      size: 16,
                                      color: selected
                                          ? Colors.white
                                          : Theme.of(context)
                                              .colorScheme
                                              .primary,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      vendorLabel,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13.5,
                                        color: selected ? Colors.white : null,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  singleFruit ??
                                      '${vBatches.length} ${s.t("තොග වර්ග", "stock types")}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: selected
                                        ? Colors.white.withValues(alpha: 0.9)
                                        : Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.color,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),

                    // Step 2: Fruit Type / Stock Batch Tiles
                    if (_selectedVendorSource != null &&
                        activeVendorBatches.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Text(
                            '2. ${s.t("පළතුරු වර්ගය තෝරන්න", "Select Fruit Type")}',
                            style:
                                Theme.of(context).textTheme.labelLarge?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color:
                                          Theme.of(context).colorScheme.primary,
                                    ),
                          ),
                          if (activeVendorBatches.length == 1) ...[
                            const SizedBox(width: 8),
                            Text(
                              '(${s.t("ස්වයංක්‍රීයව තේරී ඇත", "Auto-selected")})',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Colors.green.shade700,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: activeVendorBatches.map((b) {
                          final fruitLabel =
                              FruitCatalogItem.resolveForLanguage(
                            b.fruitName,
                            lang,
                          );
                          final remLabel = b.isBoxes
                              ? '${b.remainingCrates - _alreadyInCartBoxes(b.id!)} ${s.unitBoxes}'
                              : '${(b.remainingWeightKg - _alreadyInCartWeight(b.id!)).toStringAsFixed(1)} Kg';
                          final isSelected = _selectedBatch?.id == b.id;
                          return InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () {
                              setState(() {
                                _selectedBatch = b;
                                _boxesCtrl.clear();
                                _weightCtrl.clear();
                                _priceCtrl.clear();
                                _priceByBox = false;
                              });
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? Theme.of(context)
                                        .colorScheme
                                        .primaryContainer
                                    : Theme.of(context)
                                        .colorScheme
                                        .surfaceContainerLow,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isSelected
                                      ? Theme.of(context).colorScheme.primary
                                      : Theme.of(context)
                                          .colorScheme
                                          .outlineVariant,
                                  width: isSelected ? 2 : 1,
                                ),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (isSelected) ...[
                                        Icon(
                                          Icons.check_circle,
                                          size: 16,
                                          color: Theme.of(context)
                                              .colorScheme
                                              .primary,
                                        ),
                                        const SizedBox(width: 4),
                                      ],
                                      Text(
                                        fruitLabel,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${b.isPurchased ? '[${s.purchasedStock}] ' : ''}${b.batchCode} • $remLabel',
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ],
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
                    children: [
                      Expanded(
                        child: Text(
                          '${s.total}: ${s.currency} ${_money.format(liveTotal)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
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
                  // Responsive 2x2 Payment Mode Tiles (prevents text shifting/wrapping at Medium/Large phone font sizes)
                  Builder(
                    builder: (ctx) {
                      Widget buildModeBtn(
                        PaymentMode mode,
                        String label,
                        IconData icon, {
                        bool locked = false,
                      }) {
                        final isSel = _paymentMode == mode;
                        return InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () {
                            if (locked) {
                              showFullAccessRequiredDialog(
                                context,
                                featureName: s.bankPayment,
                              );
                              return;
                            }
                            setState(() {
                              _paymentMode = mode;
                              if (mode != PaymentMode.credit) {
                                _isCheque = false;
                              }
                            });
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 11,
                            ),
                            decoration: BoxDecoration(
                              color: isSel
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isSel
                                    ? Theme.of(context).colorScheme.primary
                                    : Theme.of(context)
                                        .colorScheme
                                        .outlineVariant,
                                width: isSel ? 1.8 : 1,
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  locked ? Icons.lock_outline : icon,
                                  size: 18,
                                  color: isSel
                                      ? Colors.white
                                      : Theme.of(context).colorScheme.primary,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      locked ? '$label (Pro)' : label,
                                      maxLines: 1,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: isSel ? Colors.white : null,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      return Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: buildModeBtn(
                                  PaymentMode.cash,
                                  s.t('Cash', 'Cash'),
                                  Icons.payments_outlined,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: buildModeBtn(
                                  PaymentMode.bank,
                                  s.t('Bank', 'Bank'),
                                  Icons.account_balance_outlined,
                                  locked: !state.isFullAccess,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: buildModeBtn(
                                  PaymentMode.credit,
                                  s.t('Credit', 'Credit'),
                                  Icons.credit_score_outlined,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: buildModeBtn(
                                  PaymentMode.partial,
                                  s.t('Partial', 'Partial'),
                                  Icons.pie_chart_outline,
                                ),
                              ),
                            ],
                          ),
                        ],
                      );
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
                            secondary: Icon(
                              state.isFullAccess
                                  ? Icons.request_quote_outlined
                                  : Icons.lock_outline,
                            ),
                            title: Text(
                              state.isFullAccess
                                  ? s.chequePayment
                                  : '${s.chequePayment} (Pro)',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              state.isFullAccess
                                  ? s.chequePaymentHint
                                  : s.t(
                                      'චෙක්පත් ගෙවීම් Full Access සඳහා පමණි',
                                      'Cheque payments require Full Access',
                                    ),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            value: state.isFullAccess && _isCheque,
                            onChanged: (v) {
                              if (!state.isFullAccess) {
                                showFullAccessRequiredDialog(
                                  context,
                                  featureName: s.chequePayment,
                                );
                                return;
                              }
                              setState(() => _isCheque = v);
                            },
                          ),
                          if (state.isFullAccess && _isCheque)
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
                        allowQuickAdd: true,
                      );
                      if (!cancelled && mounted) {
                        setState(() {
                          _selectedCustomer = picked;
                          _tempCustomerName = null;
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
                        suffixIcon: (_selectedCustomer != null ||
                                _tempCustomerName != null)
                            ? IconButton(
                                icon: const Icon(Icons.clear),
                                onPressed: () => setState(() {
                                  _selectedCustomer = null;
                                  _tempCustomerName = null;
                                  _includePrevBalance = false;
                                }),
                              )
                            : const Icon(Icons.arrow_drop_down),
                      ),
                      child: Text(
                        _selectedCustomer != null
                            ? '${_selectedCustomer!.displayLabel} — ${s.t("ණය", "Bal")}: ${s.currency} ${_money.format(_selectedCustomer!.outstandingBalance)}'
                            : (_tempCustomerName != null &&
                                    _tempCustomerName!.trim().isNotEmpty)
                                ? '[${s.t("තාවකාලික", "TEMP")}] ${_tempCustomerName!}'
                                : s.walkInCustomer,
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
