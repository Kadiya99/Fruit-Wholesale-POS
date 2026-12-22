import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/customer.dart';
import '../models/fruit_catalog_item.dart';
import '../models/labor_payment.dart';
import '../models/sale.dart';
import '../models/sale_return.dart';
import '../providers/app_state.dart';
import '../services/database_service.dart';
import '../services/pdf_report_service.dart';
import '../services/receipt_renderer.dart';
import '../widgets/license_gate.dart';
import '../widgets/receipt_preview_dialog.dart';

enum _DailyMetricKind {
  invoices,
  totalSales,
  cashSales,
  bankSales,
  creditGiven,
  cashCredit,
  chequeCredit,
  creditCollected,
  returns,
  laborPayments,
  cashInHand,
}

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  DateTime _selectedDate = DateTime.now();
  bool _purchasedFilterByDate = false;
  static final _money = NumberFormat('#,##0.00');
  static final _dateFmt = DateFormat('yyyy-MM-dd');
  static final _timeFmt = DateFormat('HH:mm');
  static final _dateTimeFmt = DateFormat('yyyy-MM-dd HH:mm');

  DailyReportSummary? _dailySummary;
  List<Map<String, dynamic>> _commissionRows = [];
  List<Sale> _dateSales = [];
  List<CreditPayment> _dateCreditPayments = [];
  List<SaleReturn> _dateReturns = [];
  List<LaborPayment> _dateLaborPayments = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 5, vsync: this);
    _loadDateData();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadDateData() async {
    setState(() => _loading = true);
    final db = DatabaseService.instance;
    final summary = await db.getDailySummary(_selectedDate);
    final rows = await db.getCommissionBreakdownForDate(_selectedDate);
    final sales = await db.getSalesForDate(_selectedDate);
    final creditPayments = await db.getCreditPaymentsForDate(_selectedDate);
    final returns = await db.getSaleReturnsForDate(_selectedDate);
    final labor = await db.getLaborPaymentsForDate(_selectedDate);
    if (!mounted) return;
    setState(() {
      _dailySummary = summary;
      _commissionRows = rows;
      _dateSales = sales;
      _dateCreditPayments = creditPayments;
      _dateReturns = returns;
      _dateLaborPayments = labor;
      _loading = false;
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
      await _loadDateData();
    }
  }

  Future<void> _printDailyReport({
    String? sectionTitle,
    List<String> detailLines = const [],
  }) async {
    if (_dailySummary == null) return;
    final state = context.read<AppState>();
    final soldItems = <SaleItem>[
      for (final sale in _dateSales) ...sale.items,
    ];
    final rendered = await ReceiptRenderer.renderDailySalesReportReceipt(
      summary: _dailySummary!,
      settings: state.settings,
      strings: state.strings,
      sectionTitle: sectionTitle,
      detailLines: detailLines,
      soldItems: detailLines.isEmpty ? soldItems : const [],
    );
    if (!mounted) return;
    await ReceiptPreviewDialog.show(
      context,
      rendered: rendered,
      title: sectionTitle ??
          '${state.strings.dailySalesReport} (${_dateFmt.format(_selectedDate)})',
    );
  }

  Future<void> _openSaleReceiptPreview(Sale sale) async {
    final state = context.read<AppState>();
    final s = state.strings;
    final customerCopy = await ReceiptRenderer.renderSaleReceipt(
      sale: sale,
      settings: state.settings,
      strings: s,
      isShopCopy: false,
    );
    if (!mounted) return;
    await ReceiptPreviewDialog.show(
      context,
      rendered: customerCopy,
      title: sale.isCheque ? '${sale.invoiceNo} — ${s.customerCopy}' : sale.invoiceNo,
    );
    if (sale.isCheque && mounted) {
      final shopCopy = await ReceiptRenderer.renderSaleReceipt(
        sale: sale,
        settings: state.settings,
        strings: s,
        isShopCopy: true,
      );
      if (!mounted) return;
      await ReceiptPreviewDialog.show(
        context,
        rendered: shopCopy,
        title: '${sale.invoiceNo} — ${s.shopCopy}',
      );
    }
  }

  Future<void> _openDailyMetricHistory(_DailyMetricKind kind) async {
    final state = context.read<AppState>();
    final s = state.strings;
    final d = _dailySummary!;

    late final String title;
    final List<Widget> items = [];
    final List<String> printLines = [];

    switch (kind) {
      case _DailyMetricKind.invoices:
      case _DailyMetricKind.totalSales:
        title = kind == _DailyMetricKind.invoices
            ? s.t('බිල්පත් ගණන', 'Total Invoices')
            : s.todaySales;
        final paidTodayCustomerIds = _dateCreditPayments
            .map((cp) => cp.customerId)
            .toSet();
        for (final sale in _dateSales) {
          printLines.add(
            '${sale.invoiceNo} ${_timeFmt.format(sale.createdAt)} ${sale.customerName} = ${s.currency} ${_money.format(sale.totalAmount)}',
          );
          for (final it in sale.items) {
            final fruit = FruitCatalogItem.resolveForLanguage(
              it.fruitName,
              state.settings.language,
            );
            final qtyStr = it.pricedByBox
                ? '${it.crates}Bx'
                : '${it.weightKg.toStringAsFixed(1)}Kg';
            printLines.add(
              '  • $fruit (${it.batchCode}): $qtyStr × ${it.unitPrice.toStringAsFixed(0)} = ${_money.format(it.lineTotal)}',
            );
          }
          final isCreditOrPartial =
              sale.paymentMode == PaymentMode.credit ||
                  sale.paymentMode == PaymentMode.partial;
          final bool paidToday = sale.remainingBalance <= 0.001 ||
              (sale.customerId != null &&
                  paidTodayCustomerIds.contains(sale.customerId));
          final Color? invoiceNameColor = isCreditOrPartial
              ? (paidToday ? Colors.blue.shade700 : Colors.red.shade700)
              : null;
          items.add(Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: invoiceNameColor?.withValues(alpha: 0.14),
                child: Icon(
                  Icons.receipt_long,
                  color: invoiceNameColor,
                ),
              ),
              title: Text(
                '${sale.invoiceNo} • ${sale.customerName}',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: invoiceNameColor,
                ),
              ),
              subtitle: Text(
                '${_timeFmt.format(sale.createdAt)} • ${sale.paymentMode.dbValue.toUpperCase()}${isCreditOrPartial ? (paidToday ? ' • ${s.t("ගෙවා ඇත", "Paid")}' : ' • ${s.t("නොගෙවූ", "Unpaid")}: ${s.currency} ${_money.format(sale.remainingBalance)}') : ''}${sale.discount > 0 ? ' • ${s.discount}: -${_money.format(sale.discount)}' : ''}',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${s.currency} ${_money.format(sale.totalAmount)}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.print_outlined, size: 18),
                ],
              ),
              onTap: () => _openSaleReceiptPreview(sale),
            ),
          ));
        }
        printLines.add(
          '${s.total}: ${s.currency} ${_money.format(d.totalSales)} (${d.invoiceCount})',
        );
        break;

      case _DailyMetricKind.cashSales:
        title = s.cashSales;
        final cashList = _dateSales
            .where((sale) =>
                sale.paymentMode == PaymentMode.cash ||
                (sale.paymentMode == PaymentMode.partial &&
                    sale.paidAmount > 0))
            .toList();
        for (final sale in cashList) {
          printLines.add(
            '${sale.invoiceNo} ${_timeFmt.format(sale.createdAt)} ${sale.customerName}: ${s.currency} ${_money.format(sale.paidAmount)}',
          );
          items.add(Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.payments_outlined)),
              title: Text(
                '${sale.invoiceNo} • ${sale.customerName}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                '${_timeFmt.format(sale.createdAt)} • ${sale.paymentMode.dbValue.toUpperCase()}',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${s.currency} ${_money.format(sale.paidAmount)}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.green.shade700,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.print_outlined, size: 18),
                ],
              ),
              onTap: () => _openSaleReceiptPreview(sale),
            ),
          ));
        }
        printLines.add(
          '${s.total}: ${s.currency} ${_money.format(d.cashSales + d.partialCashCollected)}',
        );
        break;

      case _DailyMetricKind.bankSales:
        title = s.bankSales;
        final bankList = _dateSales
            .where((sale) => sale.paymentMode == PaymentMode.bank)
            .toList();
        for (final sale in bankList) {
          printLines.add(
            '${sale.invoiceNo} ${_timeFmt.format(sale.createdAt)} ${sale.customerName}: ${s.currency} ${_money.format(sale.paidAmount)}',
          );
          items.add(Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading:
                  const CircleAvatar(child: Icon(Icons.account_balance_outlined)),
              title: Text(
                '${sale.invoiceNo} • ${sale.customerName}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                '${_timeFmt.format(sale.createdAt)} • BANK',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${s.currency} ${_money.format(sale.paidAmount)}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.blue.shade700,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.print_outlined, size: 18),
                ],
              ),
              onTap: () => _openSaleReceiptPreview(sale),
            ),
          ));
        }
        printLines.add(
          '${s.total}: ${s.currency} ${_money.format(d.bankSales)}',
        );
        break;

      case _DailyMetricKind.creditGiven:
        title = s.creditSales;
        final cashCreditList = _dateSales
            .where((sale) => !sale.isCheque && sale.balanceAmount > 0.001)
            .toList();
        final chequeCreditList = _dateSales
            .where((sale) => sale.isCheque && sale.balanceAmount > 0.001)
            .toList();
        final cashCreditTotal = cashCreditList.fold<double>(
            0.0, (sum, sl) => sum + sl.balanceAmount);
        final chequeCreditTotal = chequeCreditList.fold<double>(
            0.0, (sum, sl) => sum + sl.balanceAmount);

        items.add(Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            '${s.t("මුදල් ණය (Cash Credit)", "Cash Credit")} (${cashCreditList.length}) — ${s.currency} ${_money.format(cashCreditTotal)}',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: Colors.orange.shade800,
            ),
          ),
        ));
        printLines.add(
          '--- ${s.t("මුදල් ණය", "Cash Credit")} (${cashCreditList.length}): ${s.currency} ${_money.format(cashCreditTotal)} ---',
        );
        if (cashCreditList.isEmpty) {
          items.add(Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(s.noData, style: Theme.of(context).textTheme.bodySmall),
          ));
        } else {
          for (final sale in cashCreditList) {
            printLines.add(
              '${sale.invoiceNo} ${sale.customerName}: ${s.currency} ${_money.format(sale.balanceAmount)}',
            );
            items.add(Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.credit_score)),
                title: Text(
                  '${sale.invoiceNo} • ${sale.customerName}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  '${_timeFmt.format(sale.createdAt)} • ${s.t("මුදල් ණය", "Cash Credit")} • ${s.t("ඉතිරි", "Open")}: ${s.currency} ${_money.format(sale.remainingBalance)}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${s.currency} ${_money.format(sale.balanceAmount)}',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.orange.shade800,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.print_outlined, size: 18),
                  ],
                ),
                onTap: () => _openSaleReceiptPreview(sale),
              ),
            ));
          }
        }

        items.add(Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 6),
          child: Text(
            '${s.t("චෙක්පත් ණය (Cheque Credit)", "Cheque Credit")} (${chequeCreditList.length}) — ${s.currency} ${_money.format(chequeCreditTotal)}',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: Colors.deepPurple.shade700,
            ),
          ),
        ));
        printLines.add(
          '--- ${s.t("චෙක්පත් ණය", "Cheque Credit")} (${chequeCreditList.length}): ${s.currency} ${_money.format(chequeCreditTotal)} ---',
        );
        if (chequeCreditList.isEmpty) {
          items.add(Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(s.noData, style: Theme.of(context).textTheme.bodySmall),
          ));
        } else {
          for (final sale in chequeCreditList) {
            final chqTag =
                sale.chequeNo.isNotEmpty ? ' [${sale.chequeNo}]' : ' [CHEQUE]';
            printLines.add(
              '${sale.invoiceNo} ${sale.customerName}$chqTag: ${s.currency} ${_money.format(sale.balanceAmount)}',
            );
            items.add(Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.deepPurple.withValues(alpha: 0.14),
                  child: Icon(Icons.fact_check_outlined,
                      color: Colors.deepPurple.shade700),
                ),
                title: Text(
                  '${sale.invoiceNo} • ${sale.customerName}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  '${_timeFmt.format(sale.createdAt)} • ${s.t("චෙක්පත්", "Cheque")}${sale.chequeNo.isNotEmpty ? ' (${sale.chequeNo})' : ''} • ${s.t("ඉතිරි", "Open")}: ${s.currency} ${_money.format(sale.remainingBalance)}',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${s.currency} ${_money.format(sale.balanceAmount)}',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.deepPurple.shade700,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.print_outlined, size: 18),
                  ],
                ),
                onTap: () => _openSaleReceiptPreview(sale),
              ),
            ));
          }
        }
        printLines.add(
          '${s.total}: ${s.currency} ${_money.format(d.creditGiven)}',
        );
        break;

      case _DailyMetricKind.cashCredit:
        title = s.t('මුදල් ණය ඉතිහාසය (Cash Credit)', 'Cash Credit History');
        final cashCreditOnly = _dateSales
            .where((sale) => !sale.isCheque && sale.balanceAmount > 0.001)
            .toList();
        double cashCreditSum = 0.0;
        for (final sale in cashCreditOnly) {
          cashCreditSum += sale.balanceAmount;
          printLines.add(
            '${sale.invoiceNo} ${_timeFmt.format(sale.createdAt)} ${sale.customerName}: ${s.currency} ${_money.format(sale.balanceAmount)}',
          );
          items.add(Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.credit_score)),
              title: Text(
                '${sale.invoiceNo} • ${sale.customerName}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                '${_timeFmt.format(sale.createdAt)} • ${s.t("ඉතිරි", "Open")}: ${s.currency} ${_money.format(sale.remainingBalance)}',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${s.currency} ${_money.format(sale.balanceAmount)}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.orange.shade800,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.print_outlined, size: 18),
                ],
              ),
              onTap: () => _openSaleReceiptPreview(sale),
            ),
          ));
        }
        printLines.add(
          '${s.total}: ${s.currency} ${_money.format(cashCreditSum)}',
        );
        break;

      case _DailyMetricKind.chequeCredit:
        title = s.t('චෙක්පත් ණය ඉතිහාසය (Cheque Credit)', 'Cheque Credit History');
        final chequeCreditOnly = _dateSales
            .where((sale) => sale.isCheque && sale.balanceAmount > 0.001)
            .toList();
        double chequeCreditSum = 0.0;
        for (final sale in chequeCreditOnly) {
          chequeCreditSum += sale.balanceAmount;
          final chqInfo =
              sale.chequeNo.isNotEmpty ? ' (${sale.chequeNo})' : '';
          printLines.add(
            '${sale.invoiceNo} ${_timeFmt.format(sale.createdAt)} ${sale.customerName}$chqInfo: ${s.currency} ${_money.format(sale.balanceAmount)}',
          );
          items.add(Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: Colors.deepPurple.withValues(alpha: 0.14),
                child: Icon(Icons.fact_check_outlined,
                    color: Colors.deepPurple.shade700),
              ),
              title: Text(
                '${sale.invoiceNo} • ${sale.customerName}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                '${_timeFmt.format(sale.createdAt)} • ${s.t("චෙක්පත්", "Cheque")}$chqInfo • ${s.t("ඉතිරි", "Open")}: ${s.currency} ${_money.format(sale.remainingBalance)}',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${s.currency} ${_money.format(sale.balanceAmount)}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.deepPurple.shade700,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.print_outlined, size: 18),
                ],
              ),
              onTap: () => _openSaleReceiptPreview(sale),
            ),
          ));
        }
        printLines.add(
          '${s.total}: ${s.currency} ${_money.format(chequeCreditSum)}',
        );
        break;

      case _DailyMetricKind.creditCollected:
        title = s.creditCollected;
        for (final cp in _dateCreditPayments) {
          printLines.add(
            '${cp.receiptNo} ${_timeFmt.format(cp.paidAt)} ${cp.customerName}: ${s.currency} ${_money.format(cp.amount)}',
          );
          items.add(Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: const CircleAvatar(
                child: Icon(Icons.account_balance_wallet_outlined),
              ),
              title: Text(
                '${cp.receiptNo} • ${cp.customerName}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                '${_timeFmt.format(cp.paidAt)}${cp.notes.isNotEmpty ? ' • ${cp.notes}' : ''}',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${s.currency} ${_money.format(cp.amount)}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.indigo.shade700,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.print_outlined, size: 18),
                ],
              ),
              onTap: () async {
                final rendered =
                    await ReceiptRenderer.renderCreditPaymentReceipt(
                  payment: cp,
                  settings: state.settings,
                  strings: s,
                );
                if (!mounted) return;
                await ReceiptPreviewDialog.show(
                  context,
                  rendered: rendered,
                  title: cp.receiptNo,
                );
              },
            ),
          ));
        }
        printLines.add(
          '${s.total}: ${s.currency} ${_money.format(d.creditPaymentsCollected)}',
        );
        break;

      case _DailyMetricKind.returns:
        title = s.todayReturns;
        for (final r in _dateReturns) {
          final fruit = FruitCatalogItem.resolveForLanguage(
            r.fruitName,
            state.settings.language,
          );
          printLines.add(
            '${r.returnNo} (${r.invoiceNo}) $fruit: ${s.currency} ${_money.format(r.returnAmount)}',
          );
          items.add(Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: const CircleAvatar(
                child: Icon(Icons.assignment_return_outlined),
              ),
              title: Text(
                '${r.returnNo} • $fruit',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                '${r.invoiceNo} • ${r.customerName} • ${_timeFmt.format(r.createdAt)}',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${s.currency} ${_money.format(r.returnAmount)}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.red.shade700,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.print_outlined, size: 18),
                ],
              ),
              onTap: () async {
                final rendered = await ReceiptRenderer.renderReturnReceipt(
                  saleReturn: r,
                  settings: state.settings,
                  strings: s,
                );
                if (!mounted) return;
                await ReceiptPreviewDialog.show(
                  context,
                  rendered: rendered,
                  title: r.returnNo,
                );
              },
            ),
          ));
        }
        printLines.add(
          '${s.total}: ${s.currency} ${_money.format(d.totalReturns)}',
        );
        break;

      case _DailyMetricKind.laborPayments:
        title = s.laborPaymentsToday;
        for (final lp in _dateLaborPayments) {
          final methodTag = lp.isBank ? '[BANK]' : '[CASH]';
          printLines.add(
            '${lp.voucherNo} $methodTag ${_timeFmt.format(lp.paidAt)} ${lp.workerName}: ${s.currency} ${_money.format(lp.amount)}',
          );
          items.add(Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: const CircleAvatar(
                child: Icon(Icons.engineering_outlined),
              ),
              title: Text(
                '${lp.voucherNo} $methodTag • ${lp.workerName}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                '${_timeFmt.format(lp.paidAt)}${lp.notes.isNotEmpty ? ' • ${lp.notes}' : ''}',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${s.currency} ${_money.format(lp.amount)}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.print_outlined, size: 18),
                ],
              ),
              onTap: () async {
                final rendered =
                    await ReceiptRenderer.renderLaborPaymentReceipt(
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
          ));
        }
        printLines.add(
          '${s.total}: ${s.currency} ${_money.format(d.laborPaymentsTotal)}',
        );
        break;

      case _DailyMetricKind.cashInHand:
        title = s.cashInHand;
        final breakdown = [
          (s.cashSales, '+ ${s.currency} ${_money.format(d.cashSales)}'),
          (
            s.payPartial,
            '+ ${s.currency} ${_money.format(d.partialCashCollected)}'
          ),
          (
            s.creditCollected,
            '+ ${s.currency} ${_money.format(d.creditPaymentsCollected)}'
          ),
          (s.refundCash, '- ${s.currency} ${_money.format(d.cashRefunds)}'),
          (
            s.laborPaymentsToday,
            '- ${s.currency} ${_money.format(d.laborPaymentsTotal)}'
          ),
          (s.cashInHand, '${s.currency} ${_money.format(d.totalCashInHand)}'),
        ];
        for (final row in breakdown) {
          printLines.add('${row.$1}: ${row.$2}');
          items.add(Card(
            margin: const EdgeInsets.only(bottom: 6),
            child: ListTile(
              dense: true,
              title: Text(row.$1),
              trailing: Text(
                row.$2,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ));
        }
        break;
    }

    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        maxChildSize: 0.92,
        builder: (ctx, scrollCtrl) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$title — ${s.briefHistory}',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          _dateFmt.format(_selectedDate),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _printDailyReport(
                        sectionTitle: title,
                        detailLines: printLines,
                      );
                    },
                    icon: const Icon(Icons.print_outlined, size: 18),
                    label: Text(s.printReport),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: items.isEmpty
                  ? Center(child: Text(s.noData))
                  : ListView(
                      controller: scrollCtrl,
                      padding: const EdgeInsets.all(12),
                      children: items,
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openVendorBriefHistory(VendorUnsettledSummary sum) async {
    final state = context.read<AppState>();
    final s = state.strings;
    final db = DatabaseService.instance;
    final vendorId = sum.vendor.id!;

    final batches = await db.getBatchesForVendor(vendorId);
    final unsettledItems = await db.getUnsettledSaleItemsForVendor(vendorId);
    final settlements = await db.getVendorSettlements(vendorId: vendorId);

    if (!mounted) return;
    final stockText = [
      if (sum.remainingStockKg > 0.001)
        '${sum.remainingStockKg.toStringAsFixed(1)} Kg',
      if (sum.remainingStockBoxes > 0)
        '${sum.remainingStockBoxes} ${s.unitBoxes}',
    ].join(' + ');

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        maxChildSize: 0.94,
        builder: (ctx, scrollCtrl) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          sum.vendor.displayNameWithArea,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        if (sum.vendor.phone.trim().isNotEmpty)
                          Text(
                            sum.vendor.phone,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _printDailyReport(
                        sectionTitle:
                            '${s.vendorStatementReport}: ${sum.vendor.name}',
                        detailLines: [
                          '${s.t("ඉතිරි තොග", "Remaining Stock")}: ${stockText.isEmpty ? "0" : stockText}',
                          '${s.grossSales}: ${s.currency} ${_money.format(sum.unsettledGrossSales)}',
                          '${s.commission10}: ${s.currency} ${_money.format(sum.unsettledCommission)}',
                          '${s.vendorPayable90}: ${s.currency} ${_money.format(sum.unsettledPayable)}',
                          if (settlements.isNotEmpty)
                            '${s.settlementHistory}: ${settlements.length}',
                        ],
                      );
                    },
                    icon: const Icon(Icons.print_outlined, size: 18),
                    label: Text(s.printReport),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                controller: scrollCtrl,
                padding: const EdgeInsets.all(14),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          _kv(
                            s.t('ඉතිරි තොග', 'Remaining Stock'),
                            stockText.isEmpty ? '0' : stockText,
                          ),
                          _kv(
                            s.grossSales,
                            '${s.currency} ${_money.format(sum.unsettledGrossSales)}',
                          ),
                          _kv(
                            s.commission10,
                            '${s.currency} ${_money.format(sum.unsettledCommission)}',
                          ),
                          _kv(
                            s.vendorPayable90,
                            '${s.currency} ${_money.format(sum.unsettledPayable)}',
                            bold: true,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '${s.rcSoldItems} (${s.unsettled}: ${unsettledItems.length})',
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  if (unsettledItems.isEmpty)
                    Text(s.noData, style: Theme.of(context).textTheme.bodySmall)
                  else
                    ...unsettledItems.take(10).map((it) {
                      final fruit = FruitCatalogItem.resolveForLanguage(
                        it.fruitName,
                        state.settings.language,
                      );
                      final qty = it.pricedByBox
                          ? '${it.crates} ${s.unitBoxes}'
                          : '${it.weightKg.toStringAsFixed(1)} Kg';
                      return Card(
                        margin: const EdgeInsets.only(bottom: 6),
                        child: ListTile(
                          dense: true,
                          title: Text('$fruit (${it.batchCode})'),
                          subtitle: Text('$qty × ${s.currency} ${it.unitPrice.toStringAsFixed(0)}'),
                          trailing: Text(
                            '${s.currency} ${_money.format(it.lineTotal)}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      );
                    }),
                  const SizedBox(height: 12),
                  Text(
                    '${s.vendorBatches} (${batches.length})',
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  if (batches.isEmpty)
                    Text(s.noData, style: Theme.of(context).textTheme.bodySmall)
                  else
                    ...batches.take(8).map((b) {
                      final qty = b.isBoxes
                          ? '${b.remainingCrates}/${b.initialCrates} ${s.unitBoxes}'
                          : '${b.remainingWeightKg.toStringAsFixed(1)}/${b.initialWeightKg.toStringAsFixed(1)} Kg';
                      return Card(
                        margin: const EdgeInsets.only(bottom: 6),
                        child: ListTile(
                          dense: true,
                          title: Text('${b.fruitName} • ${b.batchCode}'),
                          subtitle: Text(
                            '${_dateTimeFmt.format(b.receivedAt)} • ${b.isPurchased ? s.purchasedStock : s.vendorStock}',
                          ),
                          trailing: Text(qty),
                        ),
                      );
                    }),
                  const SizedBox(height: 12),
                  Text(
                    '${s.settlementHistory} (${settlements.length})',
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  if (settlements.isEmpty)
                    Text(s.noData, style: Theme.of(context).textTheme.bodySmall)
                  else
                    ...settlements.take(8).map((st) => Card(
                          margin: const EdgeInsets.only(bottom: 6),
                          child: ListTile(
                            dense: true,
                            title: Text(st.settlementNo),
                            subtitle: Text(_dateTimeFmt.format(st.settledAt)),
                            trailing: Text(
                              '${s.currency} ${_money.format(st.netPayable)}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Colors.green.shade700,
                              ),
                            ),
                          ),
                        )),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final s = state.strings;

    if (state.isFreeTier) {
      return Scaffold(
        appBar: AppBar(
          title: Text(s.reportsTitle),
        ),
        body: FullAccessLockedView(
          featureTitle: s.reportsTitle,
          icon: Icons.analytics_outlined,
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(s.reportsTitle),
        actions: [
          TextButton.icon(
            onPressed: _pickDate,
            icon: const Icon(Icons.calendar_today, size: 18),
            label: Text(_dateFmt.format(_selectedDate)),
          ),
          IconButton(
            tooltip: s.printReport,
            icon: const Icon(Icons.print_outlined),
            onPressed: _dailySummary == null ? null : () => _printDailyReport(),
          ),
          IconButton(
            tooltip: s.sharePdf,
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: _dailySummary == null
                ? null
                : () => PdfReportService.shareDailySummaryPdf(
                      summary: _dailySummary!,
                      commissionRows: _commissionRows,
                      settings: state.settings,
                    ),
          ),
        ],
        bottom: TabBar(
          controller: _tabCtrl,
          isScrollable: true,
          tabs: [
            Tab(text: s.dailySalesReport),
            Tab(text: s.dailyCommissionReport),
            Tab(text: s.vendorStatementReport),
            Tab(text: s.customerOutstandingReport),
            Tab(text: s.purchasedHistoryReport),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabCtrl,
              children: [
                // 1. Daily Sales Report (Clickable brief history + Print Report)
                _buildDailySalesTab(context),
                // 2. Daily Commission Report
                _buildCommissionTab(context),
                // 3. Vendor Statement (Simplified list, tap vendor for brief history)
                _buildVendorStatementTab(context, state),
                // 4. Customer Outstanding
                _buildCustomerOutstandingTab(context, state),
                // 5. Purchased Stock History
                _buildPurchasedHistoryTab(context, state),
              ],
            ),
    );
  }

  Widget _buildDailySalesTab(BuildContext context) {
    final s = context.read<AppState>().strings;
    final d = _dailySummary!;
    return RefreshIndicator(
      onRefresh: _loadDateData,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          _MetricTile(
            title: s.t('බිල්පත් ගණන', 'Total Invoices'),
            value: '${d.invoiceCount}',
            icon: Icons.receipt_long,
            color: Colors.blueGrey,
            onTap: () => _openDailyMetricHistory(_DailyMetricKind.invoices),
          ),
          _MetricTile(
            title: s.todaySales,
            value: '${s.currency} ${_money.format(d.totalSales)}',
            icon: Icons.point_of_sale,
            color: Colors.teal,
            onTap: () => _openDailyMetricHistory(_DailyMetricKind.totalSales),
          ),
          _MetricTile(
            title: s.cashSales,
            value:
                '${s.currency} ${_money.format(d.cashSales + d.partialCashCollected)}',
            icon: Icons.payments_outlined,
            color: Colors.green,
            onTap: () => _openDailyMetricHistory(_DailyMetricKind.cashSales),
          ),
          _MetricTile(
            title: s.bankSales,
            value: '${s.currency} ${_money.format(d.bankSales)}',
            icon: Icons.account_balance_outlined,
            color: Colors.blue,
            onTap: () => _openDailyMetricHistory(_DailyMetricKind.bankSales),
          ),
          _MetricTile(
            title: s.creditSales,
            value: '${s.currency} ${_money.format(d.creditGiven)}',
            icon: Icons.credit_score,
            color: Colors.orange,
            onTap: () => _openDailyMetricHistory(_DailyMetricKind.creditGiven),
          ),
          _MetricTile(
            title: '↳ ${s.t("මුදල් ණය (Cash Credit)", "Cash Credit")}',
            value:
                '${s.currency} ${_money.format(_dateSales.where((sl) => !sl.isCheque && sl.balanceAmount > 0.001).fold<double>(0.0, (sum, sl) => sum + sl.balanceAmount))}',
            icon: Icons.payments_outlined,
            color: Colors.deepOrange,
            onTap: () => _openDailyMetricHistory(_DailyMetricKind.cashCredit),
          ),
          _MetricTile(
            title: '↳ ${s.t("චෙක්පත් ණය (Cheque Credit)", "Cheque Credit")}',
            value:
                '${s.currency} ${_money.format(_dateSales.where((sl) => sl.isCheque && sl.balanceAmount > 0.001).fold<double>(0.0, (sum, sl) => sum + sl.balanceAmount))}',
            icon: Icons.fact_check_outlined,
            color: Colors.deepPurple,
            onTap: () => _openDailyMetricHistory(_DailyMetricKind.chequeCredit),
          ),
          _MetricTile(
            title: s.creditCollected,
            value:
                '${s.currency} ${_money.format(d.creditPaymentsCollected)}',
            icon: Icons.account_balance_wallet_outlined,
            color: Colors.indigo,
            onTap: () =>
                _openDailyMetricHistory(_DailyMetricKind.creditCollected),
          ),
          _MetricTile(
            title: s.todayReturns,
            value: '${s.currency} ${_money.format(d.totalReturns)}',
            icon: Icons.assignment_return_outlined,
            color: Colors.red.shade700,
            onTap: () => _openDailyMetricHistory(_DailyMetricKind.returns),
          ),
          _MetricTile(
            title: s.laborPaymentsToday,
            value: '${s.currency} ${_money.format(d.laborPaymentsTotal)}',
            icon: Icons.engineering_outlined,
            color: Colors.deepOrange,
            onTap: () =>
                _openDailyMetricHistory(_DailyMetricKind.laborPayments),
          ),
          _MetricTile(
            title: s.cashInHand,
            value: '${s.currency} ${_money.format(d.totalCashInHand)}',
            icon: Icons.savings_outlined,
            color: Colors.green.shade800,
            highlight: true,
            onTap: () => _openDailyMetricHistory(_DailyMetricKind.cashInHand),
          ),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: () => _printDailyReport(),
            icon: const Icon(Icons.print_outlined),
            label: Text(s.printReport),
          ),
        ],
      ),
    );
  }

  Widget _buildCommissionTab(BuildContext context) {
    final s = context.read<AppState>().strings;
    final d = _dailySummary!;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(
          color: Theme.of(context).colorScheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Text(
                  s.dailyCommissionReport,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  '${s.currency} ${_money.format(d.totalCommission)}',
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (_commissionRows.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Center(child: Text(s.noData)),
          )
        else
          ..._commissionRows.map((row) {
            final kg = (row['total_kg'] as num?)?.toDouble() ?? 0.0;
            final gross = (row['gross_sales'] as num?)?.toDouble() ?? 0.0;
            final comm = (row['commission_amount'] as num?)?.toDouble() ?? 0.0;
            final vendorAmt = (row['vendor_amount'] as num?)?.toDouble() ?? 0.0;
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(
                  '${row['fruit_name']} (${row['batch_code']})',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  '${row['vendor_name']} • ${kg.toStringAsFixed(1)} Kg\n${s.grossSales}: ${s.currency} ${_money.format(gross)} | ${s.vendorPayable90}: ${s.currency} ${_money.format(vendorAmt)}',
                ),
                isThreeLine: true,
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${s.currency} ${_money.format(comm)}',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.green.shade800,
                      ),
                    ),
                    Text(s.commission10, style: const TextStyle(fontSize: 11)),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  /// Simplified Vendor Statement: clean compact list; tap any Vendor for Brief History!
  Widget _buildVendorStatementTab(BuildContext context, AppState state) {
    final s = state.strings;
    if (state.vendorSummaries.isEmpty) {
      return Center(child: Text(s.noData));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(14),
      itemCount: state.vendorSummaries.length,
      itemBuilder: (ctx, i) {
        final v = state.vendorSummaries[i];
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
              child: const Icon(Icons.local_shipping_outlined),
            ),
            title: Text(
              v.vendor.displayNameWithArea,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              '${s.netPayable}: ${s.currency} ${_money.format(v.unsettledPayable)}',
              style: TextStyle(
                color: v.unsettledPayable > 0
                    ? Colors.green.shade700
                    : Colors.grey,
                fontWeight: FontWeight.w600,
              ),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _openVendorBriefHistory(v),
          ),
        );
      },
    );
  }

  Widget _buildCustomerOutstandingTab(BuildContext context, AppState state) {
    final s = state.strings;
    final debtors = state.customers
        .where((c) => c.outstandingBalance > 0.01)
        .toList()
      ..sort((a, b) => b.outstandingBalance.compareTo(a.outstandingBalance));

    if (debtors.isEmpty) {
      return Center(child: Text(s.noData));
    }

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(
          color: Colors.orange.withValues(alpha: 0.14),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  s.totalOutstanding,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Text(
                  '${s.currency} ${_money.format(state.totalCustomerOutstanding)}',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                    color: Colors.red.shade700,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        ...debtors.map((c) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(
                  c.displayLabel,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  '${c.phone} | ${s.creditLimit}: ${s.currency} ${_money.format(c.creditLimit)}',
                ),
                trailing: Text(
                  '${s.currency} ${_money.format(c.outstandingBalance)}',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: c.isOverLimit
                        ? Colors.red.shade700
                        : Colors.orange.shade800,
                  ),
                ),
              ),
            )),
      ],
    );
  }

  /// Purchased Stock History tab (All Dates or Selected Date + Print Report)
  Widget _buildPurchasedHistoryTab(BuildContext context, AppState state) {
    final s = state.strings;
    final allPurchased = state.purchasedBatches;
    final filtered = _purchasedFilterByDate
        ? allPurchased.where((b) {
            return b.receivedAt.year == _selectedDate.year &&
                b.receivedAt.month == _selectedDate.month &&
                b.receivedAt.day == _selectedDate.day;
          }).toList()
        : allPurchased;

    final totalCost = filtered.fold<double>(
      0.0,
      (sum, b) => sum + b.purchaseTotalCost,
    );

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Row(
          children: [
            ChoiceChip(
              label: Text(s.allDates),
              selected: !_purchasedFilterByDate,
              onSelected: (_) => setState(() => _purchasedFilterByDate = false),
            ),
            const SizedBox(width: 8),
            ChoiceChip(
              label: Text(
                '${s.selectedDateOnly} (${_dateFmt.format(_selectedDate)})',
              ),
              selected: _purchasedFilterByDate,
              onSelected: (_) => setState(() => _purchasedFilterByDate = true),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Card(
          color: Colors.indigo.withValues(alpha: 0.12),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.purchasedHistoryReport,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text('${filtered.length} ${s.vendorBatches}'),
                  ],
                ),
                Text(
                  '${s.currency} ${_money.format(totalCost)}',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                    color: Colors.indigo.shade700,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (filtered.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Center(child: Text(s.noData)),
          )
        else ...[
          ...filtered.map((b) {
            final fruitLabel = FruitCatalogItem.resolveForLanguage(
              b.fruitName,
              state.settings.language,
            );
            final qtyText = b.isBoxes
                ? '${b.initialCrates} ${s.unitBoxes} (${s.t("ඉතිරි", "Rem")}: ${b.remainingCrates})'
                : '${b.initialWeightKg.toStringAsFixed(1)} Kg (${s.t("ඉතිරි", "Rem")}: ${b.remainingWeightKg.toStringAsFixed(1)} Kg)';
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.indigo.withValues(alpha: 0.15),
                  child: Icon(Icons.shopping_bag_outlined,
                      color: Colors.indigo.shade700),
                ),
                title: Text(
                  '$fruitLabel • ${b.batchCode}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  '${b.sourceDisplayName} • ${_dateTimeFmt.format(b.receivedAt)}\n$qtyText • @ ${s.currency} ${_money.format(b.purchaseUnitCost)}',
                ),
                isThreeLine: true,
                trailing: Text(
                  '${s.currency} ${_money.format(b.purchaseTotalCost)}',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.indigo.shade700,
                  ),
                ),
              ),
            );
          }),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: () {
              final lines = filtered
                  .map((b) =>
                      '${b.batchCode} ${FruitCatalogItem.resolveForLanguage(b.fruitName, state.settings.language)} (${b.sourceDisplayName}) = ${s.currency} ${_money.format(b.purchaseTotalCost)}')
                  .toList()
                ..add('${s.total}: ${s.currency} ${_money.format(totalCost)}');
              _printDailyReport(
                sectionTitle: s.purchasedHistoryReport,
                detailLines: lines,
              );
            },
            icon: const Icon(Icons.print_outlined),
            label: Text(s.printReport),
          ),
        ],
      ],
    );
  }

  Widget _kv(String label, String val, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(
            val,
            style: TextStyle(
              fontWeight: bold ? FontWeight.bold : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;
  final bool highlight;
  final VoidCallback? onTap;

  const _MetricTile({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
    this.highlight = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: highlight ? color.withValues(alpha: 0.1) : null,
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.15),
          child: Icon(icon, color: color),
        ),
        title: Text(title),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: color,
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right, size: 18),
            ],
          ],
        ),
      ),
    );
  }
}
