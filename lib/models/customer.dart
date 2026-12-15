class Customer {
  final int? id;
  final String name;
  final String phone;
  final String shopName;
  final double creditLimit;
  final double outstandingBalance;
  final DateTime createdAt;

  const Customer({
    this.id,
    required this.name,
    required this.phone,
    required this.shopName,
    required this.creditLimit,
    this.outstandingBalance = 0.0,
    required this.createdAt,
  });

  String get displayLabel =>
      shopName.trim().isNotEmpty ? '$name ($shopName)' : name;

  bool get isOverLimit => creditLimit > 0 && outstandingBalance > creditLimit;

  Customer copyWith({
    int? id,
    String? name,
    String? phone,
    String? shopName,
    double? creditLimit,
    double? outstandingBalance,
    DateTime? createdAt,
  }) {
    return Customer(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      shopName: shopName ?? this.shopName,
      creditLimit: creditLimit ?? this.creditLimit,
      outstandingBalance: outstandingBalance ?? this.outstandingBalance,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'phone': phone,
      'shop_name': shopName,
      'credit_limit': creditLimit,
      'outstanding_balance': outstandingBalance,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory Customer.fromMap(Map<String, dynamic> map) {
    return Customer(
      id: map['id'] as int?,
      name: map['name'] as String,
      phone: (map['phone'] as String?) ?? '',
      shopName: (map['shop_name'] as String?) ?? '',
      creditLimit: (map['credit_limit'] as num?)?.toDouble() ?? 0.0,
      outstandingBalance:
          (map['outstanding_balance'] as num?)?.toDouble() ?? 0.0,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}

class CreditPayment {
  final int? id;
  final String receiptNo;
  final int customerId;
  final String customerName;
  final double amount;
  final double previousBalance;
  final double remainingBalance;
  final String notes;
  final DateTime paidAt;

  const CreditPayment({
    this.id,
    required this.receiptNo,
    required this.customerId,
    this.customerName = '',
    required this.amount,
    required this.previousBalance,
    required this.remainingBalance,
    this.notes = '',
    required this.paidAt,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'receipt_no': receiptNo,
      'customer_id': customerId,
      'amount': amount,
      'previous_balance': previousBalance,
      'remaining_balance': remainingBalance,
      'notes': notes,
      'paid_at': paidAt.toIso8601String(),
    };
  }

  factory CreditPayment.fromMap(Map<String, dynamic> map) {
    return CreditPayment(
      id: map['id'] as int?,
      receiptNo: map['receipt_no'] as String,
      customerId: map['customer_id'] as int,
      customerName: (map['customer_name'] as String?) ?? '',
      amount: (map['amount'] as num).toDouble(),
      previousBalance: (map['previous_balance'] as num).toDouble(),
      remainingBalance: (map['remaining_balance'] as num).toDouble(),
      notes: (map['notes'] as String?) ?? '',
      paidAt: DateTime.parse(map['paid_at'] as String),
    );
  }
}

/// Manual / pre-existing Old Credit entry recorded under Customers & Credit Log.
class OldCreditEntry {
  final int? id;
  final String entryNo;
  final int customerId;
  final String customerName;
  final double amount;
  final String notes;
  final DateTime recordedAt;

  const OldCreditEntry({
    this.id,
    required this.entryNo,
    required this.customerId,
    this.customerName = '',
    required this.amount,
    this.notes = '',
    required this.recordedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'entry_no': entryNo,
      'customer_id': customerId,
      'amount': amount,
      'notes': notes,
      'recorded_at': recordedAt.toIso8601String(),
    };
  }

  factory OldCreditEntry.fromMap(Map<String, dynamic> map) {
    return OldCreditEntry(
      id: map['id'] as int?,
      entryNo: (map['entry_no'] as String?) ?? '',
      customerId: (map['customer_id'] as num).toInt(),
      customerName: (map['customer_name'] as String?) ?? '',
      amount: (map['amount'] as num).toDouble(),
      notes: (map['notes'] as String?) ?? '',
      recordedAt: DateTime.parse(map['recorded_at'] as String),
    );
  }
}
