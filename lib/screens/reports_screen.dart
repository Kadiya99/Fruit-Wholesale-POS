import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../providers/app_state.dart';
import '../services/database_service.dart';
import '../services/pdf_report_service.dart';
import '../widgets/license_gate.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  DateTime _selectedDate = DateTime.now();
  static final _money = NumberFormat('#,##0.00');
  static final _dateFmt = DateFormat('yyyy-MM-dd');

  DailyReportSummary? _dailySummary;
  List<Map<String, dynamic>> _commissionRows = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 4, vsync: this);
    _loadDateData();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadDateData() async {
    setState(() => _loading = true);
    final summary = await DatabaseService.instance.getDailySummary(_selectedDate);
    final rows =
        await DatabaseService.instance.getCommissionBreakdownForDate(_selectedDate);
    if (!mounted) return;
    setState(() {
      _dailySummary = summary;
      _commissionRows = rows;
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
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabCtrl,
              children: [
                // 1. Daily Sales Report
                _buildDailySalesTab(context),
                // 2. Daily Commission Report
                _buildCommissionTab(context),
                // 3. Vendor Statement
                _buildVendorStatementTab(context, state),
                // 4. Customer Outstanding
                _buildCustomerOutstandingTab(context, state),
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
          ),
          _MetricTile(
            title: s.todaySales,
            value: '${s.currency} ${_money.format(d.totalSales)}',
            icon: Icons.point_of_sale,
            color: Colors.teal,
          ),
          _MetricTile(
            title: s.cashSales,
            value: '${s.currency} ${_money.format(d.cashSales + d.partialCashCollected)}',
            icon: Icons.payments_outlined,
            color: Colors.green,
          ),
          _MetricTile(
            title: s.creditSales,
            value: '${s.currency} ${_money.format(d.creditGiven)}',
            icon: Icons.credit_score,
            color: Colors.orange,
          ),
          _MetricTile(
            title: s.creditCollected,
            value: '${s.currency} ${_money.format(d.creditPaymentsCollected)}',
            icon: Icons.account_balance_wallet_outlined,
            color: Colors.indigo,
          ),
          _MetricTile(
            title: s.todayReturns,
            value: '${s.currency} ${_money.format(d.totalReturns)}',
            icon: Icons.assignment_return_outlined,
            color: Colors.red.shade700,
          ),
          _MetricTile(
            title: s.laborPaymentsToday,
            value: '${s.currency} ${_money.format(d.laborPaymentsTotal)}',
            icon: Icons.engineering_outlined,
            color: Colors.deepOrange,
          ),
          _MetricTile(
            title: s.cashInHand,
            value: '${s.currency} ${_money.format(d.totalCashInHand)}',
            icon: Icons.savings_outlined,
            color: Colors.green.shade800,
            highlight: true,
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
          margin: const EdgeInsets.only(bottom: 10),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  v.vendor.displayNameWithArea,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                const Divider(),
                _kv(
                  s.t('ඉතිරි තොග', 'Remaining Stock'),
                  [
                    if (v.remainingStockKg > 0.001)
                      '${v.remainingStockKg.toStringAsFixed(1)} Kg',
                    if (v.remainingStockBoxes > 0)
                      '${v.remainingStockBoxes} ${s.unitBoxes}',
                  ].isEmpty
                      ? '0'
                      : [
                          if (v.remainingStockKg > 0.001)
                            '${v.remainingStockKg.toStringAsFixed(1)} Kg',
                          if (v.remainingStockBoxes > 0)
                            '${v.remainingStockBoxes} ${s.unitBoxes}',
                        ].join(' + '),
                ),
                _kv(s.grossSales,
                    '${s.currency} ${_money.format(v.unsettledGrossSales)}'),
                _kv(s.commission10,
                    '${s.currency} ${_money.format(v.unsettledCommission)}'),
                _kv(
                  s.vendorPayable90,
                  '${s.currency} ${_money.format(v.unsettledPayable)}',
                  bold: true,
                ),
              ],
            ),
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

  const _MetricTile({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: highlight ? color.withValues(alpha: 0.1) : null,
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.15),
          child: Icon(icon, color: color),
        ),
        title: Text(title),
        trailing: Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 16,
            color: color,
          ),
        ),
      ),
    );
  }
}
