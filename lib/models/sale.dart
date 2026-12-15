enum PaymentMode {
  cash('cash'),
  credit('credit'),
  partial('partial'),
  bank('bank');

  final String dbValue;
  const PaymentMode(this.dbValue);

  static PaymentMode fromDb(String value) {
    return PaymentMode.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => PaymentMode.cash,
    );
  }
}

class SaleItem {
  final int? id;
  final int? saleId;
  final int batchId;
  final String batchCode;
  final int vendorId;
  final String vendorName;
  final String fruitName;
  final double weightKg;
  final int crates;
  final bool pricedByBox;
  final double unitPrice;
  final double lineTotal;
  final double commissionAmount;
  final double vendorAmount;
  final int? settlementId;

  const SaleItem({
    this.id,
    this.saleId,
    required this.batchId,
    required this.batchCode,
    required this.vendorId,
    this.vendorName = '',
    required this.fruitName,
    required this.weightKg,
    this.crates = 0,
    this.pricedByBox = false,
    required this.unitPrice,
    required this.lineTotal,
    required this.commissionAmount,
    required this.vendorAmount,
    this.settlementId,
  });

  SaleItem copyWith({
    int? id,
    int? saleId,
    int? batchId,
    String? batchCode,
    int? vendorId,
    String? vendorName,
    String? fruitName,
    double? weightKg,
    int? crates,
    bool? pricedByBox,
    double? unitPrice,
    double? lineTotal,
    double? commissionAmount,
    double? vendorAmount,
    int? settlementId,
  }) {
    return SaleItem(
      id: id ?? this.id,
      saleId: saleId ?? this.saleId,
      batchId: batchId ?? this.batchId,
      batchCode: batchCode ?? this.batchCode,
      vendorId: vendorId ?? this.vendorId,
      vendorName: vendorName ?? this.vendorName,
      fruitName: fruitName ?? this.fruitName,
      weightKg: weightKg ?? this.weightKg,
      crates: crates ?? this.crates,
      pricedByBox: pricedByBox ?? this.pricedByBox,
      unitPrice: unitPrice ?? this.unitPrice,
      lineTotal: lineTotal ?? this.lineTotal,
      commissionAmount: commissionAmount ?? this.commissionAmount,
      vendorAmount: vendorAmount ?? this.vendorAmount,
      settlementId: settlementId ?? this.settlementId,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      if (saleId != null) 'sale_id': saleId,
      'batch_id': batchId,
      'batch_code': batchCode,
      'vendor_id': vendorId,
      'fruit_name': fruitName,
      'weight_kg': weightKg,
      'crates': crates,
      'priced_by_box': pricedByBox ? 1 : 0,
      'unit_price': unitPrice,
      'line_total': lineTotal,
      'commission_amount': commissionAmount,
      'vendor_amount': vendorAmount,
      'settlement_id': settlementId,
    };
  }

  factory SaleItem.fromMap(Map<String, dynamic> map) {
    final w = (map['weight_kg'] as num).toDouble();
    final c = (map['crates'] as num?)?.toInt() ?? 0;
    final rawPricedByBox = map['priced_by_box'];
    final pricedByBox = rawPricedByBox != null
        ? ((rawPricedByBox as num).toInt() == 1)
        : (w <= 0.001 && c > 0);
    return SaleItem(
      id: map['id'] as int?,
      saleId: map['sale_id'] as int?,
      batchId: map['batch_id'] as int,
      batchCode: map['batch_code'] as String,
      vendorId: map['vendor_id'] as int,
      vendorName: (map['vendor_name'] as String?) ?? '',
      fruitName: map['fruit_name'] as String,
      weightKg: w,
      crates: c,
      pricedByBox: pricedByBox,
      unitPrice: (map['unit_price'] as num).toDouble(),
      lineTotal: (map['line_total'] as num).toDouble(),
      commissionAmount: (map['commission_amount'] as num).toDouble(),
      vendorAmount: (map['vendor_amount'] as num).toDouble(),
      settlementId: map['settlement_id'] as int?,
    );
  }
}

