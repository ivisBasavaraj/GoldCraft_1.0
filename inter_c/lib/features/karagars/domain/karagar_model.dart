class Karagar {
  final String id;
  final String name;
  final String employeeCode;
  final String specialization;
  final String? phone;
  final String? avatarUrl;
  final String? govtIdDocumentUrl;
  final bool isActive;
  final double totalIssuedGrams;
  final double totalReturnedGrams;
  final int activeJobCount;
  final DateTime joinedAt;

  const Karagar({
    required this.id,
    required this.name,
    required this.employeeCode,
    required this.specialization,
    this.phone,
    this.avatarUrl,
    this.govtIdDocumentUrl,
    required this.isActive,
    required this.totalIssuedGrams,
    required this.totalReturnedGrams,
    required this.activeJobCount,
    required this.joinedAt,
  });

  double get outstandingCustodyGrams => totalIssuedGrams - totalReturnedGrams;

  factory Karagar.fromJson(Map<String, dynamic> json) {
    return Karagar(
      // Support existing Karagar records that predate the complete profile
      // fields instead of failing the entire manager/admin list.
      id: json['_id']?.toString() ?? json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Unnamed Karagar',
      employeeCode: json['employeeCode']?.toString() ?? 'Not assigned',
      specialization: json['specialization']?.toString() ?? 'Not specified',
      phone: json['phone']?.toString(),
      avatarUrl: json['avatarUrl']?.toString(),
      govtIdDocumentUrl: json['govtIdDocumentUrl']?.toString(),
      isActive: json['isActive'] as bool? ?? true,
      totalIssuedGrams: (json['totalIssuedGrams'] as num? ?? 0).toDouble(),
      totalReturnedGrams: (json['totalReturnedGrams'] as num? ?? 0).toDouble(),
      activeJobCount: (json['activeJobCount'] as num?)?.toInt() ?? 0,
      joinedAt: DateTime.tryParse(
            (json['joinedAt'] ?? json['createdAt'] ?? '').toString(),
          ) ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}
