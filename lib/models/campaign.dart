class Campaign {
  final int id;
  final String title;
  final String slug;
  final String? description;
  final String? cover;
  final int goalTrees;
  final int treesCount;
  final int progress;
  final int participantsCount;
  final String? governorateName;
  final String status;
  final bool isJoined;

  /// الجهة الراعية (اختياري).
  final String? sponsorName;
  final String? sponsorLogo;
  final String? sponsorUrl;

  /// أشجار المستخدم المعتمدة ضمن الحملة (تأتي في صفحة الحملة فقط).
  final int? myTrees;

  /// تاريخ البداية والنهاية (yyyy-mm-dd) إن وُجدا.
  final String? startsAt;
  final String? endsAt;

  bool get isEnded => status == 'ended';

  Campaign({
    required this.id,
    required this.title,
    required this.slug,
    this.description,
    this.cover,
    this.goalTrees = 0,
    this.treesCount = 0,
    this.progress = 0,
    this.participantsCount = 0,
    this.governorateName,
    this.status = 'active',
    this.isJoined = false,
    this.sponsorName,
    this.sponsorLogo,
    this.sponsorUrl,
    this.myTrees,
    this.startsAt,
    this.endsAt,
  });

  factory Campaign.fromJson(Map<String, dynamic> j) {
    return Campaign(
      id: j['id'],
      title: j['title'] ?? '',
      slug: j['slug'] ?? '',
      description: j['description'],
      cover: j['cover'],
      goalTrees: j['goal_trees'] ?? 0,
      treesCount: j['trees_count'] ?? 0,
      progress: j['progress'] ?? 0,
      participantsCount: j['participants_count'] ?? 0,
      governorateName: j['governorate']?['name'],
      status: j['status'] ?? 'active',
      isJoined: j['is_joined'] ?? false,
      sponsorName: j['sponsor']?['name'],
      sponsorLogo: j['sponsor']?['logo'],
      sponsorUrl: j['sponsor']?['url'],
      myTrees: j['my_trees'] as int?,
      startsAt: j['starts_at'],
      endsAt: j['ends_at'],
    );
  }
}

class CampaignParticipant {
  final int id;
  final String name;
  final String? avatar;
  final int plantsCount;
  CampaignParticipant({required this.id, required this.name, this.avatar, this.plantsCount = 0});

  factory CampaignParticipant.fromJson(Map<String, dynamic> j) =>
      CampaignParticipant(
        id: j['id'],
        name: j['name'] ?? '',
        avatar: j['avatar'],
        plantsCount: (j['plants_count'] ?? 0) as int,
      );
}
