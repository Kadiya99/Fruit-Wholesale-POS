enum StockUnit {
  kg('kg'),
  boxes('boxes');

  final String dbValue;
  const StockUnit(this.dbValue);

  static StockUnit fromDb(String? value) {
    return value == 'boxes' ? StockUnit.boxes : StockUnit.kg;
  }
}

class FruitBatch {
  final int? id;
  final String batchCode;
  final int vendorId;
  final String vendorName;
  final String vendorArea;
  final String fruitName;
  final StockUnit stockUnit;
  final double initialWeightKg;
  final double remainingWeightKg;
  final int initialCrates;
  final int remainingCrates;
  final String notes;
  final bool isClosed;
  final DateTime receivedAt;

  const FruitBatch({
    this.id,
    required this.batchCode,
    required this.vendorId,
    this.vendorName = '',
    this.vendorArea = '',
    required this.fruitName,
    this.stockUnit = StockUnit.kg,
    required this.initialWeightKg,
    required this.remainingWeightKg,
    this.initialCrates = 0,
    this.remainingCrates = 0,
    this.notes = '',
    this.isClosed = false,
    required this.receivedAt,
  });

  bool get isBoxes => stockUnit == StockUnit.boxes;

  double get initialQuantity =>
      isBoxes ? initialCrates.toDouble() : initialWeightKg;

  double get remainingQuantity =>
      isBoxes ? remainingCrates.toDouble() : remainingWeightKg;

  bool get hasRemainingStock =>
      !isClosed && (isBoxes ? remainingCrates > 0 : remainingWeightKg > 0.001);

  String get vendorDisplayName =>
      vendorArea.trim().isNotEmpty ? '$vendorName (${vendorArea.trim()})' : vendorName;

  double get soldWeightKg =>
      (initialWeightKg - remainingWeightKg).clamp(0.0, initialWeightKg);

  FruitBatch copyWith({
    int? id,
    String? batchCode,
    int? vendorId,
    String? vendorName,
    String? vendorArea,
    String? fruitName,
    StockUnit? stockUnit,
    double? initialWeightKg,
    double? remainingWeightKg,
    int? initialCrates,
    int? remainingCrates,
    String? notes,
    bool? isClosed,
    DateTime? receivedAt,
  }) {
    return FruitBatch(
      id: id ?? this.id,
      batchCode: batchCode ?? this.batchCode,
      vendorId: vendorId ?? this.vendorId,
      vendorName: vendorName ?? this.vendorName,
      vendorArea: vendorArea ?? this.vendorArea,
      fruitName: fruitName ?? this.fruitName,
      stockUnit: stockUnit ?? this.stockUnit,
      initialWeightKg: initialWeightKg ?? this.initialWeightKg,
      remainingWeightKg: remainingWeightKg ?? this.remainingWeightKg,
      initialCrates: initialCrates ?? this.initialCrates,
      remainingCrates: remainingCrates ?? this.remainingCrates,
      notes: notes ?? this.notes,
      isClosed: isClosed ?? this.isClosed,
      receivedAt: receivedAt ?? this.receivedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'batch_code': batchCode,
      'vendor_id': vendorId,
      'fruit_name': fruitName,
      'stock_unit': stockUnit.dbValue,
      'initial_weight_kg': initialWeightKg,
      'remaining_weight_kg': remainingWeightKg,
      'initial_crates': initialCrates,
      'remaining_crates': remainingCrates,
      'notes': notes,
      'is_closed': isClosed ? 1 : 0,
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
      stockUnit: StockUnit.fromDb(map['stock_unit'] as String?),
      initialWeightKg: (map['initial_weight_kg'] as num).toDouble(),
      remainingWeightKg: (map['remaining_weight_kg'] as num).toDouble(),
      initialCrates: (map['initial_crates'] as num?)?.toInt() ?? 0,
      remainingCrates: (map['remaining_crates'] as num?)?.toInt() ?? 0,
      notes: (map['notes'] as String?) ?? '',
      isClosed: ((map['is_closed'] as num?)?.toInt() ?? 0) == 1,
      receivedAt: DateTime.parse(map['received_at'] as String),
    );
  }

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
