import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/fruit_catalog_item.dart';
import '../providers/app_state.dart';

class FruitListScreen extends StatefulWidget {
  const FruitListScreen({super.key});

  @override
  State<FruitListScreen> createState() => _FruitListScreenState();
}

class _FruitListScreenState extends State<FruitListScreen> {
  String _search = '';

  Future<void> _showFruitDialog({FruitCatalogItem? existing}) async {
    final state = context.read<AppState>();
    final s = state.strings;
    final siCtrl = TextEditingController(text: existing?.nameSi ?? '');
    final enCtrl = TextEditingController(text: existing?.nameEn ?? '');

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? s.addFruit : s.editFruit),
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
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: enCtrl,
                decoration: InputDecoration(
                  labelText: s.fruitNameEn,
                  hintText: 'e.g. Mango (Karthakolomban)',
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
              final si = siCtrl.text.trim();
              final en = enCtrl.text.trim();
              if (si.isEmpty && en.isEmpty) return;
              try {
                if (existing == null) {
                  await state.addFruit(nameSi: si, nameEn: en);
                } else {
                  await state.updateFruit(existing.copyWith(
                    name: FruitCatalogItem.combineNames(si, en),
                    nameSi: si,
                    nameEn: en,
                  ));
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
      ),
    );
  }

  Future<void> _confirmDelete(FruitCatalogItem item) async {
    final state = context.read<AppState>();
    final s = state.strings;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.delete),
        content: Text(
          '${s.deleteFruitConfirm}\n\n${item.localizedName(state.settings.language)}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(s.delete),
          ),
        ],
      ),
    );
    if (ok == true && item.id != null) {
      await state.deleteFruit(item.id!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final s = state.strings;
    final lang = state.settings.language;

    final filtered = state.fruits.where((f) {
      if (_search.trim().isEmpty) return true;
      final q = _search.trim().toLowerCase();
      return f.name.toLowerCase().contains(q) ||
          f.nameSi.toLowerCase().contains(q) ||
          f.nameEn.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(s.manageFruitList),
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
                      final item = filtered[i];
                      final primary = item.localizedName(lang);
                      final hasBoth = item.nameSi.trim().isNotEmpty &&
                          item.nameEn.trim().isNotEmpty;
                      final secondary = hasBoth
                          ? (s.isSi ? item.nameEn.trim() : item.nameSi.trim())
                          : null;

                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: const CircleAvatar(
                            child: Icon(Icons.eco_outlined),
                          ),
                          title: Text(
                            primary,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: secondary != null ? Text(secondary) : null,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: s.edit,
                                icon: const Icon(Icons.edit_outlined),
                                onPressed: () =>
                                    _showFruitDialog(existing: item),
                              ),
                              IconButton(
                                tooltip: s.delete,
                                icon: const Icon(
                                  Icons.delete_outline,
                                  color: Colors.red,
                                ),
                                onPressed: () => _confirmDelete(item),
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
        onPressed: () => _showFruitDialog(),
        icon: const Icon(Icons.add),
        label: Text(s.addFruit),
      ),
    );
  }
}
