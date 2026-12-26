import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'backend_client.dart';
import 'models.dart';

/// 正式联调由构建配置启用；默认只使用本地演示数据。
const communityAccessEnabled = bool.fromEnvironment('COMMUNITY_ACCESS_ENABLED');
const communityOrigin = 'https://shuiyuan.sjtu.edu.cn';

class ForumException implements Exception {
  final String message;
  const ForumException(this.message);
  @override
  String toString() => message;
}

abstract class ForumRepository {
  bool get isDemo;

  /// 站点「精品」tag 名称：水源把它做成中文 tag，只有 `/tag/<名称>.json` 能过滤。
  String get featuredTag;

  /// 站点热门标签（来自 `/site.json` 的 `top_tags`）；演示模式给出虚构标签。
  List<String> get topTags;

  Future<List<ForumCategory>> categories();
  Future<List<Topic>> topics({
    int page = 0,
    int? categoryId,
    String query = '',
    String? tag,
    bool newest = false,
  });

  /// 读取话题；[postNumber] 非空时请求 `/t/<id>/<postNumber>.json`，
  /// 返回该楼层附近的一段帖子（`stream` 仍是整个话题的楼层 id）。
  Future<TopicThread> thread(int topicId, {int? postNumber});
  Future<List<ForumPost>> morePosts(int topicId, List<int> ids);
  Future<int> publish(Draft draft);
  Future<void> like(int postId);
  Future<ForumUser> currentUser();

  /// 社区个人统计（访问天数 / 已读帖子 / 获赞 / 送赞）；站点未提供时返回 null。
  Future<UserStats?> userStats(String username);

  /// 指定用户发布的话题（「我的话题」）。
  Future<List<Topic>> myTopics(String username);

  /// 只读获取社区通知（`/notifications.json?recent=true`）；离线体验返回虚构数据。
  Future<List<ForumNotification>> notifications();
  void close();
}

/// 与 [Chang-Yo/Dela](https://github.com/Chang-Yo/Dela) 已跑通的水源协议对齐：
/// User API Key 头、/site.json 站点结构、slug 分类路由、post_ids[] 批量楼层、
/// more_topics_url 分页、20 次/60 秒额度与 429 暂停、密钥撤销。
/// 详见 docs/DELA_PROTOCOL_ALIGNMENT.md。
class DiscourseRepository implements ForumRepository {
  final http.Client client;
  final String apiKey;
  final String clientId;
  final Uri origin;
  final Uri? proxy;

  /// 水源社区 User API Key 实测额度：每 60 秒 20 次（参考 Dela budget.ts）。
  static const int _budgetLimit = 20;
  static const Duration _budgetWindow = Duration(seconds: 60);

  /// 站点结构与未读计数变化慢，Dela 用 10 分钟缓存；这里只缓存站点结构。
  static const Duration _siteCacheTtl = Duration(minutes: 10);

  /// 站点把「精品」做成中文 tag，实测仅 /tag/<中文名>.json 可过滤。
  @override
  String get featuredTag => '精品';

  final List<DateTime> _sentAt = [];
  DateTime? _pausedUntil;
  final Map<int, String> _categorySlugs = {};
  final List<ForumCategory> _categories = [];
  final List<String> _topTags = [];
  final Map<String, String> _customEmoji = {};
  DateTime? _siteAttemptedAt;

  /// feed 键 -> 上一页返回的 more_topics_url（Dela：分页原样回传）。
  final Map<String, Object> _requests = {};
  final Map<String, String> _nextPage = {};

  DiscourseRepository({
    required this.apiKey,
    required this.clientId,
    http.Client? client,
    Uri? origin,
    this.proxy,
  }) : client = client ?? http.Client(),
       origin = origin ?? Uri.parse(communityOrigin);
  @override
  bool get isDemo => false;

  /// 站点自定义表情（来自 /site.json，未授权/离线时为空）。
  Map<String, String> get customEmoji => Map.unmodifiable(_customEmoji);
  @override
  List<String> get topTags => List.unmodifiable(_topTags);

  String _feedKey(int? categoryId, String query, String? tag) =>
      '${categoryId ?? 0}|${query.trim()}|${tag ?? ''}';

