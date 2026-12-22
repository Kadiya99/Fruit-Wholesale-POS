import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/fruit_batch.dart';
import '../models/fruit_catalog_item.dart';
import '../models/sale.dart';
import '../models/vendor.dart';
import '../models/vendor_settlement.dart';
import '../providers/app_state.dart';
import '../services/database_service.dart';
import '../services/pdf_report_service.dart';
import '../services/receipt_renderer.dart';
import '../widgets/license_gate.dart';
import '../widgets/receipt_preview_dialog.dart';
import 'fruit_list_screen.dart';

class VendorsScreen extends StatefulWidget {
  const VendorsScreen({super.key});

  @override
  State<VendorsScreen> createState() => _VendorsScreenState();
}

class _VendorsScreenState extends State<VendorsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  static final _money = NumberFormat('#,##0.00');
  static final _dateFmt = DateFormat('yyyy-MM-dd HH:mm');

  String _vendorSearch = '';
  String _stockSearch = '';
  StockSource? _stockSourceFilter; // null = All, vendor, or purchased
  final Set<int> _expandedVendorIds = {};

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _showVendorDialog({Vendor? existing}) async {
    final state = context.read<AppState>();
    final s = state.strings;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final areaCtrl = TextEditingController(text: existing?.area ?? '');

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? s.addVendor : s.editVendor),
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
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(labelText: s.phone),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: areaCtrl,
                decoration: InputDecoration(labelText: s.villageArea),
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
              if (nameCtrl.text.trim().isEmpty) return;
              if (existing == null) {
                await state.addVendor(
                  name: nameCtrl.text,
                  phone: phoneCtrl.text,
                  area: areaCtrl.text,
                );
              } else {
                await state.updateVendor(existing.copyWith(
                  name: nameCtrl.text.trim(),
                  phone: phoneCtrl.text.trim(),
                  area: areaCtrl.text.trim(),
                ));
              }
              if (ctx.mounted) Navigator.pop(ctx, true);
            },
            child: Text(s.save),
          ),
        ],
      ),
    );

    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.t('වෙන්ඩර් සුරැකිණි', 'Vendor saved'))),
      );
    }
  }

  /// Shows a clean selector dialog: "Vendor Stock" vs "Purchased Stock" before opening Stock In.
  Future<void> _chooseStockTypeAndOpenStockIn({
    Vendor? preselectedVendor,
  }) async {
    final state = context.read<AppState>();
    final s = state.strings;

    final chosen = await showDialog<StockSource>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.selectStockType),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.green.withValues(alpha: 0.15),
                  child: Icon(Icons.local_shipping_outlined,
                      color: Colors.green.shade800),
                ),
                title: Text(
                  s.vendorStock,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  s.t('10% කොමිස් ක්‍රමයට ලැබෙන වෙන්ඩර් තොග',
                      'Consignment stock on vendor commission'),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pop(ctx, StockSource.vendor),
              ),
            ),
            Card(
              margin: EdgeInsets.zero,
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.indigo.withValues(alpha: 0.15),
                  child: Icon(Icons.shopping_bag_outlined,
                      color: Colors.indigo.shade700),
                ),
                title: Text(
                  s.purchasedStock,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  s.t('වෙළඳසැල මගින් මුදල් ගෙවා මිලදී ගත් තොග',
                      'Direct shop-purchased stock (cost tracked)'),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pop(ctx, StockSource.purchased),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(s.cancel),
          ),
        ],
      ),
    );

    if (chosen == null || !mounted) return;
    await _showStockInDialog(
      preselectedVendor: preselectedVendor,
      initialSource: chosen,
    );
  }

  Future<Vendor?> _showQuickAddVendorDialog() async {
    final state = context.read<AppState>();
    final s = state.strings;
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final areaCtrl = TextEditingController();
    final existingIds = state.vendors.map((v) => v.id).whereType<int>().toSet();

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.addVendor),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                autofocus: true,
                decoration: InputDecoration(labelText: s.name),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(labelText: s.phone),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: areaCtrl,
                decoration: InputDecoration(labelText: s.villageArea),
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
              if (nameCtrl.text.trim().isEmpty) return;
              await state.addVendor(
                name: nameCtrl.text,
                phone: phoneCtrl.text,
                area: areaCtrl.text,
              );
              if (ctx.mounted) Navigator.pop(ctx, true);
            },
            child: Text(s.save),
          ),
        ],
      ),
    );
    if (created != true) return null;
    for (final v in state.vendors) {
      if (v.id != null && !existingIds.contains(v.id)) return v;
    }
    final byName = state.vendors.where(
      (v) => v.name.trim().toLowerCase() == nameCtrl.text.trim().toLowerCase(),
    );
    return byName.isNotEmpty
        ? byName.last
        : (state.vendors.isNotEmpty ? state.vendors.last : null);
  }

  Future<String?> _showQuickAddFruitDialog() async {
    final state = context.read<AppState>();
    final s = state.strings;
    final siCtrl = TextEditingController();
    final enCtrl = TextEditingController();

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.addFruitTypeBtn),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: siCtrl,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: s.fruitNameSi,
                  hintText: 'උදා: අඹ (කර්තකොලොම්බන්)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: enCtrl,
                decoration: InputDecoration(
                  labelText: s.fruitNameEn,
                  hintText: 'e.g. Mango (Karthakolomban)',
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
              final si = siCtrl.text.trim();
              final en = enCtrl.text.trim();
              if (si.isEmpty && en.isEmpty) return;
              await state.addFruit(
                nameSi: si.isNotEmpty ? si : en,
                nameEn: en.isNotEmpty ? en : si,
              );
              if (ctx.mounted) Navigator.pop(ctx, true);
            },
            child: Text(s.save),
          ),
        ],
      ),
    );
    if (created != true) return null;
    final si = siCtrl.text.trim();
    final en = enCtrl.text.trim();
    final match = state.fruits.where((f) =>
        (si.isNotEmpty && f.nameSi.trim().toLowerCase() == si.toLowerCase()) ||
        (en.isNotEmpty && f.nameEn.trim().toLowerCase() == en.toLowerCase()));
    if (match.isNotEmpty) return match.last.name;
    return si.isNotEmpty ? si : en;
  }

  Future<void> _showStockInDialog({
    Vendor? preselectedVendor,
    FruitBatch? existingBatch,
    StockSource initialSource = StockSource.vendor,
  }) async {
    final state = context.read<AppState>();
    final s = state.strings;

    final isEdit = existingBatch != null;
    StockSource selectedSource =
        isEdit ? existingBatch.stockSource : initialSource;

    Vendor? selectedVendor;
    if (state.vendors.isNotEmpty) {
      if (isEdit) {
        final match = state.vendors.where((v) => v.id == existingBatch.vendorId);
        selectedVendor = match.isNotEmpty ? match.first : state.vendors.first;
      } else {
        selectedVendor = preselectedVendor ?? state.vendors.first;
      }
    }

    final batchCode = isEdit
        ? existingBatch.batchCode
        : await state.getNextBatchCode(
            source: selectedSource,
            vendorName: selectedVendor?.name,
          );
    if (!mounted) return;

    StockUnit selectedUnit = isEdit ? existingBatch.stockUnit : StockUnit.kg;
    String selectedQuality = isEdit ? existingBatch.quality : '';
    final batchCtrl = TextEditingController(text: batchCode);
    final fruitCtrl =
        TextEditingController(text: isEdit ? existingBatch.fruitName : '');
    String fruitFilter = '';
    final qtyCtrl = TextEditingController(
      text: isEdit
          ? (existingBatch.isBoxes
              ? existingBatch.remainingCrates.toString()
              : existingBatch.remainingWeightKg.toStringAsFixed(1))
          : '',
    );
    final purchaseUnitCostCtrl = TextEditingController(
      text: (isEdit && existingBatch.purchaseUnitCost > 0)
          ? existingBatch.purchaseUnitCost.toStringAsFixed(2)
          : '',
    );
    final supplierCtrl = TextEditingController(
      text: isEdit ? existingBatch.supplierName : '',
    );
    final notesCtrl =
        TextEditingController(text: isEdit ? existingBatch.notes : '');

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final liveQty = double.tryParse(qtyCtrl.text.trim()) ?? 0.0;
          final liveUnitCost =
              double.tryParse(purchaseUnitCostCtrl.text.trim()) ?? 0.0;
          final livePurchaseTotal = liveQty * liveUnitCost;

          return AlertDialog(
            title: Text(
              isEdit
                  ? s.editStock
                  : (selectedSource == StockSource.purchased
                      ? s.purchasedStock
                      : s.vendorStock),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!isEdit) ...[
                    SegmentedButton<StockSource>(
                      segments: [
                        ButtonSegment(
                          value: StockSource.vendor,
                          label: Text(s.vendorStock),
                          icon: const Icon(Icons.local_shipping_outlined,
                              size: 16),
                        ),
                        ButtonSegment(
                          value: StockSource.purchased,
                          label: Text(s.purchasedStock),
                          icon: const Icon(Icons.shopping_bag_outlined,
                              size: 16),
                        ),
                      ],
                      selected: {selectedSource},
                      onSelectionChanged: (sel) async {
                        final nextSource = sel.first;
                        final nextCode = await state.getNextBatchCode(
                          source: nextSource,
                          vendorName: selectedVendor?.name,
                        );
                        if (ctx.mounted) {
                          setModalState(() {
                            selectedSource = nextSource;
                            batchCtrl.text = nextCode;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                  DropdownButtonFormField<int>(
                    key: ValueKey(
                      'vendor_${selectedVendor?.id}_${state.vendors.length}',
                    ),
                    isExpanded: true,
                    initialValue: selectedVendor?.id,
                    decoration: InputDecoration(
                      labelText: s.rcVendor,
                      hintText: state.vendors.isEmpty
                          ? s.t('වෙන්ඩර් කෙනෙක් එක් කරන්න', 'Add a vendor first')
                          : null,
                    ),
                    items: state.vendors
                        .map((v) => DropdownMenuItem(
                              value: v.id,
                              child: Text(
                                v.displayNameWithArea,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ))
                        .toList(),
                    onChanged: (id) async {
                      if (id == null) return;
                      final picked =
                          state.vendors.firstWhere((v) => v.id == id);
                      String? nextCode;
                      if (!isEdit) {
                        nextCode = await state.getNextBatchCode(
                          source: selectedSource,
                          vendorName: picked.name,
                        );
                      }
                      if (ctx.mounted) {
                        setModalState(() {
                          selectedVendor = picked;
                          if (nextCode != null) batchCtrl.text = nextCode;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () async {
                        final added = await _showQuickAddVendorDialog();
                        if (added != null && ctx.mounted) {
                          String? nextCode;
                          if (!isEdit) {
                            nextCode = await state.getNextBatchCode(
                              source: selectedSource,
                              vendorName: added.name,
                            );
                          }
                          if (ctx.mounted) {
                            setModalState(() {
                              selectedVendor = added;
                              if (nextCode != null) batchCtrl.text = nextCode;
                            });
                          }
                        }
                      },
                      icon: const Icon(Icons.person_add_alt_1, size: 16),
                      label: Text(s.addVendor),
                    ),
                  ),
                  if (selectedSource == StockSource.purchased) ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: supplierCtrl,
                      decoration: InputDecoration(
                        labelText: s.supplierNameOpt,
                        hintText: selectedVendor?.displayNameWithArea ?? '',
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    controller: batchCtrl,
                    decoration: InputDecoration(labelText: s.batchCode),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        s.fruitType,
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () async {
                          final addedFruit = await _showQuickAddFruitDialog();
                          if (addedFruit != null && ctx.mounted) {
                            setModalState(() {
                              fruitCtrl.text = addedFruit;
                              fruitFilter = '';
                            });
                          }
                        },
                        icon: const Icon(Icons.add_circle_outline, size: 16),
                        label: Text(s.addFruitTypeBtn),
                      ),
                    ],
                  ),
                  TextField(
                    decoration: InputDecoration(
                      hintText: s.t('පළතුර සොයන්න...', 'Filter fruits...'),
                      prefixIcon: const Icon(Icons.search, size: 18),
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (v) => setModalState(() => fruitFilter = v),
                  ),
                  const SizedBox(height: 8),
                  Builder(builder: (_) {
                    final allFruitNames = state.fruits.isNotEmpty
                        ? state.fruits.map((f) => f.name).toList()
                        : FruitBatch.commonFruitSuggestions;
                    final q = fruitFilter.trim().toLowerCase();
                    final shownFruits = q.isEmpty
                        ? allFruitNames
                        : allFruitNames
                            .where((f) => f.toLowerCase().contains(q))
                            .toList();
                    return ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 170),
                      child: SingleChildScrollView(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: shownFruits.map((fullName) {
                            final selected = fruitCtrl.text.trim() == fullName;
                            final displayLabel =
                                FruitCatalogItem.resolveForLanguage(
                              fullName,
                              state.settings.language,
                            );
                            return ChoiceChip(
                              label: Text(
                                displayLabel,
                                style: TextStyle(
                                  fontWeight: selected
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                  fontSize: 12.5,
                                ),
                              ),
                              selected: selected,
                              onSelected: (_) {
                                setModalState(() => fruitCtrl.text = fullName);
                              },
                            );
                          }).toList(),
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 10),
                  Text(
                    s.t('ගුණාත්මකභාවය (Quality)', 'Quality'),
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: FruitBatch.qualityOptions.map((qOpt) {
                      final label = qOpt.isEmpty
                          ? s.t('සාමාන්‍ය', 'Standard')
                          : (qOpt == 'Ripe'
                              ? s.t('ඉදුණු (Ripe)', 'Ripe')
                              : qOpt == 'Raw'
                                  ? s.t('අමු (Raw)', 'Raw')
                                  : qOpt);
                      final isSel = selectedQuality == qOpt;
                      return ChoiceChip(
                        label: Text(
                          label,
                          style: const TextStyle(fontSize: 12),
                        ),
                        selected: isSel,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) =>
                            setModalState(() => selectedQuality = qOpt),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    s.stockUnitLabel,
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  const SizedBox(height: 6),
                  SegmentedButton<StockUnit>(
                    segments: [
                      ButtonSegment(
                        value: StockUnit.kg,
                        label: Text(s.unitKg),
                        icon: const Icon(Icons.scale_outlined, size: 18),
                      ),
                      ButtonSegment(
                        value: StockUnit.boxes,
                        label: Text(s.unitBoxes),
                        icon: const Icon(Icons.inventory_2_outlined, size: 18),
                      ),
                    ],
                    selected: {selectedUnit},
                    onSelectionChanged: (sel) {
                      setModalState(() => selectedUnit = sel.first);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: qtyCtrl,
                    keyboardType: selectedUnit == StockUnit.boxes
                        ? TextInputType.number
                        : const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: selectedUnit == StockUnit.boxes
                          ? s.boxesQtyLabel
                          : '${s.quantityLabel} (Kg)',
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (_) => setModalState(() {}),
                  ),
                  if (selectedSource == StockSource.purchased) ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: purchaseUnitCostCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                          decimal: true),
                      decoration: InputDecoration(
                        labelText: s.purchaseUnitPrice,
                        prefixText: '${s.currency} ',
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (_) => setModalState(() {}),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${s.purchaseTotalCost}: ${s.currency} ${_money.format(livePurchaseTotal)}',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.indigo.shade700,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    controller: notesCtrl,
                    decoration: InputDecoration(labelText: s.notes),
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
                  final qty = double.tryParse(qtyCtrl.text.trim()) ?? 0;
                  final vendor = selectedVendor;
                  if (vendor == null || vendor.id == null) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      SnackBar(
                        content: Text(s.t('පළමුව වෙන්ඩර් කෙනෙකු තෝරන්න හෝ එක් කරන්න',
                            'Please select or add a vendor first')),
                      ),
                    );
                    return;
                  }
                  if (fruitCtrl.text.trim().isEmpty || qty <= 0) return;
                  final unitCost =
                      double.tryParse(purchaseUnitCostCtrl.text.trim()) ?? 0.0;
                  final totalCost =
                      double.parse((qty * unitCost).toStringAsFixed(2));

                  try {
                    if (isEdit) {
                      final isBoxes = selectedUnit == StockUnit.boxes;
                      final intQty = qty.round();
                      final updatedInitialKg = isBoxes
                          ? 0.0
                          : (qty > existingBatch.initialWeightKg
                              ? qty
                              : existingBatch.initialWeightKg);
                      final updatedInitialBoxes = isBoxes
                          ? (intQty > existingBatch.initialCrates
                              ? intQty
                              : existingBatch.initialCrates)
                          : 0;
                      await state.updateBatch(existingBatch.copyWith(
                        batchCode: batchCtrl.text.trim(),
                        vendorId: vendor.id!,
                        fruitName: fruitCtrl.text.trim(),
                        quality: selectedQuality,
                        stockUnit: selectedUnit,
                        stockSource: selectedSource,
                        purchaseUnitCost: selectedSource == StockSource.purchased
                            ? unitCost
                            : 0.0,
                        purchaseTotalCost: selectedSource == StockSource.purchased
                            ? totalCost
                            : 0.0,
                        supplierName: selectedSource == StockSource.purchased
                            ? supplierCtrl.text.trim()
                            : '',
                        initialWeightKg: updatedInitialKg,
                        remainingWeightKg: isBoxes ? 0.0 : qty,
                        initialCrates: updatedInitialBoxes,
                        remainingCrates: isBoxes ? intQty : 0,
                        notes: notesCtrl.text.trim(),
                        isClosed: false,
                      ));
                    } else {
                      await state.addBatch(
                        batchCode: batchCtrl.text,
                        vendorId: vendor.id!,
                        fruitName: fruitCtrl.text,
                        quality: selectedQuality,
                        stockUnit: selectedUnit,
                        stockSource: selectedSource,
                        purchaseUnitCost: unitCost,
                        purchaseTotalCost: totalCost,
                        supplierName: supplierCtrl.text.trim(),
                        quantity: qty,
                        notes: notesCtrl.text,
                      );
                    }
                    if (ctx.mounted) Navigator.pop(ctx);
                  } catch (e) {
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(
                          content: Text('$e'),
                          backgroundColor: Colors.red.shade700,
                        ),
                      );
                    }
                  }
                },
                child: Text(s.save),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showSettleVendorDialog(VendorUnsettledSummary summary) async {
    final state = context.read<AppState>();
    final s = state.strings;
    if (summary.unsettledItemCount == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(s.t('මෙම වෙන්ඩර් සඳහා පියවීමට විකුණුම් නොමැත',
              'No unsettled sales for this vendor')),
        ),
      );
      return;
    }

    final unsettledItems =
        await state.getUnsettledSaleItemsForVendor(summary.vendor.id!);
    final unsettledDamaged =
        await state.getUnsettledDamagedBatchesForVendor(summary.vendor.id!);
    if (!mounted) return;

    // Map each unsettled item's batchId -> stock received date (yyyy-MM-dd) for Split By Date
    final dayFmt = DateFormat('yyyy-MM-dd');
    final batchDateById = <int, String>{
      for (final b in state.allBatches)
        if (b.id != null) b.id!: dayFmt.format(b.receivedAt),
    };
    final itemDates = unsettledItems
        .map((it) => batchDateById[it.batchId] ?? dayFmt.format(DateTime.now()))
        .toList();
    final uniqueDates = itemDates.toSet().toList()..sort((a, b) => b.compareTo(a));

    String splitMode = 'all'; // 'all' | 'date' | 'custom'
    String selectedDateKey =
        uniqueDates.isNotEmpty ? uniqueDates.first : dayFmt.format(DateTime.now());
    final selectedCustomIdx = <int>{
      for (int i = 0; i < unsettledItems.length; i++) i,
    };

    bool isEditMode = false;
    final commPct = state.settings.commissionPercent;
    final qtyCtrls = unsettledItems
        .map((it) => TextEditingController(
              text: it.pricedByBox
                  ? it.crates.toString()
                  : it.weightKg.toStringAsFixed(1),
            ))
        .toList();
    final priceCtrls = unsettledItems
        .map((it) => TextEditingController(
              text: it.unitPrice.toStringAsFixed(2),
            ))
        .toList();
    final commCtrls = unsettledItems
        .map((it) => TextEditingController(
              text: it.commissionAmount.toStringAsFixed(2),
            ))
        .toList();

    final unsettledVendorLabor =
        await state.getUnsettledVendorLaborCharges(summary.vendor.id!);
    if (!mounted) return;
    final autoVendorLabor = unsettledVendorLabor.fold<double>(
      0.0,
      (acc, lp) => acc + lp.amount,
    );
    final laborCtrl = TextEditingController(
      text: autoVendorLabor > 0 ? autoVendorLabor.toStringAsFixed(2) : '0',
    );
    final transportCtrl = TextEditingController(text: '0');
    final notesCtrl = TextEditingController();
    String settlementPayMethod = 'cash'; // 'cash' | 'bank'

    List<int> activeIndices() {
      if (splitMode == 'date') {
        return [
          for (int i = 0; i < unsettledItems.length; i++)
            if (itemDates[i] == selectedDateKey) i,
        ];
      }
      if (splitMode == 'custom') {
        return [
          for (int i = 0; i < unsettledItems.length; i++)
            if (selectedCustomIdx.contains(i)) i,
        ];
      }
      return [for (int i = 0; i < unsettledItems.length; i++) i];
    }

    final settlement = await showDialog<VendorSettlement>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final labor = double.tryParse(laborCtrl.text.trim()) ?? 0.0;
          final transport = double.tryParse(transportCtrl.text.trim()) ?? 0.0;
          final idxs = activeIndices();
          final isPartialSplit =
              splitMode != 'all' && idxs.length < unsettledItems.length;

          double effGross = 0.0;
          double effComm = 0.0;
          double effShare = 0.0;
          if (!isEditMode && !isPartialSplit) {
            effGross = summary.unsettledGrossSales;
            effComm = summary.unsettledCommission;
            effShare = summary.unsettledPayable;
          } else {
            for (final i in idxs) {
              if (isEditMode) {
                final q = (double.tryParse(qtyCtrls[i].text.trim()) ?? 0.0)
                    .clamp(0.0, double.infinity);
                final p = (double.tryParse(priceCtrls[i].text.trim()) ?? 0.0)
                    .clamp(0.0, double.infinity);
                final c = (double.tryParse(commCtrls[i].text.trim()) ?? 0.0)
                    .clamp(0.0, double.infinity);
                effGross += q * p;
                effComm += c;
              } else {
                effGross += unsettledItems[i].lineTotal;
                effComm += unsettledItems[i].commissionAmount;
              }
            }
            effShare = (effGross - effComm).clamp(0.0, double.infinity);
          }
          final net = (effShare - labor - transport).clamp(0.0, double.infinity);

          return AlertDialog(
            title: Text(
                '${s.settleVendorNow} — ${summary.vendor.displayNameWithArea}'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (unsettledVendorLabor.isNotEmpty) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.indigo.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Colors.indigo.shade400.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.t(
                              'ස්වයංක්‍රීයව එක් කළ වෙන්ඩර් කම්කරු ගාස්තු:',
                              'Auto-Included Vendors Labor Charges:',
                            ),
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12.5,
                              color: Colors.indigo.shade700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          for (final lp in unsettledVendorLabor)
                            Text(
                              '• ${lp.voucherNo}: ${s.currency} ${_money.format(lp.amount)}${lp.notes.isNotEmpty ? ' (${lp.notes})' : ''}',
                              style: const TextStyle(fontSize: 12),
                            ),
                        ],
                      ),
                    ),
                  ],
                  if (unsettledDamaged.isNotEmpty) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.orange.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Colors.orange.shade700.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.t(
                              'නාස්ති තොග (Damage Stock) — බිලට ඇතුළත් වේ:',
                              'Damage Stock (Included on Settlement Bill):',
                            ),
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12.5,
                              color: Colors.orange.shade900,
                            ),
                          ),
                          const SizedBox(height: 4),
                          for (final d in unsettledDamaged)
                            Text(
                              '• ${FruitCatalogItem.resolveForLanguage(d.fruitName, state.settings.language)} [${d.batchCode}]: ${d.isBoxes ? '${d.damagedCrates} ${s.unitBoxes}' : '${d.damagedWeightKg.toStringAsFixed(1)} Kg'}${d.damageNotes.trim().isNotEmpty ? ' (${d.damageNotes.trim()})' : ''}',
                              style: const TextStyle(fontSize: 12),
                            ),
                        ],
                      ),
                    ),
                  ],
                  // Split Bill Scope: All | By Date | Custom Stock
                  if (unsettledItems.length > 1) ...[
                    SegmentedButton<String>(
                      segments: [
                        ButtonSegment(value: 'all', label: Text(s.splitAll)),
                        ButtonSegment(
                            value: 'date', label: Text(s.splitByDate)),
                        ButtonSegment(
                            value: 'custom', label: Text(s.splitCustom)),
                      ],
                      selected: {splitMode},
                      onSelectionChanged: (sel) {
                        setModalState(() => splitMode = sel.first);
                      },
                    ),
                    const SizedBox(height: 8),
                    if (splitMode == 'date' && uniqueDates.isNotEmpty)
                      DropdownButtonFormField<String>(
                        initialValue: selectedDateKey,
                        decoration: InputDecoration(
                          labelText: s.date,
                          isDense: true,
                          border: const OutlineInputBorder(),
                        ),
                        items: uniqueDates
                            .map((d) => DropdownMenuItem(
                                  value: d,
                                  child: Text(d),
                                ))
                            .toList(),
                        onChanged: (d) {
                          if (d != null) {
                            setModalState(() => selectedDateKey = d);
                          }
                        },
                      ),
                    if (splitMode == 'custom')
                      Container(
                        constraints: const BoxConstraints(maxHeight: 160),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: Theme.of(context).dividerColor,
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: unsettledItems.length,
                          itemBuilder: (_, i) {
                            final it = unsettledItems[i];
                            final checked = selectedCustomIdx.contains(i);
                            return CheckboxListTile(
                              dense: true,
                              value: checked,
                              onChanged: (v) {
                                setModalState(() {
                                  if (v == true) {
                                    selectedCustomIdx.add(i);
                                  } else {
                                    selectedCustomIdx.remove(i);
                                  }
                                });
                              },
                              title: Text(
                                '${FruitCatalogItem.resolveForLanguage(it.fruitName, state.settings.language)} (${it.batchCode})',
                                style: const TextStyle(fontSize: 12.5),
                              ),
                              subtitle: Text(
                                '${itemDates[i]} • ${s.currency} ${_money.format(it.lineTotal)}',
                                style: const TextStyle(fontSize: 11.5),
                              ),
                            );
                          },
                        ),
                      ),
                    const SizedBox(height: 8),
                  ],
                  SegmentedButton<bool>(
                    segments: [
                      ButtonSegment(
                        value: false,
                        label: Text(s.keepCurrent),
                        icon: const Icon(Icons.lock_clock_outlined, size: 16),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text(s.editSettlement),
                        icon: const Icon(Icons.edit_outlined, size: 16),
                      ),
                    ],
                    selected: {isEditMode},
                    onSelectionChanged: (sel) {
                      setModalState(() => isEditMode = sel.first);
                    },
                  ),
                  const SizedBox(height: 10),
                  if (isEditMode && idxs.isNotEmpty) ...[
                    for (final i in idxs)
                      Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${FruitCatalogItem.resolveForLanguage(unsettledItems[i].fruitName, state.settings.language)} (${unsettledItems[i].batchCode})',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: qtyCtrls[i],
                                      keyboardType: const TextInputType
                                          .numberWithOptions(decimal: true),
                                      decoration: InputDecoration(
                                        labelText: unsettledItems[i].pricedByBox
                                            ? s.unitBoxes
                                            : '${s.quantityLabel} (Kg)',
                                        isDense: true,
                                        border: const OutlineInputBorder(),
                                      ),
                                      onChanged: (_) {
                                        final q = double.tryParse(
                                                qtyCtrls[i].text.trim()) ??
                                            0.0;
                                        final p = double.tryParse(
                                                priceCtrls[i].text.trim()) ??
                                            0.0;
                                        commCtrls[i].text =
                                            ((q * p) * commPct / 100.0)
                                                .toStringAsFixed(2);
                                        setModalState(() {});
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: TextField(
                                      controller: priceCtrls[i],
                                      keyboardType: const TextInputType
                                          .numberWithOptions(decimal: true),
                                      decoration: InputDecoration(
                                        labelText: s.stockPriceLabel,
                                        isDense: true,
                                        border: const OutlineInputBorder(),
                                      ),
                                      onChanged: (_) {
                                        final q = double.tryParse(
                                                qtyCtrls[i].text.trim()) ??
                                            0.0;
                                        final p = double.tryParse(
                                                priceCtrls[i].text.trim()) ??
                                            0.0;
                                        commCtrls[i].text =
                                            ((q * p) * commPct / 100.0)
                                                .toStringAsFixed(2);
                                        setModalState(() {});
                                      },
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: commCtrls[i],
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                        decimal: true),
                                decoration: InputDecoration(
                                  labelText: s.commissionPriceLabel,
                                  isDense: true,
                                  border: const OutlineInputBorder(),
                                ),
                                onChanged: (_) => setModalState(() {}),
                              ),
                            ],
                          ),
                        ),
                      ),
                    const Divider(),
                  ],
                  _SettlementRow(
                    label: s.grossSales,
                    value: '${s.currency} ${_money.format(effGross)}',
                  ),
                  _SettlementRow(
                    label: s.rcCommission,
                    value: '- ${s.currency} ${_money.format(effComm)}',
                    color: Colors.red.shade700,
                  ),
                  _SettlementRow(
                    label: s.vendorPayable90,
                    value: '${s.currency} ${_money.format(effShare)}',
                    bold: true,
                  ),
                  const Divider(),
                  TextField(
                    controller: laborCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: s.laborFee,
                      prefixText: '${s.currency} ',
                    ),
                    onChanged: (_) => setModalState(() {}),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: transportCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: s.transportFee,
                      prefixText: '${s.currency} ',
                    ),
                    onChanged: (_) => setModalState(() {}),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: notesCtrl,
                    decoration: InputDecoration(labelText: s.notes),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    s.t('ගෙවීම් ක්‍රමය (Payment Method)', 'Settlement Payment Method'),
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 6),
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
                    selected: {settlementPayMethod},
                    onSelectionChanged: (sel) =>
                        setModalState(() => settlementPayMethod = sel.first),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    settlementPayMethod == 'cash'
                        ? s.t(
                            'මුදල් (Cash) තේරූ විට Cash in Hand වෙතින් අඩු වී Other Payments වෙත එක් වේ.',
                            'Cash deducts from Cash in Hand and records in Other Payments.',
                          )
                        : s.t(
                            'බැංකු (Bank) හරහා පියවීම — Cash in Hand වෙනස් නොවේ.',
                            'Bank transfer settlement — does not deduct from Cash in Hand.',
                          ),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const Divider(),
                  _SettlementRow(
                    label: s.netPayable,
                    value: '${s.currency} ${_money.format(net)}',
                    bold: true,
                    color: Colors.green.shade800,
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(s.cancel),
              ),
              FilledButton.icon(
                icon: const Icon(Icons.check_circle_outline),
                label: Text(s.confirm),
                onPressed: idxs.isEmpty
                    ? null
                    : () async {
                        final onlyIds = splitMode == 'all'
                            ? null
                            : {
                                for (final i in idxs)
                                  if (unsettledItems[i].id != null)
                                    unsettledItems[i].id!,
                              };
                        List<SaleItem>? editedPayload;
                        if (isEditMode && idxs.isNotEmpty) {
                          editedPayload = [];
                          for (final i in idxs) {
                            final orig = unsettledItems[i];
                            final q = (double.tryParse(
                                        qtyCtrls[i].text.trim()) ??
                                    0.0)
                                .clamp(0.0, double.infinity);
                            final p = (double.tryParse(
                                        priceCtrls[i].text.trim()) ??
                                    0.0)
                                .clamp(0.0, double.infinity);
                            final line =
                                double.parse((q * p).toStringAsFixed(2));
                            final c = double.parse(
                                ((double.tryParse(commCtrls[i].text.trim()) ??
                                            0.0)
                                        .clamp(0.0, line))
                                    .toStringAsFixed(2));
                            final vAmt = double.parse(
                                (line - c).clamp(0.0, line).toStringAsFixed(2));
                            editedPayload.add(SaleItem(
                              id: orig.id,
                              saleId: orig.saleId,
                              batchId: orig.batchId,
                              batchCode: orig.batchCode,
                              vendorId: orig.vendorId,
                              vendorName: orig.vendorName,
                              fruitName: orig.fruitName,
                              weightKg: orig.pricedByBox ? orig.weightKg : q,
                              crates:
                                  orig.pricedByBox ? q.round() : orig.crates,
                              pricedByBox: orig.pricedByBox,
                              unitPrice: p,
                              lineTotal: line,
                              commissionAmount: c,
                              vendorAmount: vAmt,
                            ));
                          }
                        }
                        final result = await state.settleVendor(
                          vendor: summary.vendor,
                          laborCharge: labor,
                          transportCharge: transport,
                          paymentMethod: settlementPayMethod,
                          notes: notesCtrl.text.trim(),
                          editedItems: editedPayload,
                          onlyItemIds: onlyIds,
                        );
                        if (ctx.mounted) Navigator.pop(ctx, result);
                      },
              ),
            ],
          );
        },
      ),
    );

    if (settlement != null && mounted) {
      final rendered = await ReceiptRenderer.renderVendorSettlementReceipt(
        settlement: settlement,
        settings: state.settings,
        strings: s,
      );
      if (!mounted) return;
      await ReceiptPreviewDialog.show(
        context,
        rendered: rendered,
        title: settlement.settlementNo,
      );
    }
  }

  Future<void> _showVendorOtherChargesDialog(Vendor vendor) async {
    final state = context.read<AppState>();
    final s = state.strings;
    if (!state.isFullAccess) {
      showFullAccessRequiredDialog(
        context,
        featureName: s.t('වෙනත් ගාස්තු (Other Charges)', 'Other Charges'),
      );
      return;
    }

    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    String payMethod = 'cash';

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(
            '${s.t("වෙනත් ගාස්තු", "Other Charges")} — ${vendor.displayNameWithArea}',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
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
                const SizedBox(height: 6),
                Text(
                  payMethod == 'cash'
                      ? s.t(
                          'Cash in Hand වෙතින් අඩු වී Other Payments වෙත එක් වේ.',
                          'Deducts from Cash in Hand & adds to Other Payments.',
                        )
                      : s.t(
                          'Bank ලෙස Other Payments වෙත සටහන් වේ (Cash in Hand වෙනස් නොවේ).',
                          'Recorded as Bank in Other Payments (Cash in Hand unchanged).',
                        ),
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountCtrl,
                  autofocus: true,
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
                  controller: noteCtrl,
                  decoration: InputDecoration(
                    labelText: s.t('සටහන / විස්තරය (Note)', 'Note / Description'),
                    border: const OutlineInputBorder(),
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
                final note = noteCtrl.text.trim();
                await state.recordLaborPayment(
                  workerName:
                      '${vendor.name} — ${note.isNotEmpty ? note : s.t("වෙනත් ගාස්තු", "Other Charge")}',
                  amount: amt,
                  paymentMethod: payMethod,
                  category: 'vendor_other_charge',
                  vendorId: vendor.id,
                  vendorName: vendor.name,
                  notes: note,
                );
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: Text(s.save),
            ),
          ],
        ),
      ),
    );
    amountCtrl.dispose();
    noteCtrl.dispose();

    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            payMethod == 'cash'
                ? s.t(
                    'වෙනත් ගාස්තු Cash ලෙස සුරකින ලදී (Other Payments & Cash in Hand යාවත්කාලීන විය).',
                    'Vendor Other Charge saved as Cash (deducted from Cash in Hand & added to Other Payments).',
                  )
                : s.t(
                    'වෙනත් ගාස්තු Bank ලෙස Other Payments වෙත සුරකින ලදී.',
                    'Vendor Other Charge saved as Bank in Other Payments.',
                  ),
          ),
        ),
      );
    }
  }

  Future<void> _showClearStockDialog(FruitBatch b) async {
    final state = context.read<AppState>();
    final s = state.strings;
    final remLabel = b.isBoxes
        ? '${b.remainingCrates} ${s.unitBoxes}'
        : '${b.remainingWeightKg.toStringAsFixed(1)} Kg';
    final damageReasonCtrl = TextEditingController();

    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.cleaning_services_outlined, color: Colors.orange.shade800),
            const SizedBox(width: 8),
            Expanded(
              child: Text(s.t('තොගය ඉවත් / නාස්ති කරන්න', 'Clear Stock')),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${FruitCatalogItem.resolveForLanguage(b.fruitName, state.settings.language)} (${b.batchCode})',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                '${s.t("ඉතිරි ප්‍රමාණය", "Remaining Stock")}: $remLabel',
                style: TextStyle(
                  color: Colors.orange.shade900,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: damageReasonCtrl,
                decoration: InputDecoration(
                  labelText: s.t(
                    'නාස්ති වීමේ හේතුව (විකල්ප)',
                    'Damage Reason / Notes (Optional)',
                  ),
                  hintText: s.t('උදා: නරක් වී ඇත / තැලී ඇත', 'e.g. Spoiled / Overripe'),
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              if (!b.isPurchased)
                Text(
                  s.t(
                    '• "නාස්ති තොග ලෙස එක් කරන්න" තේරූ විට ඉතිරි තොගය වෙන්ඩර් ගිණුම් පියවීමේ බිලෙහි (Vendor Settlement Bill) සඳහන් වේ.\n• "ඉවත් කරන්න" තේරූ විට නාස්ති ලෙස සටහන් නොවී තොගය ඉවත් වේ.',
                    '• "Add as Damage" records remaining stock as Damage Stock and prints it on the Vendor Settlement Bill.\n• "Remove" clears the stock without adding damage.',
                  ),
                  style: Theme.of(context).textTheme.bodySmall,
                )
              else
                Text(
                  s.t(
                    'මිලදී ගත් තොගය නාස්ති ලෙස සටහන් කර හෝ සම්පූර්ණයෙන් ඉවත් කළ හැක.',
                    'Record remaining purchased stock as Damage or Remove it from active stocks.',
                  ),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(s.cancel),
          ),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, 'remove'),
            icon: const Icon(Icons.delete_outline, size: 18),
            label: Text(s.t('ඉවත් කරන්න', 'Remove')),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: Colors.orange.shade800),
            onPressed: () => Navigator.pop(ctx, 'damage'),
            icon: const Icon(Icons.report_problem_outlined, size: 18),
            label: Text(s.t('නාස්ති ලෙස එක් කරන්න', 'Add as Damage')),
          ),
        ],
      ),
    );

    if (choice == null || !mounted) return;
    if (choice == 'damage') {
      await state.markBatchAsDamage(
        batchId: b.id!,
        damageNotes: damageReasonCtrl.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.t(
              'නාස්ති තොග ලෙස සටහන් කරන ලදී ($remLabel). වෙන්ඩර් බිලෙහි පෙන්වනු ඇත.',
              'Recorded $remLabel as Damage Stock (will appear on Vendor Settlement Bill).',
            ),
          ),
          backgroundColor: Colors.orange.shade800,
        ),
      );
    } else if (choice == 'remove') {
      await state.clearOrRemoveBatch(b.id!);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.t('තොගය ඉවත් කරන ලදී.', 'Stock cleared / removed.'),
          ),
        ),
      );
    }
  }

  String _formatVendorRemainingStock(
      VendorUnsettledSummary sum, dynamic s) {
    final parts = <String>[];
    if (sum.remainingStockKg > 0.001) {
      parts.add('${sum.remainingStockKg.toStringAsFixed(1)} Kg');
    }
    if (sum.remainingStockBoxes > 0) {
      parts.add('${sum.remainingStockBoxes} ${s.unitBoxes}');
    }
    if (parts.isEmpty) {
      return '0';
    }
    return parts.join(' + ');
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final s = state.strings;

    final filteredVendors = state.vendorSummaries.where((sum) {
      if (_vendorSearch.trim().isEmpty) return true;
      final q = _vendorSearch.trim().toLowerCase();
      final v = sum.vendor;
      return v.name.toLowerCase().contains(q) ||
          v.area.toLowerCase().contains(q) ||
          v.phone.toLowerCase().contains(q);
    }).toList();

    final filteredBatches = state.availableBatches.where((b) {
      if (_stockSourceFilter != null && b.stockSource != _stockSourceFilter) {
        return false;
      }
      if (_stockSearch.trim().isEmpty) return true;
      final q = _stockSearch.trim().toLowerCase();
      return b.fruitName.toLowerCase().contains(q) ||
          b.batchCode.toLowerCase().contains(q) ||
          b.vendorName.toLowerCase().contains(q) ||
          b.vendorArea.toLowerCase().contains(q) ||
          b.supplierName.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(s.vendorsTitle),
        bottom: TabBar(
          controller: _tabCtrl,
          isScrollable: true,
          tabAlignment: TabAlignment.center,
          tabs: [
            Tab(text: s.navVendors),
            Tab(text: s.vendorBatches),
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (state.isFreeTier) ...[
                    const Icon(Icons.lock_outline, size: 15),
                    const SizedBox(width: 4),
                  ],
                  Text(s.settlementHistory),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: s.manageFruitList,
            icon: const Icon(Icons.eco_outlined),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const FruitListScreen()),
              );
            },
          ),
          IconButton(
            tooltip: s.addBatch,
            icon: const Icon(Icons.add_box_outlined),
            onPressed: () => _chooseStockTypeAndOpenStockIn(),
          ),
          IconButton(
            tooltip: s.addVendor,
            icon: const Icon(Icons.person_add_alt_1),
            onPressed: () => _showVendorDialog(),
          ),
        ],
      ),
      body: TabBarView(
        controller: _tabCtrl,
        children: [
          // Tab 1: Vendors & Unsettled Payables (with Search & Address in Brackets)
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
                child: TextField(
                  decoration: InputDecoration(
                    hintText: s.searchVendors,
                    prefixIcon: const Icon(Icons.search),
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _vendorSearch = v),
                ),
              ),
              Expanded(
                child: filteredVendors.isEmpty
                    ? Center(child: Text(s.noData))
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: filteredVendors.length,
                        itemBuilder: (ctx, i) {
                          final sum = filteredVendors[i];
                          final v = sum.vendor;
                          final isExpanded =
                              v.id != null && _expandedVendorIds.contains(v.id);
                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                ListTile(
                                  title: Text(
                                    v.displayNameWithArea,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.bold),
                                  ),
                                  trailing: Icon(
                                    isExpanded
                                        ? Icons.expand_less
                                        : Icons.expand_more,
                                  ),
                                  onTap: () {
                                    if (v.id == null) return;
                                    setState(() {
                                      if (isExpanded) {
                                        _expandedVendorIds.remove(v.id);
                                      } else {
                                        _expandedVendorIds
                                          ..clear()
                                          ..add(v.id!);
                                      }
                                    });
                                  },
                                ),
                                if (isExpanded)
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                        14, 0, 14, 14),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Divider(height: 8),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                v.phone.trim().isNotEmpty
                                                    ? '${s.phone}: ${v.phone}'
                                                    : s.t('දුරකථන අංකය නොමැත',
                                                        'No phone number'),
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .bodySmall,
                                              ),
                                            ),
                                            IconButton(
                                              tooltip: s.editVendor,
                                              icon: const Icon(
                                                  Icons.edit_outlined),
                                              onPressed: () =>
                                                  _showVendorDialog(existing: v),
                                            ),
                                          ],
                                        ),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              '${s.t("ඉතිරි තොග", "Stock")}: ${_formatVendorRemainingStock(sum, s)}',
                                            ),
                                            Text(
                                              '${s.netPayable}: ${s.currency} ${_money.format(sum.unsettledPayable)}',
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                color: sum.unsettledPayable > 0
                                                    ? Colors.green.shade700
                                                    : Colors.grey,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 10),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: OutlinedButton.icon(
                                                onPressed: () =>
                                                    _chooseStockTypeAndOpenStockIn(
                                                  preselectedVendor: v,
                                                ),
                                                icon: const Icon(
                                                    Icons.add_circle_outline),
                                                label: Text(s.stockIn),
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: FilledButton.icon(
                                                onPressed: state.isFreeTier
                                                    ? () =>
                                                        showFullAccessRequiredDialog(
                                                          context,
                                                          featureName: s
                                                              .vendorSettlement,
                                                        )
                                                    : (sum.unsettledItemCount > 0
                                                        ? () =>
                                                            _showSettleVendorDialog(
                                                                sum)
                                                        : null),
                                                icon: Icon(
                                                  state.isFreeTier
                                                      ? Icons.lock_outline
                                                      : Icons.payments_outlined,
                                                ),
                                                label: Text(s.vendorSettlement),
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (v.id != null &&
                                            state.vendorHasAnyStock(v.id!)) ...[
                                          const SizedBox(height: 8),
                                          SizedBox(
                                            width: double.infinity,
                                            child: OutlinedButton.icon(
                                              onPressed: () =>
                                                  _showVendorOtherChargesDialog(
                                                      v),
                                              icon: Icon(
                                                state.isFreeTier
                                                    ? Icons.lock_outline
                                                    : Icons.receipt_long_outlined,
                                              ),
                                              label: Text(
                                                s.t('වෙනත් ගාස්තු (Other Charges)',
                                                    'Other Charges'),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),

          // Tab 2: Active Stocks (Vendor Stock & Purchased Stock filter + Edit Stock)
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
                child: TextField(
                  decoration: InputDecoration(
                    hintText: s.search,
                    prefixIcon: const Icon(Icons.search),
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _stockSearch = v),
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Row(
                  children: [
                    ChoiceChip(
                      label: Text(s.logFilterAll),
                      selected: _stockSourceFilter == null,
                      onSelected: (_) =>
                          setState(() => _stockSourceFilter = null),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text(s.vendorStock),
                      selected: _stockSourceFilter == StockSource.vendor,
                      onSelected: (_) => setState(
                          () => _stockSourceFilter = StockSource.vendor),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text(s.purchasedStock),
                      selected: _stockSourceFilter == StockSource.purchased,
                      onSelected: (_) => setState(
                          () => _stockSourceFilter = StockSource.purchased),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: filteredBatches.isEmpty
                    ? Center(child: Text(s.noData))
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 88),
                        itemCount: filteredBatches.length,
                        itemBuilder: (ctx, i) {
                          final b = filteredBatches[i];
                          final ratio = b.initialQuantity > 0
                              ? (b.remainingQuantity / b.initialQuantity)
                                  .clamp(0.0, 1.0)
                              : 0.0;
                          final stockLabel = b.isBoxes
                              ? '${b.remainingCrates} / ${b.initialCrates} ${s.unitBoxes}'
                              : '${b.remainingWeightKg.toStringAsFixed(1)} / ${b.initialWeightKg.toStringAsFixed(1)} Kg';
                          final fruitDisplay =
                              FruitCatalogItem.resolveForLanguage(
                            b.fruitName,
                            state.settings.language,
                          );

                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    '$fruitDisplay${b.quality.trim().isNotEmpty ? ' [${b.quality.trim()}]' : ''} — ${b.batchCode}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: (b.isPurchased
                                                  ? Colors.indigo
                                                  : Colors.green)
                                              .withValues(alpha: 0.14),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          b.isPurchased
                                              ? s.purchasedStock
                                              : s.vendorStock,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: b.isPurchased
                                                ? Colors.indigo.shade700
                                                : Colors.green.shade800,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '${b.sourceDisplayName} • ${_dateFmt.format(b.receivedAt)}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ],
                                  ),
                                  if (b.isPurchased &&
                                      b.purchaseTotalCost > 0) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      '${s.purchaseTotalCost}: ${s.currency} ${_money.format(b.purchaseTotalCost)}',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.indigo.shade700,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 8),
                                  LinearProgressIndicator(value: ratio),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${s.t("ඉතිරි", "Remaining")}: $stockLabel',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    alignment: WrapAlignment.end,
                                    children: [
                                      OutlinedButton.icon(
                                        onPressed: () => _showStockInDialog(
                                          existingBatch: b,
                                        ),
                                        icon: const Icon(Icons.edit_outlined,
                                            size: 18),
                                        label: Text(s.editStock),
                                      ),
                                      OutlinedButton.icon(
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor:
                                              Colors.orange.shade900,
                                        ),
                                        onPressed: () =>
                                            _showClearStockDialog(b),
                                        icon: const Icon(
                                            Icons.cleaning_services_outlined,
                                            size: 18),
                                        label: Text(
                                          s.t('තොගය ඉවත් කරන්න', 'Clear Stock'),
                                        ),
                                      ),
                                    ],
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

          // Tab 3: Settlement History (Full Access Only)
          if (state.isFreeTier)
            FullAccessLockedView(
              featureTitle: s.settlementHistory,
              icon: Icons.receipt_long_outlined,
            )
          else
            FutureBuilder<List<VendorSettlement>>(
            future: DatabaseService.instance.getVendorSettlements(),
            builder: (ctx, snap) {
              if (!snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final settlements = snap.data!;
              if (settlements.isEmpty) {
                return Center(child: Text(s.noData));
              }
              return ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: settlements.length,
                itemBuilder: (ctx, i) {
                  final st = settlements[i];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      title: Text(
                        '${st.settlementNo} — ${st.vendorName}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        '${_dateFmt.format(st.settledAt)}\n${s.grossSales}: ${s.currency} ${_money.format(st.grossSales)} | ${s.rcCommission}: ${s.currency} ${_money.format(st.commissionAmount)}',
                      ),
                      isThreeLine: true,
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '${s.currency} ${_money.format(st.netPayable)}',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.green.shade700,
                            ),
                          ),
                          const Icon(Icons.print_outlined, size: 18),
                        ],
                      ),
                      onTap: () async {
                        final rendered = await ReceiptRenderer
                            .renderVendorSettlementReceipt(
                          settlement: st,
                          settings: state.settings,
                          strings: s,
                        );
                        if (!mounted) return;
                        await ReceiptPreviewDialog.show(
                          // ignore: use_build_context_synchronously
                          context,
                          rendered: rendered,
                          title: st.settlementNo,
                        );
                      },
                      onLongPress: () =>
                          PdfReportService.shareVendorSettlementPdf(
                        settlement: st,
                        settings: state.settings,
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _chooseStockTypeAndOpenStockIn(),
        icon: const Icon(Icons.add),
        label: Text(s.stockIn),
      ),
    );
  }
}

class _SettlementRow extends StatelessWidget {
  final String label;
  final String value;
  final bool bold;
  final Color? color;

  const _SettlementRow({
    required this.label,
    required this.value,
    this.bold = false,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontWeight: bold ? FontWeight.bold : FontWeight.normal,
      color: color,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: style),
          Text(value, style: style),
        ],
      ),
    );
  }
}
