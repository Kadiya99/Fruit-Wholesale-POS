import 'fruit_batch.dart';
import 'sale.dart';
import 'sale_return.dart';

class VendorSettlement {
  final int? id;
  final String settlementNo;
  final int vendorId;
  final String vendorName;
  final int? batchId;
  final String? batchCode;
  final double grossSales;
  final double commissionAmount;
  final double laborCharge;
  final double transportCharge;
  final double netPayable;
  final String paymentMethod; // 'cash' | 'bank'
  final String notes;
  final DateTime settledAt;
  final List<SaleItem> items;
  final List<SaleReturn> returns;
  final List<FruitBatch> damagedBatches;

  const VendorSettlement({
    this.id,
    required this.settlementNo,
    required this.vendorId,
    this.vendorName = '',
    this.batchId,
    this.batchCode,
    required this.grossSales,
    required this.commissionAmount,
    this.laborCharge = 0.0,
    this.transportCharge = 0.0,
    required this.netPayable,
    this.paymentMethod = 'cash',
    this.notes = '',
    required this.settledAt,
    this.items = const [],
    this.returns = const [],
    this.damagedBatches = const [],
  });

  int get totalBoxesSold {
    final sold = items.fold<int>(0, (sum, i) => sum + i.crates);
    final ret = returns.fold<int>(0, (sum, r) => sum + r.crates);
    return (sold - ret).clamp(0, sold);
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'settlement_no': settlementNo,
      'vendor_id': vendorId,
      'batch_id': batchId,
      'gross_sales': grossSales,
      'commission_amount': commissionAmount,
      'labor_charge': laborCharge,
      'transport_charge': transportCharge,
      'net_payable': netPayable,
      'payment_method': paymentMethod,
      'notes': notes,
      'settled_at': settledAt.toIso8601String(),
    };
  }

  factory VendorSettlement.fromMap(
    Map<String, dynamic> map, {
    List<SaleItem> items = const [],
    List<SaleReturn> returns = const [],
    List<FruitBatch> damagedBatches = const [],
  }) {
    return VendorSettlement(
      id: map['id'] as int?,
      settlementNo: map['settlement_no'] as String,
      vendorId: map['vendor_id'] as int,
      vendorName: (map['vendor_name'] as String?) ?? '',
      batchId: map['batch_id'] as int?,
      batchCode: map['batch_code'] as String?,
      grossSales: (map['gross_sales'] as num).toDouble(),
      commissionAmount: (map['commission_amount'] as num).toDouble(),
      laborCharge: (map['labor_charge'] as num?)?.toDouble() ?? 0.0,
      transportCharge: (map['transport_charge'] as num?)?.toDouble() ?? 0.0,
      netPayable: (map['net_payable'] as num).toDouble(),
      paymentMethod: (map['payment_method'] as String?) ?? 'cash',
      notes: (map['notes'] as String?) ?? '',
      settledAt: DateTime.parse(map['settled_at'] as String),
      items: items,
      returns: returns,
      damagedBatches: damagedBatches,
    );
  }
}
