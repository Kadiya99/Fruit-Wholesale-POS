enum StockUnit {
  kg('kg'),
  boxes('boxes');

  final String dbValue;
  const StockUnit(this.dbValue);

  static StockUnit fromDb(String? value) {
    return value == 'boxes' ? StockUnit.boxes : StockUnit.kg;
  }
}

enum StockSource {
  vendor('vendor'),
  purchased('purchased');

  final String dbValue;
  const StockSource(this.dbValue);

  static StockSource fromDb(String? value) {
    return value == 'purchased' ? StockSource.purchased : StockSource.vendor;
  }
}

class FruitBatch {
  final int? id;
  final String batchCode;
  final int vendorId;
  final String vendorName;
  final String vendorArea;
  final String fruitName;
  final String quality;
  final StockUnit stockUnit;
  final StockSource stockSource;
  final double purchaseUnitCost;
  final double purchaseTotalCost;
  final String supplierName;
  final double initialWeightKg;
  final double remainingWeightKg;
  final int initialCrates;
  final int remainingCrates;
  final String notes;
  final bool isClosed;
  final double damagedWeightKg;
  final int damagedCrates;
  final String damageNotes;
  final int? damageSettlementId;
  final DateTime receivedAt;

  const FruitBatch({
    this.id,
    required this.batchCode,
    required this.vendorId,
    this.vendorName = '',
    this.vendorArea = '',
    required this.fruitName,
    this.quality = '',
    this.stockUnit = StockUnit.kg,
    this.stockSource = StockSource.vendor,
    this.purchaseUnitCost = 0.0,
    this.purchaseTotalCost = 0.0,
    this.supplierName = '',
    required this.initialWeightKg,
    required this.remainingWeightKg,
    this.initialCrates = 0,
    this.remainingCrates = 0,
    this.notes = '',
    this.isClosed = false,
    this.damagedWeightKg = 0.0,
    this.damagedCrates = 0,
    this.damageNotes = '',
    this.damageSettlementId,
    required this.receivedAt,
  });

  bool get isBoxes => stockUnit == StockUnit.boxes;
  bool get isPurchased => stockSource == StockSource.purchased;
  bool get isVendorStock => stockSource == StockSource.vendor;
  bool get hasDamage => isBoxes ? damagedCrates > 0 : damagedWeightKg > 0.001;

  double get initialQuantity =>
      isBoxes ? initialCrates.toDouble() : initialWeightKg;

  double get remainingQuantity =>
      isBoxes ? remainingCrates.toDouble() : remainingWeightKg;

  bool get hasRemainingStock =>
      !isClosed && (isBoxes ? remainingCrates > 0 : remainingWeightKg > 0.001);

  String get vendorDisplayName =>
      vendorArea.trim().isNotEmpty ? '$vendorName (${vendorArea.trim()})' : vendorName;

  String get sourceDisplayName =>
      supplierName.trim().isNotEmpty ? supplierName.trim() : vendorDisplayName;

  double get soldWeightKg =>
      (initialWeightKg - remainingWeightKg).clamp(0.0, initialWeightKg);

