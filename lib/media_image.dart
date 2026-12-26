import 'dart:collection';

import 'package:pointycastle/digests/sha256.dart';

import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show DiagnosticsProperty;

import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:http/http.dart' as http;

/// 站内媒体图片的加载与凭据处理。
///
/// 水源社区的 `/uploads/` 等站内资源需要登录后访问（见
/// `docs/ANDROID_LIVE_INTEGRATION.md` 第 7 条）。`Image.network` 不会携带
/// `X-Shuiyuan-Key` / `X-Shuiyuan-Client-Id`，因此这里统一用带凭据的 HTTP
/// 请求拿到图片字节，再交给 [MemoryImage] 渲染，并做一个小容量的内存缓存。
///
/// 非站内图片（外站 CDN）与 `data:` 内联图不经过这里，直接返回 [NetworkImage]。

/// 图片加载所需的凭据与同源代理配置。
class MediaAuth {
  /// 同源代理基址；非空时站内图片走 `<proxy>/api/media?url=` 并附带凭据头。
  final Uri? proxy;

  /// 站点 User API Key 与 Client ID；为空时按匿名请求（仅能加载公开资源）。
  final String? apiKey;
  final String? clientId;

  const MediaAuth({this.proxy, this.apiKey, this.clientId});

  static const MediaAuth none = MediaAuth();

  bool get hasCredentials =>
      apiKey != null &&
      apiKey!.isNotEmpty &&
      clientId != null &&
      clientId!.isNotEmpty;

  /// 判断目标地址是否是我方同源代理（`<proxy>/api/media`）。
  bool isProxyUrl(String url) {
    final uri = Uri.tryParse(url);
    final base = proxy;
    return base != null &&
        uri != null &&
        uri.path == '/api/media' &&
        uri.host.isNotEmpty &&
        uri.host == base.host &&
        uri.port == base.port &&
        uri.scheme == base.scheme;
  }

  /// 组装给站内直连请求的凭据头（Discourse User API 标准头）。
  Map<String, String> siteCredentialHeaders() => {
    if (hasCredentials) ...{
      'User-Api-Key': apiKey!,
      'User-Api-Client-Id': clientId!,
    },
  };

  /// 组装给同源代理 `/api/discourse`、`/api/media` 的凭据头（由代理转发上游）。
  Map<String, String> proxyCredentialHeaders() => {
    if (hasCredentials) ...{
      'X-Shuiyuan-Key': apiKey!,
      'X-Shuiyuan-Client-Id': clientId!,
    },
  };

  /// 按请求目标选择凭据头：代理用 `X-Shuiyuan-*`，直连水源用 `User-Api-*`。
  Map<String, String> credentialHeadersFor(String url) => isProxyUrl(url)
      ? proxyCredentialHeaders()
      : isCommunityMediaUrl(url)
      ? siteCredentialHeaders()
      : {};

  /// 两个配置是否等价（用于缓存键与变更判断）。
  String get signature => base64Encode(
    SHA256Digest().process(
      utf8.encode(jsonEncode([proxy?.toString(), apiKey, clientId])),
    ),
  );

  @override
  bool operator ==(Object other) =>
      other is MediaAuth && other.signature == signature;

  @override
  int get hashCode => signature.hashCode;
}

/// 判断 URL 是否指向水源站内资源（简化实现，不依赖 `forum_html.dart`）。
bool isCommunityMediaUrl(
  String url, {
  String origin = 'https://shuiyuan.sjtu.edu.cn',
}) {
  final uri = Uri.tryParse(url);
  if (uri == null || !uri.hasScheme) return false;
  final base = Uri.tryParse(origin);
  if (base == null) return false;
  return uri.scheme == base.scheme &&
      uri.host == base.host &&
      uri.port == base.port;
}

/// 站内图片请求错误：附带友好的中文提示与是否可重试。
class MediaLoadException implements Exception {
  final String message;
  final bool retryable;
  final int? statusCode;
  const MediaLoadException(
    this.message, {
    this.retryable = true,
    this.statusCode,
  });

