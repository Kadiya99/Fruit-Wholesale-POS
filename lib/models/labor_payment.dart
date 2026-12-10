class LaborPayment {
  final int? id;
  final String voucherNo;
  final String workerName;
  final double amount;
  final String notes;
  final DateTime paidAt;

  const LaborPayment({
    this.id,
    required this.voucherNo,
    required this.workerName,
    required this.amount,
    this.notes = '',
    required this.paidAt,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'voucher_no': voucherNo,
      'worker_name': workerName,
      'amount': amount,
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
      notes: (map['notes'] as String?) ?? '',
      paidAt: DateTime.parse(map['paid_at'] as String),
    );
  }
}
