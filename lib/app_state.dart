import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'backend_client.dart';
import 'forum_api.dart';
import 'media_image.dart';
import 'models.dart';

class AppState extends ChangeNotifier {
  /// 浏览历史最多保留的条数（仅本机）。
  static const int historyLimit = 50;

  /// 最近搜索关键词最多保留的条数（仅本机、按账号作用域隔离）。
  static const int searchHistoryLimit = 8;

  /// 帖子正文字号倍率：标准 1.0 / 大 1.15 / 特大 1.3，仅作用于阅读器正文。
  static const List<double> contentScales = [1.0, 1.15, 1.3];

  final SharedPreferences prefs;
  final FlutterSecureStorage secureStorage;
  ForumRepository repository;
  List<Topic> bookmarks = [];
  List<Draft> drafts = [];
  List<Topic> history = [];
  List<String> recentSearches = [];
  ThemeMode themeMode = ThemeMode.system;
  double contentScale = 1.0;
  bool compactFeed = false;

  /// 圣诞节日主题（默认开启）：控制节日配色与装饰，关闭后回到源流经典主题。
  bool festiveTheme = true;
  String? username;
  ForumUser? user;
  UserStats? _liveStats;
  bool statsLoading = false;
  bool statsUnavailable = false;
  Uri? backendUri;
  BackendClient? backendClient;
  String? _cachedKey;
  String? _cachedClientId;
  AppState(
    this.prefs, {
    FlutterSecureStorage? secureStorage,
    ForumRepository? repository,
  }) : secureStorage =
           secureStorage ??
           const FlutterSecureStorage(
             mOptions: MacOsOptions(usesDataProtectionKeychain: false),
           ),
       repository = repository ?? DemoRepository() {
    _loadLocalData();
    themeMode = ThemeMode.values.firstWhere(
      (e) => e.name == prefs.getString('theme'),
      orElse: () => ThemeMode.system,
    );
    final savedScale = prefs.getDouble('content_scale');
    contentScale = savedScale != null && contentScales.contains(savedScale)
        ? savedScale
        : 1.0;
    compactFeed = prefs.getBool('compact_feed') ?? false;
    festiveTheme = prefs.getBool('festive_theme') ?? true;
    final defined = const String.fromEnvironment('BACKEND_URL');
    setBackendUri(
      defined.isNotEmpty ? defined : prefs.getString('backend_url'),
      persist: false,
    );
  }
  String get _scope => repository.isDemo ? 'demo' : 'live-$username';
  final readNotifications = <int>{};

  Future<void> markNotificationsRead(Iterable<int> ids) async {
    readNotifications.addAll(ids);
    while (readNotifications.length > 500) {
      readNotifications.remove(readNotifications.first);
    }
    notifyListeners();
    await prefs.setStringList('$_scope-read-notices',
        readNotifications.map((id) => '$id').toList());
  }

  int? savedFloor(int id) => prefs.getInt('$_scope-floor-$id');

  Future<void> saveFloor(int id, int floor) async {
    if (floor < 1 || savedFloor(id) == floor) return;
    await prefs.setInt('$_scope-floor-$id', floor);
  }

  String exportCollections() => jsonEncode({
    'format': 'shuiyuan-flow/1',
    'bookmarks': bookmarks.map((t) => t.toJson()).toList(),
    'drafts': drafts.map((d) => d.toJson()).toList(),
  });

  void _loadLocalData() {
    readNotifications
      ..clear()
      ..addAll((prefs.getStringList('$_scope-read-notices') ?? [])
          .map(int.tryParse).whereType<int>());
    bookmarks = _parseItems('$_scope-bookmarks', Topic.fromJson);
    drafts = _parseItems('$_scope-drafts', Draft.fromJson);
    history = _parseItems('$_scope-history', Topic.fromJson);
    recentSearches = _readStrings('$_scope-searches');
  }

  List<String> _readStrings(String key) {
    try {
      final raw = jsonDecode(prefs.getString(key) ?? '[]');
      if (raw is! List) return [];
      final seen = <String>{};
      final result = <String>[];
      for (final item in raw.whereType<String>()) {
        final trimmed = item.trim();
        if (trimmed.isEmpty || !seen.add(trimmed)) continue;
        result.add(trimmed);
        if (result.length >= searchHistoryLimit) break;
      }
      return result;
    } catch (_) {
      return [];
    }
  }

  List<T> _parseItems<T>(String key, T Function(Map<String, dynamic>) parse) {
    final result = <T>[];
    for (final item in _readList(key)) {
      try {
        result.add(parse(item));
      } catch (_) {
        // 单条损坏数据不能阻塞启动或丢弃其他可恢复记录。
      }
    }
    return result;
  }

