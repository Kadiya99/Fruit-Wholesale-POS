import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/customer.dart';
import '../providers/app_state.dart';
import '../services/database_service.dart';
import '../services/receipt_renderer.dart';
import '../widgets/license_gate.dart';
import '../widgets/receipt_preview_dialog.dart';

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  static final _money = NumberFormat('#,##0.00');
  static final _dateFmt = DateFormat('yyyy-MM-dd HH:mm');
  String _search = '';

  Future<void> _confirmDeleteCustomer(Customer customer) async {
    final state = context.read<AppState>();
    final s = state.strings;
    if (!state.isFullAccess) {
      await showFullAccessRequiredDialog(
        context,
        featureName: s.t('ගැනුම්කරු ඉවත් කිරීම', 'Remove Customer'),
      );
      return;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.person_remove_outlined, color: Colors.red.shade700),
            const SizedBox(width: 8),
            Expanded(
              child: Text(s.t('ගැනුම්කරු ඉවත් කරන්නද?', 'Remove Customer?')),
            ),
          ],
        ),
        content: Text(
          '${customer.displayLabel}${customer.phone.isNotEmpty ? ' (${customer.phone})' : ''}\n\n'
          '${customer.outstandingBalance > 0.01 ? s.t('අවවාදයයි: මෙම ගැනුම්කරුට ${s.currency} ${_money.format(customer.outstandingBalance)} ණය ශේෂයක් ඇත.\n\n', 'Warning: This customer still has an outstanding balance of ${s.currency} ${_money.format(customer.outstandingBalance)}.\n\n') : ''}'
          '${s.t('ගැනුම්කරු ලැයිස්තුවෙන් ඉවත් වනු ඇත (පෙර බිල්පත් වාර්තා සුරැකී පවතී).', 'This removes the customer from your Customers list (past bills & sales reports remain intact).')}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.t('ඉවත් කරන්න', 'Remove')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await state.deleteCustomer(customer.id!);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          s.t('ගැනුම්කරු ඉවත් කරන ලදී.', 'Customer removed.'),
        ),
        backgroundColor: Colors.orange.shade800,
      ),
    );
  }

  Future<void> _showCustomerDialog({Customer? existing}) async {
    final state = context.read<AppState>();
    final s = state.strings;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final shopCtrl = TextEditingController(text: existing?.shopName ?? '');
    final limitCtrl = TextEditingController(
      text: existing != null ? existing.creditLimit.toStringAsFixed(0) : '50000',
    );

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? s.addCustomer : s.editCustomer),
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
                controller: shopCtrl,
                decoration: InputDecoration(labelText: s.shopName),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(labelText: s.phone),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: limitCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: s.creditLimit,
                  prefixText: '${s.currency} ',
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
              if (nameCtrl.text.trim().isEmpty) return;
              final limit = double.tryParse(limitCtrl.text.trim()) ?? 0.0;
              if (existing == null) {
                await state.addCustomer(
                  name: nameCtrl.text,
                  phone: phoneCtrl.text,
                  shopName: shopCtrl.text,
                  creditLimit: limit,
                );
              } else {
                await state.updateCustomer(existing.copyWith(
                  name: nameCtrl.text.trim(),
                  phone: phoneCtrl.text.trim(),
                  shopName: shopCtrl.text.trim(),
                  creditLimit: limit,
                ));
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: Text(s.save),
          ),
        ],
      ),
    );
  }

  Future<void> _showCreditPaymentDialog(Customer customer) async {
    final state = context.read<AppState>();
    final s = state.strings;
    if (customer.outstandingBalance <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(s.t('මෙම ගැනුම්කරුට ගෙවීමට ණය නොමැත',
              'This customer has no outstanding balance')),
        ),
      );
      return;
    }

    final amountCtrl = TextEditingController(
      text: customer.outstandingBalance.toStringAsFixed(2),
    );
    final notesCtrl = TextEditingController();

    final payment = await showDialog<CreditPayment>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${s.recordPayment}\n${customer.displayLabel}'),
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

  Future<void> _showAddOldCreditDialog({Customer? preselected}) async {
    final state = context.read<AppState>();
    final s = state.strings;
    if (!state.isFullAccess) {
      await showFullAccessRequiredDialog(
        context,
        featureName: s.oldCreditHistory,
      );
      return;
    }
    if (state.customers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(s.t('පළමුව ගැනුම්කරුවෙක් එක් කරන්න',
              'Please add a customer first')),
        ),
      );
      return;
    }

    Customer selected = preselected ?? state.customers.first;
    final amountCtrl = TextEditingController();
    final notesCtrl = TextEditingController(
      text: s.t('පැරණි ණය ශේෂය', 'Old credit balance'),
    );
    DateTime entryDate = DateTime.now();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(s.addOldCredit),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<int>(
                  isExpanded: true,
                  initialValue: selected.id,
                  decoration: InputDecoration(
                    labelText: s.selectCustomer,
                    border: const OutlineInputBorder(),
                  ),
                  items: state.customers
                      .map((c) => DropdownMenuItem<int>(
                            value: c.id,
                            child: Text(
                              '${c.displayLabel} (${s.currency} ${_money.format(c.outstandingBalance)})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ))
                      .toList(),
                  onChanged: preselected != null
                      ? null
                      : (id) {
                          final match = state.customers.where((c) => c.id == id);
                          if (match.isNotEmpty) {
                            setDlgState(() => selected = match.first);
                          }
                        },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amountCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: s.t('පැරණි ණය මුදල', 'Old Credit Amount'),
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
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: entryDate,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now(),
                    );
                    if (picked != null) {
                      setDlgState(() => entryDate = picked);
                    }
                  },
                  icon: const Icon(Icons.calendar_today, size: 16),
                  label: Text(
                    '${s.date}: ${DateFormat('yyyy-MM-dd').format(entryDate)}',
                  ),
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
                final amt = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
                if (amt <= 0) return;
                await state.recordOldCreditEntry(
                  customer: selected,
                  amount: amt,
                  notes: notesCtrl.text.trim(),
                  recordedAt: entryDate,
                );
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: Text(s.save),
            ),
          ],
        ),
      ),
    );

    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(s.t(
            'පැරණි ණය සටහන එක් කරන ලදී',
            'Old credit entry added & customer balance updated',
          )),
        ),
      );
    }
  }

  Future<void> _showGlobalOldCreditHistorySheet() async {
    final state = context.read<AppState>();
    final s = state.strings;
    if (!state.isFullAccess) {
      await showFullAccessRequiredDialog(
        context,
        featureName: s.oldCreditHistory,
      );
      return;
    }
    final entries = await state.getOldCreditEntries();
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
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      s.oldCreditHistory,
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await _showAddOldCreditDialog();
                    },
                    icon: const Icon(Icons.add),
                    label: Text(s.addOldCredit),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: entries.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          s.t(
                            'පැරණි ණය සටහන් තවම නොමැත. ඉහත "පැරණි ණය එක් කරන්න" බොත්තම මගින් එක් කරන්න.',
                            'No old credit entries yet. Tap "Add Old Credit" above to record a customer\'s pre-existing balance.',
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: scrollCtrl,
                      itemCount: entries.length,
                      itemBuilder: (_, i) {
                        final oc = entries[i];
                        return ListTile(
                          leading: const CircleAvatar(
                            child: Icon(Icons.history_edu_outlined),
                          ),
                          title: Text(
                            '${oc.entryNo} • ${oc.customerName}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            '${_dateFmt.format(oc.recordedAt)}${oc.notes.isNotEmpty ? ' • ${oc.notes}' : ''}',
                          ),
                          trailing: Text(
                            '+ ${s.currency} ${_money.format(oc.amount)}',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.orange.shade800,
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showLedgerSheet(Customer customer) async {
    final state = context.read<AppState>();
    final s = state.strings;
    final sales = await DatabaseService.instance.getSalesForCustomer(customer.id!);
    final payments =
        await DatabaseService.instance.getCreditPayments(customerId: customer.id!);
    final oldCredits =
        await DatabaseService.instance.getOldCreditEntries(customerId: customer.id!);
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        maxChildSize: 0.94,
        builder: (ctx, scrollCtrl) => DefaultTabController(
          length: 3,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                customer.displayLabel,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleLarge
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                              Text(
                                '${s.outstandingBalance}: ${s.currency} ${_money.format(customer.outstandingBalance)}',
                                style: TextStyle(
                                  color: Colors.red.shade700,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: s.printReport,
                          icon: const Icon(Icons.print_outlined),
                          onPressed: () async {
                            final lines = <String>[
                              '${s.outstandingBalance}: ${s.currency} ${_money.format(customer.outstandingBalance)}',
                              ...oldCredits.map((oc) =>
                                  '${oc.entryNo} ${_dateFmt.format(oc.recordedAt)} +${_money.format(oc.amount)} (${oc.notes})'),
                              ...sales.take(12).map((sl) =>
                                  '${sl.invoiceNo} ${_dateFmt.format(sl.createdAt)} ${s.currency} ${_money.format(sl.totalAmount)} (Due: ${_money.format(sl.remainingBalance)})'),
                              ...payments.take(12).map((p) =>
                                  '${p.receiptNo} ${_dateFmt.format(p.paidAt)} -${_money.format(p.amount)}'),
                            ];
                            final summary = DailyReportSummary(
                              date: DateTime.now(),
                              totalSales: customer.outstandingBalance,
                              cashSales: 0,
                              partialCashCollected: 0,
                              creditGiven: customer.outstandingBalance,
                              creditPaymentsCollected: 0,
                              totalCommission: 0,
                              invoiceCount: sales.length,
                            );
                            final rendered = await ReceiptRenderer
                                .renderDailySalesReportReceipt(
                              summary: summary,
                              settings: state.settings,
                              strings: s,
                              sectionTitle:
                                  '${s.oldCreditHistory}: ${customer.name}',
                              detailLines: lines,
                            );
                            if (!mounted) return;
                            await ReceiptPreviewDialog.show(
                              context,
                              rendered: rendered,
                              title: customer.name,
                            );
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              if (!state.isFullAccess) {
                                await showFullAccessRequiredDialog(
                                  context,
                                  featureName: s.oldCreditHistory,
                                );
                                return;
                              }
                              Navigator.pop(ctx);
                              await _showAddOldCreditDialog(
                                  preselected: customer);
                            },
                            icon: Icon(
                              state.isFullAccess
                                  ? Icons.history_edu_outlined
                                  : Icons.lock_outline,
                              size: 18,
                            ),
                            label: Text(
                              state.isFullAccess
                                  ? s.addOldCredit
                                  : '${s.addOldCredit} (Pro)',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () {
                              Navigator.pop(ctx);
                              _showCreditPaymentDialog(customer);
                            },
                            icon: const Icon(Icons.payments, size: 18),
                            label: Text(s.settleCredit),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              TabBar(
                isScrollable: true,
                tabs: [
                  Tab(text: '${s.oldCreditHistory} (${oldCredits.length})'),
                  Tab(text: '${s.creditInvoices} (${sales.length})'),
                  Tab(text: '${s.paymentHistory} (${payments.length})'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    !state.isFullAccess
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.lock_outline, size: 42),
                                  const SizedBox(height: 10),
                                  Text(
                                    '${s.oldCreditHistory} — Full Access Only',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 8),
                                  FilledButton.icon(
                                    onPressed: () =>
                                        showFullAccessRequiredDialog(
                                      context,
                                      featureName: s.oldCreditHistory,
                                    ),
                                    icon: const Icon(Icons.vpn_key_outlined),
                                    label: Text(s.t('Full Access සක්‍රීය කරන්න',
                                        'Unlock Full Access')),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : oldCredits.isEmpty
                            ? Center(child: Text(s.noData))
                            : ListView.builder(
                                controller: scrollCtrl,
                                itemCount: oldCredits.length,
                                itemBuilder: (_, i) {
                                  final oc = oldCredits[i];
                                  return ListTile(
                                    leading:
                                        const Icon(Icons.history_edu_outlined),
                                    title: Text(
                                      '${oc.entryNo} — +${s.currency} ${_money.format(oc.amount)}',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold),
                                    ),
                                    subtitle: Text(
                                      '${_dateFmt.format(oc.recordedAt)}${oc.notes.isNotEmpty ? ' • ${oc.notes}' : ''}',
                                    ),
                                  );
                                },
                              ),
                    sales.isEmpty
                        ? Center(child: Text(s.noData))
                        : ListView.builder(
                            itemCount: sales.length,
                            itemBuilder: (_, i) {
                              final sale = sales[i];
                              final statusText = sale.remainingBalance > 0.001
                                  ? '${s.balanceDue}: ${_money.format(sale.remainingBalance)}'
                                  : s.t('පියවා ඇත', 'Settled');
                              return ListTile(
                                title: Text(
                                    '${sale.invoiceNo}${sale.isCheque ? ' [CHEQUE]' : ''} — ${s.currency} ${_money.format(sale.totalAmount)}'),
                                subtitle: Text(
                                    '${_dateFmt.format(sale.createdAt)} | ${s.rcPaid}: ${_money.format(sale.effectivePaidAmount)} | $statusText'),
                                trailing: const Icon(Icons.receipt_outlined),
                                onTap: () async {
                                  final rendered =
                                      await ReceiptRenderer.renderSaleReceipt(
                                    sale: sale,
                                    settings: state.settings,
                                    strings: s,
                                  );
                                  if (!mounted) return;
                                  await ReceiptPreviewDialog.show(
                                    context,
                                    rendered: rendered,
                                    title: sale.isCheque
                                        ? '${sale.invoiceNo} — ${s.customerCopy}'
                                        : sale.invoiceNo,
                                  );
                                  if (sale.isCheque && mounted) {
                                    final shopCopy = await ReceiptRenderer
                                        .renderSaleReceipt(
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
                                },
                              );
                            },
                          ),
                    payments.isEmpty
                        ? Center(child: Text(s.noData))
                        : ListView.builder(
                            itemCount: payments.length,
                            itemBuilder: (_, i) {
                              final p = payments[i];
                              return ListTile(
                                title: Text(
                                    '${p.receiptNo} — ${s.currency} ${_money.format(p.amount)}'),
                                subtitle: Text(
                                    '${_dateFmt.format(p.paidAt)} | ${s.rcNewBalance}: ${s.currency} ${_money.format(p.remainingBalance)}'),
                                trailing: const Icon(Icons.print_outlined),
                                onTap: () async {
                                  final rendered = await ReceiptRenderer
                                      .renderCreditPaymentReceipt(
                                    payment: p,
                                    settings: state.settings,
                                    strings: s,
                                  );
                                  if (!mounted) return;
                                  await ReceiptPreviewDialog.show(
                                    context,
                                    rendered: rendered,
                                    title: p.receiptNo,
                                  );
                                },
                              );
                            },
                          ),
                  ],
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

    final filtered = state.customers.where((c) {
      if (_search.trim().isEmpty) return true;
      final q = _search.toLowerCase();
      return c.name.toLowerCase().contains(q) ||
          c.shopName.toLowerCase().contains(q) ||
          c.phone.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(s.customersTitle),
        actions: [
          TextButton.icon(
            onPressed: _showGlobalOldCreditHistorySheet,
            icon: Icon(
              state.isFullAccess
                  ? Icons.history_edu_outlined
                  : Icons.lock_outline,
              size: 18,
            ),
            label: Text(
              state.isFullAccess
                  ? s.t('පැරණි ණය', 'Old Credit')
                  : s.t('පැරණි ණය (Pro)', 'Old Credit (Pro)'),
            ),
          ),
          IconButton(
            tooltip: s.addCustomer,
            icon: const Icon(Icons.person_add_alt_1),
            onPressed: () => _showCustomerDialog(),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            child: TextField(
              decoration: InputDecoration(
                hintText: s.search,
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
              ),
              onChanged: (v) => setState(() => _search = v),
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? Center(child: Text(s.noData))
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: filtered.length,
                    itemBuilder: (ctx, i) {
                      final c = filtered[i];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          onTap: () => _showLedgerSheet(c),
                          title: Text(
                            c.displayLabel,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            '${c.phone}  |  ${s.creditLimit}: ${s.currency} ${_money.format(c.creditLimit)}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    '${s.currency} ${_money.format(c.outstandingBalance)}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: c.isOverLimit
                                          ? Colors.red.shade700
                                          : (c.outstandingBalance > 0
                                              ? Colors.orange.shade800
                                              : Colors.green.shade700),
                                    ),
                                  ),
                                  Text(
                                    s.outstandingBalance,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall,
                                  ),
                                ],
                              ),
                              IconButton(
                                icon: const Icon(Icons.payments_outlined),
                                tooltip: s.settleCredit,
                                onPressed: () => _showCreditPaymentDialog(c),
                              ),
                              IconButton(
                                icon: const Icon(Icons.edit_outlined),
                                onPressed: () =>
                                    _showCustomerDialog(existing: c),
                              ),
                              IconButton(
                                icon: Icon(
                                  state.isFullAccess
                                      ? Icons.delete_outline
                                      : Icons.lock_outline,
                                  color: state.isFullAccess
                                      ? Colors.red.shade700
                                      : Colors.grey,
                                ),
                                tooltip: s.t(
                                  'ගැනුම්කරු ඉවත් කරන්න (Full Access)',
                                  'Remove Customer (Full Access)',
                                ),
                                onPressed: () => _confirmDeleteCustomer(c),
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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCustomerDialog(),
        icon: const Icon(Icons.person_add),
        label: Text(s.addCustomer),
      ),
    );
  }
}