class Sale {
  final int? id;
  final String invoiceNo;
  final int? customerId;
  final String customerName;
  final PaymentMode paymentMode;
  final bool isCheque;
  final String chequeNo;
  final bool includePreviousBalance;
  final double previousCustomerBalance;
  final double laborCharge;
  final double transportCharge;
  final double discount;
  final double totalAmount;
  final double paidAmount;
  final double balanceAmount;
  final double settledCreditAmount;
  final double commissionTotal;
  final String notes;
  final DateTime createdAt;
  final List<SaleItem> items;

  const Sale({
    this.id,
    required this.invoiceNo,
    this.customerId,
    required this.customerName,
    required this.paymentMode,
    this.isCheque = false,
    this.chequeNo = '',
    this.includePreviousBalance = false,
    this.previousCustomerBalance = 0.0,
    this.laborCharge = 0.0,
    this.transportCharge = 0.0,
    this.discount = 0.0,
    required this.totalAmount,
    required this.paidAmount,
    required this.balanceAmount,
    this.settledCreditAmount = 0.0,
    required this.commissionTotal,
    this.notes = '',
    required this.createdAt,
    this.items = const [],
  });

  double get itemsSubtotal =>
      items.fold<double>(0.0, (sum, item) => sum + item.lineTotal);

  int get totalBoxes =>
      items.fold<int>(0, (sum, item) => sum + item.crates);

  /// Remaining unpaid balance on this bill after subsequent customer credit settlements.
  double get remainingBalance =>
      (balanceAmount - settledCreditAmount).clamp(0.0, balanceAmount);

  /// Total amount paid on this bill (initial paid + later credit settlements).
  double get effectivePaidAmount =>
      (paidAmount + settledCreditAmount).clamp(0.0, totalAmount);

  bool get isCreditSettled =>
      balanceAmount > 0.001 && remainingBalance <= 0.001;

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'invoice_no': invoiceNo,
      'customer_id': customerId,
      'customer_name': customerName,
      'payment_mode': paymentMode.dbValue,
      'is_cheque': isCheque ? 1 : 0,
      'cheque_no': chequeNo,
      'include_previous_balance': includePreviousBalance ? 1 : 0,
      'previous_customer_balance': previousCustomerBalance,
      'labor_charge': laborCharge,
      'transport_charge': transportCharge,
      'discount': discount,
      'total_amount': totalAmount,
      'paid_amount': paidAmount,
      'balance_amount': balanceAmount,
      'settled_credit_amount': settledCreditAmount,
      'commission_total': commissionTotal,
      'notes': notes,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory Sale.fromMap(Map<String, dynamic> map, {List<SaleItem> items = const []}) {
    return Sale(
      id: map['id'] as int?,
      invoiceNo: map['invoice_no'] as String,
      customerId: map['customer_id'] as int?,
      customerName: map['customer_name'] as String,
      paymentMode: PaymentMode.fromDb(map['payment_mode'] as String),
      isCheque: ((map['is_cheque'] as num?)?.toInt() ?? 0) == 1 ||
          map['is_cheque'] == true,
      chequeNo: (map['cheque_no'] as String?) ?? '',
      includePreviousBalance:
          ((map['include_previous_balance'] as num?)?.toInt() ?? 0) == 1 ||
              map['include_previous_balance'] == true,
      previousCustomerBalance:
          (map['previous_customer_balance'] as num?)?.toDouble() ?? 0.0,
      laborCharge: (map['labor_charge'] as num?)?.toDouble() ?? 0.0,
      transportCharge: (map['transport_charge'] as num?)?.toDouble() ?? 0.0,
      discount: (map['discount'] as num?)?.toDouble() ?? 0.0,
      totalAmount: (map['total_amount'] as num).toDouble(),
      paidAmount: (map['paid_amount'] as num).toDouble(),
      balanceAmount: (map['balance_amount'] as num).toDouble(),
      settledCreditAmount:
          (map['settled_credit_amount'] as num?)?.toDouble() ?? 0.0,
      commissionTotal: (map['commission_total'] as num).toDouble(),
      notes: (map['notes'] as String?) ?? '',
      createdAt: DateTime.parse(map['created_at'] as String),
      items: items,
    );
  }
}