  List<Map<String, dynamic>> _readList(String key) {
    try {
      return (jsonDecode(prefs.getString(key) ?? '[]') as List)
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> restoreSession() async {
    if (!communityAccessEnabled || prefs.getBool('live_mode') != true) return;
    final key = await secureStorage.read(key: 'shuiyuan_api_key');
    final id = await secureStorage.read(key: 'shuiyuan_client_id');
    if (key != null && id != null) {
      _cachedKey = key;
      _cachedClientId = id;
      await connect(key, id);
    }
  }

  /// 可选同源代理：留空则直连水源；配置后复用 web/ 服务的缓存与限流保护。
  Future<bool> setBackendUri(String? raw, {bool persist = true}) async {
    final trimmed = raw?.trim() ?? '';
    final parsed = BackendClient.tryParse(trimmed.isNotEmpty ? trimmed : null);
    if (trimmed.isNotEmpty && parsed == null) return false;
    backendUri = parsed?.base;
    backendClient?.close();
    backendClient = parsed;
    if (persist) {
      if (parsed == null) {
        await prefs.remove('backend_url');
      } else {
        await prefs.setString('backend_url', parsed.base.toString());
      }
    }
    if (_cachedKey != null &&
        _cachedClientId != null &&
        repository is DiscourseRepository) {
      final next = DiscourseRepository(
        apiKey: _cachedKey!,
        clientId: _cachedClientId!,
        proxy: backendUri,
      );
      try {
        final profile = await next.currentUser();
        repository.close();
        repository = next;
        user = profile;
        username = profile.username;
        _resetProfileData();
        _loadLocalData();
      } catch (_) {
        next.close();
      }
    }
    notifyListeners();
    return true;
  }

  Future<BackendConfig?> discoverBackendConfig() async {
    final client = backendClient;
    if (client == null) return null;
    try {
      return await client.config();
    } catch (_) {
      return null;
    }
  }

  Future<void> connect(String key, String clientId) async {
    if (!communityAccessEnabled)
      throw const ForumException('当前构建为离线体验版，尚未启用真实社区联调。');
    final next = DiscourseRepository(
      apiKey: key.trim(),
      clientId: clientId.trim(),
      proxy: backendUri,
    );
    try {
      final profile = await next.currentUser();
      await secureStorage.write(key: 'shuiyuan_api_key', value: key.trim());
      await secureStorage.write(
        key: 'shuiyuan_client_id',
        value: clientId.trim(),
      );
      await prefs.setBool('live_mode', true);
      repository.close();
      repository = next;
      user = profile;
      username = profile.username;
      _cachedKey = key.trim();
      _cachedClientId = clientId.trim();
      _resetProfileData();
      _loadLocalData();
      notifyListeners();
    } catch (_) {
      next.close();
      rethrow;
    }
  }

  Future<void> disconnect() async {
    final current = repository;
    if (current is DiscourseRepository) {
      // Dela：站点没有密钥管理界面，退出前必须撤销；失败（网络 / 非 403、404）直接抛出，
      // 由调用方保留本机凭据供重试，避免留下无法撤销的休眠密钥。
      await current.revoke();
    }
    await secureStorage.delete(key: 'shuiyuan_api_key');
    await secureStorage.delete(key: 'shuiyuan_client_id');
    await prefs.setBool('live_mode', false);
    repository.close();
    repository = DemoRepository();
    username = null;
    user = null;
    _cachedKey = null;
    _cachedClientId = null;
    _resetProfileData();
    _loadLocalData();
    notifyListeners();
  }

  void _resetProfileData() {
    _liveStats = null;
    statsLoading = false;
    statsUnavailable = false;
  }

  /// 站内媒体图片加载所需的凭据与代理配置：始终与当前仓库实例保持一致。
  MediaAuth get mediaAuth {
    final current = repository;
    if (current is DiscourseRepository) {
      return MediaAuth(
        proxy: current.proxy,
        apiKey: current.apiKey,
        clientId: current.clientId,
      );
    }
    return MediaAuth(proxy: backendUri);
  }

  /// 当前账号信息：离线体验使用虚构演示用户；联网后来自 `/session/current.json`。
  ForumUser get account => repository.isDemo
      ? DemoRepository.demoUser
      : (user ?? ForumUser(username: username ?? '已连接'));

  /// 离线体验返回虚构演示统计；联网后仅在站点返回 `user_summary` 时有值。
  UserStats? get stats =>
      repository.isDemo ? DemoRepository.demoStats : _liveStats;

  Future<void> loadStats({bool force = false}) async {
    if (repository.isDemo || statsLoading) return;
    if (!force && (_liveStats != null || statsUnavailable)) return;
    final name = username;
    if (name == null) return;
    final source = repository;
    statsLoading = true;
    statsUnavailable = false;
    notifyListeners();
    try {
      final result = await source.userStats(name);
      if (!identical(source, repository)) return;
      _liveStats = result;
      statsUnavailable = result == null;
    } catch (_) {
      if (!identical(source, repository)) return;
      statsUnavailable = true;
    } finally {
      if (identical(source, repository)) {
        statsLoading = false;
        notifyListeners();
      }
    }
  }

  /// 记录最近阅读的话题（仅本机、按账号作用域隔离），供「浏览历史」使用。
  Future<void> recordVisit(Topic t) async {
    final next = [t, ...history.where((e) => e.id != t.id)];
    if (next.length > historyLimit) next.removeRange(historyLimit, next.length);
    history = next;
    notifyListeners();
    try {
      await prefs.setString(
        '$_scope-history',
        jsonEncode(next.map((e) => e.toJson()).toList()),
      );
    } catch (_) {
      // 写入失败不阻断阅读；本次会话仍可在内存中查看记录。
    }
  }

  Future<void> clearHistory() async {
    history = [];
    final prefix = '$_scope-floor-';
    final keys = prefs.getKeys().where((key) => key.startsWith(prefix)).toList();
    await Future.wait([prefs.remove('$_scope-history'), ...keys.map(prefs.remove)]);
    notifyListeners();
  }

  /// 记录一次搜索关键词：去重并移到最前，最多保留 [searchHistoryLimit] 条。
  Future<void> recordSearch(String raw) async {
    final value = raw.trim();
    if (value.isEmpty) return;
    final next = [value, ...recentSearches.where((e) => e != value)];
    if (next.length > searchHistoryLimit) {
      next.removeRange(searchHistoryLimit, next.length);
    }
    recentSearches = next;
    notifyListeners();
    try {
      await prefs.setString('$_scope-searches', jsonEncode(next));
    } catch (_) {
      // 写入失败不阻断搜索；本次会话仍可在内存中看到最近关键词。
    }
  }

  Future<void> clearSearchHistory() async {
    recentSearches = [];
    await prefs.remove('$_scope-searches');
    notifyListeners();
  }

  bool isBookmarked(Topic t) => bookmarks.any((e) => e.id == t.id);
  Future<void> toggleBookmark(Topic t) async {
    final next = [...bookmarks];
    isBookmarked(t) ? next.removeWhere((e) => e.id == t.id) : next.add(t);
    await prefs.setString(
      '$_scope-bookmarks',
      jsonEncode(next.map((e) => e.toJson()).toList()),
    );
    bookmarks = next;
    notifyListeners();
  }

  Future<void> saveDraft(Draft d) async {
    final next = [...drafts.where((e) => e.id != d.id), d];
    await prefs.setString(
      '$_scope-drafts',
      jsonEncode(next.map((e) => e.toJson()).toList()),
    );
    drafts = next;
    notifyListeners();
  }

  Future<void> deleteDraft(String id) async {
    final next = drafts.where((e) => e.id != id).toList();
    await prefs.setString(
      '$_scope-drafts',
      jsonEncode(next.map((e) => e.toJson()).toList()),
    );
    drafts = next;
    notifyListeners();
  }

  Future<void> setTheme(ThemeMode mode) async {
    await prefs.setString('theme', mode.name);
    themeMode = mode;
    notifyListeners();
  }

  /// 设置帖子正文字号；非法值直接忽略，保持当前档位。
  Future<void> setContentScale(double scale) async {
    if (!contentScales.contains(scale) || scale == contentScale) return;
    await prefs.setDouble('content_scale', scale);
    contentScale = scale;
    notifyListeners();
  }

  /// 信息流紧凑密度：仅影响话题卡片留白与摘要行数，持久化在本机。
  Future<void> setCompactFeed(bool value) async {
    if (compactFeed == value) return;
    await prefs.setBool('compact_feed', value);
    compactFeed = value;
    notifyListeners();
  }

  /// 圣诞节日主题开关：持久化在本机，相同取值不重复通知。
  Future<void> setFestiveTheme(bool value) async {
    if (festiveTheme == value) return;
    await prefs.setBool('festive_theme', value);
    festiveTheme = value;
    notifyListeners();
  }

  @override
  void dispose() {
    repository.close();
    super.dispose();
  }
}
