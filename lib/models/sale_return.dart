enum ReturnRefundMode {
  cash('cash'),
  reduceCredit('reduce_credit');

  final String dbValue;
  const ReturnRefundMode(this.dbValue);

  static ReturnRefundMode fromDb(String val) {
    return ReturnRefundMode.values.firstWhere(
      (e) => e.dbValue == val,
      orElse: () => ReturnRefundMode.cash,
    );
  }
}

class SaleReturn {
  final int? id;
  final String returnNo;
  final int saleId;
  final String invoiceNo;
  final int saleItemId;
  final int batchId;
  final String batchCode;
  final int vendorId;
  final String vendorName;
  final int? customerId;
  final String customerName;
  final String fruitName;
  final double weightKg;
  final int crates;
  final double unitPrice;
  final double returnAmount;
  final double commissionReversed;
  final double vendorDeducted;
  final ReturnRefundMode refundMode;
  final bool restockBatch;
  final String reason;
  final int? settlementId;
  final DateTime createdAt;

  const SaleReturn({
    this.id,
    required this.returnNo,
    required this.saleId,
    required this.invoiceNo,
    required this.saleItemId,
    required this.batchId,
    required this.batchCode,
    required this.vendorId,
    this.vendorName = '',
    this.customerId,
    required this.customerName,
    required this.fruitName,
    required this.weightKg,
    this.crates = 0,
    required this.unitPrice,
    required this.returnAmount,
    required this.commissionReversed,
    required this.vendorDeducted,
    required this.refundMode,
    this.restockBatch = true,
    this.reason = '',
    this.settlementId,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'return_no': returnNo,
      'sale_id': saleId,
      'invoice_no': invoiceNo,
      'sale_item_id': saleItemId,
      'batch_id': batchId,
      'batch_code': batchCode,
      'vendor_id': vendorId,
      'customer_id': customerId,
      'customer_name': customerName,
      'fruit_name': fruitName,
      'weight_kg': weightKg,
      'crates': crates,
      'unit_price': unitPrice,
      'return_amount': returnAmount,
      'commission_reversed': commissionReversed,
      'vendor_deducted': vendorDeducted,
      'refund_mode': refundMode.dbValue,
      'restock_batch': restockBatch ? 1 : 0,
      'reason': reason,
      'settlement_id': settlementId,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory SaleReturn.fromMap(Map<String, dynamic> map) {
    return SaleReturn(
      id: map['id'] as int?,
      returnNo: map['return_no'] as String,
      saleId: map['sale_id'] as int,
      invoiceNo: map['invoice_no'] as String,
      saleItemId: map['sale_item_id'] as int,
      batchId: map['batch_id'] as int,
      batchCode: map['batch_code'] as String,
      vendorId: map['vendor_id'] as int,
      vendorName: (map['vendor_name'] as String?) ?? '',
      customerId: map['customer_id'] as int?,
      customerName: map['customer_name'] as String,
      fruitName: map['fruit_name'] as String,
      weightKg: (map['weight_kg'] as num).toDouble(),
      crates: (map['crates'] as num?)?.toInt() ?? 0,
      unitPrice: (map['unit_price'] as num).toDouble(),
      returnAmount: (map['return_amount'] as num).toDouble(),
      commissionReversed: (map['commission_reversed'] as num).toDouble(),
      vendorDeducted: (map['vendor_deducted'] as num).toDouble(),
      refundMode: ReturnRefundMode.fromDb(map['refund_mode'] as String),
      restockBatch: ((map['restock_batch'] as num?)?.toInt() ?? 1) == 1,
      reason: (map['reason'] as String?) ?? '',
      settlementId: map['settlement_id'] as int?,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}
