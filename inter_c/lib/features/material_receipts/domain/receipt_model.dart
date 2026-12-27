class MaterialReceipt {
  final String id;
  final String transactionId;
  final String jobId;
  final String? jobTitle;
  final String karagarId;
  final String karagarName;
  final String receiptType;
  final double physicalWeightGrams;
  final bool reversed;
  final String? notes;
  final double? ocrReadingGrams;
  final double? ocrConfidence;
  final String? ocrImageUrl;
  final DateTime? ocrCapturedAt;
  final bool karagarVerified;
  final double? karagarOcrGrams;
  final String? karagarOcrImageUrl;
  final DateTime? karagarOcrCapturedAt;
  final DateTime createdAt;

  const MaterialReceipt({
    required this.id,
    required this.transactionId,
    required this.jobId,
    this.jobTitle,
    required this.karagarId,
    required this.karagarName,
    required this.receiptType,
    required this.physicalWeightGrams,
    required this.reversed,
    this.notes,
    this.ocrReadingGrams,
    this.ocrConfidence,
    this.ocrImageUrl,
    this.ocrCapturedAt,
    this.karagarVerified = false,
    this.karagarOcrGrams,
    this.karagarOcrImageUrl,
    this.karagarOcrCapturedAt,
    required this.createdAt,
  });

  factory MaterialReceipt.fromJson(Map<String, dynamic> json) {
    String toStr(dynamic value) {
      if (value == null) return '';
      if (value is String) return value;
      if (value is Map) return (value[r'$oid'] ?? value['oid'] ?? '').toString();
      return value.toString();
    }

    return MaterialReceipt(
      id: toStr(json['_id']),
      transactionId: json['transactionId'] as String,
      jobId: toStr(json['jobId']),
      jobTitle: json['jobTitle'] as String?,
      karagarId: json['karagarId'] as String,
      karagarName: json['karagarName'] as String,
      receiptType: json['receiptType'] as String,
      physicalWeightGrams: (json['physicalWeightGrams'] as num? ??
              (json['physicalWeightMg'] as num? ?? 0) / 1000)
          .toDouble(),
      reversed: json['reversed'] as bool? ?? false,
      notes: json['notes'] as String?,
      ocrReadingGrams: (json['ocrDetectedWeight'] as num? ?? json['ocrReadingGrams'] as num?)?.toDouble(),
      ocrConfidence: (json['ocrConfidence'] as num?)?.toDouble(),
      ocrImageUrl: json['ocrImageUrl'] as String?,
      ocrCapturedAt: json['ocrCapturedAt'] == null
          ? null
          : DateTime.tryParse(json['ocrCapturedAt'] as String)?.toLocal(),
      karagarVerified: json['karagarVerified'] as bool? ?? false,
      karagarOcrGrams: (json['karagarOcrGrams'] as num?)?.toDouble(),
      karagarOcrImageUrl: json['karagarOcrImageUrl'] as String?,
      karagarOcrCapturedAt: json['karagarOcrCapturedAt'] == null
          ? null
          : DateTime.tryParse(json['karagarOcrCapturedAt'] as String)
              ?.toLocal(),
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }
}
