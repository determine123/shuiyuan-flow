import 'package:flutter_test/flutter_test.dart';
import 'package:shuiyuan_flow/forum_html.dart';

void main() {
  group('prepareCooked', () {
    test('可选为普通引用追加楼层入口，不重复插入原有链接', () {
      const html =
          '<aside class="quote" data-post="5"><blockquote>摘要</blockquote></aside>';
      expect(prepareCooked(html, topicId: 9), html);
      final result = prepareCooked(html, topicId: 9, linkQuotes: true);
      expect(result, contains('<a href="/t/9/5">查看原楼层</a>'));
      expect(prepareCooked(result, topicId: 9, linkQuotes: true), result);
      const linked =
          '<aside class="quote" data-post="5" data-topic="8"><a href="/t/slug/8/5">原帖</a></aside>';
      expect(prepareCooked(linked, topicId: 9, linkQuotes: true), linked);
      const cut =
          '<aside class="quote" data-post="5"><blockquote>&lt;img src="x"</blockquote></aside>';
      final truncated = prepareCooked(cut, topicId: 9, linkQuotes: true);
      expect(truncated, contains(quoteTruncatedLabel));
      expect('查看原楼层'.allMatches(truncated), hasLength(1));
    });

    test('普通引用保留正文并移除 quote-controls', () {
      const html =
          '<p>正文</p>'
          '<aside class="quote no-group" data-username="alice" data-post="3" data-topic="42">'
          '<div class="title"><div class="quote-controls"></div>alice：</div>'
          '<blockquote><p>原始引用内容</p></blockquote>'
          '</aside><p>结束</p>';
      final out = prepareCooked(html, topicId: 42);
      expect(out, startsWith('<p>正文</p>'));
      expect(out, endsWith('<p>结束</p>'));
      expect(out, contains('<blockquote><p>原始引用内容</p></blockquote>'));
      expect(out, contains('alice：'));
      expect(out, isNot(contains('quote-controls')));
      expect(out, isNot(contains('查看原楼层')));
    });

    test('截断被转义的 HTML 残片并追加「查看原楼层」链接', () {
      const html =
          '<aside class="quote no-group" data-username="bob" data-post="7" data-topic="42">'
          '<div class="title"><div class="quote-controls"></div>bob：</div>'
          '<blockquote><p>引用开头 &lt;div class=&quot;lightbox-wrapper&quot;&gt;&lt;a href=&quot;x&quot;&gt; 残片</p></blockquote>'
          '</aside>';
      final out = prepareCooked(html, topicId: 42);
      expect(out, contains('<p>引用开头'));
      expect(out, isNot(contains('lightbox-wrapper')));
      expect(out, isNot(contains('残片')));
      expect(out, contains('<a href="/t/42/7">$quoteTruncatedLabel</a>'));
      expect(out.indexOf('引用开头'), lessThan(out.indexOf('查看原楼层')));
    });

    test('代码块里的转义标签是正常内容，不触发截断', () {
      const html =
          '<aside class="quote" data-post="2" data-topic="42"><blockquote>'
          '<p>示例代码：</p>'
          '<pre><code>&lt;div class=&quot;box&quot;&gt;demo&lt;/div&gt;</code></pre>'
          '</blockquote></aside>';
      final out = prepareCooked(html, topicId: 42);
      expect(
        out,
        contains('&lt;div class=&quot;box&quot;&gt;demo&lt;/div&gt;'),
      );
      expect(out, isNot(contains('查看原楼层')));
    });

    test('代码块之后出现的残片仍会被截断', () {
      const html =
          '<aside class="quote" data-post="4" data-topic="42"><blockquote>'
          '<pre><code>&lt;a href=&quot;x&quot;&gt;</code></pre>'
          '<p>正常段落</p><p>&lt;span id=&quot;tail&quot;&gt; 残片</p>'
          '</blockquote></aside>';
      final out = prepareCooked(html, topicId: 42);
      expect(out, contains('&lt;a href=&quot;x&quot;&gt;'));
      expect(out, contains('正常段落'));
      expect(out, isNot(contains('残片')));
      expect(out, contains('<a href="/t/42/4">$quoteTruncatedLabel</a>'));
    });

    test('缺少 data-post 时只清理残片，不追加楼层链接', () {
      const html =
          '<aside class="quote" data-topic="42"><blockquote>'
          '<p>开头 &lt;div class=&quot;x&quot;&gt; 残片</p>'
          '</blockquote></aside>';
      final out = prepareCooked(html, topicId: 42);
      expect(out, contains('开头'));
      expect(out, isNot(contains('&lt;div')));
      expect(out, isNot(contains('查看原楼层')));
    });

    test('缺少 data-topic 时回退到当前话题 id', () {
      const html =
          '<aside class="quote" data-post="5"><blockquote>'
          '<p>开头 &lt;b class=&quot;x&quot;&gt; 残</p>'
          '</blockquote></aside>';
      final out = prepareCooked(html, topicId: 99);
      expect(out, contains('<a href="/t/99/5">$quoteTruncatedLabel</a>'));
    });

    test('多个引用独立处理，正常引用不受相邻引用影响', () {
      const html =
          '<aside class="quote" data-post="2" data-topic="42"><blockquote>'
          '<p>甲 &lt;div class=&quot;a&quot;&gt; 残</p>'
          '</blockquote></aside>'
          '<p>中间</p>'
          '<aside class="quote" data-post="3" data-topic="42"><blockquote>'
          '<p>正常引用</p>'
          '</blockquote></aside>';
      final out = prepareCooked(html, topicId: 42);
      expect('<a href="/t/42/2">'.allMatches(out).length, 1);
      expect(out, isNot(contains('<a href="/t/42/3">')));
      expect(out, contains('<p>正常引用</p>'));
      expect(out, contains('<p>中间</p>'));
    });

    test('没有 aside 引用或空内容时原样返回', () {
      expect(prepareCooked('<p>只有正文</p>', topicId: 1), '<p>只有正文</p>');
      expect(prepareCooked('', topicId: 1), '');
    });
  });

  group('rewriteMediaUrls / resolveMediaUrl', () {
    final proxy = Uri.parse('https://proxy.example.com');

    test('站内相对资源补全为绝对地址，未配置代理时直连水源', () {
      const html =
          '<p><img src="/uploads/default/original/1X/a.png" alt="图"></p>';
      final out = rewriteMediaUrls(html);
      expect(
        out,
        contains(
          'src="https://shuiyuan.sjtu.edu.cn/uploads/default/original/1X/a.png"',
        ),
      );
      expect(out, isNot(contains('/api/media')));
    });

    test('配置代理后站内静态资源改走 /api/media?url=，含 images 与 user_avatar', () {
      const html =
          '<img src="/uploads/a.png">'
          '<img src="/images/emoji/1.png">'
          '<img src="https://shuiyuan.sjtu.edu.cn/user_avatar/shuiyuan/u/1.png">'
          '<img src="/assets/logo.svg">';
      final out = rewriteMediaUrls(html, proxy: proxy);
      String wrapped(String abs) =>
          'https://proxy.example.com/api/media?url=${Uri.encodeQueryComponent(abs)}';
      expect(
        out,
        contains(
          'src="${wrapped('https://shuiyuan.sjtu.edu.cn/uploads/a.png')}"',
        ),
      );
      expect(
        out,
        contains(
          'src="${wrapped('https://shuiyuan.sjtu.edu.cn/images/emoji/1.png')}"',
        ),
      );
      expect(
        out,
        contains(
          'src="${wrapped('https://shuiyuan.sjtu.edu.cn/user_avatar/shuiyuan/u/1.png')}"',
        ),
      );
      expect(
        out,
        contains(
          'src="${wrapped('https://shuiyuan.sjtu.edu.cn/assets/logo.svg')}"',
        ),
      );
    });

    test('非静态资源路径的站内地址只补全不代理', () {
      const html = '<img src="/t/42.json">';
      expect(
        rewriteMediaUrls(html, proxy: proxy),
        '<img src="https://shuiyuan.sjtu.edu.cn/t/42.json">',
      );
    });

    test('外站图片保持绝对地址，查询串的 &amp; 正确往返', () {
      const html = '<img src="https://cdn.example.com/pic.png?x=1&amp;y=2">';
      final out = rewriteMediaUrls(html, proxy: proxy);
      expect(
        out,
        contains('src="https://cdn.example.com/pic.png?x=1&amp;y=2"'),
      );
      expect(out, isNot(contains('/api/media')));
    });

    test('协议相对地址继承水源协议；站内资源同样可走代理', () {
      expect(
        resolveMediaUrl('//cdn.example.com/a.png'),
        'https://cdn.example.com/a.png',
      );
      expect(
        resolveMediaUrl('//shuiyuan.sjtu.edu.cn/uploads/b.png', proxy: proxy),
        startsWith('https://proxy.example.com/api/media?url='),
      );
    });

    test('视频 poster 与 source 的地址一并重写', () {
      const html =
          '<video poster="/uploads/poster.jpg" controls>'
          '<source src="/uploads/clip.mp4" type="video/mp4"></video>';
      final out = rewriteMediaUrls(html, proxy: proxy);
      expect(out, contains('poster="https://proxy.example.com/api/media?url='));
      expect(out, contains('src="https://proxy.example.com/api/media?url='));
      expect(
        out,
        contains(
          Uri.encodeQueryComponent(
            'https://shuiyuan.sjtu.edu.cn/uploads/poster.jpg',
          ),
        ),
      );
      expect(
        out,
        contains(
          Uri.encodeQueryComponent(
            'https://shuiyuan.sjtu.edu.cn/uploads/clip.mp4',
          ),
        ),
      );
    });

    test('不安全协议被移除，data:image 保留，其他 data/blob 拒绝', () {
      expect(resolveMediaUrl('javascript:alert(1)'), isNull);
      expect(resolveMediaUrl('vbscript:msgbox'), isNull);
      expect(resolveMediaUrl('blob:https://shuiyuan.sjtu.edu.cn/abc'), isNull);
      expect(resolveMediaUrl('file:///etc/passwd'), isNull);
      expect(resolveMediaUrl('data:text/html,<script>'), isNull);
      expect(
        resolveMediaUrl('data:image/png;base64,AAAA'),
        'data:image/png;base64,AAAA',
      );
      const html = '<img src="javascript:alert(1)" alt="x">';
      expect(rewriteMediaUrls(html), '<img alt="x">');
    });

    test('不含媒体标签的正文原样返回', () {
      const html = '<p>纯文本 <a href="/uploads/x">链接</a></p>';
      expect(rewriteMediaUrls(html, proxy: proxy), same(html));
      expect(rewriteMediaUrls('', proxy: proxy), '');
    });
  });

  group('extractImageUrls', () {
    test('按顺序提取内容图片并还原 &amp;，跳过 emoji 与头像', () {
      const html =
          '<p><img src="/uploads/a.png" alt="甲"><img class="emoji" src="/images/emoji/smile.png" alt=":smile:">'
          '<img src=\'/uploads/b.png?x=1&amp;y=2\' alt="乙">'
          '<img class="avatar user-avatar" src="/user_avatar/shuiyuan/u/1.png">'
          '<img src="/uploads/a.png" alt="重复"></p>';
      expect(extractImageUrls(html), [
        '/uploads/a.png',
        '/uploads/b.png?x=1&y=2',
      ]);
    });

    test('装饰图、无 src 或空正文返回空列表', () {
      expect(extractImageUrls(''), isEmpty);
      expect(extractImageUrls('<p>没有图片</p>'), isEmpty);
      expect(
        extractImageUrls(
          '<img class="emoji only-emoji" src="/images/emoji/a.png"><img alt="缺地址">',
        ),
        isEmpty,
      );
    });
  });

  group('parseFloorLink', () {
    test('解析 /t/<id>、/t/<id>/<floor> 与带 slug 的形式', () {
      final short = parseFloorLink('/t/42/5')!;
      expect(short.topicId, 42);
      expect(short.postNumber, 5);

      final slug = parseFloorLink(
        '/t/welcome-to-shuiyuan/42/5?u=alice#post_5',
      )!;
      expect(slug.topicId, 42);
      expect(slug.postNumber, 5);

      final topicOnly = parseFloorLink('/t/42')!;
      expect(topicOnly.topicId, 42);
      expect(topicOnly.postNumber, isNull);

      final slugOnly = parseFloorLink('/t/hello/42')!;
      expect(slugOnly.topicId, 42);
      expect(slugOnly.postNumber, isNull);
    });

    test('同源绝对地址可用，跨站与无关路径返回 null', () {
      final absolute = parseFloorLink(
        'https://shuiyuan.sjtu.edu.cn/t/slug/42/9',
      )!;
      expect(absolute.topicId, 42);
      expect(absolute.postNumber, 9);

      expect(parseFloorLink('https://evil.example/t/42/9'), isNull);
      expect(parseFloorLink('http://shuiyuan.sjtu.edu.cn/t/42/9'), isNull);
      expect(parseFloorLink('//evil.example/t/42/9'), isNull);
      expect(parseFloorLink('/latest.json'), isNull);
      expect(parseFloorLink('/t/abc'), isNull);
      expect(parseFloorLink('/u/alice'), isNull);
      expect(parseFloorLink(''), isNull);
    });
  });

  group('站内跳转', () {
    test('同源协议相对链接、楼层锚点与末楼', () {
      expect(
        parseFloorLink('//shuiyuan.sjtu.edu.cn/t/42#post_12')!.postNumber,
        12,
      );
      expect(parseFloorLink('/t/示例/42/#post_12')!.postNumber, 12);
      expect(parseFloorLink('/t/42/last')!.postNumber, -1);
      expect(parseFloorLink('/t/话题/42/last?u=example')!.postNumber, -1);
      expect(parseFloorLink('/t/42/3#post_5')!.postNumber, 3);
      expect(
        parseFloorLink('https://shuiyuan.sjtu.edu.cn:443/t/1')!.topicId,
        1,
      );
      expect(
        parseFloorLink(
          '//demo.invalid:8443/t/1',
          origin: 'https://demo.invalid:8443',
        )!.topicId,
        1,
      );
    });

    test('拒绝无效编号和未支持的子路径', () {
      for (final url in [
        '/t/0',
        '/t/0/2',
        '/t/-1/2',
        '/t/3/0',
        '/t/3/-1',
        '/t/test/12/0',
        '/t/test/12/nope',
        '/t/25#post_0',
        '/t/5//2',
        '/t/1/2/3',
        '/t/slug/1/2/3',
        '/t/2/last/more',
      ]) {
        expect(parseFloorLink(url), isNull, reason: url);
      }
    });

    test('解析分类、用户、标签、搜索与站内导航', () {
      final examples = <String, (ForumLinkKind, String)>{
        '/c/42': (ForumLinkKind.category, '42'),
        '/c/life/': (ForumLinkKind.category, 'life'),
        '/c/life/12': (ForumLinkKind.category, '12'),
        '/c/life/books/3': (ForumLinkKind.category, '3'),
        '/tag/%E4%B9%A6': (ForumLinkKind.tag, '书'),
        '/tags/dart': (ForumLinkKind.tag, 'dart'),
        '/u/%E5%90%8C%E5%AD%A6': (ForumLinkKind.user, '同学'),
        '/search?q=a+b%2Bc': (ForumLinkKind.search, 'a b+c'),
        '/search': (ForumLinkKind.search, ''),
        '//shuiyuan.sjtu.edu.cn/latest': (ForumLinkKind.latest, ''),
        '/new': (ForumLinkKind.newest, ''),
        '/categories': (ForumLinkKind.categories, ''),
        '/notifications': (ForumLinkKind.notifications, ''),
      };
      for (final e in examples.entries) {
        final link = parseForumLink(e.key)!;
        expect((link.kind, link.value), e.value, reason: e.key);
      }
    });

    test('拒绝伪造来源、凭据、危险路径段和错误编码', () {
      for (final host in [
        'https://shuiyuan.sjtu.edu.cn:444',
        '//shuiyuan.sjtu.edu.cn:444',
        'https://u@shuiyuan.sjtu.edu.cn',
        'https://@shuiyuan.sjtu.edu.cn',
        'http://shuiyuan.sjtu.edu.cn',
        '//shuiyuan.sjtu.edu.cn.evil.invalid',
      ]) {
        expect(parseForumLink('$host/tag/topic'), isNull, reason: host);
        expect(parseFloorLink('$host/t/12'), isNull, reason: host);
      }
      for (final url in [
        '/u/.',
        '/u/%2E%2e',
        '/tags/../latest',
        '/u/%2e%2E/t/3',
        '/u/alice%5cposts',
        '/tag/a%2Fb',
        '/tags/%252F',
        '/tag/a%00b',
        '/tag/%FF',
        '/search?q=%FF',
        '/u/name/summary',
        '/c/abc/0',
        '/c/abc/def',
        '/notifications/extra',
        '/login',
        '/user-api-key/new',
      ]) {
        expect(parseForumLink(url), isNull, reason: url);
        expect(parseFloorLink(url), isNull, reason: url);
      }
    });
  });
}
