/// 楼层阅读相关的 HTML 预处理：引用残片清理、媒体地址重写与站内楼层链接解析。
///
/// 水源（Discourse）生成的 `aside.quote` 引用摘要在图片等富文本场景下会把
/// 原始 HTML 转义成文字并截断，留下 `&lt;div class=&quot;...` 这类残片。
/// 这里按 Web 端 `sanitizeCooked` 的规则处理：截断残片并追加「查看原楼层」链接。
/// 媒体地址与 Web 端 `mediaUrl` 对齐：站内静态资源在配置了同源代理时改走
/// `/api/media?url=`，复用代理的图片缓存与类型/大小校验。
library;

/// 站内话题或楼层引用，例如 `/t/42`、`/t/42/7`、`/t/<slug>/42/7`。
class FloorRef {
  final int topicId;
  final int? postNumber;
  const FloorRef(this.topicId, this.postNumber);
  @override
  String toString() => 'FloorRef($topicId, $postNumber)';
}

final RegExp _digitsOnly = RegExp(r'^\d+$');
final RegExp _quotePattern = RegExp(
  r'<aside\b([^>]*)>([\s\S]*?)</aside>',
  caseSensitive: false,
);
final RegExp _blockquotePattern = RegExp(
  r'(<blockquote\b[^>]*>)([\s\S]*?)(</blockquote>)',
  caseSensitive: false,
);
final RegExp _quoteControlsPattern = RegExp(
  r'<div\b[^>]*class="[^"]*\bquote-controls\b[^"]*"[^>]*>[\s\S]*?</div>',
  caseSensitive: false,
);

/// 转义后的 HTML 标签残片，如 `&lt;div class=&quot;...`。
final RegExp _escapedTagPattern = RegExp(
  r'&lt;[a-z][a-z0-9]*\s+[a-z-]+\s*=',
  caseSensitive: false,
);

/// 代码块里的转义标签是正常内容，不应被当作截断残片。
final RegExp _codeSpanPattern = RegExp(
  r'<(code|pre)\b[\s\S]*?</\1>',
  caseSensitive: false,
);

const String quoteTruncatedLabel = '引用内容未完整显示，查看原楼层';

/// 清理 `aside.quote`：移除站点注入的 `quote-controls`；一旦在引用正文
/// 发现被转义并截断的 HTML 残片，就丢弃残片并追加指向原楼层的链接。
///
/// 链接形如 `/t/<topicId>/<postNumber>`，由阅读器拦截后在应用内跳楼。
String prepareCooked(String html, {required int topicId}) {
  if (html.isEmpty || !html.toLowerCase().contains('<aside')) return html;
  return html.replaceAllMapped(_quotePattern, (quote) {
    final attrs = quote[1] ?? '';
    var inner = (quote[2] ?? '').replaceAll(_quoteControlsPattern, '');
    if (!inner.toLowerCase().contains('&lt;'))
      return '<aside$attrs>$inner</aside>';
    final quoteTopic = _attrInt(attrs, 'data-topic') ?? topicId;
    final quotePost = _attrInt(attrs, 'data-post');
    inner = inner.replaceAllMapped(_blockquotePattern, (block) {
      final body = block[2] ?? '';
      final cut = _fragmentIndex(body);
      if (cut == null) return block[0]!;
      final kept = body.substring(0, cut).trimRight();
      final link = quotePost == null
          ? ''
          : '<p><a href="/t/$quoteTopic/$quotePost">$quoteTruncatedLabel</a></p>';
      // 残片之后的内容在站点摘要里已经被截断，直接丢弃。
      return '${block[1]}$kept$link${block[3]}';
    });
    return '<aside$attrs>$inner</aside>';
  });
}

/// 在引用正文里查找第一处不在代码块内的转义标签残片。
int? _fragmentIndex(String body) {
  final codeRanges = <List<int>>[
    for (final m in _codeSpanPattern.allMatches(body)) [m.start, m.end],
  ];
  for (final m in _escapedTagPattern.allMatches(body)) {
    final inCode = codeRanges.any((r) => m.start >= r[0] && m.start < r[1]);
    if (!inCode) return m.start;
  }
  return null;
}

