import 'dart:convert';

class ForumCategory {
  final int id;
  final String name;
  final String color;
  final String? slug;
  const ForumCategory(this.id, this.name, this.color, {this.slug});
  factory ForumCategory.fromJson(Map<String, dynamic> json) => ForumCategory(
    json['id'] as int,
    json['name'] as String? ?? '未分类',
    json['color'] as String? ?? '607D8B',
    slug: json['slug'] as String?,
  );
}

class Topic {
  static int newestFirst(Topic a, Topic b) {
    final left = a.createdAt;
    final right = b.createdAt;
    if (left == null && right != null) return 1;
    if (right == null && left != null) return -1;
    final order = right?.compareTo(left!) ?? 0;
    return order == 0 ? b.id.compareTo(a.id) : order;
  }

  final int id;
  final String title;
  final int categoryId;
  final int replies;
  final int views;
  final List<String> tags;

  /// 搜索结果里 Discourse 会给出命中片段；列表展示优先用它。
  final String excerpt;

  /// 楼主用户名：`posters[].user_id` 联查 `topic_list` 顶层 `users[]` 得到。
  final String? authorUsername;
  final bool pinned;
  final bool closed;
  final bool bookmarked;

  /// 最后回复时间与发布时间（来自列表接口的 `last_posted_at` / `created_at`），用于展示相对时间。
  final DateTime? lastPostedAt;
  final DateTime? createdAt;
  const Topic({
    required this.id,
    required this.title,
    required this.categoryId,
    this.replies = 0,
    this.views = 0,
    this.tags = const [],
    this.excerpt = '',
    this.authorUsername,
    this.pinned = false,
    this.closed = false,
    this.bookmarked = false,
    this.lastPostedAt,
    this.createdAt,
  });
  factory Topic.fromJson(Map<String, dynamic> json) => Topic(
    id: json['id'] as int,
    title:
        json['title'] as String? ?? json['fancy_title'] as String? ?? '(无标题)',
    categoryId: json['category_id'] as int? ?? 0,
    replies: ((json['posts_count'] as int? ?? 1) - 1).clamp(0, 1000000),
    views: json['views'] as int? ?? 0,
    tags: (json['tags'] as List? ?? [])
        .map((e) => e is Map ? (e['name']?.toString() ?? '') : e.toString())
        .where((e) => e.isNotEmpty)
        .toList(),
    excerpt: json['excerpt'] as String? ?? '',
    authorUsername: json['author_username'] as String?,
    pinned: json['pinned'] as bool? ?? false,
    closed: json['closed'] as bool? ?? false,
    bookmarked: json['bookmarked'] as bool? ?? false,
    lastPostedAt: _asDate(json['last_posted_at']),
    createdAt: _asDate(json['created_at']),
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'category_id': categoryId,
    'posts_count': replies + 1,
    'views': views,
    'tags': tags,
    if (excerpt.isNotEmpty) 'excerpt': excerpt,
    if (authorUsername != null) 'author_username': authorUsername,
    if (pinned) 'pinned': true,
    if (closed) 'closed': true,
    if (bookmarked) 'bookmarked': true,
    if (lastPostedAt != null)
      'last_posted_at': lastPostedAt!.toUtc().toIso8601String(),
    if (createdAt != null) 'created_at': createdAt!.toUtc().toIso8601String(),
  };
}

DateTime? _asDate(dynamic value) =>
    value is String && value.isNotEmpty ? DateTime.tryParse(value) : null;

class ForumPost {
  final int id;
  final int number;
  final String username;
  final String cooked;
  final int likes;

  /// `actions_summary` 中 id=2 的 acted：当前用户是否已点赞。
  final bool liked;
  final bool yours;
  final int? replyToPostNumber;
  final String? avatarTemplate;
  final String? displayName;

  /// 楼层发布时间（`created_at`），阅读页展示相对时间。
  final DateTime? createdAt;
  const ForumPost({
    required this.id,
    required this.number,
    required this.username,
    required this.cooked,
    this.likes = 0,
    this.liked = false,
    this.yours = false,
    this.replyToPostNumber,
    this.avatarTemplate,
    this.displayName,
    this.createdAt,
  });
  factory ForumPost.fromJson(Map<String, dynamic> json) {
    Map? like;
    for (final action in (json['actions_summary'] as List? ?? [])) {
      if (action is Map && action['id'] == 2) {
        like = action;
        break;
      }
    }
    return ForumPost(
      id: json['id'] as int,
      number: json['post_number'] as int? ?? 1,
      username: json['username'] as String? ?? '匿名',
      cooked: json['cooked'] as String? ?? '',
      likes: like == null ? 0 : (like['count'] as int? ?? 0),
      liked: like?['acted'] as bool? ?? false,
      yours: json['yours'] as bool? ?? false,
      replyToPostNumber: json['reply_to_post_number'] as int?,
      avatarTemplate: json['avatar_template'] as String?,
      displayName: json['name'] as String?,
      createdAt: _asDate(json['created_at']),
    );
  }
}

class TopicThread {
  final List<ForumPost> posts;

  /// 话题全部楼层 post id；`posts` 只是已加载的一段，不一定从头开始。
  final List<int> stream;

