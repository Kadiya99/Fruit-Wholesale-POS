class LaborPayment {
  final int? id;
  final String voucherNo;
  final String workerName;
  final double amount;
  final String paymentMethod; // 'cash' | 'bank'
  final String category; // 'other' | 'vendor_labor' | 'vendor_other_charge' | 'vendor_settlement'
  final int? vendorId;
  final String vendorName;
  final int? settlementId;
  final String notes;
  final DateTime paidAt;

  const LaborPayment({
    this.id,
    required this.voucherNo,
    required this.workerName,
    required this.amount,
    this.paymentMethod = 'cash',
    this.category = 'other',
    this.vendorId,
    this.vendorName = '',
    this.settlementId,
    this.notes = '',
    required this.paidAt,
  });

  bool get isBank => paymentMethod == 'bank';
  bool get isCash => paymentMethod != 'bank';
  bool get isVendorLabor => category == 'vendor_labor';
  bool get isVendorOtherCharge => category == 'vendor_other_charge';
  bool get isVendorSettlement => category == 'vendor_settlement';

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'voucher_no': voucherNo,
      'worker_name': workerName,
      'amount': amount,
      'payment_method': paymentMethod,
      'category': category,
      'vendor_id': vendorId,
      'vendor_name': vendorName,
      'settlement_id': settlementId,
      'notes': notes,
      'paid_at': paidAt.toIso8601String(),
    };
  }

  factory LaborPayment.fromMap(Map<String, dynamic> map) {
    return LaborPayment(
      id: map['id'] as int?,
      voucherNo: map['voucher_no'] as String,
      workerName: map['worker_name'] as String,
      amount: (map['amount'] as num).toDouble(),
      paymentMethod: (map['payment_method'] as String?) ?? 'cash',
      category: (map['category'] as String?) ?? 'other',
      vendorId: (map['vendor_id'] as num?)?.toInt(),
      vendorName: (map['vendor_name'] as String?) ?? '',
      settlementId: (map['settlement_id'] as num?)?.toInt(),
      notes: (map['notes'] as String?) ?? '',
      paidAt: DateTime.parse(map['paid_at'] as String),
    );
  }
}