int? _attrInt(String attrs, String name) {
  final m = RegExp(
    '(?:^|\\s)$name\\s*=\\s*["\']?(\\d+)',
    caseSensitive: false,
  ).firstMatch(attrs);
  return m == null ? null : int.tryParse(m[1]!);
}

/// 解析站内话题或楼层链接，返回 `(topicId, postNumber?)`。
///
/// 支持 `/t/<id>`、`/t/<id>/<floor>`、`/t/<slug>/<id>[/<floor>]` 以及同源
/// 绝对地址；跨站地址与其他路径返回 null，由调用方按外链处理。
FloorRef? parseFloorLink(
  String rawUrl, {
  String origin = 'https://shuiyuan.sjtu.edu.cn',
}) {
  final trimmed = rawUrl.trim();
  if (trimmed.isEmpty) return null;
  final uri = Uri.tryParse(trimmed);
  if (uri == null) return null;
  if (uri.hasScheme) {
    final base = Uri.parse(origin);
    if (uri.scheme != base.scheme || uri.host != base.host) return null;
  } else if (trimmed.startsWith('//')) {
    // 协议相对地址指向其他主机。
    return null;
  }
  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  if (segments.length < 2 || segments[0] != 't') return null;
  String? idPart, floorPart;
  if (segments.length == 2) {
    if (_digitsOnly.hasMatch(segments[1])) idPart = segments[1];
  } else if (segments.length == 3) {
    if (_digitsOnly.hasMatch(segments[1]) &&
        _digitsOnly.hasMatch(segments[2])) {
      // /t/<topicId>/<postNumber>
      idPart = segments[1];
      floorPart = segments[2];
    } else if (_digitsOnly.hasMatch(segments[2])) {
      // /t/<slug>/<topicId>
      idPart = segments[2];
    }
  } else {
    // /t/<slug>/<topicId>/<postNumber>
    if (_digitsOnly.hasMatch(segments[2])) {
      idPart = segments[2];
      if (_digitsOnly.hasMatch(segments[3])) floorPart = segments[3];
    }
  }
  final topicId = idPart == null ? null : int.tryParse(idPart);
  if (topicId == null) return null;
  return FloorRef(topicId, floorPart == null ? null : int.tryParse(floorPart));
}

/// 同源代理 `/api/media` 允许转发的站内静态资源前缀（与 `web/server.mjs` 一致）。
final RegExp _proxyableMediaPath = RegExp(
  r'^/(?:uploads|images|user_avatar|assets)/',
);
final RegExp _mediaTagPattern = RegExp(
  r'<(?:img|video|audio|source)\b[^>]*>',
  caseSensitive: false,
);
final RegExp _mediaAttrPattern = RegExp(
  r'''(\s(?:src|poster)\s*=\s*)(?:"([^"]*)"|'([^']*)')''',
  caseSensitive: false,
);
final RegExp _imgTagPattern = RegExp(r'<img\b[^>]*>', caseSensitive: false);
final RegExp _classAttrPattern = RegExp(
  r'''\sclass\s*=\s*(?:"([^"]*)"|'([^']*)')''',
  caseSensitive: false,
);
final RegExp _srcAttrPattern = RegExp(
  r'''\ssrc\s*=\s*(?:"([^"]*)"|'([^']*)')''',
  caseSensitive: false,
);

/// 表情、头像、站点图标是装饰性图片，不进入灯箱图库。
final RegExp _decorativeImageClass = RegExp(
  r'(?:^|\s)(?:emoji|avatar|site-icon)(?:\s|$)',
  caseSensitive: false,
);
final RegExp _trailingSlashPattern = RegExp(r'/+$');

