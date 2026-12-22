import 'dart:convert';

import '../services/receipt_renderer.dart';

class NonStockBillRecord {
  final int? id;
  final String customerName;
  final String notes;
  final List<NonStockBillItem> items;
  final double totalAmount;
  final int totalBoxes;
  final DateTime createdAt;

  const NonStockBillRecord({
    this.id,
    this.customerName = '',
    this.notes = '',
    required this.items,
    required this.totalAmount,
    this.totalBoxes = 0,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    final encodedItems = jsonEncode(
      items
          .map((i) => {
                'item_name': i.itemName,
                'quantity': i.quantity,
                'unit_price': i.unitPrice,
                'boxes': i.boxes,
              })
          .toList(),
    );
    return {
      if (id != null) 'id': id,
      'customer_name': customerName,
      'notes': notes,
      'items_json': encodedItems,
      'total_amount': totalAmount,
      'total_boxes': totalBoxes,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory NonStockBillRecord.fromMap(Map<String, dynamic> map) {
    final parsedItems = <NonStockBillItem>[];
    final rawJson = (map['items_json'] as String?) ?? '[]';
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is List) {
        for (final entry in decoded) {
          if (entry is Map) {
            parsedItems.add(NonStockBillItem(
              itemName: (entry['item_name'] ?? '').toString(),
              quantity: (entry['quantity'] as num?)?.toDouble() ?? 0.0,
              unitPrice: (entry['unit_price'] as num?)?.toDouble() ?? 0.0,
              boxes: (entry['boxes'] as num?)?.toInt() ?? 0,
            ));
          }
        }
      }
    } catch (_) {}

    return NonStockBillRecord(
      id: map['id'] as int?,
      customerName: (map['customer_name'] as String?) ?? '',
      notes: (map['notes'] as String?) ?? '',
      items: parsedItems,
      totalAmount: (map['total_amount'] as num?)?.toDouble() ?? 0.0,
      totalBoxes: (map['total_boxes'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}
