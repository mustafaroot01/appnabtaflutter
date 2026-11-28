class HeroEntry {
  final int id;
  final String name;
  final String? avatar;
  final int plantsCount;
  final int waterings;
  final int score;
  final int rank;
  final bool isHero;
  final bool isMe;

  HeroEntry({
    required this.id,
    required this.name,
    this.avatar,
    required this.plantsCount,
    required this.waterings,
    required this.score,
    required this.rank,
    required this.isHero,
    required this.isMe,
  });

  factory HeroEntry.fromJson(Map<String, dynamic> j) => HeroEntry(
        id: j['id'],
        name: j['name'] ?? '',
        avatar: j['avatar'],
        plantsCount: j['plants_count'] ?? 0,
        waterings: j['waterings'] ?? 0,
        score: j['score'] ?? 0,
        rank: j['rank'] ?? 0,
        isHero: j['is_hero'] ?? false,
        isMe: j['is_me'] ?? false,
      );
}
