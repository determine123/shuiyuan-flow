import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'backend_client.dart';
import 'forum_api.dart';
import 'models.dart';

class AppState extends ChangeNotifier {
  final SharedPreferences prefs;
  final FlutterSecureStorage secureStorage;
  ForumRepository repository;
  List<Topic> bookmarks = [];
  List<Draft> drafts = [];
  ThemeMode themeMode = ThemeMode.system;
  String? username;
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
    final defined = const String.fromEnvironment('BACKEND_URL');
    setBackendUri(defined.isNotEmpty ? defined : prefs.getString('backend_url'),
        persist: false);
  }
  String get _scope => repository.isDemo ? 'demo' : 'live-$username';
  void _loadLocalData() {
    bookmarks = _parseItems('$_scope-bookmarks', Topic.fromJson);
    drafts = _parseItems('$_scope-drafts', Draft.fromJson);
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
    if (_cachedKey != null && _cachedClientId != null &&
        repository is DiscourseRepository) {
      final next = DiscourseRepository(
        apiKey: _cachedKey!,
        clientId: _cachedClientId!,
        proxy: backendUri,
      );
      try {
        final user = await next.currentUser();
        repository.close();
        repository = next;
        username = user;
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
      final user = await next.currentUser();
      await secureStorage.write(key: 'shuiyuan_api_key', value: key.trim());
      await secureStorage.write(
        key: 'shuiyuan_client_id',
        value: clientId.trim(),
      );
      await prefs.setBool('live_mode', true);
      repository.close();
      repository = next;
      username = user;
      _cachedKey = key.trim();
      _cachedClientId = clientId.trim();
      _loadLocalData();
      notifyListeners();
    } catch (_) {
      next.close();
      rethrow;
    }
  }

  Future<void> disconnect() async {
    await secureStorage.delete(key: 'shuiyuan_api_key');
    await secureStorage.delete(key: 'shuiyuan_client_id');
    await prefs.setBool('live_mode', false);
    repository.close();
    repository = DemoRepository();
    username = null;
    _cachedKey = null;
    _cachedClientId = null;
    _loadLocalData();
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

  @override
  void dispose() {
    repository.close();
    super.dispose();
  }
}
