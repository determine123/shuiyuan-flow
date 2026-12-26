import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shuiyuan_flow/app_state.dart';
import 'package:shuiyuan_flow/forum_api.dart';
import 'package:shuiyuan_flow/main.dart';
import 'package:shuiyuan_flow/models.dart';

/// 40 楼合成话题：首次只返回前 20 楼；带 postNumber 时模拟
/// `/t/<id>/<postNumber>.json` 只返回目标楼层附近的一段窗口。
class _LongThreadRepo extends DemoRepository {
  int? lastPostNumber;
  int threadCalls = 0;

  @override
  Future<TopicThread> thread(int topicId, {int? postNumber}) async {
    threadCalls += 1;
    lastPostNumber = postNumber;
    final all = List.generate(
      40,
      (i) => ForumPost(
        id: 500 + i,
        number: i + 1,
        username: '测试用户${i + 1}',
        // 第 14 楼模拟当前用户两小时前回复 2 楼，用于验证「我」徽标、相对时间与回复标记跳楼。
        replyToPostNumber: i == 13 ? 2 : null,
        yours: i == 13,
        createdAt: i == 13
            ? DateTime.now().subtract(const Duration(hours: 2, minutes: 5))
            : null,
        cooked:
            '<p>第 ${i + 1} 楼正文</p>'
            '${i == 0 ? '<p>快捷链接：<a href="/t/$topicId/35">直达第 35 楼</a></p>' : ''}',
      ),
    );
    final stream = all.map((p) => p.id).toList();
    if (postNumber == null) {
      return TopicThread(all.take(20).toList(), stream, 40);
    }
    final start = (postNumber - 4).clamp(1, 40);
    final end = (postNumber + 4).clamp(1, all.length);
    return TopicThread(all.sublist(start - 1, end), stream, 40);
  }
}

/// 非演示模式单帖：正文含两张内容图与一个表情，用于验证媒体地址重写、
/// 灯箱图库与正文字号倍率。
const _mediaHtml =
    '<p>正文里有两张图：</p>'
    '<p><img src="/uploads/a.png" alt="示意图一">'
    '<img src="https://shuiyuan.sjtu.edu.cn/uploads/b.png" alt="示意图二"></p>'
    '<p><img class="emoji" src="/images/emoji/smile.png" alt=":smile:"></p>';

class _MediaThreadRepo extends DemoRepository {
  @override
  bool get isDemo => false;

  @override
  Future<TopicThread> thread(int topicId, {int? postNumber}) async =>
      TopicThread(
        [
          ForumPost(
            id: 900,
            number: 1,
            username: '测试用户',
            cooked: _mediaHtml,
          ),
        ],
        [900],
        1,
      );
}

