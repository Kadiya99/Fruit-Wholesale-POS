import '../l10n/app_strings.dart';

class FruitCatalogItem {
  final int? id;
  final String name;
  final String nameSi;
  final String nameEn;
  final DateTime createdAt;

  const FruitCatalogItem({
    this.id,
    required this.name,
    this.nameSi = '',
    this.nameEn = '',
    required this.createdAt,
  });

  static String combineNames(String si, String en) {
    final s = si.trim();
    final e = en.trim();
    if (s.isNotEmpty && e.isNotEmpty) return '$s / $e';
    return s.isNotEmpty ? s : e;
  }

  /// Resolves the preferred language name from a stored fruit name (`"Sinhala / English"` or single-language).
  /// If only one language is available, returns that single name.
  static String resolveForLanguage(String rawName, AppLanguage language) {
    final trimmed = rawName.trim();
    if (trimmed.contains(' / ')) {
      final idx = trimmed.indexOf(' / ');
      final left = trimmed.substring(0, idx).trim();
      final right = trimmed.substring(idx + 3).trim();
      if (left.isNotEmpty && right.isNotEmpty) {
        return language == AppLanguage.si ? left : right;
      }
      return left.isNotEmpty ? left : right;
    }
    return trimmed;
  }

  String localizedName(AppLanguage language) {
    final s = nameSi.trim();
    final e = nameEn.trim();
    if (s.isNotEmpty && e.isNotEmpty) {
      return language == AppLanguage.si ? s : e;
    }
    if (s.isNotEmpty) return s;
    if (e.isNotEmpty) return e;
    return resolveForLanguage(name, language);
  }

  FruitCatalogItem copyWith({
    int? id,
    String? name,
    String? nameSi,
    String? nameEn,
    DateTime? createdAt,
  }) {
    return FruitCatalogItem(
      id: id ?? this.id,
      name: name ?? this.name,
      nameSi: nameSi ?? this.nameSi,
      nameEn: nameEn ?? this.nameEn,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'name_si': nameSi,
      'name_en': nameEn,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory FruitCatalogItem.fromMap(Map<String, dynamic> map) {
    final rawName = (map['name'] as String?) ?? '';
    String si = (map['name_si'] as String?) ?? '';
    String en = (map['name_en'] as String?) ?? '';

    if (si.isEmpty && en.isEmpty && rawName.isNotEmpty) {
      if (rawName.contains(' / ')) {
        final idx = rawName.indexOf(' / ');
        si = rawName.substring(0, idx).trim();
        en = rawName.substring(idx + 3).trim();
      } else if (RegExp(r'[\u0D80-\u0DFF]').hasMatch(rawName)) {
        si = rawName.trim();
      } else {
        en = rawName.trim();
      }
    }

    return FruitCatalogItem(
      id: map['id'] as int?,
      name: rawName.isNotEmpty ? rawName : combineNames(si, en),
      nameSi: si,
      nameEn: en,
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }
}
