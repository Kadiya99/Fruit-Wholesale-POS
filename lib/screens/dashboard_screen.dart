import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/sale.dart';
import '../providers/app_state.dart';
import '../services/app_update_service.dart';
import '../services/receipt_renderer.dart';
import '../widgets/receipt_preview_dialog.dart';
import '../widgets/shop_logo_avatar.dart';
import '../widgets/update_dialog.dart';
import 'logs_screen.dart';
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
    final list = List<Sale>.from(raw);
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
    return list.take(limit).toList();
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
            tooltip: !settings.darkMode
                ? s.nightMode
                : (!settings.amoledMode ? s.amoledMode : s.dayMode),
            icon: Icon(
              !settings.darkMode
                  ? Icons.dark_mode_outlined
                  : (settings.amoledMode
                      ? Icons.contrast
                      : Icons.light_mode_outlined),
            ),
            onPressed: () => state.toggleDarkMode(),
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
                    ),
                    _KpiCard(
                      label: s.todayCommission,
                      value:
                          '${s.currency} ${_money.format(today?.totalCommission ?? 0)}',
                      icon: Icons.percent,
                      color: Colors.green.shade700,
                    ),
                    _KpiCard(
                      label: s.cashInHand,
                      value:
                          '${s.currency} ${_money.format(today?.totalCashInHand ?? 0)}',
                      icon: Icons.payments_outlined,
                      color: Colors.blue.shade700,
                    ),
                    _KpiCard(
                      label: s.totalOutstanding,
                      value:
                          '${s.currency} ${_money.format(state.totalCustomerOutstanding)}',
                      icon: Icons.account_balance_wallet_outlined,
                      color: Colors.orange.shade800,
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
                FilledButton.icon(
                  onPressed: () => widget.onNavigateTab(1),
                  icon: const Icon(Icons.add_shopping_cart),
                  label: Text(s.newSale),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => widget.onNavigateTab(2),
                  icon: const Icon(Icons.inventory_2_outlined),
                  label: Text('${s.stockIn} (${state.availableBatches.length})'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => widget.onNavigateTab(3),
                  icon: const Icon(Icons.credit_card_outlined),
                  label: Text(s.settleCredit),
                ),
                FilledButton.tonalIcon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const ReturnsScreen()),
                    );
                  },
                  icon: const Icon(Icons.assignment_return_outlined),
                  label: Text(s.returnItem),
                ),
                OutlinedButton.icon(
                  onPressed: () => widget.onNavigateTab(4),
                  icon: Icon(
                    state.isFreeTier ? Icons.lock_outline : Icons.bar_chart,
                  ),
                  label: Text(s.navReports),
                ),
              ],
            ),

            const SizedBox(height: 18),

            // Recent Bills
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${s.recentBills} (${state.recentSales.isEmpty ? 0 : (state.recentSales.length < settings.recentBillsLimit ? state.recentSales.length : settings.recentBillsLimit)}/${settings.recentBillsLimit})',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                IconButton.filledTonal(
                  visualDensity: VisualDensity.compact,
                  tooltip: _billSortAsc ? s.ascending : s.descending,
                  icon: Icon(
                    _billSortAsc ? Icons.arrow_upward : Icons.arrow_downward,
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
                  onSelected: (_) => setState(() => _billSortField = 'date'),
                ),
                ChoiceChip(
                  label: Text(s.sortName),
                  selected: _billSortField == 'name',
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => setState(() => _billSortField = 'name'),
                ),
                ChoiceChip(
                  label: Text(s.sortInvoice),
                  selected: _billSortField == 'invoice',
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => setState(() => _billSortField = 'invoice'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (state.recentSales.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(child: Text(s.noData)),
                ),
              )
            else
              ..._sortedRecentBills(
                state.recentSales,
                s,
                settings.recentBillsLimit,
              ).map((sale) {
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
                        '${sale.invoiceNo} • $displayCustomer',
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
                          title: sale.invoiceNo,
                        );
                      },
                    ),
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

  const _KpiCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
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
    );
  }
}