Future<AppState> start(
  WidgetTester tester, {
  Size size = const Size(400, 850),
  ForumRepository? repo,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({});
  final state = AppState(
    await SharedPreferences.getInstance(),
    repository: repo,
  );
  await tester.pumpWidget(ShuiyuanApp(state: state));
  await tester.pumpAndSettle();
  return state;
}

void main() {
  testWidgets('跳往远处后保存可见楼层，重开可继续阅读', (tester) async {
    final repo = _LongThreadRepo();
    final state = await start(tester, repo: repo);
    final title = find.text('欢迎来到源流 · 让交流自然发生');
    await tester.tap(title);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('跳楼'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('末楼'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 500));
    final id = state.history.first.id;
    final saved = state.savedFloor(id);
    expect(saved, greaterThan(1));
    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();
    await tester.tap(title);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('跳楼'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('继续阅读 · $saved 楼'));
    await tester.pumpAndSettle();
    expect(find.text('#$saved'), findsOneWidget);
    await state.clearHistory();
    expect(state.savedFloor(id), isNull);
  });

  testWidgets('发现页提供「精品」与热门标签筛选，选择标签会清空分类与搜索词', (tester) async {
    await start(tester);
    final filters = find.byKey(const Key('feed-filters'));
    final horizontal = find
        .descendant(of: filters, matching: find.byType(Scrollable))
        .first;
    // 分类与标签共用一行横向胶囊，懒加载；滚动后将目标居中以确保完整可点。
    Future<void> reveal(Finder target) async {
      await tester.scrollUntilVisible(target, 100, scrollable: horizontal);
      await Scrollable.ensureVisible(
        tester.element(target),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
    }

    // M3 Chip 的标签由自定义 RenderObject 绘制、不参与命中，测试里按胶囊键点击。
    final featuredChip = find.byKey(const ValueKey('tag-chip-精品'));
    final foodChip = find.byKey(const ValueKey('tag-chip-美食'));
    await reveal(featuredChip);
    await tester.tap(featuredChip);
    await tester.pumpAndSettle();
    expect(find.text('欢迎来到源流 · 让交流自然发生'), findsOneWidget);
    expect(find.text('用 Flutter 构建五端一致的阅读体验'), findsOneWidget);
    expect(find.text('秋日校园散步，你最喜欢哪条路线？'), findsNothing);
    // 标签筛选时演示横幅隐藏。
    expect(find.text('让交流，自然发生。'), findsNothing);

    // 继续滚动标签区，选择普通热门标签。
    await reveal(foodChip);
    await tester.tap(foodChip);
    await tester.pumpAndSettle();
    expect(find.text('一人食灵感：今天吃点什么'), findsOneWidget);
    expect(find.text('欢迎来到源流 · 让交流自然发生'), findsNothing);
    expect(find.text('秋日校园散步，你最喜欢哪条路线？'), findsNothing);

    // 回到「全部话题」恢复完整列表。
    await tester.drag(filters, const Offset(1000, 0));
    await tester.pumpAndSettle();
    expect(find.text('全部话题'), findsOneWidget);
    await tester.tap(find.text('全部话题'));
    await tester.pumpAndSettle();
    expect(find.text('让交流，自然发生。'), findsOneWidget);
    expect(find.text('秋日校园散步，你最喜欢哪条路线？'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('阅读器清理引用残片，「查看原楼层」跳楼定位；跳楼输入校验', (tester) async {
    await start(tester);
    await tester.tap(find.text('欢迎来到源流 · 让交流自然发生'));
    await tester.pumpAndSettle();

    final quoteLink = find.textContaining(
      '引用内容未完整显示，查看原楼层',
      findRichText: true,
    );
    await tester.scrollUntilVisible(
      quoteLink,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(quoteLink, findsOneWidget);
    // 站点截断留下的转义残片不应出现在阅读器里。
    expect(
      find.textContaining('lightbox-wrapper', findRichText: true),
      findsNothing,
    );

    await tester.tapOnText(find.textRange.ofSubstring('引用内容未完整显示，查看原楼层'));
    await tester.pumpAndSettle();
    final secondFloor = tester.getRect(find.text('#2'));
    expect(secondFloor.top, greaterThanOrEqualTo(0));
    expect(secondFloor.bottom, lessThanOrEqualTo(850));

    // 跳楼对话框：超出范围就地提示，不关闭对话框。
    await tester.tap(find.byTooltip('跳楼'));
    await tester.pumpAndSettle();
    expect(find.text('跳转到楼层'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('jump-floor')), '9');
    await tester.tap(find.text('跳转'));
    await tester.pumpAndSettle();
    expect(find.text('请输入 1–3 之间的楼层号'), findsOneWidget);
    expect(find.text('跳转到楼层'), findsOneWidget);

    // 合法楼层关闭对话框并定位到 3 楼。
    await tester.enterText(find.byKey(const Key('jump-floor')), '3');
    await tester.tap(find.text('跳转'));
    await tester.pumpAndSettle();
    expect(find.text('跳转到楼层'), findsNothing);
    final thirdFloor = tester.getRect(find.text('#3'));
    expect(thirdFloor.top, greaterThanOrEqualTo(0));
    expect(thirdFloor.bottom, lessThanOrEqualTo(850));
    expect(tester.takeException(), isNull);
  });

  testWidgets('跳楼按 /t/<id>/<postNumber>.json 取回目标窗口，合并后高亮定位', (tester) async {
    final repo = _LongThreadRepo();
    await start(tester, repo: repo);
    await tester.tap(find.text('欢迎来到源流 · 让交流自然发生'));
    await tester.pumpAndSettle();
    expect(find.textContaining('第 1 楼正文', findRichText: true), findsOneWidget);
    expect(find.textContaining('第 35 楼正文', findRichText: true), findsNothing);
    expect(repo.threadCalls, 1);

    await tester.tap(find.byTooltip('跳楼'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('jump-floor')), '35');
    await tester.tap(find.text('跳转'));
    await tester.pumpAndSettle();

    expect(repo.lastPostNumber, 35);
    expect(repo.threadCalls, 2);
    final target = find.textContaining('第 35 楼正文', findRichText: true);
    expect(target, findsOneWidget);
    final rect = tester.getRect(target);
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(850));
    // 目标窗口只有 31–39 楼，21–30 楼未被请求。
    expect(find.textContaining('第 25 楼正文', findRichText: true), findsNothing);
    // 命中楼层高亮。
    final card = tester.widget<Card>(
      find.ancestor(of: target, matching: find.byType(Card)).first,
    );
    expect(card.color, isNotNull);
    // 合并后的列表仍保留「加载更多回复」入口（滚到末尾可见）。
    await tester.scrollUntilVisible(
      find.text('加载更多回复'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('加载更多回复'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('阅读器内站内楼层链接在应用内跳楼，不再弹出外链确认', (tester) async {
    final repo = _LongThreadRepo();
    await start(tester, repo: repo);
    await tester.tap(find.text('欢迎来到源流 · 让交流自然发生'));
    await tester.pumpAndSettle();

    await tester.tapOnText(find.textRange.ofSubstring('直达第 35 楼'));
    await tester.pumpAndSettle();
    expect(repo.lastPostNumber, 35);
    expect(find.text('打开外部链接'), findsNothing);
    final target = find.textContaining('第 35 楼正文', findRichText: true);
    expect(target, findsOneWidget);
    final rect = tester.getRect(target);
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(850));
    expect(tester.takeException(), isNull);
  });

  testWidgets('正文图片补全为水源地址，点击图片以同帖图库打开灯箱并定位到该图', (tester) async {
    await start(tester, repo: _MediaThreadRepo());
    await tester.tap(find.text('欢迎来到源流 · 让交流自然发生'));
    await tester.pumpAndSettle();

    final htmlFinder = find.byType(HtmlWidget);
    expect(htmlFinder, findsOneWidget);
    final html = tester.widget<HtmlWidget>(htmlFinder).html;
    expect(html, contains('src="https://shuiyuan.sjtu.edu.cn/uploads/a.png"'));
    expect(html, contains('src="https://shuiyuan.sjtu.edu.cn/uploads/b.png"'));
    expect(
      html,
      contains('src="https://shuiyuan.sjtu.edu.cn/images/emoji/smile.png"'),
    );
    expect(html, isNot(contains('src="/uploads/')));

    // 测试环境不加载网络图片：直接触发 HtmlWidget 的 onTapImage 回调模拟点击第二张图。
    final widget = tester.widget<HtmlWidget>(htmlFinder);
    widget.onTapImage!(
      ImageMetadata(
        alt: '示意图二',
        sources: const [
          ImageSource('https://shuiyuan.sjtu.edu.cn/uploads/b.png'),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('image-lightbox')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('lightbox-counter'))).data,
      '2 / 2',
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('image-lightbox')),
        matching: find.text('示意图二'),
      ),
      findsOneWidget,
    );

    // 表情不进入图库：上一张切到第一张后即到边界。
    await tester.tap(find.byKey(const Key('lightbox-prev')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('lightbox-counter'))).data,
      '1 / 2',
    );

    await tester.tap(find.byKey(const Key('lightbox-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('image-lightbox')), findsNothing);
    expect(
      find.textContaining('正文里有两张图', findRichText: true),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('阅读进度条随滚动更新，滚过一屏出现「回到顶部」，跳楼后进度同步', (tester) async {
    final repo = _LongThreadRepo();
    await start(tester, repo: repo);
    await tester.tap(find.text('欢迎来到源流 · 让交流自然发生'));
    await tester.pumpAndSettle();

    double progress() => tester
        .widget<LinearProgressIndicator>(
          find.byKey(const Key('thread-progress')),
        )
        .value!;
    expect(progress(), 0);
    expect(find.byTooltip('回到顶部'), findsNothing);
    expect(find.text('回复'), findsOneWidget);

    final list = find.byType(Scrollable).first;
    await tester.drag(list, const Offset(0, -900));
    await tester.pumpAndSettle();
    final scrolled = progress();
    expect(scrolled, greaterThan(0));
    expect(scrolled, lessThan(1));
    expect(find.byTooltip('回到顶部'), findsOneWidget);
    // 「回到顶部」悬浮在「回复」上方，互不遮挡。
    final topRect = tester.getRect(find.byTooltip('回到顶部'));
    final replyRect = tester.getRect(
      find.ancestor(
        of: find.text('回复'),
        matching: find.byType(FloatingActionButton),
      ),
    );
    expect(topRect.bottom, lessThan(replyRect.top));

    // 回到顶部：平滑滚回开头，进度归零、按钮隐藏，「回复」仍在。
    await tester.tap(find.byTooltip('回到顶部'));
    await tester.pumpAndSettle();
    expect(progress(), 0);
    expect(find.byTooltip('回到顶部'), findsNothing);
    expect(find.text('回复'), findsOneWidget);
    expect(find.textContaining('第 1 楼正文', findRichText: true), findsOneWidget);

    // 跳楼到远端楼层：进度条随定位滚动同步前进。
    await tester.tap(find.byTooltip('跳楼'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('jump-floor')), '35');
    await tester.tap(find.text('跳转'));
    await tester.pumpAndSettle();
    expect(find.textContaining('第 35 楼正文', findRichText: true), findsOneWidget);
    expect(progress(), greaterThan(scrolled));
    expect(find.byTooltip('回到顶部'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('阅读页标题随滚动切换，楼中展示时间、「我」徽标与可点击的回复标记', (tester) async {
    final repo = _LongThreadRepo();
    await start(tester, repo: repo);
    await tester.tap(find.text('欢迎来到源流 · 让交流自然发生'));
    await tester.pumpAndSettle();

    Finder appBarTitle(String text) => find.descendant(
      of: find.byType(AppBar),
      matching: find.text(text),
    );
    // 顶部：顶栏显示通用标题，不显示话题标题；第 14 楼尚未进入视口。
    expect(find.text('话题详情'), findsOneWidget);
    expect(appBarTitle('欢迎来到源流 · 让交流自然发生'), findsNothing);
    expect(find.text('我'), findsNothing);

    // 滚到第 14 楼：顶栏切换为话题标题，出现「我」徽标、相对时间与可点的回复标记。
    await tester.scrollUntilVisible(
      find.text('回复 #2'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('话题详情'), findsNothing);
    expect(appBarTitle('欢迎来到源流 · 让交流自然发生'), findsOneWidget);
    expect(find.text('我'), findsOneWidget);
    expect(find.text('2 小时前'), findsOneWidget);

    // 点击「回复 #2」跳回第 2 楼并高亮，被回复楼层进入视口。
    expect(find.byTooltip('跳到第 2 楼'), findsOneWidget);
    await tester.tap(find.text('回复 #2'));
    await tester.pumpAndSettle();
    final secondFloor = tester.getRect(find.text('#2'));
    expect(secondFloor.top, greaterThanOrEqualTo(0));
    expect(secondFloor.bottom, lessThanOrEqualTo(850));
    expect(repo.lastPostNumber, isNull);

    // 继续向下滚动后「回到顶部」出现；回顶后顶栏恢复通用标题。
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -900));
    await tester.pumpAndSettle();
    expect(appBarTitle('欢迎来到源流 · 让交流自然发生'), findsOneWidget);
    await tester.tap(find.byTooltip('回到顶部'));
    await tester.pumpAndSettle();
    expect(find.text('话题详情'), findsOneWidget);
    expect(appBarTitle('欢迎来到源流 · 让交流自然发生'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('阅读器正文字号跟随设置倍率实时变化，并在重启后保留', (tester) async {
    final state = await start(tester, repo: _MediaThreadRepo());
    await tester.tap(find.text('欢迎来到源流 · 让交流自然发生'));
    await tester.pumpAndSettle();

    double bodyFontSize() =>
        tester.widget<HtmlWidget>(find.byType(HtmlWidget).first).textStyle!.fontSize!;
    expect(bodyFontSize(), 15.5);

    await state.setContentScale(1.3);
    await tester.pumpAndSettle();
    expect(bodyFontSize(), closeTo(15.5 * 1.3, 0.001));
    expect(state.prefs.getDouble('content_scale'), 1.3);

    await state.setContentScale(1.15);
    await tester.pumpAndSettle();
    expect(bodyFontSize(), closeTo(15.5 * 1.15, 0.001));

    // 新会话从本地偏好恢复上次选择的档位。
    final restored = AppState(await SharedPreferences.getInstance());
    expect(restored.contentScale, 1.15);
    restored.dispose();
    expect(tester.takeException(), isNull);
  });
}
