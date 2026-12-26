import 'package:flutter/material.dart';

import 'app_state.dart';
import 'app_theme.dart';
import 'christmas.dart';
import 'format.dart';
import 'models.dart';
import 'platform_ui.dart';

/// 消息与社区动态：只读展示 Discourse 通知，点击互动通知进入对应话题楼层。
class ActivityPage extends StatefulWidget {
  final AppState state;
  final ValueChanged<ForumNotification> onOpen;

  const ActivityPage({super.key, required this.state, required this.onOpen});

  @override
  State<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends State<ActivityPage> {
  List<ForumNotification> items = [];
  Set<int> get locallyRead => widget.state.readNotifications;
  bool loading = true;
  String? error;
  int filter = 0; // 0 全部 / 1 未读 / 2 提及与回复

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await widget.state.repository.notifications();
      if (!mounted) return;
      setState(() {
        items = result;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = '$e';
        loading = false;
      });
    }
  }

  bool _isRead(ForumNotification n) => n.read || locallyRead.contains(n.id);

  List<ForumNotification> get _visible => switch (filter) {
    1 => items.where((n) => !_isRead(n)).toList(),
    2 => items.where((n) => n.type == 1 || n.type == 2 || n.type == 3).toList(),
    _ => items,
  };

  IconData _iconFor(int type) => switch (type) {
    1 => Icons.alternate_email_rounded,
    2 || 3 => Icons.reply_rounded,
    5 => Icons.favorite_rounded,
    6 => Icons.mail_outline_rounded,
    31 => Icons.campaign_outlined,
    _ => Icons.notifications_none_rounded,
  };

  Color _colorFor(BuildContext context, int type) {
    final scheme = Theme.of(context).colorScheme;
    final festive = isFestiveTheme(context);
    return switch (type) {
      5 => const Color(0xFFD1556B),
      1 => festive ? scheme.secondary : const Color(0xFF3B6FE0),
      31 => scheme.tertiary,
      _ => scheme.primary,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final visible = _visible;
    final unread = items.where((n) => !_isRead(n)).toList();
    return Scaffold(
      backgroundColor: groupedSurface(theme),
      appBar: AppBar(
        title: const Text('消息动态'),
        actions: [
          if (unread.isNotEmpty)
            IconButton(
              tooltip: '将当前消息全部标为已读（仅本机）',
              onPressed: () {
                widget.state.markNotificationsRead(unread.map((n) => n.id));
                setState(() {});
              },
              icon: Badge.count(count: unread.length, child: const Icon(Icons.done_all)),
            ),
          IconButton(
            tooltip: '刷新动态',
            onPressed: loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (isFestiveTheme(context))
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer.withValues(
                            alpha: theme.brightness == Brightness.dark
                                ? 0.32
                                : 0.38,
                          ),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: scheme.primary.withValues(alpha: 0.14),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                widget.state.repository.isDemo
                                    ? '当前为离线演示通知，数据均为虚构；点击互动条目可体验楼层跳转。'
                                    : '来自水源社区的近期互动提醒；私信正文请前往网页端查看。',
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                            const SizedBox(width: 8),
                            ExcludeSemantics(
                              child: Snowflake(
                                size: 16,
                                color: scheme.primary.withValues(alpha: 0.6),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Text(
                        widget.state.repository.isDemo
                            ? '当前为离线演示通知，数据均为虚构；点击互动条目可体验楼层跳转。'
                            : '来自水源社区的近期互动提醒；私信正文请前往网页端查看。',
                        style: theme.textTheme.bodySmall,
                      ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (index, label) in const [
                          '全部',
                          '未读',
                          '提及与回复',
                        ].indexed)
                          ChoiceChip(
                            key: ValueKey('activity-filter-$index'),
                            label: Text(label),
                            selected: filter == index,
                            onSelected: (_) => setState(() => filter = index),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: loading
                    ? const Center(child: CircularProgressIndicator())
                    : error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.cloud_off_rounded,
                                size: 42,
                                color: scheme.onSurfaceVariant,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                '暂时无法加载动态',
                                style: theme.textTheme.titleMedium,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                error!,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall,
                              ),
                              const SizedBox(height: 14),
                              FilledButton(
                                onPressed: _load,
                                child: const Text('重试'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : visible.isEmpty
                    ? Center(
                        child: Text(
                          '这一分类下暂时没有通知',
                          style: theme.textTheme.bodyLarge,
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
                          itemCount: visible.length,
                          itemBuilder: (context, index) {
                            final item = visible[index];
                            final read = _isRead(item);
                            final accent = _colorFor(context, item.type);
                            return Card(
                              margin: const EdgeInsets.only(bottom: 10),
                              child: InkWell(
                                key: ValueKey('notification-${item.id}'),
                                borderRadius: BorderRadius.circular(20),
                                onTap: () {
                                  widget.state.markNotificationsRead([item.id]);
                                  setState(() {});
                                  widget.onOpen(item);
                                },
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    14,
                                    14,
                                    14,
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        width: 40,
                                        height: 40,
                                        decoration: BoxDecoration(
                                          color: accent.withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(
                                            13,
                                          ),
                                        ),
                                        child: Icon(
                                          _iconFor(item.type),
                                          color: accent,
                                          size: 21,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Wrap(
                                              spacing: 8,
                                              runSpacing: 4,
                                              crossAxisAlignment:
                                                  WrapCrossAlignment.center,
                                              children: [
                                                Text(
                                                  item.kindLabel,
                                                  style: theme
                                                      .textTheme
                                                      .labelMedium
                                                      ?.copyWith(
                                                        color: accent,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                      ),
                                                ),
                                                if (item.username.isNotEmpty)
                                                  Text(
                                                    item.username,
                                                    style: theme
                                                        .textTheme
                                                        .labelMedium
                                                        ?.copyWith(
                                                          color: scheme
                                                              .onSurfaceVariant,
                                                        ),
                                                  ),
                                                Text(
                                                  formatRelativeTime(
                                                    item.createdAt,
                                                  ),
                                                  style: theme
                                                      .textTheme
                                                      .bodySmall
                                                      ?.copyWith(fontSize: 12),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 5),
                                            Text(
                                              item.title.isEmpty
                                                  ? '查看详情'
                                                  : item.title,
                                              style: theme.textTheme.titleSmall,
                                            ),
                                            if (item.excerpt.isNotEmpty) ...[
                                              const SizedBox(height: 4),
                                              Text(
                                                item.excerpt,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(height: 1.5),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Column(
                                        children: [
                                          if (!read)
                                            Container(
                                              width: 8,
                                              height: 8,
                                              margin: const EdgeInsets.only(
                                                bottom: 12,
                                                top: 4,
                                              ),
                                              decoration: BoxDecoration(
                                                color: scheme.primary,
                                                shape: BoxShape.circle,
                                              ),
                                            )
                                          else
                                            const SizedBox(height: 20),
                                          Icon(
                                            Icons.chevron_right_rounded,
                                            color: scheme.onSurfaceVariant,
                                            size: 20,
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