  @override
  String toString() => message;
}

/// 带凭据的图片字节加载器：负责请求、错误分类与内存缓存。
class CommunityImageLoader {
  /// 内存缓存上限：按图片字节数粗略估算，避免大图占满内存。
  static const int _maxCacheBytes = 48 * 1024 * 1024;
  static const int _maxEntries = 80;

  static final LinkedHashMap<String, Uint8List> _cache =
      LinkedHashMap<String, Uint8List>();
  static int _cacheBytes = 0;

  /// 同一 URL 的并发请求合并，避免列表滚动时同一张图重复拉取。
  static final Map<String, Future<Uint8List>> _inflight = {};

  static http.Client _client = http.Client();

  /// 测试注入替身客户端（传 null 恢复默认）。
  static void debugSetClient(http.Client? client) {
    _client = client ?? http.Client();
    clearCache();
  }

  static void clearCache() {
    _cache.clear();
    _cacheBytes = 0;
    _inflight.clear();
  }

  static String _cacheKey(String url, MediaAuth auth) =>
      '$url#${auth.signature}';

  static void _discard(String url, MediaAuth auth, Uint8List bytes) {
    final key = _cacheKey(url, auth);
    if (identical(_cache[key], bytes)) {
      _cache.remove(key);
      _cacheBytes -= bytes.length;
    }
  }

  static void _remember(String key, Uint8List bytes) {
    if (bytes.length > _maxCacheBytes) return;
    final old = _cache.remove(key);
    if (old != null) _cacheBytes -= old.length;
    _cache[key] = bytes;
    _cacheBytes += bytes.length;
    while (_cache.length > _maxEntries || _cacheBytes > _maxCacheBytes) {
      final first = _cache.keys.first;
      _cacheBytes -= _cache.remove(first)!.length;
    }
  }

  /// 已缓存则立即返回，否则发起（并合并）网络请求。
  static Future<Uint8List> load(String url, MediaAuth auth) {
    final key = _cacheKey(url, auth);
    final cached = _cache.remove(key);
    if (cached != null) {
      _cache[key] = cached; // LRU：移到末尾
      return Future.value(cached);
    }
    final pending = _inflight[key];
    if (pending != null) return pending;
    final future = _fetch(url, auth)
        .then((bytes) {
          _remember(key, bytes);
          return bytes;
        })
        .whenComplete(() {
          _inflight.remove(key);
        });
    _inflight[key] = future;
    return future;
  }

  // 每次跳转重新判断来源，避免将自定义凭据转发给 CDN。
  static Future<http.Response> _request(
    Uri uri,
    Map<String, String> headers,
  ) async {
    final origin = uri.origin;
    for (var count = 0; count <= 5; count++) {
      final request = http.Request('GET', uri)..followRedirects = false;
      request.headers.addAll(headers);
      final result = await _client.send(request);
      final location = result.headers['location'];
      if (location == null ||
          !const [301, 302, 303, 307, 308].contains(result.statusCode)) {
        return http.Response.fromStream(result);
      }
      await result.stream.drain<void>();
      uri = uri.resolve(location);
      if (uri.scheme != 'https' &&
          (uri.scheme != 'http' || uri.origin != origin)) {
        throw const MediaLoadException('图片跳转地址无效。');
      }
      if (uri.origin != origin) headers = {'Accept': headers['Accept']!};
    }
    throw const MediaLoadException('图片重定向次数过多。');
  }

