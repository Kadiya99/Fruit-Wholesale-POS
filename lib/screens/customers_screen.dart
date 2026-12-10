import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/customer.dart';
import '../providers/app_state.dart';
import '../services/database_service.dart';
import '../services/receipt_renderer.dart';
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

  Future<void> _showLedgerSheet(Customer customer) async {
    final state = context.read<AppState>();
    final s = state.strings;
    final sales = await DatabaseService.instance.getSalesForCustomer(customer.id!);
    final payments =
        await DatabaseService.instance.getCreditPayments(customerId: customer.id!);
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        maxChildSize: 0.92,
        builder: (ctx, scrollCtrl) => DefaultTabController(
          length: 2,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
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
                    FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _showCreditPaymentDialog(customer);
                      },
                      icon: const Icon(Icons.payments),
                      label: Text(s.settleCredit),
                    ),
                  ],
                ),
              ),
              TabBar(
                tabs: [
                  Tab(text: '${s.creditInvoices} (${sales.length})'),
                  Tab(text: '${s.paymentHistory} (${payments.length})'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    sales.isEmpty
                        ? Center(child: Text(s.noData))
                        : ListView.builder(
                            controller: scrollCtrl,
                            itemCount: sales.length,
                            itemBuilder: (_, i) {
                              final sale = sales[i];
                              return ListTile(
                                title: Text(
                                    '${sale.invoiceNo} — ${s.currency} ${_money.format(sale.totalAmount)}'),
                                subtitle: Text(
                                    '${_dateFmt.format(sale.createdAt)} | ${s.rcPaid}: ${_money.format(sale.paidAmount)} | ${s.balanceDue}: ${_money.format(sale.balanceAmount)}'),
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
                                    title: sale.invoiceNo,
                                  );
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
