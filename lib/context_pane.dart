import 'package:flutter/material.dart';

import 'app_state.dart';
import 'app_theme.dart';
import 'christmas.dart';
import 'models.dart';

/// 宽屏（≥1200px）右侧上下文栏：站点概览、分类与标签快捷入口、最近浏览与合规说明。
///
/// 与「发现」页共享同一份筛选状态，在任意主页面都可用；点选分类或标签后切回「发现」。
class DesktopContextPane extends StatelessWidget {
  final AppState state;
  final List<ForumCategory> categories;
  final List<String> tags;
  final String featuredTag;
  final int? selectedCategoryId;
  final String? selectedTag;
  final ValueChanged<int?> onSelectCategory;
  final ValueChanged<String> onSelectTag;
  final ValueChanged<Topic> onOpenTopic;
  final VoidCallback onOpenHistory;
  final VoidCallback onOpenSettings;
  const DesktopContextPane({
    super.key,
    required this.state,
    required this.categories,
    required this.tags,
    required this.featuredTag,
    required this.selectedCategoryId,
    required this.selectedTag,
    required this.onSelectCategory,
    required this.onSelectTag,
    required this.onOpenTopic,
    required this.onOpenHistory,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final history = state.history;
    final visibleTags = <String>[
      if (featuredTag.isNotEmpty) featuredTag,
      ...tags.where((t) => t != featuredTag),
    ];
    return Material(
      key: const Key('desktop-context-pane'),
      color: theme.colorScheme.surfaceContainerLow,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _overview(context),
            const SizedBox(height: 20),
            _sectionLabel(context, '分类'),
            const SizedBox(height: 6),
            _categoryTile(context, null, '不限分类'),
            for (final c in categories)
              _categoryTile(context, c.id, c.name, accent: _accent(c, theme)),
            const SizedBox(height: 18),
            _sectionLabel(context, '热门标签'),
            const SizedBox(height: 8),
            if (visibleTags.isEmpty)
              Text('暂无标签', style: theme.textTheme.bodySmall)
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final value in visibleTags)
                    _tagChip(context, value, featured: value == featuredTag),
                ],
              ),
            const SizedBox(height: 18),
            _sectionLabel(context, '最近浏览'),
            const SizedBox(height: 6),
            if (history.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  '打开过的话题会出现在这里，仅保存在本机。',
                  style: theme.textTheme.bodySmall,
                ),
              )
            else ...[
              for (final topic in history.take(3)) _historyTile(context, topic),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: const Key('context-history-all'),
                  onPressed: onOpenHistory,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                  ),
                  child: Text('查看全部 ${history.length} 条'),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Text(
              '源流是非官方客户端，不代表水源社区或上海交通大学；离线体验内容均为虚构演示。',
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11.5,
                height: 1.55,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _accent(ForumCategory category, ThemeData theme) =>
      categoryAccent(category, theme.brightness);

  Widget _sectionLabel(BuildContext context, String text) => Text(
    text,
    style: Theme.of(context).textTheme.labelMedium
        ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: 0.4),
  );

  Widget _overview(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final festive = isFestiveTheme(context);
    final live = !state.repository.isDemo;
    final proxy = state.backendUri;
    final lines = <String>[
      live ? '已连接水源社区 · ${state.username ?? '已连接'}' : '离线体验模式 · 当前内容均为虚构演示',
      proxy == null ? '连接方式：直连水源' : '连接方式：同源代理 ${proxy.host}',
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: festive
              ? (dark
                    ? const [Color(0xFF34161A), Color(0xFF15201C)]
                    : const [Color(0xFFFFE8E1), Color(0xFFFFFFFF)])
              : (dark
                    ? const [Color(0xFF143330), Color(0xFF15201E)]
                    : const [Color(0xFFDCF2ED), Color(0xFFFFFFFF)]),
        ),
        border: Border.all(
          color: festive
              ? scheme.primary.withValues(alpha: dark ? 0.38 : 0.2)
              : scheme.primary.withValues(alpha: dark ? 0.26 : 0.16),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                festive
                    ? Icons.park_rounded
                    : (live
                          ? Icons.public_rounded
                          : Icons.offline_bolt_outlined),
                size: 16,
                color: scheme.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '站点概览',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              if (festive)
                ExcludeSemantics(
                  child: Snowflake(
                    size: 16,
                    color: scheme.primary.withValues(alpha: 0.55),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                line,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 12.5,
                  height: 1.45,
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurface,
                ),
              ),
            ),
          Text(
            '浏览记录只保存在本机，不上传浏览轨迹。',
            style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
          ),
          const SizedBox(height: 4),
          TextButton.icon(
            key: const Key('context-settings'),
            onPressed: onOpenSettings,
            icon: const Icon(Icons.settings_outlined, size: 17),
            label: const Text('应用设置'),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            ),
          ),
        ],
      ),
    );
  }

  Widget _categoryTile(
    BuildContext context,
    int? id,
    String label, {
    Color? accent,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final selected = selectedTag == null && selectedCategoryId == id;
    return _PaneTile(
      key: ValueKey(
        id == null ? 'context-category-all' : 'context-category-$id',
      ),
      selected: selected,
      onTap: () => onSelectCategory(id),
      leading: id == null
          ? Icon(
              Icons.layers_outlined,
              size: 15,
              color: selected
                  ? scheme.onPrimaryContainer
                  : scheme.onSurfaceVariant,
            )
          : Container(
              width: 9,
              height: 9,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                color: accent ?? scheme.outline,
                shape: BoxShape.circle,
              ),
            ),
      label: label,
    );
  }

  Widget _tagChip(
    BuildContext context,
    String value, {
    required bool featured,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final selected = selectedTag == value;
    final fill = selected
        ? scheme.primary
        : (dark ? scheme.surfaceContainerHigh : Colors.white);
    final fg = selected ? scheme.onPrimary : scheme.onSurfaceVariant;
    return Material(
      key: ValueKey('context-tag-$value'),
      color: fill,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? Colors.transparent : scheme.outlineVariant,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onSelectTag(value),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (featured) ...[
                Icon(
                  Icons.star_rounded,
                  size: 13,
                  color: selected ? scheme.onPrimary : scheme.tertiary,
                ),
                const SizedBox(width: 3),
              ],
              Text(
                '# $value',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _historyTile(BuildContext context, Topic topic) {
    final theme = Theme.of(context);
    return _PaneTile(
      key: ValueKey('context-history-${topic.id}'),
      selected: false,
      onTap: () => onOpenTopic(topic),
      leading: Icon(
        Icons.article_outlined,
        size: 15,
        color: theme.colorScheme.onSurfaceVariant,
      ),
      label: topic.title,
      maxLines: 1,
    );
  }
}

/// 上下文栏里的单行入口：悬停 / 选中底色，统一圆角与内边距。
class _PaneTile extends StatelessWidget {
  final bool selected;
  final VoidCallback onTap;
  final Widget leading;
  final String label;
  final int maxLines;
  const _PaneTile({
    super.key,
    required this.selected,
    required this.onTap,
    required this.leading,
    required this.label,
    this.maxLines = 1,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final fg = selected ? scheme.onPrimaryContainer : scheme.onSurface;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Material(
        color: selected
            ? scheme.primaryContainer.withValues(alpha: dark ? 0.85 : 0.75)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                SizedBox(width: 16, child: Center(child: leading)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    maxLines: maxLines,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 13.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: fg,
                    ),
                  ),
                ),
                if (selected)
                  Icon(Icons.check_rounded, size: 15, color: scheme.primary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