  static Future<Uint8List> _fetch(String url, MediaAuth auth) async {
    final uri = Uri.tryParse(url);
    if (uri == null) {
      throw const MediaLoadException('图片地址无效。', retryable: false);
    }
    final proxyUrl = auth.isProxyUrl(url);
    final community = proxyUrl || isCommunityMediaUrl(url);
    final headers = <String, String>{
      'Accept': 'image/avif,image/webp,image/*,*/*;q=0.8',
      'User-Agent': 'ShuiyuanFlow/0.3.5-preview.1',
      if (community) ...auth.credentialHeadersFor(url),
    };
    http.Response response;
    try {
      response = await _request(
        uri,
        headers,
      ).timeout(const Duration(seconds: 20));
    } on MediaLoadException {
      rethrow;
    } catch (_) {
      throw const MediaLoadException('图片加载失败，请检查网络后重试。');
    }
    if (response.statusCode != 200) {
      throw _errorFor(
        response,
        community: community,
        authenticated: auth.hasCredentials,
      );
    }
    final type = response.headers['content-type']?.toLowerCase() ?? '';
    if (type.isNotEmpty && !type.startsWith('image/')) {
      throw const MediaLoadException('目标不是图片资源。', retryable: false);
    }
    if (response.bodyBytes.isEmpty)
      throw const MediaLoadException('图片内容为空，请重试。');
    return response.bodyBytes;
  }

  static MediaLoadException _errorFor(
    http.Response response, {
    required bool community,
    required bool authenticated,
  }) {
    final status = response.statusCode;
    if (status == 403 && community && authenticated) {
      return const MediaLoadException(
        '当前账号权限不足，无法查看这张图片。',
        statusCode: 403,
        retryable: false,
      );
    }
    if (status == 401 || status == 403) {
      return MediaLoadException(
        community ? '图片需要登录后才能查看，请重新授权。' : '图片访问被拒绝（HTTP $status）。',
        statusCode: status,
        retryable: false,
      );
    }
    if (status == 404) {
      return const MediaLoadException(
        '图片不存在或已被删除。',
        retryable: false,
        statusCode: 404,
      );
    }
    if (status == 429) {
      return const MediaLoadException('图片加载过于频繁，请稍后重试。', statusCode: 429);
    }
    if (status >= 500) {
      return MediaLoadException('图片服务暂时不可用，请稍后重试。', statusCode: status);
    }
    // 代理返回的 JSON 错误包可能带有更具体的提示。
    try {
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is Map && data['error'] is String) {
        return MediaLoadException(
          '${data['error']}（HTTP $status）',
          statusCode: status,
        );
      }
    } catch (_) {
      // 非 JSON：使用通用错误。
    }
    return MediaLoadException('图片加载失败（HTTP $status）。', statusCode: status);
  }
}

/// 将图片加载错误转成给用户看的提示文案。
String mediaErrorText(Object error) {
  if (error is MediaLoadException) return error.message;
  return '图片加载失败，请检查网络后重试。';
}

/// 针对 [url] 的 [ImageProvider]：站内图片走带凭据的 [CommunityImageLoader]，
/// 其余（外站 CDN、`data:` 等）直接使用 [NetworkImage]（`data:` 由调用方处理）。
class CommunityImageProvider extends ImageProvider<CommunityImageProvider> {
  final String url;
  final MediaAuth auth;
  final double scale;

  /// 重试计数：参与缓存键比较，使 `Image` 缓存中的失败状态不会屏蔽重试。
  final int attempt;

  const CommunityImageProvider(
    this.url, {
    this.auth = MediaAuth.none,
    this.scale = 1.0,
    this.attempt = 0,
  });

  @override
  Future<CommunityImageProvider> obtainKey(ImageConfiguration configuration) =>
      Future.value(this);

  @override
  ImageStreamCompleter loadImage(
    CommunityImageProvider key,
    ImageDecoderCallback decode,
  ) {
    return MultiFrameImageStreamCompleter(
      codec: _loadAsync(decode),
      scale: key.scale,
      debugLabel: key.url,
      informationCollector: () => [
        DiagnosticsProperty<String>('URL', key.url),
        DiagnosticsProperty<bool>('站内图片', isCommunityMediaUrl(key.url)),
      ],
    );
  }

