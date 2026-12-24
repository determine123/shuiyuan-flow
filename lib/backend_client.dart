import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'forum_api.dart';

/// `/api/v1/config` 声明的后端能力，供 Flutter 与 Web 共享同一套契约。
class BackendConfig {
  final String service;
  final String version;
  final String communityOrigin;
  final String featuredTag;
  final bool authEnabled;
  final bool cacheEnabled;
  final int rateLimit;
  final int windowSeconds;

  const BackendConfig({
    required this.service,
    required this.version,
    required this.communityOrigin,
    required this.featuredTag,
    required this.authEnabled,
    required this.cacheEnabled,
    required this.rateLimit,
    required this.windowSeconds,
  });

  factory BackendConfig.fromJson(Map<String, dynamic> json) {
    final rate = json['rateLimit'] as Map?;
    return BackendConfig(
      service: '${json['service'] ?? 'shuiyuan-flow-mobile'}',
      version: '${json['version'] ?? '1.1.0'}',
      communityOrigin: '${json['communityOrigin'] ?? 'https://shuiyuan.sjtu.edu.cn'}',
      featuredTag: '${json['featuredTag'] ?? '精品'}',
      authEnabled: json['authEnabled'] != false,
      cacheEnabled: json['cacheEnabled'] != false,
      rateLimit: (rate?['limit'] as num?)?.toInt() ?? 20,
      windowSeconds: (rate?['windowSeconds'] as num?)?.toInt() ?? 60,
    );
  }
}

/// 可选的同源代理客户端：凭据经请求头透传，服务端无状态转发且不落盘。
class BackendClient {
  final Uri base;
  final http.Client _client;

  BackendClient({required Uri base, http.Client? client})
    : base = base.path.endsWith('/')
          ? base
          : Uri.parse('${base.toString().replaceFirst(RegExp(r'/$'), '')}/'),
      _client = client ?? http.Client();

  /// 只接受明确的 http/https 地址，避免误配置导致异常。
  static BackendClient? tryParse(String? input, {http.Client? client}) {
    final raw = input?.trim() ?? '';
    if (raw.isEmpty) return null;
    final uri = Uri.tryParse(raw);
    if (uri == null || !uri.hasScheme || !uri.hasAuthority ||
        (uri.scheme != 'http' && uri.scheme != 'https')) {
      return null;
    }
    final clean = uri.replace(path: uri.path.replaceFirst(RegExp(r'/$'), ''), query: '', fragment: '');
    return BackendClient(base: clean, client: client);
  }

  Uri endpoint(String path, [Map<String, String>? query]) =>
      base.resolve('/api/discourse$path').replace(queryParameters: query);

  Map<String, String> credentialHeaders(String apiKey, String clientId) => {
    'X-Shuiyuan-Key': apiKey,
    'X-Shuiyuan-Client-Id': clientId,
  };

  Future<BackendConfig> config() async {
    final response = await _client
        .get(base.resolve('/api/v1/config'))
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      throw ForumException('代理服务返回异常（HTTP ${response.statusCode}）');
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data is! Map<String, dynamic>) {
      throw const ForumException('代理服务返回了不支持的数据格式');
    }
    return BackendConfig.fromJson(data);
  }

  /// 解析后端统一错误包 `{error, code, retryAfter}`，兼容旧版 Discourse errors 数组。
  static ForumException errorFrom(http.Response response) {
    String? message;
    String? code;
    int? retryAfter;
    try {
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is Map) {
        message = data['error'] as String?;
        code = data['code'] as String?;
        retryAfter = (data['retryAfter'] as num?)?.toInt();
        if (message == null && data['errors'] is List) {
          message = (data['errors'] as List).join('；');
        }
      }
    } catch (_) {
      // 非 JSON 响应沿用状态码提示
    }
    if (response.statusCode == 429) {
      final retry = retryAfter ?? int.tryParse(response.headers['retry-after'] ?? '');
      return ForumException(
        retry != null
            ? '请求过于频繁，请 ${retry} 秒后重试。'
            : '请求过于频繁（每 60 秒最多 20 次），请稍后重试。',
      );
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      return ForumException('${message ?? '访问被拒绝'}（${code ?? 'AUTH_REQUIRED'}）');
    }
    return ForumException(message ?? '请求失败（HTTP ${response.statusCode}）');
  }

  void close() => _client.close();
}