  FruitBatch copyWith({
    int? id,
    String? batchCode,
    int? vendorId,
    String? vendorName,
    String? vendorArea,
    String? fruitName,
    String? quality,
    StockUnit? stockUnit,
    StockSource? stockSource,
    double? purchaseUnitCost,
    double? purchaseTotalCost,
    String? supplierName,
    double? initialWeightKg,
    double? remainingWeightKg,
    int? initialCrates,
    int? remainingCrates,
    String? notes,
    bool? isClosed,
    double? damagedWeightKg,
    int? damagedCrates,
    String? damageNotes,
    int? damageSettlementId,
    DateTime? receivedAt,
  }) {
    return FruitBatch(
      id: id ?? this.id,
      batchCode: batchCode ?? this.batchCode,
      vendorId: vendorId ?? this.vendorId,
      vendorName: vendorName ?? this.vendorName,
      vendorArea: vendorArea ?? this.vendorArea,
      fruitName: fruitName ?? this.fruitName,
      quality: quality ?? this.quality,
      stockUnit: stockUnit ?? this.stockUnit,
      stockSource: stockSource ?? this.stockSource,
      purchaseUnitCost: purchaseUnitCost ?? this.purchaseUnitCost,
      purchaseTotalCost: purchaseTotalCost ?? this.purchaseTotalCost,
      supplierName: supplierName ?? this.supplierName,
      initialWeightKg: initialWeightKg ?? this.initialWeightKg,
      remainingWeightKg: remainingWeightKg ?? this.remainingWeightKg,
      initialCrates: initialCrates ?? this.initialCrates,
      remainingCrates: remainingCrates ?? this.remainingCrates,
      notes: notes ?? this.notes,
      isClosed: isClosed ?? this.isClosed,
      damagedWeightKg: damagedWeightKg ?? this.damagedWeightKg,
      damagedCrates: damagedCrates ?? this.damagedCrates,
      damageNotes: damageNotes ?? this.damageNotes,
      damageSettlementId: damageSettlementId ?? this.damageSettlementId,
      receivedAt: receivedAt ?? this.receivedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'batch_code': batchCode,
      'vendor_id': vendorId,
      'fruit_name': fruitName,
      'quality': quality,
      'stock_unit': stockUnit.dbValue,
      'stock_source': stockSource.dbValue,
      'purchase_unit_cost': purchaseUnitCost,
      'purchase_total_cost': purchaseTotalCost,
      'supplier_name': supplierName,
      'initial_weight_kg': initialWeightKg,
      'remaining_weight_kg': remainingWeightKg,
      'initial_crates': initialCrates,
      'remaining_crates': remainingCrates,
      'notes': notes,
      'is_closed': isClosed ? 1 : 0,
      'damaged_weight_kg': damagedWeightKg,
      'damaged_crates': damagedCrates,
      'damage_notes': damageNotes,
      'damage_settlement_id': damageSettlementId,
      'received_at': receivedAt.toIso8601String(),
    };
  }

  factory FruitBatch.fromMap(Map<String, dynamic> map) {
    return FruitBatch(
      id: map['id'] as int?,
      batchCode: map['batch_code'] as String,
      vendorId: map['vendor_id'] as int,
      vendorName: (map['vendor_name'] as String?) ?? '',
      vendorArea: (map['vendor_area'] as String?) ?? '',
      fruitName: map['fruit_name'] as String,
      quality: (map['quality'] as String?) ?? '',
      stockUnit: StockUnit.fromDb(map['stock_unit'] as String?),
      stockSource: StockSource.fromDb(map['stock_source'] as String?),
      purchaseUnitCost: (map['purchase_unit_cost'] as num?)?.toDouble() ?? 0.0,
      purchaseTotalCost:
          (map['purchase_total_cost'] as num?)?.toDouble() ?? 0.0,
      supplierName: (map['supplier_name'] as String?) ?? '',
      initialWeightKg: (map['initial_weight_kg'] as num).toDouble(),
      remainingWeightKg: (map['remaining_weight_kg'] as num).toDouble(),
      initialCrates: (map['initial_crates'] as num?)?.toInt() ?? 0,
      remainingCrates: (map['remaining_crates'] as num?)?.toInt() ?? 0,
      notes: (map['notes'] as String?) ?? '',
      isClosed: ((map['is_closed'] as num?)?.toInt() ?? 0) == 1,
      damagedWeightKg: (map['damaged_weight_kg'] as num?)?.toDouble() ?? 0.0,
      damagedCrates: (map['damaged_crates'] as num?)?.toInt() ?? 0,
      damageNotes: (map['damage_notes'] as String?) ?? '',
      damageSettlementId: (map['damage_settlement_id'] as num?)?.toInt(),
      receivedAt: DateTime.parse(map['received_at'] as String),
    );
  }

  static const List<String> qualityOptions = [
    '',
    'Grade A',
    'Grade B',
    'Grade C',
    'Ripe',
    'Raw',
  ];

  static const List<String> commonFruitSuggestions = [
    'අඹ (කර්තකොලොම්බන්) / Mango (Karthakolomban)',
    'අඹ (විලාඩ්) / Mango (Willard)',
    'කෙසෙල් (ඇඹුල්) / Banana (Ambul)',
    'කෙසෙල් (කෝලිකුට්ටු) / Banana (Kolikuttu)',
    'කෙසෙල් (සීනි) / Banana (Seeni)',
    'ගස්ලබු (රෙඩ් ලේඩි) / Papaya (Red Lady)',
    'අන්නාසි / Pineapple',
    'දොඩම් / Orange',
    'කොමඩු / Watermelon',
    'අලිගැටපේර / Avocado',
    'පේර / Guava',
  ];
}
