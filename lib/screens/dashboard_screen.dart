import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/fruit_catalog_item.dart';
import '../models/sale.dart';
import '../providers/app_state.dart';
import '../services/app_update_service.dart';
import '../services/database_service.dart';
import '../services/receipt_renderer.dart';
import '../widgets/license_gate.dart';
import '../widgets/receipt_preview_dialog.dart';
import '../widgets/shop_logo_avatar.dart';
import '../widgets/update_dialog.dart';
import 'logs_screen.dart';
import 'non_stock_bill_screen.dart';
import 'phone_signin_screen.dart';
import 'returns_screen.dart';
import 'settings_screen.dart';

class DashboardScreen extends StatefulWidget {
  final ValueChanged<int> onNavigateTab;

  const DashboardScreen({
    super.key,
    required this.onNavigateTab,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  static final _money = NumberFormat('#,##0.00');
  static final _timeFmt = DateFormat('yyyy-MM-dd HH:mm');

  String _billSortField = 'date'; // 'date' | 'name' | 'invoice'
  bool _billSortAsc = false;
  bool _todayFullBillsFilter = false;

  String _displayBillCustomer(Sale sale, AppStrings s) {
    final trimmed = sale.customerName.trim();
    final lower = trimmed.toLowerCase();
    if (sale.customerId == null ||
        trimmed.isEmpty ||
        lower == 'walk-in customer' ||
        lower == 'walk-in' ||
        trimmed == 'සාමාන්‍ය ගැනුම්කරු') {
      return s.walkInCustomer;
    }
    return trimmed;
  }

  List<Sale> _sortedRecentBills(List<Sale> raw, AppStrings s, int limit) {
    final now = DateTime.now();
    final todayOnly = _todayFullBillsFilter || limit == 0;
    final list = todayOnly
        ? raw
            .where((sl) =>
                sl.createdAt.year == now.year &&
                sl.createdAt.month == now.month &&
                sl.createdAt.day == now.day)
            .toList()
        : List<Sale>.from(raw);
    list.sort((a, b) {
      int cmp;
      switch (_billSortField) {
        case 'name':
          cmp = _displayBillCustomer(a, s)
              .toLowerCase()
              .compareTo(_displayBillCustomer(b, s).toLowerCase());
          break;
        case 'invoice':
          cmp = a.invoiceNo.toLowerCase().compareTo(b.invoiceNo.toLowerCase());
          break;
        case 'date':
        default:
          cmp = a.createdAt.compareTo(b.createdAt);
          break;
      }
      if (cmp == 0) {
        cmp = a.createdAt.compareTo(b.createdAt);
      }
      return _billSortAsc ? cmp : -cmp;
    });
    return todayOnly ? list : list.take(limit).toList();
  }

  Future<void> _showKpiHistory(String metricKey) async {
    final state = context.read<AppState>();
    final s = state.strings;
    final today = DateTime.now();
    final summary = state.todaySummary;
    final db = DatabaseService.instance;
    final timeOnly = DateFormat('HH:mm');

    String title = '';
    final lines = <String>[];

    if (metricKey == 'sales') {
      title = s.todaySales;
      final sales = await db.getSalesForDate(today);
      for (final sl in sales) {
        final cust = _displayBillCustomer(sl, s);
        lines.add(
          '${sl.invoiceNo} [${timeOnly.format(sl.createdAt)}] $cust (${sl.paymentMode.name.toUpperCase()}) = ${s.currency} ${_money.format(sl.totalAmount)}',
        );
      }
      lines.add(
        '${s.total}: ${s.currency} ${_money.format(summary?.totalSales ?? 0)} (${sales.length})',
      );
    } else if (metricKey == 'commission') {
      title = s.todayCommission;
      final rows = await db.getCommissionBreakdownForDate(today);
      for (final r in rows) {
        final fruit = FruitCatalogItem.resolveForLanguage(
          (r['fruit_name'] ?? '').toString(),
          state.settings.language,
        );
        final batch = (r['batch_code'] ?? '').toString();
        final comm = ((r['commission_total'] as num?)?.toDouble() ?? 0.0);
        lines.add('$fruit ($batch): ${s.currency} ${_money.format(comm)}');
      }
      lines.add(
        '${s.total}: ${s.currency} ${_money.format(summary?.totalCommission ?? 0)}',
      );
    } else if (metricKey == 'cash') {
      title = s.cashInHand;
      lines.add(
        '${s.cashSales}: + ${s.currency} ${_money.format((summary?.cashSales ?? 0) + (summary?.partialCashCollected ?? 0))}',
      );
      lines.add(
        '${s.creditCollected}: + ${s.currency} ${_money.format(summary?.creditPaymentsCollected ?? 0)}',
      );
      lines.add(
        '${s.todayReturns}: - ${s.currency} ${_money.format(summary?.cashRefunds ?? 0)}',
      );
      lines.add(
        '${s.laborPaymentsToday}: - ${s.currency} ${_money.format(summary?.laborPaymentsTotal ?? 0)}',
      );
      lines.add(
        '${s.cashInHand}: ${s.currency} ${_money.format(summary?.totalCashInHand ?? 0)}',
      );
    } else {
      title = s.totalOutstanding;
      final debtors = state.customers
          .where((c) => c.outstandingBalance > 0.001)
          .toList()
        ..sort((a, b) => b.outstandingBalance.compareTo(a.outstandingBalance));
      for (final c in debtors) {
        lines.add(
          '${c.displayLabel}${c.phone.isNotEmpty ? ' (${c.phone})' : ''}: ${s.currency} ${_money.format(c.outstandingBalance)}',
        );
      }
      lines.add(
        '${s.total}: ${s.currency} ${_money.format(state.totalCustomerOutstanding)} (${debtors.length})',
      );
    }

    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$title — ${s.briefHistory}'),
        content: SizedBox(
          width: double.maxFinite,
          child: lines.isEmpty
              ? Text(s.noData)
              : ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 360),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: lines.length,
                    separatorBuilder: (_, __) => const Divider(height: 10),
                    itemBuilder: (_, i) => Text(
                      lines[i],
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: i == lines.length - 1
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                  ),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(s.close),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final s = state.strings;
    final settings = state.settings;
    final today = state.todaySummary;

    return Scaffold(
      key: _scaffoldKey,
      drawer: Drawer(
        child: SafeArea(
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                color: Theme.of(context).colorScheme.primaryContainer,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ShopLogoAvatar(
                      logoPath: settings.companyLogoPath,
                      size: 56,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      settings.activeShopName(settings.language),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                    if (settings.address.trim().isNotEmpty)
                      Text(
                        settings.address,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    const SizedBox(height: 8),
                    ActionChip(
                      avatar: Icon(
                        state.isFullAccess
                            ? Icons.verified
                            : Icons.workspace_premium_outlined,
                        size: 16,
                      ),
                      label: Text(
                        state.isFullAccess
                            ? s.fullAccessMode
                            : '${s.freeTierMode} • ${s.upgradeNow}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      onPressed: () {
                        Navigator.pop(context);
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const PhoneSignInScreen(
                              openedFromSettings: true,
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  children: [
                    ListTile(
                      leading: Icon(
                        state.isFreeTier
                            ? Icons.lock_outline
                            : Icons.analytics_outlined,
                      ),
                      title: Text(s.navReports),
                      trailing: state.isFreeTier
                          ? Icon(Icons.lock,
                              size: 16, color: Colors.amber.shade800)
                          : null,
                      onTap: () {
                        Navigator.pop(context);
                        widget.onNavigateTab(4);
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.people_outline),
                      title: Text(s.navCustomers),
                      onTap: () {
                        Navigator.pop(context);
                        widget.onNavigateTab(3);
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.local_shipping_outlined),
                      title: Text(s.navVendors),
                      onTap: () {
                        Navigator.pop(context);
                        widget.onNavigateTab(2);
                      },
                    ),
                    const Divider(),
                    ListTile(
                      leading: const Icon(Icons.settings_outlined),
                      title: Text(s.navSettings),
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const SettingsScreen(),
                          ),
                        );
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.article_outlined),
                      title: Text(s.appLogsTitle),
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const LogsScreen(),
                          ),
                        );
                      },
                    ),
                    ListTile(
                      leading: Icon(
                        Icons.system_update_outlined,
                        color: AppUpdateService.latestAvailable != null
                            ? Colors.green.shade700
                            : null,
                      ),
                      title: Text(s.checkForUpdates),
                      subtitle: Text(
                        AppUpdateService.latestAvailable != null
                            ? 'v${AppUpdateService.latestAvailable!.version} available'
                            : 'v${AppUpdateService.currentVersion}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      trailing: AppUpdateService.latestAvailable != null
                          ? Chip(
                              label: const Text(
                                'NEW',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              backgroundColor:
                                  Colors.green.withValues(alpha: 0.18),
                              visualDensity: VisualDensity.compact,
                            )
                          : null,
                      onTap: () {
                        Navigator.pop(context);
                        AppUpdateDialog.checkAndShow(context);
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: 12,
        title: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => _scaffoldKey.currentState?.openDrawer(),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
            child: Row(
              children: [
                ShopLogoAvatar(logoPath: settings.companyLogoPath, size: 40),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        settings.activeShopName(settings.language),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        s.appTitle,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          IconButton(
            tooltip: !state.isFullAccess
                ? s.fullAccessRequiredTitle
                : (!settings.darkMode
                    ? s.nightMode
                    : (!settings.amoledMode ? s.amoledMode : s.dayMode)),
            icon: Icon(
              !state.isFullAccess
                  ? Icons.lock_outline
                  : (!settings.darkMode
                      ? Icons.dark_mode_outlined
                      : (settings.amoledMode
                          ? Icons.contrast
                          : Icons.light_mode_outlined)),
            ),
            onPressed: () {
              if (!state.isFullAccess) {
                showFullAccessRequiredDialog(
                  context,
                  featureName: s.themeModeTitle,
                );
                return;
              }
              state.toggleDarkMode();
            },
          ),
          if (state.isFullAccess && settings.appLockEnabled)
            IconButton(
              tooltip: s.lockNow,
              icon: const Icon(Icons.lock_outline),
              onPressed: () => state.lockApp(),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ActionChip(
              label: Text(settings.language == AppLanguage.si ? 'EN' : 'සිං'),
              avatar: const Icon(Icons.translate, size: 16),
              onPressed: () => state.toggleLanguage(),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          if (state.isFullAccess && state.settings.crossDeviceSyncEnabled) {
            try {
              await state.syncCrossDeviceNow();
            } catch (_) {}
          }
          await state.refreshAll();
        },
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            // KPI Grid
            LayoutBuilder(
              builder: (ctx, constraints) {
                final crossCount = constraints.maxWidth > 600 ? 4 : 2;
                return GridView.count(
                  crossAxisCount: crossCount,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.55,
                  children: [
                    _KpiCard(
                      label: s.todaySales,
                      value:
                          '${s.currency} ${_money.format(today?.totalSales ?? 0)}',
                      icon: Icons.point_of_sale,
                      color: Colors.teal,
                      onTap: () => _showKpiHistory('sales'),
                    ),
                    _KpiCard(
                      label: s.todayCommission,
                      value:
                          '${s.currency} ${_money.format(today?.totalCommission ?? 0)}',
                      icon: Icons.percent,
                      color: Colors.green.shade700,
                      onTap: () => _showKpiHistory('commission'),
                    ),
                    _KpiCard(
                      label: s.cashInHand,
                      value:
                          '${s.currency} ${_money.format(today?.totalCashInHand ?? 0)}',
                      icon: Icons.payments_outlined,
                      color: Colors.blue.shade700,
                      onTap: () => _showKpiHistory('cash'),
                    ),
                    _KpiCard(
                      label: s.totalOutstanding,
                      value:
                          '${s.currency} ${_money.format(state.totalCustomerOutstanding)}',
                      icon: Icons.account_balance_wallet_outlined,
                      color: Colors.orange.shade800,
                      onTap: () => _showKpiHistory('outstanding'),
                    ),
                  ],
                );
              },
            ),

            const SizedBox(height: 16),

            // Quick Actions
            Text(
              s.quickActions,
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                if (settings.quickActions.contains('new_sale'))
                  FilledButton.icon(
                    onPressed: () => widget.onNavigateTab(1),
                    icon: const Icon(Icons.add_shopping_cart),
                    label: Text(s.newSale),
                  ),
                if (settings.quickActions.contains('stock_in'))
                  FilledButton.tonalIcon(
                    onPressed: () => widget.onNavigateTab(2),
                    icon: const Icon(Icons.inventory_2_outlined),
                    label: Text('${s.stockIn} (${state.availableBatches.length})'),
                  ),
                if (settings.quickActions.contains('settle_credit'))
                  FilledButton.tonalIcon(
                    onPressed: () {
                      state.requestPosAction('settle_credit');
                      widget.onNavigateTab(1);
                    },
                    icon: const Icon(Icons.credit_card_outlined),
                    label: Text(s.settleCredit),
                  ),
                if (settings.quickActions.contains('vendor_settlement'))
                  FilledButton.tonalIcon(
                    onPressed: () {
                      if (!state.isFullAccess) {
                        showFullAccessRequiredDialog(
                          context,
                          featureName: s.vendorSettlement,
                        );
                        return;
                      }
                      widget.onNavigateTab(2);
                    },
                    icon: Icon(
                      state.isFreeTier
                          ? Icons.lock_outline
                          : Icons.handshake_outlined,
                    ),
                    label: Text(s.vendorSettlement),
                  ),
                if (settings.quickActions.contains('non_stock_bill'))
                  FilledButton.tonalIcon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => const NonStockBillScreen()),
                      );
                    },
                    icon: const Icon(Icons.receipt_outlined),
                    label: Text(s.t('තොග-රහිත බිල', 'Non-Stock Bill')),
                  ),
                if (settings.quickActions.contains('other_payments'))
                  FilledButton.tonalIcon(
                    onPressed: () {
                      if (!state.isFullAccess) {
                        showFullAccessRequiredDialog(
                          context,
                          featureName: s.laborPayment,
                        );
                        return;
                      }
                      state.requestPosAction('other_payments');
                      widget.onNavigateTab(1);
                    },
                    icon: Icon(
                      state.isFreeTier
                          ? Icons.lock_outline
                          : Icons.payments_outlined,
                    ),
                    label: Text(s.laborPayment),
                  ),
                if (settings.quickActions.contains('add_vendor'))
                  FilledButton.tonalIcon(
                    onPressed: () => widget.onNavigateTab(2),
                    icon: const Icon(Icons.person_add_alt_1),
                    label: Text(s.addVendor),
                  ),
                if (settings.quickActions.contains('add_customer'))
                  FilledButton.tonalIcon(
                    onPressed: () => widget.onNavigateTab(3),
                    icon: const Icon(Icons.group_add_outlined),
                    label: Text(s.addCustomer),
                  ),
                if (settings.quickActions.contains('return_item'))
                  FilledButton.tonalIcon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const ReturnsScreen()),
                      );
                    },
                    icon: const Icon(Icons.assignment_return_outlined),
                    label: Text(s.returnItem),
                  ),
                if (settings.quickActions.contains('reports'))
                  OutlinedButton.icon(
                    onPressed: () => widget.onNavigateTab(4),
                    icon: Icon(
                      state.isFreeTier ? Icons.lock_outline : Icons.bar_chart,
                    ),
                    label: Text(s.navReports),
                  ),
                if (settings.quickActions.contains('settings'))
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => const SettingsScreen()),
                      );
                    },
                    icon: const Icon(Icons.settings_outlined),
                    label: Text(s.navSettings),
                  ),
                if (settings.quickActions.contains('sync_now'))
                  OutlinedButton.icon(
                    onPressed: () async {
                      if (!state.isFullAccess) {
                        showFullAccessRequiredDialog(
                          context,
                          featureName: s.crossDeviceSyncTitle,
                        );
                        return;
                      }
                      try {
                        await state.syncCrossDeviceNow();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(s.t('Sync සම්පූර්ණයි!', 'Synced!')),
                            backgroundColor: Colors.green.shade700,
                          ),
                        );
                      } catch (e) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('$e'),
                            backgroundColor: Colors.red.shade700,
                          ),
                        );
                      }
                    },
                    icon: Icon(
                      state.isFreeTier
                          ? Icons.lock_outline
                          : Icons.cloud_sync_outlined,
                    ),
                    label: Text(s.syncDevicesNow),
                  ),
              ],
            ),

            const SizedBox(height: 18),

            // Recent Bills
            Builder(builder: (context) {
              final visibleBills = _sortedRecentBills(
                state.recentSales,
                s,
                settings.recentBillsLimit,
              );
              final showingTodayAll =
                  _todayFullBillsFilter || settings.recentBillsLimit == 0;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        showingTodayAll
                            ? '${s.recentBills} (${s.todayFullBills}: ${visibleBills.length})'
                            : '${s.recentBills} (${visibleBills.length}/${settings.recentBillsLimit})',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      IconButton.filledTonal(
                        visualDensity: VisualDensity.compact,
                        tooltip: _billSortAsc ? s.ascending : s.descending,
                        icon: Icon(
                          _billSortAsc
                              ? Icons.arrow_upward
                              : Icons.arrow_downward,
                          size: 18,
                        ),
                        onPressed: () {
                          setState(() => _billSortAsc = !_billSortAsc);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      ChoiceChip(
                        label: Text(s.sortDate),
                        selected: _billSortField == 'date',
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) =>
                            setState(() => _billSortField = 'date'),
                      ),
                      ChoiceChip(
                        label: Text(s.sortName),
                        selected: _billSortField == 'name',
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) =>
                            setState(() => _billSortField = 'name'),
                      ),
                      ChoiceChip(
                        label: Text(s.sortInvoice),
                        selected: _billSortField == 'invoice',
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) =>
                            setState(() => _billSortField = 'invoice'),
                      ),
                      FilterChip(
                        label: Text(s.todayFullBills),
                        selected: showingTodayAll,
                        visualDensity: VisualDensity.compact,
                        onSelected: (v) =>
                            setState(() => _todayFullBillsFilter = v),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (visibleBills.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Center(child: Text(s.noData)),
                      ),
                    )
                  else
                    ...visibleBills.map((sale) {
                      final displayCustomer = _displayBillCustomer(sale, s);
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor:
                                Theme.of(context).colorScheme.primaryContainer,
                            child: const Icon(Icons.receipt_long),
                          ),
                          title: Text(
                            '${sale.invoiceNo}${sale.isCheque ? ' [CHEQUE]' : ''} • $displayCustomer',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            '${_timeFmt.format(sale.createdAt)} • ${sale.items.length} ${s.t("අයිතම", "items")}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '${s.currency} ${_money.format(sale.totalAmount)}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold),
                                  ),
                                  if (sale.remainingBalance > 0.001)
                                    Text(
                                      '${s.t("ණය", "Due")}: ${_money.format(sale.remainingBalance)}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.orange.shade800,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    )
                                  else if (sale.isCreditSettled)
                                    Text(
                                      s.creditSettledBadge,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.green.shade700,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                ],
                              ),
                              IconButton(
                                tooltip: s.returnItem,
                                icon: const Icon(
                                  Icons.assignment_return_outlined,
                                  size: 20,
                                ),
                                onPressed: () {
                                  Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          ReturnsScreen(initialSale: sale),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                          onTap: () async {
                            final rendered =
                                await ReceiptRenderer.renderSaleReceipt(
                              sale: sale,
                              settings: settings,
                              strings: s,
                            );
                            if (!context.mounted) return;
                            await ReceiptPreviewDialog.show(
                              context,
                              rendered: rendered,
                              title: sale.isCheque
                                  ? '${sale.invoiceNo} — ${s.customerCopy}'
                                  : sale.invoiceNo,
                            );
                            if (sale.isCheque && context.mounted) {
                              final shopRendered =
                                  await ReceiptRenderer.renderSaleReceipt(
                                sale: sale,
                                settings: settings,
                                strings: s,
                                isShopCopy: true,
                              );
                              if (!context.mounted) return;
                              await ReceiptPreviewDialog.show(
                                context,
                                rendered: shopRendered,
                                title: '${sale.invoiceNo} — ${s.shopCopy}',
                              );
                            }
                          },
                        ),
                      );
                    }),
                ],
              );
            }),
          ],
        ),
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  const _KpiCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(icon, color: color, size: 20),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ),
                ],
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
