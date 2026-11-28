class Plant {
  final int id;
  final String name;
  final String? type;
  final String? description;
  final Map<String, dynamic>? category;
  final Map<String, dynamic>? owner;
  final double latitude;
  final double longitude;
  final Map<String, dynamic>? governorate;
  final String? plantingDate;
  final String? ageLabel;
  final String? image;
  final List<String> images;
  final Map<String, dynamic>? campaign;
  final String status;
  final int reportsCount;
  final int wateringsCount;
  final String? createdAt;

  /// آخر سقية للنبتة (من أي حساب) — تأتي في قائمة نباتاتي.
  final DateTime? lastWateredAt;

  /// هل أرسل الخادم وقت آخر سقية؟ (الخوادم الأقدم لا ترسله — عندها لا نعرض "تحتاج سقي").
  final bool wateringKnown;

  /// جاهزة للسقي الآن: معتمدة ولم تُسقَ خلال آخر 24 ساعة.
  bool get canWaterNow =>
      wateringKnown &&
      status == 'approved' &&
      (lastWateredAt == null || DateTime.now().difference(lastWateredAt!) >= const Duration(hours: 24));

  Plant({
    required this.id,
    required this.name,
    this.type,
    this.description,
    this.category,
    this.owner,
    required this.latitude,
    required this.longitude,
    this.governorate,
    this.plantingDate,
    this.ageLabel,
    this.image,
    this.images = const [],
    this.campaign,
    required this.status,
    this.reportsCount = 0,
    this.wateringsCount = 0,
    this.createdAt,
    this.lastWateredAt,
    this.wateringKnown = false,
  });

  factory Plant.fromJson(Map<String, dynamic> json) {
    return Plant(
      id: json['id'],
      name: json['name'] ?? '',
      type: json['type'],
      description: json['description'],
      category: json['category'],
      owner: json['owner'],
      latitude: (json['latitude'] ?? 0).toDouble(),
      longitude: (json['longitude'] ?? 0).toDouble(),
      governorate: json['governorate'],
      plantingDate: json['planting_date'],
      ageLabel: json['age_label'],
      image: json['image'],
      images: (json['images'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      campaign: json['campaign'] as Map<String, dynamic>?,
      status: json['status'] ?? 'pending',
      reportsCount: json['reports_count'] ?? 0,
      wateringsCount: json['waterings_count'] ?? 0,
      createdAt: json['created_at'],
      lastWateredAt: DateTime.tryParse((json['last_watered_at'] ?? '').toString())?.toLocal(),
      wateringKnown: json.containsKey('last_watered_at'),
    );
  }

  String get statusLabel {
    switch (status) {
      case 'approved':
        return 'معتمدة';
      case 'rejected':
        return 'مرفوضة';
      default:
        return 'قيد المراجعة';
    }
  }
}