  /// 最大楼号：删楼后会大于 postsCount，阅读进度应按它换算（参考 Dela）。
  final int highestPostNumber;
  /// 跨帖链接没有列表卡片，从同一份详情响应恢复标题与分类。
  final Topic? topic;
  const TopicThread(this.posts, this.stream, [this.highestPostNumber = 0, this.topic]);
}

class Draft {
  final String id;
  final String title;
  final String body;
  final int categoryId;
  final int? topicId;
  const Draft({
    required this.id,
    required this.title,
    required this.body,
    required this.categoryId,
    this.topicId,
  });
  factory Draft.fromJson(Map<String, dynamic> j) => Draft(
    id: j['id'] as String,
    title: j['title'] as String,
    body: j['body'] as String,
    categoryId: j['categoryId'] as int,
    topicId: j['topicId'] as int?,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'body': body,
    'categoryId': categoryId,
    'topicId': topicId,
  };
}

/// 当前登录用户，来自 `/session/current.json` 的 `current_user`。
class ForumUser {
  final String username;
  final String name;
  final int? trustLevel;
  final String? avatarTemplate;
  const ForumUser({
    required this.username,
    this.name = '',
    this.trustLevel,
    this.avatarTemplate,
  });
  factory ForumUser.fromJson(Map<String, dynamic> json) => ForumUser(
    username: json['username']?.toString() ?? '',
    name: (json['name']?.toString() ?? '').trim(),
    trustLevel: (json['trust_level'] as num?)?.toInt(),
    avatarTemplate: json['avatar_template']?.toString(),
  );
  String get displayName => name.isEmpty ? username : name;
}

/// 个人统计，来自 `/u/<username>/summary.json` 的 `user_summary`。
/// 该接口按 Discourse 标准路由实现，尚未在真实水源站点联调；不可用时由页面展示占位符。
class UserStats {
  final int daysVisited;
  final int postsRead;
  final int likesReceived;
  final int likesGiven;
  const UserStats({
    this.daysVisited = 0,
    this.postsRead = 0,
    this.likesReceived = 0,
    this.likesGiven = 0,
  });
  factory UserStats.fromJson(Map<String, dynamic> json) => UserStats(
    daysVisited: _asInt(json['days_visited']),
    postsRead: _asInt(json['posts_read_count']),
    likesReceived: _asInt(json['likes_received']),
    likesGiven: _asInt(json['likes_given']),
  );
}

int _asInt(dynamic value) =>
    value is num ? value.toInt() : int.tryParse('$value') ?? 0;

/// 社区通知（来自 Discourse `/notifications.json` 的只读列表）。
class ForumNotification {
  final int id;
  final int type;
  final bool read;
  final int? topicId;
  final int? categoryId;
  final int? postNumber;
  final String title;
  final String username;
  final String excerpt;
  final DateTime? createdAt;

  const ForumNotification({
    required this.id,
    required this.type,
    this.read = true,
    this.topicId,
    this.categoryId,
    this.postNumber,
    this.title = '',
    this.username = '',
    this.excerpt = '',
    this.createdAt,
  });

  factory ForumNotification.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic> data = const {};
    final rawData = json['data'];
    if (rawData is Map) {
      data = Map<String, dynamic>.from(rawData);
    } else if (rawData is String) {
      try {
        final decoded = jsonDecode(rawData);
        if (decoded is Map) data = Map<String, dynamic>.from(decoded);
      } catch (_) {
        // 非 JSON 附加信息忽略，不影响基础字段展示。
      }
    }
    String? nonEmpty(dynamic v) {
      final s = v?.toString().trim() ?? '';
      return s.isEmpty ? null : s;
    }

    final rawExcerpt = nonEmpty(data['excerpt']) ?? '';
    return ForumNotification(
      id: _asInt(json['id']),
      type: _asInt(json['notification_type'] ?? data['notification_type']),
      read: json['read'] as bool? ?? true,
      topicId:
          (json['topic_id'] as num?)?.toInt() ??
          (data['topic_id'] as num?)?.toInt(),
      categoryId:
          (json['category_id'] as num?)?.toInt() ??
          (data['category_id'] as num?)?.toInt(),
      postNumber:
          (data['post_number'] as num?)?.toInt() ??
          (json['post_number'] as num?)?.toInt(),
      title:
          nonEmpty(data['topic_title']) ??
          nonEmpty(data['title']) ??
          nonEmpty(json['fancy_title']) ??
          '',
      username:
          nonEmpty(data['display_username']) ??
          nonEmpty(data['username']) ??
          '',
      excerpt: rawExcerpt
          .replaceAll(RegExp('<[^>]+>'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim(),
      createdAt: _asDate(json['created_at']),
    );
  }

  /// 通知类型说明，对应 Discourse 常见的通知类型编号。
  String get kindLabel => switch (type) {
    1 => '提到了你',
    2 => '回复了你',
    3 => '引用了你',
    4 => '编辑了帖子',
    5 => '赞了你的内容',
    6 => '发来私信',
    8 => '关注了你',
    9 => '邀请了你',
    31 => '社区通知',
    _ => '社区动态',
  };
}