/// 解析并规范化正文媒体地址（`img[src]`、`video[poster|src]`、`audio[src]`、`source[src]`）。
///
/// - 相对地址按 [origin] 补全为绝对地址；
/// - 水源站内静态资源（`/uploads/`、`/images/`、`/user_avatar/`、`/assets/`）
///   在配置了同源代理 [proxy] 时改走 `<proxy>/api/media?url=...`；
/// - 外站 http(s) 地址保持原样；`data:image/` 内联图保留；
/// - `javascript:`、`vbscript:`、`data:text/...` 等不安全或非图片协议返回 null，
///   由调用方移除对应属性。
String? resolveMediaUrl(
  String raw, {
  String origin = 'https://shuiyuan.sjtu.edu.cn',
  Uri? proxy,
}) {
  var value = raw.trim();
  if (value.isEmpty) return null;
  // 属性里的 &amp; 先还原为 &，避免查询参数被解析成 amp;xxx。
  value = value.replaceAll('&amp;', '&');
  final lower = value.toLowerCase();
  if (lower.startsWith('data:')) {
    return lower.startsWith('data:image/') ? value : null;
  }
  final base = Uri.tryParse(origin);
  if (base == null || !base.hasScheme || base.host.isEmpty) return null;
  final String absolute;
  if (lower.startsWith('//')) {
    absolute = '${base.scheme}:$value';
  } else {
    final parsed = Uri.tryParse(value);
    if (parsed == null) return null;
    if (parsed.hasScheme) {
      // 只允许 http / https；javascript:、vbscript:、file: 等一律拒绝。
      if (parsed.scheme != 'http' && parsed.scheme != 'https') return null;
      absolute = value;
    } else {
      if (value.startsWith('#')) return null;
      absolute = base.resolve(value).toString();
    }
  }
  final target = Uri.tryParse(absolute);
  if (target == null) return null;
  if (proxy != null &&
      target.host == base.host &&
      _proxyableMediaPath.hasMatch(target.path)) {
    final proxyBase = proxy.toString().replaceFirst(_trailingSlashPattern, '');
    return '$proxyBase/api/media?url=${Uri.encodeQueryComponent(target.toString())}';
  }
  return absolute;
}

/// 重写正文里的媒体地址：补全相对路径，并在配置代理时让站内静态资源走
/// `<proxy>/api/media?url=`；不安全协议（`javascript:` 等）的地址直接移除。
String rewriteMediaUrls(
  String html, {
  String origin = 'https://shuiyuan.sjtu.edu.cn',
  Uri? proxy,
}) {
  if (html.isEmpty) return html;
  final lower = html.toLowerCase();
  if (!lower.contains('<img') &&
      !lower.contains('<video') &&
      !lower.contains('<audio') &&
      !lower.contains('<source')) {
    return html;
  }
  return html.replaceAllMapped(_mediaTagPattern, (tag) {
    return tag[0]!.replaceAllMapped(_mediaAttrPattern, (attr) {
      final prefix = attr[1]!;
      final quote = attr[2] != null ? '"' : "'";
      final value = attr[2] ?? attr[3] ?? '';
      final resolved = resolveMediaUrl(value, origin: origin, proxy: proxy);
      if (resolved == null) return '';
      final escaped = resolved
          .replaceAll('&', '&amp;')
          .replaceAll('"', '&quot;')
          .replaceAll("'", '&#39;');
      return '$prefix$quote$escaped$quote';
    });
  });
}

/// 提取正文中的内容图片地址（跳过 emoji / 头像等装饰图），保持出现顺序并去重。
///
/// 返回值是 HTML 属性里的地址（已还原 `&amp;`），供灯箱图库使用。
List<String> extractImageUrls(String html) {
  if (html.isEmpty) return const [];
  final seen = <String>{};
  final result = <String>[];
  for (final tag in _imgTagPattern.allMatches(html)) {
    final raw = tag[0]!;
    final cls = _classAttrPattern.firstMatch(raw);
    final classes = cls == null ? '' : (cls[1] ?? cls[2] ?? '');
    if (_decorativeImageClass.hasMatch(classes)) continue;
    final src = _srcAttrPattern.firstMatch(raw);
    if (src == null) continue;
    final value = (src[1] ?? src[2] ?? '').trim().replaceAll('&amp;', '&');
    if (value.isEmpty) continue;
    if (seen.add(value)) result.add(value);
  }
  return result;
}
