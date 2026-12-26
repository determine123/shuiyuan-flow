import 'package:flutter/material.dart';

import 'models.dart';

String topicSearchText(Topic topic) => [
  topic.title,
  topic.authorUsername ?? '',
  ...topic.tags,
  topic.excerpt,
].join(' ');

/// 搜索和排序只作用于当前页面的副本，不修改账号数据或全站搜索历史。
class LocalCollection<T> extends StatefulWidget {
  final String name;
  final Widget heading;
  final List<T> items;
  final String Function(T) searchText;
  final Widget Function(T) card;
  final Map<String, Comparator<T>> orders;

  const LocalCollection({
    super.key,
    required this.name,
    required this.heading,
    required this.items,
    required this.searchText,
    required this.card,
    this.orders = const {},
  });

  @override
  State<LocalCollection<T>> createState() => _LocalCollectionState<T>();
}

final topicOrders = <String, Comparator<Topic>>{
  '最新发布': Topic.newestFirst,
  '回复最多': (a, b) => b.replies.compareTo(a.replies),
  '浏览最多': (a, b) => b.views.compareTo(a.views),
};

class _LocalCollectionState<T> extends State<LocalCollection<T>> {
  final input = TextEditingController();
  String order = '默认顺序';

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final terms = input.text
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .toList();
    final matches = widget.items.where((item) {
      if (terms.isEmpty) return true;
      final text = widget.searchText(item).toLowerCase();
      return terms.every(text.contains);
    }).toList();
    final compare = widget.orders[order];
    if (compare != null) matches.sort(compare);
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: 1 + matches.length,
      itemBuilder: (context, index) {
        if (index > 0) return widget.card(matches[index - 1]);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            widget.heading,
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: input,
                    onChanged: (_) => setState(() {}),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: '搜索${widget.name}',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: input.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: '清除筛选',
                              icon: const Icon(Icons.close),
                              onPressed: () => setState(input.clear),
                            ),
                    ),
                  ),
                ),
                if (widget.orders.isNotEmpty)
                  PopupMenuButton<String>(
                    tooltip: '${widget.name}排序',
                    initialValue: order,
                    icon: const Icon(Icons.sort),
                    onSelected: (value) => setState(() => order = value),
                    itemBuilder: (_) => [
                      for (final label in ['默认顺序', ...widget.orders.keys])
                        PopupMenuItem(value: label, child: Text(label)),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (matches.isEmpty)
              const Text('没有匹配的内容，试试其他关键词。')
            else if (terms.isNotEmpty || compare != null)
              Text(
                '${matches.length} 条 · $order',
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        );
      },
    );
  }
}