  void _checkBudget() {
    final now = DateTime.now();
    if (_pausedUntil != null && now.isBefore(_pausedUntil!)) {
      final seconds = _pausedUntil!.difference(now).inSeconds + 1;
      throw ForumException('水源社区触发限流，请在 $seconds 秒后重试。');
    }
    _sentAt.removeWhere((t) => now.difference(t) >= _budgetWindow);
    if (_sentAt.length >= _budgetLimit) {
      throw const ForumException('请求达到水源社区限额（20 次/60 秒），请稍候再试。');
    }
    _sentAt.add(now);
  }

  /// Dela budget.ts：任何 429 都按 Retry-After 暂停，缺省 60 秒。
  void _note429(http.Response response) {
    if (response.statusCode != 429) return;
    final retry = int.tryParse(response.headers['retry-after'] ?? '');
    final until = DateTime.now().add(
      Duration(seconds: retry != null && retry > 0 ? retry : 60),
    );
    if (_pausedUntil == null || until.isAfter(_pausedUntil!)) {
      _pausedUntil = until;
    }
  }

  /// [rawQuery] 用于需要重复键（post_ids[]）或原样回传 more_topics_url 查询串的场景。
  Future<Map<String, dynamic>> _request(
    String path, {
    Map<String, String>? query,
    String? rawQuery,
    Map<String, String>? body,
    String? method,
    Set<int> tolerate = const <int>{},
    bool expectJson = true,
  }) async {
    _checkBudget();
    final queryString =
        rawQuery ??
        (query == null || query.isEmpty
            ? ''
            : Uri(queryParameters: query).query);
    final target = queryString.isEmpty ? path : '$path?$queryString';
    final uri = proxy != null
        ? proxy!.resolve('/api/discourse$target')
        : origin.resolve(target);
    final headers = <String, String>{
      'Accept': 'application/json',
      'User-Agent': 'ShuiyuanFlow/0.3.5-preview.1',
      if (proxy != null) ...{
        'X-Shuiyuan-Key': apiKey,
        'X-Shuiyuan-Client-Id': clientId,
      } else ...{
        'User-Api-Key': apiKey,
        'User-Api-Client-Id': clientId,
      },
    };
    try {
      final httpMethod = method ?? (body == null ? 'GET' : 'POST');
      final request = http.Request(httpMethod, uri)
        ..headers.addAll(headers)
        ..followRedirects = false;
      if (body != null) request.bodyFields = body;
      final response = await (() async => http.Response.fromStream(
        await client.send(request),
      ))().timeout(const Duration(seconds: 20));
      if (response.statusCode >= 300 && response.statusCode < 400) {
        throw const ForumException('接口要求跳转，请在浏览器检查账号或重新授权。');
      }
      if (response.statusCode >= 400) {
        _note429(response);
        if (tolerate.contains(response.statusCode)) return <String, dynamic>{};
        throw proxy != null
            ? BackendClient.errorFrom(response)
            : _discourseError(response);
      }
      if (!expectJson) return <String, dynamic>{};
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is! Map<String, dynamic>)
        throw const ForumException('接口返回了不支持的数据格式。');
      if (data['errors'] is List)
        throw ForumException((data['errors'] as List).join('\n'));
      return data;
    } on TimeoutException {
      throw const ForumException('连接超时，请检查校园网或网络连接。');
    } on FormatException {
      throw const ForumException('接口未返回 JSON，可能需要重新授权。');
    } on http.ClientException {
      throw const ForumException('网络不可用，请检查连接后重试。');
    }
  }

  ForumException _discourseError(http.Response response) {
    String? detail;
    try {
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is Map && data['errors'] is List) {
        detail = (data['errors'] as List).join('；');
      }
    } catch (_) {
      // 上游可能返回 HTML 错误页。
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      return ForumException(detail ?? '授权失效或权限不足，请检查站方配置和访问密钥。');
    }
    if (response.statusCode == 429) {
      final retry = response.headers['retry-after'];
      return ForumException(
        retry != null && int.tryParse(retry) != null
            ? '水源社区请求额度已用尽，请在 $retry 秒后重试。'
            : '水源社区请求额度已用尽（约 20 次/60 秒），请稍后重试。',
      );
    }
    return ForumException(
      detail != null
          ? '水源返回错误：$detail'
          : '请求失败（HTTP ${response.statusCode}），请稍后重试。',
    );
  }

  /// Dela：更多分类树、热门标签与自定义表情来自 /site.json 顶层字段
  /// （categories.json 不含完整子分类对象），站点的 tags 是 {id,name,slug} 对象。
  Future<void> _loadSiteStructure() async {
    final now = DateTime.now();
    if (_siteAttemptedAt != null &&
        now.difference(_siteAttemptedAt!) < _siteCacheTtl)
      return;
    _siteAttemptedAt = now;
    try {
      final site = await _request('/site.json');
      final raw = site['categories'] as List?;
      if (raw != null && raw.isNotEmpty) {
        final cats = <ForumCategory>[];
        _categorySlugs.clear();
        for (final e in raw) {
          final m = Map<String, dynamic>.from(e as Map);
          final id = m['id'] as int?;
          if (id == null) continue;
          final slug = m['slug'] as String?;
          if (slug != null && slug.isNotEmpty) _categorySlugs[id] = slug;
          if (slug == 'uncategorized') continue;
          cats.add(
            ForumCategory(
              id,
              m['name'] as String? ?? '未分类',
              m['color'] as String? ?? '607D8B',
              slug: slug,
            ),
          );
        }
        _categories
          ..clear()
          ..addAll(cats);
      }
      _topTags
        ..clear()
        ..addAll(
          (site['top_tags'] as List? ?? [])
              .whereType<Map>()
              .map((e) => e['name']?.toString() ?? '')
              .where((e) => e.isNotEmpty),
        );
      _customEmoji.clear();
      for (final e in (site['custom_emoji'] as List? ?? []).whereType<Map>()) {
        final name = e['name']?.toString();
        final url = e['url']?.toString();
        if (name != null && name.isNotEmpty && url != null && url.isNotEmpty) {
          _customEmoji[name] = url;
        }
      }
    } catch (_) {
      // 站点未开放 /site.json 时回退到 /categories.json。
      _categories.clear();
    }
  }

  @override
  Future<List<ForumCategory>> categories() async {
    await _loadSiteStructure();
    if (_categories.isNotEmpty) return List.unmodifiable(_categories);
    final j = await _request('/categories.json');
    final raw = (j['category_list'] as Map?)?['categories'] as List? ?? [];
    final result = raw
        .map((e) => ForumCategory.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    for (final e in raw) {
      final m = Map<String, dynamic>.from(e as Map);
      final id = m['id'] as int?;
      final slug = m['slug'] as String?;
      if (id != null && slug != null && slug.isNotEmpty) {
        _categorySlugs[id] = slug;
      }
    }
    return result;
  }

  String _categoryRoute(int categoryId) =>
      _categorySlugs[categoryId] ?? '$categoryId';

  /// Dela moreUrlToPath：只接受同源相对路径，规整为 .json 并保留查询串。
  String? _normalizeMoreUrl(dynamic raw) {
    if (raw is! String ||
        raw.isEmpty ||
        !raw.startsWith('/') ||
        raw.startsWith('//'))
      return null;
    final uri = origin.resolve(raw);
    if (uri.host != origin.host) return null;
    final path = '${uri.path.replaceAll(RegExp(r'\.json$'), '')}.json';
    return uri.query.isEmpty ? path : '$path?${uri.query}';
  }

  /// Dela：topic_list 顶层 users[] 与 posters[].user_id 联查楼主；
  /// 搜索结果的 posts[].blurb 作为命中摘要；tags 元素可能是对象。
  List<Topic> _mapTopics(Map<String, dynamic> j, {required bool searching}) {
    final listMap = searching
        ? j
        : (j['topic_list'] as Map? ?? <String, dynamic>{});
    final rawTopics = listMap['topics'] as List? ?? [];
    final users = <int, Map>{};
    for (final e in (j['users'] as List? ?? []).whereType<Map>()) {
      final id = e['id'];
      if (id is int) users[id] = e;
    }
    final blurbs = <int, String>{};
    if (searching) {
      for (final e in (j['posts'] as List? ?? []).whereType<Map>()) {
        final topicId = e['topic_id'];
        final blurb = e['blurb']?.toString();
        if (topicId is int &&
            blurb != null &&
            blurb.isNotEmpty &&
            !blurbs.containsKey(topicId)) {
          blurbs[topicId] = blurb;
        }
      }
    }
    return rawTopics.whereType<Map>().map((e) {
      final m = Map<String, dynamic>.from(e);
      final posters = m['posters'] as List? ?? [];
      Map? op;
      for (final p in posters) {
        if (p is Map &&
            (p['description']?.toString() ?? '').contains('Original Poster')) {
          op = p;
          break;
        }
      }
      if (op == null && posters.isNotEmpty && posters.first is Map) {
        op = posters.first as Map;
      }
      final uid = op?['user_id'];
      if (uid is int && users.containsKey(uid)) {
        final name = users[uid]?['username']?.toString();
        if (name != null && name.isNotEmpty) m['author_username'] = name;
      }
      final id = m['id'];
      if (id is int && blurbs.containsKey(id)) m['excerpt'] = blurbs[id];
      return Topic.fromJson(m);
    }).toList();
  }

  @override
  Future<List<Topic>> topics({
    int page = 0,
    int? categoryId,
    String query = '',
    String? tag,
    bool newest = false,
  }) async {
    final tagName = tag?.trim();
    final searching = query.trim().isNotEmpty;
    // 搜索优先：输入关键词时忽略标签筛选，与 Web 端切换搜索即退出标签流一致。
    final tagOnly = !searching && tagName != null && tagName.isNotEmpty;
    final byCreation = newest && !searching;
    final key = '$byCreation|${_feedKey(categoryId, query, tagOnly ? tagName : null)}';
    // 翻页时改用站点返回的 more_topics_url（Dela 实测 latest.json?page=N 无效）。
    final morePath = page > 0 ? _nextPage[key] : null;
    if (page > 0 && morePath == null) return <Topic>[];
    final ticket = Object();
    _requests[key] = ticket;
    await _loadSiteStructure();

    String path;
    String? rawQuery;
    Map<String, String>? q;
    String? searchQ;
    if (morePath != null) {
      final parts = morePath.split('?');
      path = parts[0];
      if (parts.length > 1 && parts[1].isNotEmpty) rawQuery = parts[1];
    } else if (searching) {
      path = '/search.json';
      searchQ =
          '${query.trim()}${categoryId == null ? '' : ' category:${_categoryRoute(categoryId)}'}';
      q = {'q': searchQ, 'page': '${page + 1}'};
    } else if (tagOnly) {
      // 中文 tag（含「精品」）经 URL 编码后走 /tag/<名称>.json，分页仍用 more_topics_url。
      path = '/tag/${Uri.encodeComponent(tagName)}.json';
    } else if (categoryId == null) {
      path = '/latest.json';
    } else {
      // Dela 实测分类端点是 /c/<slug>/<id>.json。
      path = '/c/${_categoryRoute(categoryId)}/$categoryId.json';
    }
    if (byCreation) {
      final params = Uri(query: rawQuery).queryParametersAll;
      rawQuery = Uri(queryParameters: {
        ...params, 'order': 'created', 'ascending': 'false',
      }).query;
    }
    final j = await _request(path, query: q, rawQuery: rawQuery);
    if (!identical(_requests[key], ticket)) return [];
    _requests.remove(key);
    final topics = _mapTopics(
      j,
      searching: searching || morePath != null && path == '/search.json',
    );

    String? next;
    if (searching || (morePath != null && path == '/search.json')) {
      final moreFullPage =
          (j['grouped_search_result'] as Map?)?['more_full_page_results']
              as bool? ??
          false;
      if (moreFullPage) {
        final baseQ =
            searchQ ??
            Uri.decodeComponent(
              (rawQuery ?? '')
                  .split('&')
                  .firstWhere((e) => e.startsWith('q='), orElse: () => 'q=')
                  .substring(2),
            );
        next =
            '/search.json?q=${Uri.encodeQueryComponent(baseQ)}&page=${page + 2}';
      }
    } else {
      next = _normalizeMoreUrl((j['topic_list'] as Map?)?['more_topics_url']);
    }
    if (next == null || next == morePath) {
      _nextPage.remove(key);
    } else {
      _nextPage[key] = next;
    }
    return topics;
  }

  @override
  Future<TopicThread> thread(int topicId, {int? postNumber}) async {
    // 跳楼：/t/<id>/<postNumber>.json 返回目标楼层附近的帖子窗口。
    final j = await _request(
      postNumber == null ? '/t/$topicId.json' : '/t/$topicId/$postNumber.json',
    );
    final stream = j['post_stream'] as Map? ?? <String, dynamic>{};
    final posts = (stream['posts'] as List? ?? [])
        .map((e) => ForumPost.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final ids = (stream['stream'] as List? ?? []).whereType<int>().toList();
    // 删楼后 highest_post_number 会大于 posts_count，阅读进度按它换算。
    final highest =
        j['highest_post_number'] as int? ??
        j['posts_count'] as int? ??
        posts.length;
    final topic = j['id'] == topicId && j['title'] is String
        ? Topic.fromJson(j)
        : null;
    return TopicThread(posts, ids, highest, topic);
  }

  @override
  Future<List<ForumPost>> morePosts(int topicId, List<int> ids) async {
    final result = <ForumPost>[];
    // Dela 实测：单次最多 100 个 id，且用重复键 post_ids[]（不是 post_ids[i]）。
    for (var start = 0; start < ids.length; start += 100) {
      final batch = ids.skip(start).take(100).toList();
      final rawQuery = batch.map((id) => 'post_ids%5B%5D=$id').join('&');
      final j = await _request('/t/$topicId/posts.json', rawQuery: rawQuery);
      final posts = (j['post_stream'] as Map?)?['posts'] as List? ?? [];
      result.addAll(
        posts.map(
          (e) => ForumPost.fromJson(Map<String, dynamic>.from(e as Map)),
        ),
      );
    }
    return result;
  }

  @override
  Future<int> publish(Draft draft) async {
    final j = await _request(
      '/posts.json',
      body: {
        'raw': draft.body,
        if (draft.topicId != null) 'topic_id': '${draft.topicId}',
        if (draft.topicId == null) ...{
          'title': draft.title,
          'category': '${draft.categoryId}',
        },
      },
    );
    return j['topic_id'] as int;
  }

  @override
  Future<void> like(int postId) async {
    await _request(
      '/post_actions.json',
      body: {'id': '$postId', 'post_action_type_id': '2'},
    );
  }

  @override
  Future<ForumUser> currentUser() async {
    final j = await _request('/session/current.json');
    final raw = j['current_user'];
    if (raw is! Map || (raw['username']?.toString() ?? '').isEmpty) {
      throw const ForumException('水源没有返回账号信息，请重新发起授权。');
    }
    return ForumUser.fromJson(Map<String, dynamic>.from(raw));
  }

  /// Discourse 标准用户统计接口；403/404 视为站点未开放（返回 null），由页面显示占位。
  @override
  Future<UserStats?> userStats(String username) async {
    final j = await _request(
      '/u/${Uri.encodeComponent(username)}/summary.json',
      tolerate: const {403, 404},
    );
    final summary = j['user_summary'];
    if (summary is! Map) return null;
    return UserStats.fromJson(Map<String, dynamic>.from(summary));
  }

  /// Discourse 标准「用户发布的话题」路由（`/topics/created-by/<username>.json`）。
  @override
  Future<List<Topic>> myTopics(String username) async {
    final j = await _request(
      '/topics/created-by/${Uri.encodeComponent(username)}.json',
    );
    return _mapTopics(j, searching: false);
  }

  @override
  Future<List<ForumNotification>> notifications() async {
    // 通知属于用户私有接口，不进入缓存；代理白名单已包含 /notifications.json。
    final j = await _request(
      '/notifications.json',
      query: const {'recent': 'true'},
    );
    return (j['notifications'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => ForumNotification.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Dela unbind：站点没有密钥管理界面，撤销必须在此完成；
  /// 403/404 视为已失效（本地凭据可安全清除）。失败时由调用方保留凭据供重试。
  Future<void> revoke() async {
    await _request(
      '/user-api-key/revoke',
      method: 'POST',
      tolerate: const {403, 404},
      expectJson: false,
    );
  }

  @override
  void close() => client.close();
}

/// 演示内容均为虚构，不访问、缓存或镜像真实社区帖子。
class DemoRepository implements ForumRepository {
  @override
  bool get isDemo => true;
  @override
  String get featuredTag => '精品';
  @override
  List<String> get topTags => const [
    '使用指南',
    '校园漫步',
    '学习方法',
    'Flutter',
    '美食',
    '开源',
  ];
  static const demoCategories = [
    ForumCategory(1, '校园生活', '00897B'),
    ForumCategory(2, '学习交流', '3F51B5'),
    ForumCategory(3, '技术分享', '9C27B0'),
    ForumCategory(4, '站务与反馈', 'EF6C00'),
  ];
  static const demoUser = ForumUser(
    username: '离线体验',
    name: '离线体验',
    trustLevel: 3,
  );

  /// 个人中心展示的虚构统计，与演示话题一样仅用于体验界面。
  static const demoStats = UserStats(
    daysVisited: 8,
    postsRead: 24,
    likesReceived: 16,
    likesGiven: 9,
  );

  /// 演示时间戳按进程首次访问时刻相对生成，让界面上的「N 分钟前 / N 小时前」保持鲜活。
  static DateTime _ago(Duration d) => DateTime.now().subtract(d);
  static final List<Topic> demoTopics = [
    Topic(
      id: 1,
      title: '欢迎来到源流 · 让交流自然发生',
      categoryId: 4,
      replies: 2,
      views: 128,
      tags: ['使用指南', '精品'],
      authorUsername: '离线体验',
      lastPostedAt: _ago(const Duration(minutes: 25)),
    ),
    Topic(
      id: 2,
      title: '秋日校园散步，你最喜欢哪条路线？',
      categoryId: 1,
      replies: 12,
      views: 368,
      tags: ['校园漫步'],
      lastPostedAt: _ago(const Duration(hours: 3)),
    ),
    Topic(
      id: 3,
      title: '分享我的课程笔记整理方法',
      categoryId: 2,
      replies: 8,
      views: 246,
      tags: ['学习方法'],
      authorUsername: '离线体验',
      lastPostedAt: _ago(const Duration(days: 1, hours: 2)),
    ),
    Topic(
      id: 4,
      title: '用 Flutter 构建五端一致的阅读体验',
      categoryId: 3,
      replies: 6,
      views: 192,
      tags: ['Flutter', '开源', '精品'],
      lastPostedAt: _ago(const Duration(days: 2, hours: 5)),
    ),
    Topic(
      id: 5,
      title: '一人食灵感：今天吃点什么',
      categoryId: 1,
      replies: 23,
      views: 512,
      tags: ['美食'],
      lastPostedAt: _ago(const Duration(hours: 6)),
    ),
    Topic(
      id: 6,
      title: '图书馆自习的专注小技巧',
      categoryId: 2,
      replies: 4,
      views: 168,
      lastPostedAt: _ago(const Duration(days: 4)),
    ),
  ];
  @override
  Future<List<ForumCategory>> categories() async => demoCategories;

  @override
  Future<List<ForumNotification>> notifications() async => [
    ForumNotification(
      id: 101,
      type: 2,
      read: false,
      topicId: 2,
      categoryId: 1,
      postNumber: 2,
      title: '秋日校园散步，你最喜欢哪条路线？',
      username: '校园漫游者',
      excerpt: '傍晚从思源门走到涵泽湖那一段最舒服，树荫和晚风都刚刚好。',
      createdAt: DateTime.now().subtract(const Duration(minutes: 42)),
    ),
    ForumNotification(
      id: 102,
      type: 5,
      read: false,
      topicId: 3,
      categoryId: 2,
      postNumber: 1,
      title: '分享我的课程笔记整理方法',
      username: '图书馆常驻人口',
      excerpt: '这个分栏复习法很实用，已经把模板整理下来了。',
      createdAt: DateTime.now().subtract(const Duration(hours: 2, minutes: 15)),
    ),
    ForumNotification(
      id: 103,
      type: 1,
      read: true,
      topicId: 4,
      categoryId: 3,
      postNumber: 2,
      title: '用 Flutter 构建五端一致的阅读体验',
      username: '代码筑巢人',
      excerpt: '桌面端的三栏阅读和键盘快捷键也很顺手。',
      createdAt: DateTime.now().subtract(const Duration(days: 1)),
    ),
    ForumNotification(
      id: 104,
      type: 31,
      read: true,
      title: '欢迎来到源流体验环境',
      username: '源流助手',
      excerpt: '这里展示的通知均为虚构演示，点击互动类通知可直接跳转到对应演示楼层。',
      createdAt: DateTime.now().subtract(const Duration(days: 2)),
    ),
  ];

  @override
  Future<List<Topic>> topics({
    int page = 0,
    int? categoryId,
    String query = '',
    String? tag,
    bool newest = false,
  }) async {
    if (page > 0) return [];
    final needle = query.toLowerCase();
    final filtered = demoTopics
        .where(
          (t) =>
              (categoryId == null || t.categoryId == categoryId) &&
              (tag == null || t.tags.contains(tag)) &&
              (needle.isEmpty ||
                  t.title.toLowerCase().contains(needle) ||
                  t.tags.any((item) => item.toLowerCase().contains(needle))),
        )
        .toList();
    if (newest) filtered.sort(Topic.newestFirst);
    return filtered;
  }

  @override
  Future<TopicThread> thread(int topicId, {int? postNumber}) async {
    final now = DateTime.now();
    final posts = [
      ForumPost(
        id: topicId * 10,
        number: 1,
        username: '源流体验官',
        likes: 5,
        createdAt: now.subtract(const Duration(hours: 3)),
        cooked:
            '<h2>${demoTopics.firstWhere((t) => t.id == topicId).title}</h2>'
            '<p>这是一篇用于测试客户端的<strong>虚构演示帖子</strong>，并非水源社区真实内容。</p>'
            '<p>在这里，你可以体验阅读、搜索、分类筛选和本地收藏。手机与桌面采用自适应布局。</p>'
            '<blockquote>让信息有序流动，让交流自然发生。</blockquote>'
            '<p>引用摘要被截断时，会移除残片并给出「查看原楼层」链接，点击即可定位到原楼层。</p>'
            '<aside class="quote no-group" data-username="校园漫游者" data-post="2" data-topic="$topicId">'
            '<div class="title"><div class="quote-controls"></div>校园漫游者：</div>'
            '<blockquote><p>欢迎体验！试试收藏这篇帖子 &lt;div class=&quot;lightbox-wrapper&quot;&gt;&lt;a href=&quot;/uploads/demo.png&quot; class=&quot;lightbox&quot; title=&quot;demo&quot; cut</p></blockquote>'
            '</aside>'
            '<p>发帖和回复可以先存为本地草稿，重启应用后仍可继续编辑。</p>'
            '<p>取得社区许可并完成站方接口配置后，可在应用设置中连接真实社区。</p>',
      ),
      ForumPost(
        id: topicId * 10 + 1,
        number: 2,
        username: '校园漫游者',
        createdAt: now.subtract(const Duration(hours: 1, minutes: 40)),
        cooked: '<p>欢迎体验！试试收藏这篇帖子，再去收藏页找到它。</p>',
      ),
      ForumPost(
        id: topicId * 10 + 2,
        number: 3,
        username: '代码与咖啡',
        replyToPostNumber: 2,
        createdAt: now.subtract(const Duration(minutes: 35)),
        cooked: '<p>也欢迎测试横屏、系统深色模式和键盘弹出的布局。</p>',
      ),
    ];
    return TopicThread(posts, [
      topicId * 10,
      topicId * 10 + 1,
      topicId * 10 + 2,
    ], 3, demoTopics.firstWhere((t) => t.id == topicId));
  }

  @override
  Future<List<ForumPost>> morePosts(int topicId, List<int> ids) async => [];
  @override
  Future<int> publish(Draft draft) =>
      throw const ForumException('演示模式不发布帖子，请保存为本地草稿。');
  @override
  Future<void> like(int postId) =>
      throw const ForumException('演示模式不向真实社区发送点赞。');
  @override
  Future<ForumUser> currentUser() async => demoUser;
  @override
  Future<UserStats?> userStats(String username) async => demoStats;
  @override
  Future<List<Topic>> myTopics(String username) async =>
      demoTopics.where((t) => t.authorUsername == username).toList();
  @override
  void close() {}
}