  Future<ui.Codec> _loadAsync(ImageDecoderCallback decode) async {
    final bytes = await CommunityImageLoader.load(url, auth);
    try {
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      return await decode(buffer);
    } catch (_) {
      CommunityImageLoader._discard(url, auth, bytes);
      throw const MediaLoadException('图片损坏或格式不受支持。');
    }
  }

  @override
  bool operator ==(Object other) =>
      other is CommunityImageProvider &&
      other.url == url &&
      other.scale == scale &&
      other.auth == auth &&
      other.attempt == attempt;

  @override
  int get hashCode => Object.hash(url, scale, auth, attempt);
}

/// 为图片 URL 选择合适的 [ImageProvider]。
///
/// 站内图片（水源 `uploads` / `images` / `user_avatar` / `assets` 及代理地址）
/// 统一走带凭据的加载器；外站图片仍用 [NetworkImage]。
ImageProvider imageProviderFor(String url, MediaAuth auth, {int attempt = 0}) {
  final uri = Uri.tryParse(url);
  if (uri != null && (uri.scheme == 'data' || uri.scheme == 'asset')) {
    return NetworkImage(url);
  }
  if (isCommunityMediaUrl(url) || auth.isProxyUrl(url)) {
    return CommunityImageProvider(url, auth: auth, attempt: attempt);
  }
  return NetworkImage(url);
}

bool _isProxyMedia(String url, MediaAuth auth) => auth.isProxyUrl(url);

/// 供 `HtmlWidget.factoryBuilder` 使用的图片工厂：接管网络图片的
/// [ImageProvider]，让正文里的站内图片同样带凭据加载；其余渲染保持默认行为。
class CommunityWidgetFactory extends WidgetFactory {
  final MediaAuth auth;
  final String origin;

  CommunityWidgetFactory({
    this.auth = MediaAuth.none,
    this.origin = 'https://shuiyuan.sjtu.edu.cn',
  });

  @override
  ImageProvider? imageProviderFromNetwork(String url) {
    if (url.isEmpty) return null;
    if (isCommunityMediaUrl(url, origin: origin) || _isProxyMedia(url, auth)) {
      return CommunityImageProvider(url, auth: auth);
    }
    return super.imageProviderFromNetwork(url);
  }
}

/// 站内图片部件：加载中显示占位，失败展示原因并支持点击重试。
class CommunityImage extends StatefulWidget {
  final String url;
  final MediaAuth auth;
  final BoxFit fit;
  final double? width;
  final double? height;
  final Widget? loadingPlaceholder;
  final Widget Function(BuildContext context, Object error, VoidCallback retry)?
  errorBuilder;

  const CommunityImage(
    this.url, {
    super.key,
    this.auth = MediaAuth.none,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.loadingPlaceholder,
    this.errorBuilder,
  });

  @override
  State<CommunityImage> createState() => _CommunityImageState();
}

class _CommunityImageState extends State<CommunityImage> {
  int _attempt = 0;

  void _retry() => setState(() => _attempt += 1);

  @override
  Widget build(BuildContext context) {
    final provider = imageProviderFor(
      widget.url,
      widget.auth,
      attempt: _attempt,
    );
    final image = Image(
      key: ValueKey('${widget.url}#$_attempt'),
      image: provider,
      fit: widget.fit,
      width: widget.width,
      height: widget.height,
      gaplessPlayback: true,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return widget.loadingPlaceholder ??
            const Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              ),
            );
      },
      errorBuilder: (context, error, stackTrace) {
        final builder = widget.errorBuilder;
        if (builder != null) return builder(context, error, _retry);
        return _DefaultMediaError(error: error, onRetry: _retry);
      },
    );
    return image;
  }
}

class _DefaultMediaError extends StatelessWidget {
  final Object error;
  final VoidCallback onRetry;
  const _DefaultMediaError({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onRetry,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.broken_image_outlined,
              size: 18,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                '${mediaErrorText(error)} 点击重试',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
