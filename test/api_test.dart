import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shuiyuan_flow/forum_api.dart';
import 'package:shuiyuan_flow/models.dart';

http.Response jsonOk(Object data) => http.Response(
  jsonEncode(data),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  DiscourseRepository repo(
    Future<http.Response> Function(http.Request) callback, {
    Uri? proxy,
  }) => DiscourseRepository(
    apiKey: 'test-key',
    clientId: 'test-client',
    client: MockClient(callback),
    proxy: proxy,
  );

  test('请求仅使用 User API 授权并解析标签、楼主与置顶字段', () async {
    final r = repo((request) async {
      expect(request.headers['User-Api-Key'], 'test-key');
      expect(request.headers['User-Api-Client-Id'], 'test-client');
      expect(request.headers.containsKey('Api-Key'), false);
      expect(request.followRedirects, false);
      if (request.url.path == '/site.json') return jsonOk({});
      expect(request.url.host, 'shuiyuan.sjtu.edu.cn');
      expect(request.url.path, '/latest.json');
      return jsonOk({
        'topic_list': {
          'topics': [
            {
              'id': 1,
              'title': '测试',
              'category_id': 2,
              'posts_count': 3,
              'tags': [
                {'id': 1, 'name': '校园', 'slug': 'campus'},
                {'id': 2, 'name': '', 'slug': 'empty'},
              ],
              'posters': [
                {
                  'user_id': 9,
                  'description': 'Original Poster, Most Recent Poster',
                },
              ],
              'pinned': true,
              'last_posted_at': '2026-12-24T08:00:00.000Z',
              'created_at': '2026-12-23T02:30:00.000Z',
            },
          ],
        },
        'users': [
          {'id': 9, 'username': 'alice'},
        ],
      });
    });
    final result = await r.topics();
    expect(result.single.replies, 2);
    expect(result.single.tags, ['校园']);
    expect(result.single.authorUsername, 'alice');
    expect(result.single.pinned, isTrue);
    expect(result.single.lastPostedAt?.toUtc(), DateTime.utc(2026, 12, 24, 8));
    expect(
      result.single.createdAt?.toUtc(),
      DateTime.utc(2026, 12, 23, 2, 30),
    );
    r.close();
  });

  test('时间字段缺失或非法时解析为 null，不误用默认时间', () {
    final missing = Topic.fromJson({'id': 1, 'title': '无时间'});
    expect(missing.lastPostedAt, isNull);
    expect(missing.createdAt, isNull);
    final bad = Topic.fromJson({
      'id': 2,
      'title': '非法时间',
      'last_posted_at': 'not-a-date',
      'created_at': '',
    });
    expect(bad.lastPostedAt, isNull);
    expect(bad.createdAt, isNull);
  });

  test('搜索正确编码查询与分页，并取 posts[].blurb 作为命中摘要', () async {
    final requests = <Uri>[];
    final r = repo((request) async {
      requests.add(request.url);
      if (request.url.path == '/site.json') {
        return jsonOk({
          'categories': [
            {'id': 1, 'name': '校园生活', 'slug': 'campus'},
          ],
        });
      }
      expect(request.url.path, '/search.json');
      if (request.url.queryParameters['page'] == '1') {
        return jsonOk({
          'topics': [
            {'id': 5, 'title': '食堂指南', 'posts_count': 2, 'category_id': 1},
          ],
          'posts': [
            {'topic_id': 5, 'blurb': '来自搜索的命中摘要'},
          ],
          'grouped_search_result': {'more_full_page_results': true},
        });
      }
      expect(request.url.queryParameters['page'], '2');
      return jsonOk({'topics': [], 'posts': []});
    });
    final first = await r.topics(query: '食堂 & 校园', categoryId: 1);
    expect(first.single.excerpt, '来自搜索的命中摘要');
    final search = requests.last;
    expect(search.queryParameters['q'], '食堂 & 校园 category:campus');
    expect(search.queryParameters['page'], '1');

    expect(
      await r.topics(query: '食堂 & 校园', categoryId: 1, page: 1),
      isEmpty,
    );
    expect(requests.last.queryParameters['q'], '食堂 & 校园 category:campus');
    expect(requests.last.queryParameters['page'], '2');

    // 站点未给出更多结果时，继续翻页直接返回空且不再请求。
    final count = requests.length;
    expect(
      await r.topics(query: '食堂 & 校园', categoryId: 1, page: 2),
      isEmpty,
    );
    expect(requests.length, count);
    r.close();
  });

  test('分类使用 /site.json 的 slug 路由，并缓存站点结构', () async {
    final paths = <String>[];
    final r = repo((request) async {
      paths.add(request.url.path);
      if (request.url.path == '/site.json') {
        return jsonOk({
          'categories': [
            {'id': 3, 'name': '学习交流', 'slug': 'study', 'color': '3F51B5'},
            {'id': 0, 'name': '未分类', 'slug': 'uncategorized'},
          ],
          'top_tags': [
            {'id': 1, 'name': '精品', 'slug': 'featured'},
          ],
          'custom_emoji': [
            {'name': 'sjtu', 'url': '/images/emoji/sjtu.png'},
          ],
        });
      }
      expect(request.url.path, '/c/study/3.json');
      return jsonOk({
        'topic_list': {'topics': []},
      });
    });
    final cats = await r.categories();
    expect(cats.map((e) => e.name), ['学习交流']);
    expect(cats.single.color, '3F51B5');
    expect(r.topTags, ['精品']);
    expect(r.customEmoji['sjtu'], '/images/emoji/sjtu.png');
    await r.topics(categoryId: 3);
    expect(paths, ['/site.json', '/c/study/3.json']);
    r.close();
  });

  test('最新发布从服务端分页，保留游标并与活跃流隔离', () async {
    final r = repo((request) async {
      if (request.url.path == '/site.json') return jsonOk({});
      expect(request.url.path, '/latest.json');
      final q = request.url.queryParameters;
      final newest = q['order'] == 'created';
      if (newest) expect(q['ascending'], 'false');
      final second = q.containsKey('cursor');
      if (second) expect(q['cursor'], newest ? 'new+2' : 'hot');
      return jsonOk({
        'topic_list': {
          'topics': [
            {'id': (newest ? 10 : 20) + (second ? 1 : 0)},
          ],
          if (!second) 'more_topics_url': newest ? '/latest?cursor=new%2B2' : '/latest?cursor=hot',
        },
      });
    });
    expect((await r.topics(newest: true)).single.id, 10);
    expect((await r.topics()).single.id, 20);
    expect((await r.topics(newest: true, page: 1)).single.id, 11);
    expect((await r.topics(page: 1)).single.id, 21);
    expect(await r.topics(newest: true, page: 2), isEmpty);
  });

  test('翻页改用 more_topics_url，规整 .json 并拒绝跨站地址', () async {
    final requests = <Uri>[];
    final r = repo((request) async {
      requests.add(request.url);
      if (request.url.path == '/site.json') return jsonOk({});
      if (request.url.path == '/latest.json' &&
          request.url.queryParameters['page'] == null) {
        return jsonOk({
          'topic_list': {
            'topics': [
              {'id': 1, 'title': '第一页', 'posts_count': 1},
            ],
            'more_topics_url': '/latest?page=1',
          },
        });
      }
      if (request.url.path == '/latest.json' &&
          request.url.queryParameters['page'] == '1') {
        return jsonOk({
          'topic_list': {
            'topics': [
              {'id': 2, 'title': '第二页', 'posts_count': 1},
            ],
            'more_topics_url': 'https://evil.example/latest?page=2',
          },
        });
      }
      throw StateError('unexpected ${request.url}');
    });
    expect((await r.topics()).single.title, '第一页');
    expect((await r.topics(page: 1)).single.title, '第二页');
    expect(await r.topics(page: 2), isEmpty);
    final more = requests.firstWhere((u) => u.query.isNotEmpty);
    expect(more.path, '/latest.json');
    expect(more.queryParameters['page'], '1');
    r.close();
  });

  test('标签流请求 /tag/<编码名称>.json，分页沿用 more_topics_url 且按标签隔离', () async {
    final requests = <Uri>[];
    final encoded = Uri.encodeComponent('精品');
    final r = repo((request) async {
      requests.add(request.url);
      if (request.url.path == '/site.json') {
        return jsonOk({
          'top_tags': [
            {'id': 1, 'name': '精品'},
            {'id': 2, 'name': '美食'},
          ],
        });
      }
      if (request.url.path == '/tag/$encoded.json' &&
          request.url.query.isEmpty) {
        return jsonOk({
          'topic_list': {
            'topics': [
              {
                'id': 8,
                'title': '精品话题',
                'posts_count': 2,
                'tags': [
                  {'name': '精品'},
                ],
              },
            ],
            'more_topics_url': '/tag/$encoded?page=1',
          },
        });
      }
      if (request.url.path == '/tag/$encoded.json' &&
          request.url.queryParameters['page'] == '1') {
        return jsonOk({
          'topic_list': {
            'topics': [
              {'id': 9, 'title': '精品第二页', 'posts_count': 1},
            ],
          },
        });
      }
      throw StateError('unexpected ${request.url}');
    });
    final first = await r.topics(tag: '精品');
    expect(first.single.title, '精品话题');
    expect(first.single.tags, ['精品']);
    expect(r.topTags, ['精品', '美食']);
    final second = await r.topics(tag: '精品', page: 1);
    expect(second.single.title, '精品第二页');
    final more = requests.last;
    expect(more.path, '/tag/$encoded.json');
    expect(more.queryParameters['page'], '1');
    // 最后一页没有 more_topics_url 后不再请求；其他标签不复用「精品」的分页游标。
    expect(await r.topics(tag: '精品', page: 2), isEmpty);
    final before = requests.length;
    expect(await r.topics(tag: '美食', page: 1), isEmpty);
    expect(requests.length, before);
    r.close();
  });

  test('跳楼请求 /t/<id>/<postNumber>.json，保留最高楼号与完整 stream', () async {
    final paths = <String>[];
    final r = repo((request) async {
      paths.add(request.url.path);
      return jsonOk({
        'id': 12,
        'highest_post_number': 40,
        'post_stream': {
          'stream': [301, 302, 303],
          'posts': [
            {
              'id': 301,
              'post_number': 20,
              'username': 'alice',
              'cooked': '<p>第二十楼</p>',
            },
            {
              'id': 302,
              'post_number': 21,
              'username': 'bob',
              'cooked': '<p>第二十一楼</p>',
            },
          ],
        },
      });
    });
    final window = await r.thread(12, postNumber: 20);
    expect(paths, ['/t/12/20.json']);
    expect(window.posts.map((p) => p.number), [20, 21]);
    expect(window.highestPostNumber, 40);
    expect(window.stream, [301, 302, 303]);
    await r.thread(12);
    expect(paths.last, '/t/12.json');
    r.close();
  });

  test('演示数据：精品与热门标签可筛选，跳楼返回完整演示话题', () async {
    final r = DemoRepository();
    expect(r.featuredTag, '精品');
    expect(r.topTags, contains('美食'));
    expect((await r.topics(tag: '精品')).map((t) => t.id), [1, 4]);
    expect((await r.topics(tag: '美食')).single.id, 5);
    expect(await r.topics(tag: '不存在的标签'), isEmpty);
    expect((await r.topics()).length, 6);
    final thread = await r.thread(1, postNumber: 2);
    expect(thread.highestPostNumber, 3);
    expect(thread.posts.map((p) => p.number), [1, 2, 3]);
  });

  for (final status in [302, 401, 403, 429, 500]) {
    test('HTTP $status 转换为可理解错误', () async {
      final r = repo((_) async => http.Response('{}', status));
      await expectLater(r.thread(1), throwsA(isA<ForumException>()));
      r.close();
    });
  }

  test('HTML 登录页不被当作 JSON', () async {
    final r = repo((_) async => http.Response('<html>login</html>', 200));
    await expectLater(r.thread(1), throwsA(isA<ForumException>()));
    r.close();
  });

  test('服务端业务错误不会误报发布成功', () async {
    final r = repo((_) async => http.Response('{"errors":["denied"]}', 200));
    await expectLater(
      r.publish(const Draft(id: 'a', title: 't', body: 'b', categoryId: 1)),
      throwsA(isA<ForumException>()),
    );
    r.close();
  });

  test('回复只发送 topic_id 不新建主题', () async {
    final r = repo((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/posts.json');
      final fields = Uri.splitQueryString(request.body);
      expect(fields['topic_id'], '42');
      expect(fields.containsKey('title'), false);
      expect(fields['raw'], '回复内容');
      return http.Response('{"topic_id":42}', 200);
    });
    expect(
      await r.publish(
        const Draft(
          id: 'a',
          title: '回复',
          body: '回复内容',
          categoryId: 1,
          topicId: 42,
        ),
      ),
      42,
    );
    r.close();
  });

  test('批量楼层使用重复键 post_ids[] 且单批不超过 100 个 id', () async {
    final requests = <http.Request>[];
    final r = repo((request) async {
      requests.add(request);
      final id =
          int.parse(request.url.queryParametersAll['post_ids[]']!.first);
      return jsonOk({
        'post_stream': {
          'posts': [
            {
              'id': id,
              'username': 'alice',
              'cooked': '<p>hello</p>',
              'post_number': 21,
            },
          ],
        },
      });
    });
    final first = await r.morePosts(1, [21]);
    expect(first.single.number, 21);
    expect(requests.single.url.path, '/t/1/posts.json');
    expect(requests.single.url.query, 'post_ids%5B%5D=21');
    expect(requests.single.url.queryParametersAll['post_ids[]'], ['21']);

    requests.clear();
    final ids = List.generate(150, (i) => i + 1);
    await r.morePosts(1, ids);
    expect(requests.length, 2);
    final firstBatch = requests[0].url.queryParametersAll['post_ids[]']!;
    final secondBatch = requests[1].url.queryParametersAll['post_ids[]']!;
    expect(firstBatch, hasLength(100));
    expect(firstBatch.first, '1');
    expect(firstBatch.last, '100');
    expect(secondBatch, hasLength(50));
    expect(secondBatch.first, '101');
    expect(secondBatch.last, '150');
    r.close();
  });

  test('话题详情解析 highest_post_number 与 actions_summary 点赞', () async {
    final r = repo((request) async {
      expect(request.url.path, '/t/7.json');
      return jsonOk({
        'id': 7,
        'title': '长话题',
        'posts_count': 2,
        'highest_post_number': 8,
        'post_stream': {
          'stream': [70, 71],
          'posts': [
            {
              'id': 70,
              'post_number': 1,
              'username': 'alice',
              'cooked': '<p>a</p>',
              'created_at': '2026-12-24T08:00:00.000Z',
              'actions_summary': [
                {'id': 2, 'count': 3, 'acted': true},
              ],
            },
            {
              'id': 71,
              'post_number': 8,
              'username': 'bob',
              'cooked': '<p>b</p>',
              'actions_summary': [
                {'id': 2, 'count': 0},
              ],
            },
          ],
        },
      });
    });
    final thread = await r.thread(7);
    expect(thread.highestPostNumber, 8);
    expect(thread.stream, [70, 71]);
    expect(thread.posts.first.likes, 3);
    expect(thread.posts.first.liked, isTrue);
    expect(
      thread.posts.first.createdAt?.toUtc(),
      DateTime.utc(2026, 12, 24, 8),
    );
    expect(thread.posts.last.likes, 0);
    expect(thread.posts.last.liked, isFalse);
    expect(thread.posts.last.createdAt, isNull);
    r.close();
  });

  test('429 按 Retry-After 暂停，后续请求在暂停期内不再发出', () async {
    var calls = 0;
    final r = repo((request) async {
      calls++;
      return http.Response('{}', 429, headers: {'retry-after': '7'});
    });
    await expectLater(
      r.thread(1),
      throwsA(
        isA<ForumException>().having(
          (e) => e.message,
          'message',
          contains('7 秒'),
        ),
      ),
    );
    await expectLater(
      r.thread(1),
      throwsA(
        isA<ForumException>().having(
          (e) => e.message,
          'message',
          contains('触发限流'),
        ),
      ),
    );
    expect(calls, 1);
    r.close();
  });

  test('请求额度为每 60 秒 20 次，超限后不再发出请求', () async {
    var calls = 0;
    final r = repo((request) async {
      calls++;
      return jsonOk({
        'current_user': {
          'username': 'alice',
          'name': ' 张三 ',
          'trust_level': 3,
          'avatar_template': '/user_avatar/shuiyuan.sjtu.edu.cn/alice/{size}/1.png',
        },
      });
    });
    for (var i = 0; i < 20; i++) {
      final user = await r.currentUser();
      expect(user.username, 'alice');
      expect(user.displayName, '张三');
      expect(user.trustLevel, 3);
      expect(user.avatarTemplate, contains('{size}'));
    }
    await expectLater(
      r.currentUser(),
      throwsA(
        isA<ForumException>().having(
          (e) => e.message,
          'message',
          contains('20 次/60 秒'),
        ),
      ),
    );
    expect(calls, 20);
    r.close();
  });

  test('密钥撤销使用 POST，403/404 视为已失效，其他错误抛出', () async {
    final requests = <http.Request>[];
    var status = 200;
    final r = repo((request) async {
      requests.add(request);
      return http.Response('{}', status);
    });
    await r.revoke();
    expect(requests.single.method, 'POST');
    expect(requests.single.url.path, '/user-api-key/revoke');
    expect(requests.single.headers['User-Api-Key'], 'test-key');
    status = 403;
    await r.revoke();
    status = 404;
    await r.revoke();
    status = 500;
    await expectLater(r.revoke(), throwsA(isA<ForumException>()));
    r.close();
  });

  test('个人统计与我的话题使用标准用户路由，站点未开放时统计返回 null', () async {
    final seen = <String>[];
    final r = repo((request) async {
      seen.add(request.url.path);
      if (request.url.path == '/u/alice/summary.json') {
        return jsonOk({
          'user_summary': {
            'days_visited': 53,
            'posts_read_count': 20000,
            'likes_received': 160,
            'likes_given': 158,
          },
        });
      }
      if (request.url.path == '/u/denied/summary.json') {
        return http.Response('{}', 404);
      }
      if (request.url.path == '/topics/created-by/alice.json') {
        return jsonOk({
          'topic_list': {
            'topics': [
              {
                'id': 5,
                'title': '我的话题',
                'posts_count': 4,
                'category_id': 2,
                'posters': [
                  {'user_id': 1, 'description': 'Original Poster'},
                ],
                'tags': [
                  {'id': 1, 'name': '笔记', 'slug': 'notes'},
                ],
              },
            ],
          },
          'users': [
            {'id': 1, 'username': 'alice'},
          ],
        });
      }
      throw StateError('unexpected ${request.url}');
    });
    final stats = await r.userStats('alice');
    expect(stats!.daysVisited, 53);
    expect(stats.postsRead, 20000);
    expect(stats.likesReceived, 160);
    expect(stats.likesGiven, 158);
    expect(await r.userStats('denied'), isNull);
    final mine = await r.myTopics('alice');
    expect(mine.single.title, '我的话题');
    expect(mine.single.authorUsername, 'alice');
    expect(mine.single.tags, ['笔记']);
    expect(seen, [
      '/u/alice/summary.json',
      '/u/denied/summary.json',
      '/topics/created-by/alice.json',
    ]);
    r.close();
  });

  test('代理模式只发送 X-Shuiyuan-* 头并改写为 /api/discourse 路径', () async {
    final requests = <http.Request>[];
    final r = repo((request) async {
      requests.add(request);
      return jsonOk({
        'current_user': {'username': 'proxy-user'},
      });
    }, proxy: Uri.parse('https://flow.example.com'));
    final user = await r.currentUser();
    expect(user.username, 'proxy-user');
    expect(
      requests.single.url.toString(),
      'https://flow.example.com/api/discourse/session/current.json',
    );
    expect(requests.single.headers['X-Shuiyuan-Key'], 'test-key');
    expect(requests.single.headers['X-Shuiyuan-Client-Id'], 'test-client');
    expect(requests.single.headers.containsKey('User-Api-Key'), false);
    r.close();
  });
}
