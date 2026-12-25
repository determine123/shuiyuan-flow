import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'christmas.dart';
import 'models.dart';
import 'platform_ui.dart';

/// 板块导览页：以卡片网格展示分类、相关标签与热门标签云，方便触屏与桌面浏览。
class CategoriesPage extends StatelessWidget {
  final List<ForumCategory> categories;
  final List<Topic> topics;
  final String featuredTag;
  final List<String> topTags;
  final int? selectedCategoryId;
  final String? selectedTag;
  final ValueChanged<int?> onSelectCategory;
  final ValueChanged<String> onSelectTag;

  const CategoriesPage({
    super.key,
    required this.categories,
    required this.topics,
    required this.featuredTag,
    required this.topTags,
    required this.selectedCategoryId,
    required this.selectedTag,
    required this.onSelectCategory,
    required this.onSelectTag,
  });

  static const _descriptions = {
    1: '校园日常、吃喝玩乐、宿舍与出行见闻',
    2: '课程经验、选课攻略、自习与学术互助',
    3: '编程开发、开源项目、效率工具与数码',
    4: '社区公告、使用帮助、意见与功能建议',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      backgroundColor: groupedSurface(theme),
      appBar: AppBar(title: const Text('板块导览')),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final columns = width >= 1080 ? 3 : (width >= 700 ? 2 : 1);
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  width >= 700 ? 28 : 16,
                  12,
                  width >= 700 ? 28 : 16,
                  40,
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 4, 18),
                    child: Container(
                      clipBehavior: isFestiveTheme(context)
                          ? Clip.antiAlias
                          : Clip.none,
                      decoration: isFestiveTheme(context)
                          ? BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: theme.brightness == Brightness.dark
                                    ? const [
                                        Color(0xFF35171B),
                                        Color(0xFF17271E),
                                      ]
                                    : const [
                                        Color(0xFFFFE8E0),
                                        Color(0xFFFFF9EE),
                                      ],
                              ),
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(
                                color: scheme.primary.withValues(alpha: 0.18),
                              ),
                            )
                          : null,
                      child: Stack(
                        children: [
                          Padding(
                            padding: isFestiveTheme(context)
                                ? const EdgeInsets.fromLTRB(18, 28, 18, 16)
                                : EdgeInsets.zero,
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '按兴趣浏览板块',
                                        style: theme.textTheme.headlineSmall,
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        '选择一个分类或标签，快速聚焦你关心的校园讨论。',
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                              color: scheme.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (selectedCategoryId != null ||
                                    selectedTag != null)
                                  OutlinedButton(
                                    onPressed: () => onSelectCategory(null),
                                    child: const Text('清除筛选'),
                                  ),
                              ],
                            ),
                          ),
                          if (isFestiveTheme(context))
                            Positioned(
                              top: 0,
                              left: 0,
                              right: 0,
                              child: IgnorePointer(
                                child: GarlandLights(
                                  height: 20,
                                  swags: 3,
                                  wireColor: ChristmasColors.pine.withValues(
                                    alpha: 0.32,
                                  ),
                                  bulbColors: const [
                                    ChristmasColors.crimson,
                                    ChristmasColors.gold,
                                    ChristmasColors.pine,
                                    ChristmasColors.holly,
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  LayoutBuilder(
                    builder: (context, inner) {
                      final gap = 12.0;
                      final itemWidth =
                          (inner.maxWidth - gap * (columns - 1)) / columns;
                      return Wrap(
                        spacing: gap,
                        runSpacing: gap,
                        children: [
                          for (final category in categories)
                            SizedBox(
                              width: itemWidth,
                              child: _CategoryCard(
                                category: category,
                                description:
                                    _descriptions[category.id] ??
                                    '浏览该板块下的最新讨论与精华内容',
                                topicCount: topics
                                    .where((t) => t.categoryId == category.id)
                                    .length,
                                tags: _categoryTags(category.id),
                                selected:
                                    selectedTag == null &&
                                    selectedCategoryId == category.id,
                                onTap: () => onSelectCategory(category.id),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 28),
                  Row(
                    children: [
                      Icon(Icons.tag_rounded, size: 20, color: scheme.primary),
                      const SizedBox(width: 8),
                      Text('热门标签', style: theme.textTheme.titleLarge),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (featuredTag.isNotEmpty)
                        _tagAction(context, featuredTag, featured: true),
                      for (final tag in topTags.where((t) => t != featuredTag))
                        _tagAction(context, tag),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  List<String> _categoryTags(int categoryId) {
    final result = <String>[];
    for (final topic in topics.where((t) => t.categoryId == categoryId)) {
      for (final tag in topic.tags) {
        if (!result.contains(tag)) result.add(tag);
      }
    }
    return result.take(3).toList();
  }

  Widget _tagAction(
    BuildContext context,
    String value, {
    bool featured = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final selected = selectedTag == value;
    return ActionChip(
      key: ValueKey('category-tag-$value'),
      avatar: Icon(
        featured ? Icons.star_rounded : Icons.tag_rounded,
        size: 16,
        color: selected
            ? scheme.onPrimary
            : (featured ? scheme.tertiary : scheme.onSurfaceVariant),
      ),
      label: Text(value),
      labelStyle: TextStyle(
        fontWeight: FontWeight.w600,
        color: selected ? scheme.onPrimary : scheme.onSurface,
      ),
      backgroundColor: selected ? scheme.primary : scheme.surfaceContainerLow,
      side: BorderSide(
        color: selected ? Colors.transparent : scheme.outlineVariant,
      ),
      onPressed: () => onSelectTag(value),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  final ForumCategory category;
  final String description;
  final int topicCount;
  final List<String> tags;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryCard({
    required this.category,
    required this.description,
    required this.topicCount,
    required this.tags,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = isFestiveTheme(context)
        ? switch (category.id) {
            1 => scheme.primary,
            2 => scheme.secondary,
            3 =>
              theme.brightness == Brightness.dark
                  ? scheme.tertiary
                  : const Color(0xFFB47916),
            _ =>
              theme.brightness == Brightness.dark
                  ? const Color(0xFFF2A3B0)
                  : const Color(0xFFB44960),
          }
        : categoryAccent(category, theme.brightness);
    return Card(
      margin: EdgeInsets.zero,
      color: selected
          ? scheme.primaryContainer.withValues(alpha: 0.45)
          : scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: selected ? scheme.primary : scheme.outlineVariant,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: accent.withValues(
                        alpha: theme.brightness == Brightness.dark
                            ? 0.24
                            : 0.13,
                      ),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(Icons.forum_outlined, color: accent, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(category.name, style: theme.textTheme.titleMedium),
                        const SizedBox(height: 2),
                        Text(
                          topicCount > 0 ? '$topicCount 个相关演示话题' : '分类话题流',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    selected
                        ? Icons.check_circle_rounded
                        : Icons.chevron_right_rounded,
                    color: selected ? scheme.primary : scheme.onSurfaceVariant,
                    size: 21,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
              ),
              if (tags.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final tag in tags)
                      Text(
                        '#$tag',
                        style: theme.textTheme.labelSmall?.copyWith(
                          letterSpacing: 0,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
