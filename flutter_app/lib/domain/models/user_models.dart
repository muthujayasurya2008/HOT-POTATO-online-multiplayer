class UserStats {
  const UserStats({
    this.totalMatches = 0,
    this.wins = 0,
    this.losses = 0,
  });

  final int totalMatches;
  final int wins;
  final int losses;

  factory UserStats.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const UserStats();
    return UserStats(
      totalMatches: (json['totalMatches'] as num?)?.toInt() ?? 0,
      wins: (json['wins'] as num?)?.toInt() ?? 0,
      losses: (json['losses'] as num?)?.toInt() ?? 0,
    );
  }
}

class UserProfile {
  const UserProfile({
    required this.id,
    required this.username,
    required this.displayName,
    required this.avatarColor,
    required this.createdAt,
    this.stats = const UserStats(),
  });

  final String id;
  final String username;
  final String displayName;
  final String avatarColor;
  final int createdAt;
  final UserStats stats;

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: json['id'] as String? ?? '',
      username: json['username'] as String? ?? '',
      displayName: json['displayName'] as String? ?? json['username'] as String? ?? 'Player',
      avatarColor: json['avatarColor'] as String? ?? '#ff627a',
      createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
      stats: UserStats.fromJson(json['stats'] as Map<String, dynamic>?),
    );
  }
}
