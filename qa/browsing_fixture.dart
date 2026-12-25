import 'package:shuiyuan_flow/forum_api.dart';
import 'package:shuiyuan_flow/models.dart';

/// 合成数据仅用于体验测试，不访问真实水源社区。
class BrowsingFixture extends DemoRepository {
  final int count;
  bool fail = false;
  BrowsingFixture({this.count = 500});
  @override
  Future<List<Topic>> topics({
    int page = 0,
    int? categoryId,
    String query = '',
    String? tag,
    bool newest = false,
  }) async {
    if (fail) throw const ForumException('合成网络错误，请重试');
    if (page > 0) return [];
    return List.generate(
          count,
          (i) => Topic(
            id: 10000 + i,
            title: '合成测试话题 ${i.toString().padLeft(4, '0')} · 校园阅读体验',
            categoryId: 1 + i % 4,
            replies: i % 50,
            views: i * 11,
            tags: ['测试数据'],
          ),
        )
        .where(
          (t) =>
              (categoryId == null || t.categoryId == categoryId) &&
              (tag == null || t.tags.contains(tag)) &&
              (query.isEmpty || t.title.contains(query)),
        )
        .toList();
  }

  @override
  Future<TopicThread> thread(int topicId, {int? postNumber}) async {
    final posts = List.generate(
      40,
      (i) => ForumPost(
        id: topicId * 100 + i,
        number: i + 1,
        username: '测试用户$i',
        cooked:
            '<h3>合成长帖第 ${i + 1} 楼</h3>'
            '<p>${List.filled(8, '这是合成阅读内容，用于验证长话题和滚动。').join()}</p>'
            '<pre><code>final message = "hello Shuiyuan";</code></pre>'
            '<table><tr><th>项目</th><th>说明</th></tr><tr><td>阅读</td><td>合成数据</td></tr></table>',
      ),
    );
    final stream = List.generate(40, (i) => topicId * 100 + i);
    if (postNumber == null) return TopicThread(posts, stream, 40);
    // 与真实站点一致：/t/<id>/<postNumber>.json 只返回目标附近的一段楼层。
    final start = (postNumber - 3).clamp(1, 40);
    final end = (postNumber + 6).clamp(1, 41);
    return TopicThread(posts.sublist(start - 1, end), stream, 40);
  }
}
