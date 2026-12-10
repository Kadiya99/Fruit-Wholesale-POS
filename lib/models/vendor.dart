class Vendor {
  final int? id;
  final String name;
  final String phone;
  final String area;
  final DateTime createdAt;

  const Vendor({
    this.id,
    required this.name,
    required this.phone,
    required this.area,
    required this.createdAt,
  });

  String get displayNameWithArea =>
      area.trim().isNotEmpty ? '$name (${area.trim()})' : name;

  Vendor copyWith({
    int? id,
    String? name,
    String? phone,
    String? area,
    DateTime? createdAt,
  }) {
    return Vendor(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      area: area ?? this.area,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'phone': phone,
      'area': area,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory Vendor.fromMap(Map<String, dynamic> map) {
    return Vendor(
      id: map['id'] as int?,
      name: map['name'] as String,
      phone: (map['phone'] as String?) ?? '',
      area: (map['area'] as String?) ?? '',
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}
