import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'activity_page.dart';
import 'update_page.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'app_state.dart';
import 'app_theme.dart';
import 'categories_page.dart';
import 'christmas.dart';
import 'context_pane.dart';
import 'format.dart';
import 'file_actions.dart';
import 'forum_api.dart';
import 'forum_html.dart';
import 'lightbox.dart';
import 'local_collection.dart';
import 'media_image.dart';
import 'markdown_preview.dart';
import 'models.dart';
import 'platform_ui.dart';
import 'shortcuts.dart';
import 'shuiyuan_auth.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState(await SharedPreferences.getInstance());
  String? startupError;
  try {
    await state.restoreSession();
  } catch (e) {
    startupError = '$e';
  }
  runApp(ShuiyuanApp(state: state, startupError: startupError));
}

class ShuiyuanApp extends StatefulWidget {
  final AppState state;
  final String? startupError;
  const ShuiyuanApp({super.key, required this.state, this.startupError});
  @override
  State<ShuiyuanApp> createState() => _ShuiyuanAppState();
}

class _ShuiyuanAppState extends State<ShuiyuanApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final GlobalKey<_HomePageState> _homeKey = GlobalKey<_HomePageState>();

  /// 首页快捷键只在主页面生效；二级页面与弹层（含对话框、灯箱）打开时让位给它们自己。
  bool get _atHome => _navigatorKey.currentState?.canPop() != true;

  void _focusSearch() {
    if (_atHome) _homeKey.currentState?.focusSearch();
  }

  void _selectTab(int index) {
    if (_atHome) _homeKey.currentState?.selectTab(index);
  }

  void _refresh() {
    if (_atHome) _homeKey.currentState?.refreshFeed();
  }

  /// Esc：优先关闭弹层，再返回上一级；未保存的编辑页由 PopScope 拦截后弹出确认。
  /// 已在首页（无路由可退）时交给首页处理搜索框：先清空搜索词，再取消焦点。
  void _dismiss() {
    final navigator = _navigatorKey.currentState;
    if (navigator != null && navigator.canPop()) {
      navigator.maybePop();
      return;
    }
    _homeKey.currentState?.handleEscape();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.state,
    builder: (context, _) {
      final state = widget.state;
      final brightness = switch (state.themeMode) {
        ThemeMode.light => Brightness.light,
        ThemeMode.dark => Brightness.dark,
        ThemeMode.system =>
          WidgetsBinding.instance.platformDispatcher.platformBrightness,
      };
      final dark = brightness == Brightness.dark;
      final theme = buildShuiyuanTheme(brightness, festive: state.festiveTheme);
      return AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
          systemNavigationBarColor: theme.scaffoldBackgroundColor,
          systemNavigationBarIconBrightness: dark
              ? Brightness.light
              : Brightness.dark,
        ),
        child: MaterialApp(
          title: '源流 · Shuiyuan Flow',
          debugShowCheckedModeBanner: false,
          navigatorKey: _navigatorKey,
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [Locale('zh', 'CN')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          themeMode: state.themeMode,
          theme: buildShuiyuanTheme(Brightness.light, festive: state.festiveTheme),
          darkTheme: buildShuiyuanTheme(Brightness.dark, festive: state.festiveTheme),
          scrollBehavior: const FlowScrollBehavior(),
          // 挂在 Navigator 之上：任意主页面与文本输入聚焦时都能响应快捷键。
          builder: (context, child) => CallbackShortcuts(
            bindings: appShortcutBindings(
              focusSearch: _focusSearch,
              selectTab: _selectTab,
              refresh: _refresh,
              dismiss: _dismiss,
            ),
            child: child ?? const SizedBox.shrink(),
          ),
          home: HomePage(
            key: _homeKey,
            state: state,
            startupError: widget.startupError,
          ),
        ),
      );
    },
  );
}

Color darkRailColor(ThemeData theme) => theme.brightness == Brightness.dark
    ? theme.colorScheme.surfaceContainerLow
    : Colors.white;

void showMessage(BuildContext context, Object text) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$text')));

Future<void> openExternal(BuildContext context, String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null || !['https', 'http'].contains(uri.scheme)) {
    showMessage(context, '不支持的链接类型');
    return;
  }
  final allowed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('打开外部链接'),
      content: SelectableText(uri.toString()),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('在浏览器打开'),
        ),
      ],
    ),
  );
  if (allowed != true) return;
  try {
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
        context.mounted)
      showMessage(context, '无法打开浏览器');
  } catch (_) {
    if (context.mounted) showMessage(context, '无法打开浏览器');
  }
}

void _showActivity(BuildContext context, AppState state, [ForumCategory Function(int)? category]) => Navigator.push(
    context,
    appRoute(
      (_) => ActivityPage(
        state: state,
        onOpen: (item) {
          if (item.topicId == null) {
            showDialog<void>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: Text(item.title.isEmpty ? item.kindLabel : item.title),
                content: Text(
                  item.excerpt.isEmpty ? item.username : item.excerpt,
                ),
                actions: [
                  FilledButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('知道了'),
                  ),
                ],
              ),
            );
            return;
          }
          final topic = Topic(
            id: item.topicId!,
            title: item.title.isEmpty ? '社区话题 #${item.topicId}' : item.title,
            categoryId: item.categoryId ?? 0,
            lastPostedAt: item.createdAt,
          );
          Navigator.push(
            context,
            appRoute(
              (_) => ThreadPage(
                state: state,
                topic: topic,
                category: category?.call(topic.categoryId) ?? ForumCategory(topic.categoryId,'话题','607D8B'),
                initialPostNumber: item.postNumber,
              ),
            ),
          );
        },
      ),
    ),
  );

/// 正文、引用与编辑预览共用入口。站内路由采用 push，返回时原帖或草稿仍在。
Future<void> openForumLink(BuildContext context, AppState state, String raw, {
  int? currentTopicId,
  Future<void> Function(int)? jump,
}) async {
  final url = raw.trim();
  if (url.isEmpty) return;
  final target = currentTopicId != null && (url.startsWith('#post_') || url.startsWith('#post-'))
      ? '/t/$currentTopicId$url' : url;
  final ref = parseFloorLink(target, origin: communityOrigin);
  if (ref != null) {
    if (ref.topicId == currentTopicId && jump != null) {
      await jump(ref.postNumber ?? 1);
      return;
    }
    final topic = [...state.history, ...state.bookmarks].where((t)=>t.id==ref.topicId).firstOrNull ??
        Topic(id:ref.topicId, title:'水源话题 #${ref.topicId}', categoryId:0);
    Navigator.push(context,appRoute((_)=>ThreadPage(
      state:state,topic:topic,fromLink:true,
      category:ForumCategory(topic.categoryId,'话题','607D8B'),
      initialPostNumber:ref.postNumber,
    )));
    return;
  }
  final link=parseForumLink(url,origin:communityOrigin);
  if(link!=null){
    if(link.kind==ForumLinkKind.notifications){
      _showActivity(context,state);
    }else{
      Navigator.push(context,appRoute((_)=>link.kind==ForumLinkKind.user
        ? MyTopicsPage(state:state,username:link.value)
        : HomePage(state:state,initialFilter:link)));
    }
    return;
  }
  final uri=Uri.tryParse(url);
  if(uri==null || uri.userInfo.isNotEmpty || url.contains(r'\')){
    showMessage(context,'链接格式不正确');
    return;
  }
  await openExternal(context,Uri.parse(communityOrigin).resolveUri(uri).toString());
}

class HomePage extends StatefulWidget {
  final AppState state;
  final String? startupError;
  final ForumLink? initialFilter;
  const HomePage({super.key, required this.state, this.startupError, this.initialFilter});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int tab = 0;
  String? _categorySlug;
  bool _directory = false;
  int? categoryId;
  String? tag;
  String query = '';
  Topic? _inlineTopic;
  int _sortMode = 0; // 0 最新活跃 / 1 回复最多 / 2 浏览最多 / 3 最新发布
  final search = TextEditingController();
  final FocusNode _searchFocus = FocusNode(debugLabel: 'home-search');
  Timer? debounce;
  List<ForumCategory> categories = [];
  List<String> tags = [];
  List<Topic> topics = [];
  bool loading = true, loadingMore = false, hasMore = true;
  String? error;
  int page = 0, generation = 0;
  String _loadedQuery = '';
  int? _loadedCategory;
  String? _loadedTag;
  final ScrollController _feedController = ScrollController();
  double _feedOffset = 0;
  late ForumRepository repository;

  /// 最近搜索条是否展开：搜索框聚焦、关键词为空且未筛选时才显示。
  final ValueNotifier<bool> _historyOpen = ValueNotifier(false);
  @override
  void initState() {
    super.initState();
    repository = widget.state.repository;
    widget.state.addListener(_stateChanged);
    _searchFocus.addListener(_syncHistory);
    final link = widget.initialFilter;
    if(link!=null){
      switch(link.kind){
        case ForumLinkKind.category:
          categoryId=int.tryParse(link.value);
          if(categoryId==null) _categorySlug=link.value;
        case ForumLinkKind.tag:
          tag=link.value;
        case ForumLinkKind.search:
          query=search.text=link.value;
        case ForumLinkKind.newest:
          _sortMode=3;
        case ForumLinkKind.categories:
          _directory=true;
        default:
          break;
      }
    }
    search.addListener(_syncHistory);
    _load();
    if (widget.startupError != null)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showMessage(context, widget.startupError!);
      });
  }

  void _stateChanged() {
    if (!identical(repository, widget.state.repository)) {
      repository = widget.state.repository;
      categoryId = null;
      tag = null;
      query = '';
      _inlineTopic = null;
      search.clear();
      _load();
    } else if (mounted) {
      setState(() {});
    }
    _syncHistory();
  }

  bool _loadedNewest = false;

  void _selectSort(int value) {
    if (value == _sortMode) return;
    final remote = value == 3 || _sortMode == 3;
    if (_feedController.hasClients) _feedController.jumpTo(0);
    setState(() => _sortMode = value);
    if (remote) _load();
  }

  Future<void> _load({bool more = false}) async {
    if (query.isNotEmpty && _sortMode == 3) _sortMode = 0;
    final newest = _sortMode == 3;
    if (more && (loading || loadingMore || !hasMore)) return;
    final token = more ? generation : ++generation;
    final source = repository;
    final changed =
        newest != _loadedNewest ||
        query != _loadedQuery ||
        categoryId != _loadedCategory ||
        tag != _loadedTag;
    setState(() {
      error = null;
      if (more) {
        loadingMore = true;
      } else {
        loading = true;
        loadingMore = false;
        page = 0;
        // 搜索词、分类或标签变化时先清空上一次结果：新查询失败不应继续展示旧列表。
        if (changed) topics = [];
      }
    });
    if (!more) {
      // 防抖结束或确认搜索后记入本机历史；重复关键词会移到最前。
      if (query.isNotEmpty && widget.initialFilter == null) widget.state.recordSearch(query);
      _syncHistory();
    }
    try {
      List<ForumCategory>? resolved;
      if (_categorySlug != null) {
        resolved = await source.categories();
        if (!mounted || token != generation) return;
        final found = resolved.where((c)=>c.slug == _categorySlug).firstOrNull;
        if(found == null) throw const ForumException('找不到链接中的分类');
        categoryId = found.id;
        _categorySlug = null;
      }
      final nextPage = more ? page + 1 : 0;
      final result = await source.topics(
        page: nextPage,
        newest: newest,
        categoryId: categoryId,
        query: query,
        tag: tag,
      );
      final cats = more ? categories : resolved ?? await source.categories();
      final siteTags = more ? tags : source.topTags;
      if (!mounted || token != generation) return;
      setState(() {
        categories = cats;
        tags = siteTags;
        page = nextPage;
        _loadedNewest = newest;
        _loadedQuery = query;
        _loadedCategory = categoryId;
        _loadedTag = tag;
        hasMore = result.isNotEmpty;
        final ids = <int>{};
        topics = [
          if (more) ...topics,
          ...result,
        ].where((topic) => ids.add(topic.id)).toList();
        loading = false;
        loadingMore = false;
      });
    } catch (e) {
      if (!mounted || token != generation) return;
      setState(() {
        error = '$e';
        loading = false;
        loadingMore = false;
      });
    }
  }

  void _selectTab(int next) {
    if (next == tab) {
      if (_inlineTopic != null) setState(() => _inlineTopic = null);
      return;
    }
    if (tab == 0 && _feedController.hasClients)
      _feedOffset = _feedController.offset;
    setState(() {
      tab = next;
      _inlineTopic = null;
    });
    _syncHistory();
    if (next == 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_feedController.hasClients) return;
        _feedController.jumpTo(
          _feedOffset
              .clamp(0.0, _feedController.position.maxScrollExtent)
              .toDouble(),
        );
      });
    }
  }

  /// 快捷键入口：切换主页面；内嵌阅读打开时保持当前阅读上下文，先由 Esc 或侧栏关闭阅读窗格。
  void selectTab(int index) {
    if (_inlineTopic != null) return;
    _selectTab(index);
  }

  /// 快捷键入口：切回「发现」并把焦点放进搜索框。
  void focusSearch() {
    if (tab != 0 || _inlineTopic != null) {
      _inlineTopic = null;
      _feedOffset = 0;
      _selectTab(0);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocus.requestFocus();
      });
    } else {
      _searchFocus.requestFocus();
    }
  }

  /// 快捷键入口：刷新「发现」列表（其余主页面没有可刷新的数据流）。
  void refreshFeed() {
    if (tab == 0) _load();
  }

  /// 清空搜索词并重新加载发现流：搜索框清空按钮与首页 Esc 共用。
  void _clearSearch() {
    debounce?.cancel();
    search.clear();
    query = '';
    _load();
  }

  /// 首页无路由可退时的 Esc：仅当停留在「发现」且搜索框聚焦时生效，
  /// 有搜索词先清空并恢复列表，没有则让搜索框失焦；其余情况不做事。
  void handleEscape() {
    if (_inlineTopic != null) {
      setState(() => _inlineTopic = null);
      return;
    }
    if (tab != 0 || !_searchFocus.hasFocus) return;
    if (search.text.isNotEmpty || query.isNotEmpty) {
      _clearSearch();
    } else {
      _searchFocus.unfocus();
    }
  }

  /// 根据搜索框焦点、关键词与筛选状态决定是否展开「最近搜索」条。
  ///
  /// 只在结果变化时写入 [_historyOpen]，避免每次按键都重建整个发现页。
  void _syncHistory() {
    final open =
        mounted &&
        tab == 0 &&
        _searchFocus.hasFocus &&
        search.text.trim().isEmpty &&
        query.isEmpty &&
        categoryId == null &&
        tag == null &&
        widget.state.recentSearches.isNotEmpty;
    if (open != _historyOpen.value) _historyOpen.value = open;
  }

  /// 点选最近搜索：回填关键词并立即搜索，同时收起软键盘与历史条。
  void _applyRecent(String value) {
    debounce?.cancel();
    search.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
    query = value;
    tag = null;
    _searchFocus.unfocus();
    _load();
  }

  /// 上下文栏 / 筛选胶囊共用：选定分类（null 表示不限），必要时切回「发现」。
  void selectCategory(int? id) {
    _categorySlug=null;
    tag = null;
    categoryId = id;
    _inlineTopic = null;
    if (tab != 0) {
      _feedOffset = 0;
      _selectTab(0);
    }
    _load();
  }

  /// 上下文栏 / 标签胶囊共用：选定标签，清空分类与搜索词，必要时切回「发现」。
  void selectTag(String value) {
    _categorySlug=null;
    debounce?.cancel();
    search.clear();
    query = '';
    categoryId = null;
    tag = value;
    _inlineTopic = null;
    if (tab != 0) {
      _feedOffset = 0;
      _selectTab(0);
    }
    _load();
  }

  @override
  void dispose() {
    debounce?.cancel();
    _searchFocus.removeListener(_syncHistory);
    search.removeListener(_syncHistory);
    _historyOpen.dispose();
    search.dispose();
    _searchFocus.dispose();
    _feedController.dispose();
    widget.state.removeListener(_stateChanged);
    super.dispose();
  }

  ForumCategory category(int id) => categories.firstWhere(
    (e) => e.id == id,
    orElse: () => const ForumCategory(0, '未分类', '607D8B'),
  );
  Future<void> compose([Draft? draft]) async => Navigator.push(
    context,
    appRoute(
      (_) => ComposerPage(
        state: widget.state,
        categories: categories,
        draft: draft,
      ),
    ),
  );
  void openTopic(Topic topic) {
    widget.state.recordVisit(topic);
    // 宽屏采用「列表 + 阅读窗格」主从布局，列表保持挂载以保留滚动位置；窄屏推入独立页面。
    if (widget.initialFilter == null && MediaQuery.sizeOf(context).width >= AppBreakpoints.splitReader) {
      setState(() {
        if (tab != 0) {
          _feedOffset = 0;
          tab = 0;
        }
        _inlineTopic = topic;
      });
      _syncHistory();
      return;
    }
    _pushThread(topic);
  }

  void _pushThread(Topic topic, {int? postNumber}) {
    widget.state.recordVisit(topic);
    Navigator.push(
      context,
      appRoute(
        (_) => ThreadPage(
          state: widget.state,
          topic: topic,
          category: category(topic.categoryId),
          initialPostNumber: postNumber,
        ),
      ),
    );
  }

  void _openCategories() => Navigator.push(
    context,
    appRoute(
      (_) => CategoriesPage(
        categories: categories,
        topics: topics,
        featuredTag: repository.featuredTag,
        topTags: tags.isEmpty ? repository.topTags : tags,
        selectedCategoryId: categoryId,
        selectedTag: tag,
        onSelectCategory: (id) {
          Navigator.pop(context);
          selectCategory(id);
        },
        onSelectTag: (value) {
          Navigator.pop(context);
          selectTag(value);
        },
      ),
    ),
  );

  void _openActivity() => _showActivity(context, widget.state, category);

  Future<void> _quickToggleTheme() => widget.state.setTheme(
    Theme.of(context).brightness == Brightness.dark
        ? ThemeMode.light
        : ThemeMode.dark,
  );

  List<Topic> get _displayTopics {
    final result = List<Topic>.of(topics);
    if (_sortMode == 1) {
      result.sort((a, b) => b.replies.compareTo(a.replies));
    } else if (_sortMode == 2) {
      result.sort((a, b) => b.views.compareTo(a.views));
    } else if (_sortMode == 3) {
      result.sort(Topic.newestFirst);
    }
    return result;
  }

  /// 筛选胶囊：分类与标签共用；选中填色，未选中保留细描边。
  Widget _filterChip(
    BuildContext context, {
    Key? key,
    required String label,
    required bool selected,
    required VoidCallback onSelected,
    IconData? avatar,
    Color? avatarColor,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return ChoiceChip(
      key: key,
      avatar: avatar == null
          ? null
          : Icon(
              avatar,
              size: 16,
              color: selected
                  ? scheme.onPrimary
                  : (avatarColor ?? scheme.tertiary),
            ),
      label: Text(label),
      labelStyle: TextStyle(
        fontSize: 13,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
        color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
      ),
      selected: selected,
      side: BorderSide(
        color: selected ? Colors.transparent : scheme.outlineVariant,
      ),
      onSelected: (_) => onSelected(),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.initialFilter!=null){
      if (_directory && !loading && error==null) {
        return CategoriesPage(categories:categories, topics:topics,
          featuredTag:repository.featuredTag,topTags:tags,selectedCategoryId:categoryId,
          selectedTag:tag,onSelectCategory:(id){_directory=false;selectCategory(id);},
          onSelectTag:(value){_directory=false;selectTag(value);});
      }
      final heading = categoryId!=null
          ? categories.where((c)=>c.id==categoryId).firstOrNull?.name ?? '分类 #$categoryId'
          : tag!=null ? '# $tag' : query.isNotEmpty ? '站内搜索' : '水源话题';
      return Scaffold(appBar:AppBar(title:Text(heading,overflow:TextOverflow.ellipsis)),
        body:SafeArea(child:Center(child:ConstrainedBox(
          constraints:const BoxConstraints(maxWidth:1000),child:_feed()))));
    }
    final media = MediaQuery.of(context);
    final wide = media.size.width >= AppBreakpoints.wideShell;
    final showContextPane = media.size.width >= AppBreakpoints.contextPane;
    final showInlineReader =
        wide &&
        _inlineTopic != null &&
        tab == 0 &&
        media.size.width >= AppBreakpoints.splitReader;
    final compactHeader =
        media.size.width < 360 || media.textScaler.scale(1) > 1.3;
    final showTagline = !compactHeader && media.size.width >= 460;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final labels = ['发现', '收藏', '草稿', '我的'];
    final icons = [
      Icons.explore_outlined,
      Icons.bookmarks_outlined,
      Icons.edit_note,
      Icons.person_outline,
    ];
    final selectedIcons = [
      Icons.explore,
      Icons.bookmarks,
      Icons.edit_note,
      Icons.person,
    ];
    final sectionTitles = ['社区广场', '书签库', '写作箱', '账号与偏好'];

    final statusPill = _StatusPill(
      demo: repository.isDemo,
      label: repository.isDemo ? '离线体验' : widget.state.username ?? '已连接',
    );
    final rail = NavigationRail(
      extended: media.size.width >= AppBreakpoints.extendedRail,
      minExtendedWidth: 196,
      backgroundColor: darkRailColor(theme),
      selectedIndex: tab,
      onDestinationSelected: _selectTab,
      leading: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BrandMark(size: 34),
            const SizedBox(height: 6),
            Text(
              '源流',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: scheme.primary,
              ),
            ),
          ],
        ),
      ),
      destinations: List.generate(
        4,
        (i) => NavigationRailDestination(
          icon: Icon(icons[i]),
          selectedIcon: Icon(selectedIcons[i]),
          label: Text(labels[i]),
        ),
      ),
    );

    final feedPane = Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000),
        child: switch (tab) {
          0 => _feed(inlineMode: showInlineReader),
          1 => _bookmarks(),
          2 => _drafts(),
          _ => ProfilePage(state: widget.state, onSelectTab: _selectTab),
        },
      ),
    );

    final inlineTopic = _inlineTopic;
    final bodyContent = Row(
      children: [
        if (wide) rail,
        if (wide) const VerticalDivider(width: 1),
        if (showInlineReader && inlineTopic != null) ...[
          SizedBox(
            width: ((media.size.width - 196) * 0.36)
                .clamp(320.0, 440.0)
                .toDouble(),
            child: _feed(inlineMode: true),
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: ThreadPage(
              key: ValueKey('inline-thread-${inlineTopic.id}'),
              state: widget.state,
              topic: inlineTopic,
              category: category(inlineTopic.categoryId),
              embedded: true,
              onClose: () => setState(() => _inlineTopic = null),
              onExpand: () => Navigator.push(
                context,
                appRoute(
                  (_) => ThreadPage(
                    state: widget.state,
                    topic: inlineTopic,
                    category: category(inlineTopic.categoryId),
                  ),
                ),
              ),
            ),
          ),
        ] else
          Expanded(child: feedPane),
        if (showContextPane && !showInlineReader) ...[
          const VerticalDivider(width: 1),
          SizedBox(
            width: 296,
            child: DesktopContextPane(
              state: widget.state,
              categories: categories,
              tags: tags,
              featuredTag: repository.featuredTag,
              selectedCategoryId: categoryId,
              selectedTag: tag,
              onSelectCategory: selectCategory,
              onSelectTag: selectTag,
              onOpenTopic: openTopic,
              onOpenHistory: () => Navigator.push(
                context,
                appRoute((_) => HistoryPage(state: widget.state)),
              ),
              onOpenSettings: () => Navigator.push(
                context,
                appRoute((_) => SettingsRoute(state: widget.state)),
              ),
            ),
          ),
        ],
      ],
    );

    return Scaffold(
      backgroundColor: wide ? scheme.surface : theme.scaffoldBackgroundColor,
      appBar: wide
          ? AppBar(
              titleSpacing: 24,
              backgroundColor: darkRailColor(theme),
              toolbarHeight: 68,
              title: Row(
                children: [
                  if (media.size.width >= 1040) ...[
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 180),
                      child: Text(
                        sectionTitles[tab],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 20),
                  ],
                  Expanded(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 500),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        child: _searchField(context, compact: true),
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                if (media.size.width >= 920)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilledButton.icon(
                      key: const Key('compose'),
                      onPressed: () => compose(),
                      icon: const Icon(Icons.add_rounded, size: 20),
                      label: const Text('写帖子'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                    ),
                  )
                else
                  IconButton(
                    key: const Key('compose'),
                    tooltip: '写帖子',
                    onPressed: () => compose(),
                    icon: const Icon(Icons.edit_outlined),
                  ),
                IconButton(
                  tooltip: '板块导览',
                  onPressed: _openCategories,
                  icon: const Icon(Icons.grid_view_outlined, size: 21),
                ),
                IconButton(
                  tooltip: '消息动态',
                  onPressed: _openActivity,
                  icon: const Icon(Icons.notifications_none_rounded, size: 22),
                ),
                IconButton(
                  tooltip: '切换深浅色主题',
                  onPressed: _quickToggleTheme,
                  icon: Icon(
                    theme.brightness == Brightness.dark
                        ? Icons.light_mode_outlined
                        : Icons.dark_mode_outlined,
                    size: 20,
                  ),
                ),
                if (media.size.width >= 980)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 14, 20, 14),
                    child: statusPill,
                  )
                else
                  const SizedBox(width: 8),
              ],
            )
          : AppBar(
              titleSpacing: 16,
              toolbarHeight: isCupertinoTouch ? 58 : 60,
              title: Row(
                children: [
                  const BrandMark(size: 32),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      '源流',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  if (showTagline) ...[
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'SHUIYUAN FLOW',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          letterSpacing: 1.6,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                if (media.size.width >= 380) ...[
                  IconButton(
                    tooltip: '板块导览',
                    onPressed: _openCategories,
                    icon: const Icon(Icons.grid_view_outlined, size: 21),
                  ),
                  IconButton(
                    tooltip: '消息动态',
                    onPressed: _openActivity,
                    icon: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        const Icon(Icons.notifications_none_rounded, size: 22),
                        if (repository.isDemo)
                          Positioned(
                            right: 1,
                            top: 1,
                            child: Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: scheme.tertiary,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: theme.scaffoldBackgroundColor,
                                  width: 1.5,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ] else
                  IconButton(
                    tooltip: '消息动态',
                    onPressed: _openActivity,
                    icon: const Icon(
                      Icons.notifications_none_rounded,
                      size: 21,
                    ),
                  ),
                if (compactHeader)
                  const SizedBox(width: 8)
                else
                  Padding(
                    padding: const EdgeInsets.only(right: 12, left: 2),
                    child: Center(widthFactor: 1, child: statusPill),
                  ),
              ],
            ),
      body: wide
          ? Column(
              children: [
                ValueListenableBuilder<bool>(
                  valueListenable: _historyOpen,
                  builder: (context, open, _) => open
                      ? Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 620),
                              child: _recentSearchBar(context),
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                Expanded(child: bodyContent),
              ],
            )
          : bodyContent,
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: tab,
              onDestinationSelected: _selectTab,
              destinations: List.generate(
                4,
                (i) => NavigationDestination(
                  icon: Icon(icons[i]),
                  selectedIcon: Icon(selectedIcons[i]),
                  label: labels[i],
                ),
              ),
            ),
      floatingActionButton: !wide && (tab == 0 || tab == 2)
          ? FloatingActionButton.extended(
              key: const Key('compose'),
              onPressed: () => compose(),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('写点什么'),
            )
          : null,
    );
  }

  bool _isForumAddress(String text){
    final value=text.trim();
    return (value.startsWith('/')||value.startsWith('https://')) &&
        (parseFloorLink(value)!=null||parseForumLink(value)!=null);
  }

  void _openAddress(String value){
    debounce?.cancel();
    _searchFocus.unfocus();
    setState(()=>search.text=query);
    openForumLink(context,widget.state,value);
  }

  Widget _searchField(BuildContext context, {bool compact = false}) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fieldFill = theme.brightness == Brightness.dark
        ? scheme.surfaceContainerLow
        : (compact ? scheme.surfaceContainer : Colors.white);
    final radius = BorderRadius.circular(compact ? 14 : 18);
    final searchBorder = OutlineInputBorder(
      borderRadius: radius,
      borderSide: BorderSide(
        color: compact ? Colors.transparent : scheme.outlineVariant,
      ),
    );
    return TextField(
      key: const Key('search'),
      textInputAction: TextInputAction.search,
      controller: search,
      focusNode: _searchFocus,
      decoration: InputDecoration(
        hintText: compact ? '搜索话题、标签…' : '搜索话题、灵感与答案',
        prefixIcon: const Icon(Icons.search, size: 21),
        prefixIconColor: scheme.onSurfaceVariant,
        suffixIconColor: scheme.onSurfaceVariant,
        suffixIcon: _isForumAddress(search.text)
          ? IconButton(tooltip:'在源流打开',icon:const Icon(Icons.arrow_forward_rounded),onPressed:()=>_openAddress(search.text))
          : query.isEmpty
            ? (desktopShortcutsPlatform
                  ? Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: Center(
                        widthFactor: 1,
                        child: KeyHint(shortcutKeysLabel('K')),
                      ),
                    )
                  : null)
            : IconButton(
                tooltip: '清空搜索',
                icon: const Icon(Icons.close, size: 19),
                onPressed: _clearSearch,
              ),
        filled: true,
        fillColor: fieldFill,
        contentPadding: EdgeInsets.symmetric(vertical: compact ? 9 : 13),
        border: searchBorder,
        enabledBorder: searchBorder,
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: scheme.primary, width: 1.6),
        ),
      ),
      onChanged: (v) {
        debounce?.cancel();
        setState((){});
        if(_isForumAddress(v))return;
        debounce = Timer(const Duration(milliseconds: 350), () {
          query = v.trim();
          if (query.isNotEmpty) tag = null;
          _load();
        });
      },
      onSubmitted: (v) {
        if(_isForumAddress(v)){_openAddress(v);return;}
        debounce?.cancel();
        query = v.trim();
        if (query.isNotEmpty) tag = null;
        _load();
      },
    );
  }

  Widget _feed({bool inlineMode = false}) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDemo = repository.isDemo;
    final width = MediaQuery.sizeOf(context).width;
    final narrowOrLargeText =
        width < 380 || MediaQuery.textScalerOf(context).scale(1) > 1.4;
    final wide = widget.initialFilter == null && width >= AppBreakpoints.wideShell;
    final compactCards = inlineMode || widget.state.compactFeed;
    final sorted = _displayTopics;
    final sortLabels = const ['最新活跃', '回复最多', '浏览最多', '最新发布'];
    return Column(
      children: [
        if (!wide)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: _searchField(context),
          ),
        Padding(
          padding: EdgeInsets.fromLTRB(inlineMode ? 14 : 20, 4, 12, 0),
          child: Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        _sortMode == 0
                            ? (categoryId == null &&
                                      tag == null &&
                                      query.isEmpty
                                  ? '社区热议'
                                  : '筛选结果')
                            : '当前排序',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (!inlineMode && !narrowOrLargeText) ...[
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          '${sorted.length} 条',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                tooltip: widget.state.compactFeed ? '切换为舒适密度' : '切换为紧凑密度',
                visualDensity: VisualDensity.compact,
                onPressed: () =>
                    widget.state.setCompactFeed(!widget.state.compactFeed),
                icon: Icon(
                  compactCards
                      ? Icons.view_agenda_outlined
                      : Icons.density_small_outlined,
                  size: 19,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              PopupMenuButton<int>(
                tooltip: '信息流排序',
                initialValue: _sortMode,
                onSelected: _selectSort,
                itemBuilder: (_) => [
                  for (var i = 0; i < sortLabels.length; i++)
                    if (i != 3 || query.isEmpty)
                      PopupMenuItem(value: i, child: Text(sortLabels[i])),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                  child: narrowOrLargeText
                      ? Icon(
                          Icons.sort_rounded,
                          size: 22,
                          color: scheme.primary,
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              sortLabels[_sortMode],
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: scheme.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Icon(
                              Icons.expand_more_rounded,
                              size: 16,
                              color: scheme.primary,
                            ),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 52,
          child: ListView(
            key: const Key('feed-filters'),
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.symmetric(horizontal: inlineMode ? 14 : 20),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _filterChip(
                  context,
                  label: '全部话题',
                  selected: categoryId == null && tag == null,
                  onSelected: () => selectCategory(null),
                ),
              ),
              ...categories.map(
                (c) => Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _filterChip(
                    context,
                    label: c.name,
                    selected: tag == null && categoryId == c.id,
                    onSelected: () => selectCategory(c.id),
                  ),
                ),
              ),
              Center(
                child: Container(
                  width: 1,
                  height: 22,
                  margin: const EdgeInsets.only(left: 2, right: 12),
                  color: scheme.outlineVariant,
                ),
              ),
              _tagChip(repository.featuredTag, star: true),
              ...tags
                  .where((t) => t != repository.featuredTag)
                  .map((t) => _tagChip(t)),
            ],
          ),
        ),
        if (!wide)
          ValueListenableBuilder<bool>(
            valueListenable: _historyOpen,
            builder: (context, open, _) =>
                open ? _recentSearchBar(context) : const SizedBox.shrink(),
          ),
        Expanded(
          child: loading && topics.isEmpty
              ? const _FeedSkeleton()
              : error != null && topics.isEmpty
              ? EmptyState(
                  icon: Icons.wifi_off_rounded,
                  title: '暂时无法加载',
                  message: error!,
                  action: () => _load(),
                  actionLabel: '重试',
                )
              : Stack(
                  children: [
                    Positioned.fill(
                      child: RefreshIndicator(
                        onRefresh: () => _load(),
                        child: ListView(
                          key: const PageStorageKey<String>(
                            'shuiyuan-feed-list',
                          ),
                          controller: _feedController,
                          padding: EdgeInsets.fromLTRB(
                            inlineMode ? 14 : 20,
                            6,
                            inlineMode ? 14 : 20,
                            inlineMode ? 40 : 100,
                          ),
                          physics: isCupertinoTouch
                              ? const BouncingScrollPhysics(
                                  parent: AlwaysScrollableScrollPhysics(),
                                )
                              : const ClampingScrollPhysics(
                                  parent: AlwaysScrollableScrollPhysics(),
                                ),
                          children: [
                            if (isDemo &&
                                !inlineMode &&
                                query.isEmpty &&
                                categoryId == null &&
                                tag == null)
                              const _HeroBanner(),
                            if (error != null)
                              Padding(
                                padding: const EdgeInsets.all(12),
                                child: Text(error!),
                              ),
                            if (topics.isEmpty)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  26,
                                  44,
                                  26,
                                  32,
                                ),
                                child: Column(
                                  children: [
                                    Container(
                                      width: 64,
                                      height: 64,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: scheme.primaryContainer
                                            .withValues(alpha: 0.6),
                                      ),
                                      child: Icon(
                                        Icons.search_off_rounded,
                                        color: scheme.primary,
                                        size: 30,
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    const Text(
                                      '没有找到相关话题，试试其他关键词。',
                                      textAlign: TextAlign.center,
                                    ),
                                  ],
                                ),
                              ),
                            ...sorted.map(
                              (t) => _topicCard(
                                t,
                                compact: compactCards,
                                selected: _inlineTopic?.id == t.id,
                              ),
                            ),
                            if (!hasMore && topics.isNotEmpty)
                              Center(child: TextButton.icon(
                                onPressed: () => _feedController.animateTo(0,
                                  duration: const Duration(milliseconds: 300), curve: Curves.easeOut),
                                icon: const Icon(Icons.vertical_align_top),
                                label: const Text('已到底 · 回到顶部'),
                              )),
                            if (hasMore && topics.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Center(
                                  child: TextButton.icon(
                                    onPressed: loadingMore
                                        ? null
                                        : () => _load(more: true),
                                    icon: loadingMore
                                        ? const SizedBox(
                                            width: 15,
                                            height: 15,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : const Icon(
                                            Icons.expand_more_rounded,
                                            size: 20,
                                          ),
                                    label: Text(loadingMore ? '正在加载…' : error != null ? '重试加载' : '加载更多'),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (loading)
                      const Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: LinearProgressIndicator(
                          key: Key('feed-refreshing'),
                          minHeight: 2,
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  /// 最近搜索条：仅占一行，关键词横向滚动，末尾提供清除入口。
  Widget _recentSearchBar(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final items = widget.state.recentSearches;
    return Padding(
      key: const Key('recent-searches'),
      padding: const EdgeInsets.fromLTRB(20, 0, 8, 6),
      child: Row(
        children: [
          Icon(Icons.history_rounded, size: 17, color: scheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Text(
            '最近搜索',
            style: theme.textTheme.labelMedium?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final q in items)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ActionChip(
                        key: ValueKey('recent-search-$q'),
                        label: Text(
                          q,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        labelStyle: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        side: BorderSide(color: scheme.outlineVariant),
                        backgroundColor: scheme.surfaceContainerLow,
                        onPressed: () => _applyRecent(q),
                      ),
                    ),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: '清除搜索记录',
            iconSize: 18,
            visualDensity: VisualDensity.compact,
            color: scheme.onSurfaceVariant,
            onPressed: () {
              debounce?.cancel();
              widget.state.clearSearchHistory();
              _syncHistory();
            },
            icon: const Icon(Icons.delete_sweep_outlined),
          ),
        ],
      ),
    );
  }

  /// 标签胶囊：「精品」与 /site.json 的 top_tags；选中标签时清空分类与搜索词。
  Widget _tagChip(String value, {bool star = false}) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: _filterChip(
      context,
      key: ValueKey('tag-chip-$value'),
      label: star ? value : '# $value',
      avatar: star ? Icons.star_rounded : null,
      selected: tag == value,
      onSelected: () => selectTag(value),
    ),
  );
  Widget _topicCard(Topic t, {bool compact = false, bool selected = false}) =>
      TopicCard(
        state: widget.state,
        topic: t,
        showCreatedAt: _sortMode == 3,
        category: category(t.categoryId),
        compact: compact,
        selected: selected,
        onTap: () => openTopic(t),
      );

  Widget _bookmarks() => widget.state.bookmarks.isEmpty
      ? const EmptyState(
          icon: Icons.bookmarks_outlined,
          title: '把值得重读的内容留在这里',
          message: '点击话题右侧的书签，即可本地收藏。',
        )
      : LocalCollection<Topic>(
          key: ValueKey(('收藏', widget.state.username)),
          name: '收藏',
          heading: Text('我的收藏', style: Theme.of(context).textTheme.headlineSmall),
          items: widget.state.bookmarks.reversed.toList(),
          searchText: topicSearchText,
          orders: topicOrders,
          card: (t) => TopicCard(
            state: widget.state,
            topic: t,
            category: category(t.categoryId),
            onTap: () => openTopic(t),
          ),
        );

  Widget _drafts() => widget.state.drafts.isEmpty
      ? const EmptyState(
          icon: Icons.edit_note,
          title: '每个想法都值得留下',
          message: '写点什么，再保存为草稿，随时回来继续。',
        )
      : LocalCollection<Draft>(
          key: ValueKey(('草稿', widget.state.username)),
          name: '草稿',
          heading: Text('本地草稿', style: Theme.of(context).textTheme.headlineSmall),
          items: widget.state.drafts,
          searchText: (d) => '${d.title} ${d.body}',
          card: (d) => Card(
            child: ListTile(
              contentPadding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
              title: Text(
                d.title.isEmpty ? '未命名草稿' : d.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  d.body,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              onTap: () => compose(d),
              trailing: IconButton(
                tooltip: '删除草稿',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final yes = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: const Text('删除这篇草稿？'),
                      content: const Text('删除后无法恢复。'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(c),
                          child: const Text('取消'),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(c, true),
                          child: const Text('删除'),
                        ),
                      ],
                    ),
                  );
                  if (yes == true) {
                    try {
                      await widget.state.deleteDraft(d.id);
                    } catch (e) {
                      if (mounted) showMessage(context, e);
                    }
                  }
                },
              ),
            ),
          ),
        );
}

/// 头像底色：按名字稳定取色，深浅色下都保持足够对比。
({Color bg, Color fg}) avatarTint(
  String name,
  ColorScheme scheme,
  Brightness brightness,
) {
  const palette = [
    Color(0xFF0E8F86),
    Color(0xFF3B6FE0),
    Color(0xFFC77A12),
    Color(0xFF8E44AD),
    Color(0xFFD1556B),
    Color(0xFF2F855A),
  ];
  var hash = 0;
  for (final rune in name.runes) {
    hash = (hash * 31 + rune) & 0x7fffffff;
  }
  final base = palette[hash % palette.length];
  return (
    bg: base.withValues(alpha: brightness == Brightness.dark ? 0.24 : 0.14),
    fg: brightness == Brightness.dark
        ? Color.lerp(base, Colors.white, 0.55)!
        : Color.lerp(base, Colors.black, 0.14)!,
  );
}

/// 卡片上的统计项：小图标 + 文字（回复、浏览共用）。
Widget _statItem(BuildContext context, IconData icon, String label) {
  final theme = Theme.of(context);
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(
        icon,
        size: 13.5,
        color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.85),
      ),
      const SizedBox(width: 3),
      Flexible(
        child: Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
        ),
      ),
    ],
  );
}

/// 标签小胶囊。
Widget _tagPill(BuildContext context, String tag) {
  final theme = Theme.of(context);
  final scheme = theme.colorScheme;
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: theme.brightness == Brightness.dark
          ? scheme.surfaceContainerHigh
          : scheme.surfaceContainer,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      '# $tag',
      style: theme.textTheme.labelSmall?.copyWith(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
        color: scheme.onSurfaceVariant,
      ),
    ),
  );
}

/// 话题卡片：发现流、收藏、浏览历史与「我的话题」共用；订阅 [state] 以同步收藏图标。
///
/// 桌面端指针悬停时描边与底色轻微高亮，提示整卡可点；触屏不受影响。
class TopicCard extends StatefulWidget {
  final AppState state;
  final Topic topic;
  final ForumCategory category;
  final VoidCallback onTap;
  final bool compact;
  final bool selected;
  final bool showCreatedAt;
  const TopicCard({
    this.showCreatedAt = false,
    super.key,
    required this.state,
    required this.topic,
    required this.category,
    required this.onTap,
    this.compact = false,
    this.selected = false,
  });
  @override
  State<TopicCard> createState() => _TopicCardState();
}

class _TopicCardState extends State<TopicCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.state,
    builder: (context, _) {
      final state = widget.state;
      final topic = widget.topic;
      final category = widget.category;
      final theme = Theme.of(context);
      final scheme = theme.colorScheme;
      final dark = theme.brightness == Brightness.dark;
      final accent = categoryAccent(category, theme.brightness);
      final author = (topic.authorUsername ?? '').trim();
      final seed = author.isNotEmpty ? author : category.name;
      final initial = seed.isEmpty ? '源' : seed.characters.first.toUpperCase();
      final bookmarked = state.isBookmarked(topic);
      final excerpt = topic.excerpt.trim();
      final time = formatRelativeTime(widget.showCreatedAt ? topic.createdAt : topic.lastPostedAt ?? topic.createdAt);
      final baseSide = scheme.outlineVariant.withValues(
        alpha: dark ? 0.55 : 0.7,
      );
      final compact = widget.compact;
      final selected = widget.selected;
      final radius = BorderRadius.circular(compact ? 16 : 20);
      return Card(
        margin: EdgeInsets.symmetric(vertical: compact ? 4 : 5),
        color: selected
            ? Color.alphaBlend(
                scheme.primary.withValues(alpha: dark ? 0.14 : 0.06),
                scheme.surfaceContainerLow,
              )
            : scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: selected
                ? scheme.primary
                : (_hovered
                      ? scheme.primary.withValues(alpha: dark ? 0.75 : 0.55)
                      : baseSide),
            width: selected ? 1.4 : 1,
          ),
        ),
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: radius,
          onHover: (value) {
            if (value != _hovered) setState(() => _hovered = value);
          },
          hoverColor: scheme.primary.withValues(alpha: dark ? 0.08 : 0.04),
          child: Padding(
            padding: compact
                ? const EdgeInsets.fromLTRB(12, 11, 4, 11)
                : const EdgeInsets.fromLTRB(14, 14, 6, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: compact ? 36 : 42,
                  height: compact ? 36 : 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: dark ? 0.20 : 0.12),
                    borderRadius: BorderRadius.circular(compact ? 11 : 14),
                  ),
                  child: Text(
                    initial,
                    style: TextStyle(
                      fontSize: compact ? 15 : 17,
                      fontWeight: FontWeight.w800,
                      color: accent,
                    ),
                  ),
                ),
                SizedBox(width: compact ? 10 : 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              category.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: accent,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          if (topic.pinned) ...[
                            const SizedBox(width: 8),
                            Icon(
                              Icons.push_pin_rounded,
                              size: 12,
                              color: scheme.tertiary,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              '置顶',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.tertiary,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0,
                              ),
                            ),
                          ],
                          if (topic.closed) ...[
                            const SizedBox(width: 8),
                            Icon(
                              Icons.lock_outline,
                              size: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              '已关闭',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        topic.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontSize: compact ? 15.5 : 16.5,
                          fontWeight: FontWeight.w700,
                          height: 1.32,
                        ),
                      ),
                      if (excerpt.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(
                          excerpt,
                          maxLines: compact ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: compact ? 12.5 : 13,
                            height: 1.5,
                          ),
                        ),
                      ],
                      SizedBox(height: compact ? 8 : 10),
                      Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _statItem(
                            context,
                            Icons.chat_bubble_outline_rounded,
                            '${topic.replies} 回复',
                          ),
                          _statItem(
                            context,
                            Icons.visibility_outlined,
                            '${topic.views} 浏览',
                          ),
                          if (time.isNotEmpty)
                            _statItem(context, Icons.schedule_rounded, time),
                          ...topic.tags
                              .take(compact ? 2 : 3)
                              .map((t) => _tagPill(context, t)),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: bookmarked ? '取消收藏' : '收藏话题',
                  iconSize: 21,
                  visualDensity: compact
                      ? VisualDensity.compact
                      : VisualDensity.standard,
                  color: bookmarked
                      ? scheme.primary
                      : scheme.onSurfaceVariant.withValues(alpha: 0.8),
                  onPressed: () async {
                    try {
                      await state.toggleBookmark(topic);
                    } catch (e) {
                      if (context.mounted) showMessage(context, e);
                    }
                  },
                  icon: Icon(
                    bookmarked
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title, message;
  final VoidCallback? action;
  final String actionLabel;
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
    this.actionLabel = '重试',
  });
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final festive = isFestiveTheme(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (festive)
                FestiveWreath(
                  key: const Key('festive-empty-art'),
                  child: Icon(icon, size: 32, color: scheme.primary),
                )
              else
                Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: scheme.primaryContainer.withValues(alpha: 0.65),
                  ),
                  child: Icon(icon, size: 36, color: scheme.primary),
                ),
              const SizedBox(height: 18),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  fontSize: 19,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.55,
                ),
              ),
              if (action != null)
                Padding(
                  padding: const EdgeInsets.only(top: 18),
                  child: FilledButton(
                    onPressed: action,
                    child: Text(actionLabel),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 首次加载或切换筛选时的卡片骨架占位：一次性淡入，不循环动画。
class _FeedSkeleton extends StatelessWidget {
  const _FeedSkeleton();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final base = theme.brightness == Brightness.dark
        ? scheme.surfaceContainerHigh
        : scheme.surfaceContainer;
    Widget bar(double width, double height) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: base,
        borderRadius: BorderRadius.circular(height / 2),
      ),
    );
    return TweenAnimationBuilder<double>(
      key: const Key('feed-skeleton'),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOut,
      builder: (context, opacity, child) =>
          Opacity(opacity: opacity, child: child),
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
        children: List.generate(
          4,
          (i) => Card(
            elevation: 0,
            margin: const EdgeInsets.only(bottom: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color: scheme.outlineVariant.withValues(alpha: 0.5),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: base,
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        bar(88 + (i % 2) * 24, 12),
                        const SizedBox(height: 10),
                        bar(double.infinity, 16),
                        const SizedBox(height: 6),
                        bar(180, 16),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            bar(56, 11),
                            const SizedBox(width: 10),
                            bar(56, 11),
                            const SizedBox(width: 10),
                            bar(64, 11),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ThreadPage extends StatefulWidget {
  final AppState state;
  final Topic topic;
  final ForumCategory category;

  /// 宽屏内嵌阅读时关闭外层 Navigator 推入，改为在右侧窗格内展示。
  final bool embedded;
  final VoidCallback? onClose;
  final VoidCallback? onExpand;

  /// 从消息通知进入时自动定位的目标楼层。
  final int? initialPostNumber;
  final bool fromLink;
  const ThreadPage({
    super.key,
    required this.state,
    required this.topic,
    required this.category,
    this.embedded = false,
    this.onClose,
    this.onExpand,
    this.initialPostNumber,
    this.fromLink = false,
  });
  @override
  State<ThreadPage> createState() => _ThreadPageState();
}

class _ThreadPageState extends State<ThreadPage> {
  late Topic _topic = widget.topic;
  late ForumCategory _category = widget.category;
  List<ForumPost> posts = [];
  List<int> stream = [];
  final liked = <int>{};
  bool loading = true, busy = false;
  String? error;
  late final source = widget.state.repository;

  /// 最大楼号（`highest_post_number`，删楼后会大于帖子数），用于校验跳楼输入。
  int highest = 1;
  bool _jumping = false;
  int? _pendingJump;
  int? _highlight;
  final ScrollController _scroll = ScrollController();
  final Map<int, GlobalKey> _postKeys = {};
  final Map<int, String> _prepared = {};

  /// 阅读进度（0–1）；-1 表示内容不足一屏、不显示进度条。
  final ValueNotifier<double> _progress = ValueNotifier(-1);

  /// 向下滚过约一屏后显示「回到顶部」按钮。
  final ValueNotifier<bool> _showTop = ValueNotifier(false);

  /// 滚过标题区后，顶栏由「话题详情」切换为话题标题。
  final ValueNotifier<bool> _showTitle = ValueNotifier(false);

  /// 帖子正文字号倍率（来自设置页），只有档位变化时才重建整页。
  late double _contentScale = widget.state.contentScale;
  bool _initialJumpScheduled = false;

  @override
  void initState() {
    super.initState();
    widget.state.addListener(_onStateChanged);
    _resumeFloor = widget.state.savedFloor(_topic.id);
    _scroll.addListener(_onScroll);
    load();
  }

  void _onStateChanged() {
    final next = widget.state.contentScale;
    if (next != _contentScale && mounted) {
      setState(() => _contentScale = next);
      WidgetsBinding.instance.addPostFrameCallback((_) => _updateProgress());
    }
  }

  @override
  void dispose() {
    widget.state.removeListener(_onStateChanged);
    _saveTimer?.cancel();
    _progress.dispose();
    _showTop.dispose();
    _showTitle.dispose();
    _scroll.dispose();
    super.dispose();
  }

  late final int? _resumeFloor;
  Timer? _saveTimer;

  void _onScroll() {
    _updateProgress();
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 350), _rememberFloor);
  }

  void _rememberFloor() {
    if (!mounted || !_scroll.hasClients || !identical(source, widget.state.repository)) return;
    final viewport = _scroll.position.context.notificationContext?.findRenderObject();
    if (viewport is! RenderBox || !viewport.hasSize) return;
    final top = viewport.localToGlobal(Offset.zero).dy;
    int? current;
    for (final post in posts) {
      final box = _postKeys[post.id]?.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final y = box.localToGlobal(Offset.zero).dy - top;
      if (y >= viewport.size.height) break;
      if (y + box.size.height > 0) {
        current = post.number;
        if (y + box.size.height > viewport.size.height * .3) break;
      }
    }
    if (current != null) widget.state.saveFloor(_topic.id, current);
  }

  /// 根据滚动位置刷新阅读进度与「回到顶部」显隐；只在值变化时通知，避免整页重建。
  void _updateProgress() {
    if (!mounted || !_scroll.hasClients) return;
    final position = _scroll.position;
    if (!position.hasContentDimensions) return;
    final max = position.maxScrollExtent;
    var value = -1.0;
    if (max > 0) {
      final ratio = (position.pixels / max).clamp(0.0, 1.0).toDouble();
      // 贴近两端时吸附到 0 / 1，避免回到顶部后残留极小的进度值。
      value = ratio < 0.0005 ? 0.0 : (ratio > 0.9995 ? 1.0 : ratio);
    }
    if (value != _progress.value) _progress.value = value;
    final showTop = max > 0 && position.pixels > 480;
    if (showTop != _showTop.value) _showTop.value = showTop;
    final showTitle = position.pixels > 160;
    if (showTitle != _showTitle.value) _showTitle.value = showTitle;
  }

  /// 回到顶部：平滑滚回开头，期间进度条与按钮随滚动位置更新。
  Future<void> _scrollToTop() async {
    if (!_scroll.hasClients) return;
    await _scroll.animateTo(
      0,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  /// 点击正文图片：以同帖内容图为图库打开灯箱，并定位到被点的那一张。
  void _openImage(ForumPost post, ImageMetadata meta) {
    final tapped = meta.sources.isEmpty ? '' : meta.sources.first.url;
    final urls = [...extractImageUrls(_prepared[post.id] ?? '')];
    if (urls.isEmpty) {
      if (tapped.isEmpty) return;
      urls.add(tapped);
    }
    final index = urls.indexOf(tapped);
    final alt = meta.alt ?? meta.title;
    openImageLightbox(context, [
      for (final url in urls)
        LightboxImage(url, alt: url == tapped ? alt : null),
    ], initialIndex: index < 0 ? 0 : index, auth: widget.state.mediaAuth);
  }

  Future<void> load({bool more = false}) async {
    if (more && busy) return;
    setState(() {
      error = null;
      if (more) {
        busy = true;
      } else {
        loading = true;
      }
    });
    try {
      if (more) {
        final ids = stream
            .where((id) => !posts.any((p) => p.id == id))
            .take(20)
            .toList();
        final next = await source.morePosts(_topic.id, ids);
        if (!mounted) return;
        final merged = {for (final p in [...posts, ...next]) p.number: p};
        posts = merged.values.toList()..sort((a, b) => a.number.compareTo(b.number));
      } else {
        final target = widget.initialPostNumber;
        final result = await source.thread(_topic.id,
          postNumber:widget.fromLink && !_initialJumpScheduled && target!=null && target>1?target:null);
        if (!mounted || !identical(source,widget.state.repository)) return;
        if (widget.fromLink) {
          _topic = result.topic ?? _topic;
          if (_topic.categoryId>0) {
            _category = ForumCategory(_topic.categoryId,'分类 #${_topic.categoryId}','607D8B');
            unawaited(_resolveCategory());
          }
          if (!_initialJumpScheduled) unawaited(widget.state.recordVisit(_topic));
        }
        posts = result.posts;
        stream = result.stream;
        highest = result.highestPostNumber > 0
            ? result.highestPostNumber
            : (result.posts.isEmpty ? 1 : result.posts.length);
        _prepared.clear();
      }
      setState(() {
        loading = false;
        busy = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _updateProgress();
        if (!more &&
            !_initialJumpScheduled &&
            widget.initialPostNumber != null) {
          _initialJumpScheduled = true;
          _jumpTo(widget.initialPostNumber == -1 ? highest : widget.initialPostNumber!);
        }
      });
    } catch (e) {
      if (mounted)
        setState(() {
          error = '$e';
          loading = false;
          busy = false;
        });
    }
  }

  Future<void> _resolveCategory() async {
    try {
      final categories=await source.categories();
      if (!mounted || !identical(source,widget.state.repository)) return;
      final match = categories.where((c)=>c.id==_topic.categoryId).firstOrNull;
      if(match!=null)setState(()=>_category=match);
    } on Exception {
      // 分类名称加载失败仍可阅读原帖。
    }
  }

  ForumPost? _postAt(int floor) {
    for (final p in posts) {
      if (p.number == floor) return p;
    }
    return null;
  }

  /// 跳楼：目标楼层已加载则直接滚动定位；否则请求 `/t/<id>/<postNumber>.json`
  /// 取回目标附近的一段帖子，合并后滚动并高亮目标楼层。
  Future<void> _followFloor(int from,int to) async {
    if(_jumping || from==to)return;
    await _jumpTo(to);
    if(!mounted || _highlight!=to)return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('已定位到第 $to 楼'),
        action:SnackBarAction(label:'返回第 $from 楼',onPressed:(){
          if(mounted)_jumpTo(from);
        })));
  }

  Future<void> _jumpTo(int floor) async {
    if (_jumping) return;
    if (floor < 1 || floor > highest) {
      showMessage(context, '请输入 1–$highest 之间的楼层号');
      return;
    }
    if (_postAt(floor) == null) {
      setState(() => _jumping = true);
      try {
        final result = await source.thread(_topic.id, postNumber: floor);
        if (!mounted) return;
        final merged = <int, ForumPost>{
          for (final p in posts) p.number: p,
          for (final p in result.posts) p.number: p,
        };
        final sorted = merged.values.toList()
          ..sort((a, b) => a.number.compareTo(b.number));
        setState(() {
          posts = sorted;
          if (result.stream.isNotEmpty) stream = result.stream;
          if (result.highestPostNumber > 0) highest = result.highestPostNumber;
          _jumping = false;
        });
        if (_postAt(floor) == null) {
          showMessage(context, '没有找到第 $floor 楼，可能已被删除。');
          return;
        }
      } catch (e) {
        if (!mounted) return;
        setState(() => _jumping = false);
        showMessage(context, '$e');
        return;
      }
    }
    if (!mounted) return;
    setState(() {
      _pendingJump = floor;
      _highlight = floor;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealPending());
  }

  /// 跳楼帧：临时放大 cacheExtent 让远距离目标楼层也被构建，再滚动到可视区。
  Future<void> _revealPending() async {
    final floor = _pendingJump;
    if (floor == null || !mounted) return;
    final target = _postAt(floor);
    final key = target == null ? null : _postKeys[target.id];
    if (key != null) {
      if (key.currentContext == null) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        if (!mounted) return;
      }
      final ctx = key.currentContext;
      if (ctx != null) {
        await Scrollable.ensureVisible(
          ctx,
          alignment: 0.06,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        );
      }
    }
    if (!mounted) return;
    setState(() => _pendingJump = null);
  }

  Future<void> _openJumpDialog() async {
    final floor = await showDialog<Object>(
      context: context,
      builder: (_) => _JumpFloorDialog(highest: highest, resume: _resumeFloor),
    );
    if (!mounted || floor == null) return;
    if(floor is String){
      await openForumLink(context,widget.state,floor,currentTopicId:_topic.id,
        jump:(n)=>_jumpTo(n==-1?highest:n));
    }else if(floor is int){
      await _jumpTo(floor);
    }
  }

  /// 点赞状态来自 `actions_summary`（id=2）的 `acted`；站点不允许取消点赞，
  /// 已点赞的楼层只展示状态，需到网页端撤销。
  Widget _likeButton(ForumPost p) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final already = p.liked || liked.contains(p.id);
    final count = p.likes + (!p.liked && liked.contains(p.id) ? 1 : 0);
    return TextButton.icon(
      style: TextButton.styleFrom(
        foregroundColor: scheme.onSurfaceVariant,
        disabledForegroundColor: scheme.tertiary,
        backgroundColor: dark
            ? scheme.surfaceContainerHigh
            : scheme.surfaceContainer,
        disabledBackgroundColor: scheme.tertiaryContainer.withValues(
          alpha: dark ? 0.55 : 0.75,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        minimumSize: const Size(0, 34),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: const StadiumBorder(),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
      ),
      icon: Icon(
        already ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        size: 16,
      ),
      label: Text('$count'),
      onPressed: already
          ? null
          : () async {
              try {
                await source.like(p.id);
                if (mounted) setState(() => liked.add(p.id));
              } catch (e) {
                if (mounted) showMessage(context, e);
              }
            },
    );
  }

  /// 阅读页头部：分类胶囊 + 标题 + 回复/浏览/更新时间/标签摘要。
  Widget _threadHeader(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = categoryAccent(_category, theme.brightness);
    final ago = formatRelativeTime(
      _topic.lastPostedAt ?? _topic.createdAt,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(child:InkWell(
              key:const Key('thread-category-link'),
              borderRadius:BorderRadius.circular(999),
              onTap:_category.id<=0?null:()=>openForumLink(context,widget.state,'/c/${_category.id}'),
              child:Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: accent.withValues(
                  alpha: theme.brightness == Brightness.dark ? 0.2 : 0.12,
                ),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      _category.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ))),
            if (_topic.pinned) ...[
              const SizedBox(width: 8),
              Icon(Icons.push_pin_rounded, size: 13, color: scheme.tertiary),
              const SizedBox(width: 2),
              Text(
                '置顶',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.tertiary,
                  letterSpacing: 0,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        Text(
          _topic.title,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontSize: 23,
            fontWeight: FontWeight.w800,
            height: 1.28,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _statItem(
              context,
              Icons.chat_bubble_outline_rounded,
              '${_topic.replies} 回复',
            ),
            _statItem(
              context,
              Icons.visibility_outlined,
              '${_topic.views} 浏览',
            ),
            if (ago.isNotEmpty) _statItem(context, Icons.schedule_rounded, ago),
            for (final tag in _topic.tags)
              InkWell(onTap:()=>openForumLink(context,widget.state,'/tag/${Uri.encodeComponent(tag)}'),
                borderRadius:BorderRadius.circular(999),child:_tagPill(context,tag)),
          ],
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // 跳楼当帧放大 cacheExtent，确保远距离目标楼层被构建后再滚动定位。
    final pending = _pendingJump != null;
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: widget.embedded ? theme.scaffoldBackgroundColor : null,
        automaticallyImplyLeading: !widget.embedded,
        leading: widget.embedded
            ? IconButton(
                tooltip: '返回',
                icon: Icon(adaptiveBackIcon(), size: 20),
                onPressed: widget.onClose,
              )
            : (isCupertinoTouch
                  ? IconButton(
                      tooltip: MaterialLocalizations.of(context)
                          .backButtonTooltip,
                      icon: Icon(adaptiveBackIcon(), size: 22),
                      onPressed: () => Navigator.maybePop(context),
                    )
                  : null),
        title: ValueListenableBuilder<bool>(
          valueListenable: _showTitle,
          builder: (context, showTitle, _) => AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.centerLeft,
              children: [...previous, if (current != null) current],
            ),
            child: showTitle
                ? Text(
                    _topic.title,
                    key: const ValueKey('thread-title'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  )
                : const Text('话题详情', key: ValueKey('thread-generic')),
          ),
        ),
        actions: [
          if (widget.embedded && widget.onExpand != null)
            IconButton(
              tooltip: '独立页面打开',
              onPressed: widget.onExpand,
              icon: const Icon(Icons.open_in_full_rounded, size: 19),
            ),
          IconButton(
            tooltip: '跳楼',
            icon: _jumping
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.format_list_numbered),
            onPressed: loading || posts.isEmpty || _jumping
                ? null
                : _openJumpDialog,
          ),
          ListenableBuilder(
            listenable: widget.state,
            builder: (context, _) => IconButton(
              tooltip: widget.state.isBookmarked(_topic)
                  ? '取消收藏'
                  : '收藏话题',
              icon: Icon(
                widget.state.isBookmarked(_topic)
                    ? Icons.bookmark
                    : Icons.bookmark_border,
              ),
              onPressed: () async {
                try {
                  await widget.state.toggleBookmark(_topic);
                } catch (e) {
                  if (context.mounted) showMessage(context, e);
                }
              },
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(3),
          child: ValueListenableBuilder<double>(
            valueListenable: _progress,
            builder: (context, value, _) => SizedBox(
              height: 3,
              child: value < 0
                  ? null
                  : LinearProgressIndicator(
                      key: const Key('thread-progress'),
                      value: value,
                      minHeight: 3,
                      borderRadius: BorderRadius.circular(2),
                      backgroundColor: Colors.transparent,
                      semanticsLabel: '阅读进度',
                    ),
            ),
          ),
        ),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null && posts.isEmpty
          ? EmptyState(
              icon: Icons.error_outline,
              title: '加载失败',
              message: error!,
              action: () => load(),
            )
          : Builder(
              builder: (context) {
                final readerList = RefreshIndicator(
                  onRefresh: () => load(),
                  child: ListView(
                    controller: _scroll,
                    scrollCacheExtent: pending
                        ? const ScrollCacheExtent.pixels(120000)
                        : null,
                    padding: EdgeInsets.fromLTRB(
                      widget.embedded ? 16 : 20,
                      12,
                      widget.embedded ? 16 : 20,
                      110,
                    ),
                    children: [
                      _threadHeader(context),
                      ...posts.map(_postCard),
                      if (error != null)
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(error!),
                        ),
                      if (posts.length < stream.length)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Center(
                            child: TextButton.icon(
                              onPressed: busy ? null : () => load(more: true),
                              icon: busy
                                  ? const SizedBox(
                                      width: 15,
                                      height: 15,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.expand_more_rounded,
                                      size: 20,
                                    ),
                              label: Text(busy ? '正在加载…' : '加载更多回复'),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
                final outlineWidth = MediaQuery.sizeOf(context).width;
                if (!widget.embedded && outlineWidth >= 1120) {
                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1180),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 850),
                              child: readerList,
                            ),
                          ),
                          SizedBox(width: 264, child: _topicOutline(context)),
                        ],
                      ),
                    ),
                  );
                }
                return Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: widget.embedded ? double.infinity : 850,
                    ),
                    child: readerList,
                  ),
                );
              },
            ),
      floatingActionButton: ValueListenableBuilder<bool>(
        valueListenable: _showTop,
        builder: (context, showTop, _) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (showTop) ...[
              FloatingActionButton.small(
                heroTag: null,
                tooltip: '回到顶部',
                onPressed: _scrollToTop,
                child: const Icon(Icons.arrow_upward_rounded, size: 20),
              ),
              const SizedBox(height: 12),
            ],
            FloatingActionButton.extended(
              onPressed: () => Navigator.push(
                context,
                appRoute(
                  (_) => ComposerPage(
                    state: widget.state,
                    categories: [_category],
                    draft: Draft(
                      id: 'reply-${DateTime.now().microsecondsSinceEpoch}',
                      title: '回复：${_topic.title}',
                      body: '',
                      categoryId: _category.id,
                      topicId: _topic.id,
                    ),
                  ),
                ),
              ),
              icon: const Icon(Icons.reply),
              label: const Text('回复'),
            ),
          ],
        ),
      ),
    );
  }

  /// 宽屏独立阅读页右侧导航卡：阅读进度、正文字号与已加载楼层速览。
  Widget _topicOutline(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 20, 32),
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('阅读导航', style: theme.textTheme.titleSmall),
              const SizedBox(height: 12),
              ValueListenableBuilder<double>(
                valueListenable: _progress,
                builder: (context, value, _) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            value < 0 ? '全文较短' : '阅读进度',
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                        Text(
                          value < 0 ? '—' : '${(value * 100).round()}%',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(
                      value: value < 0 ? 0 : value,
                      minHeight: 4,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Text('正文字号', style: theme.textTheme.labelMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final (i, label) in const ['标准', '大', '特大'].indexed)
                    ChoiceChip(
                      key: ValueKey('thread-font-$i'),
                      label: Text(label),
                      selected:
                          widget.state.contentScale ==
                          AppState.contentScales[i],
                      onSelected: (_) => widget.state.setContentScale(
                        AppState.contentScales[i],
                      ),
                    ),
                ],
              ),
              const Divider(height: 26),
              Row(
                children: [
                  Expanded(
                    child: Text('楼层速览', style: theme.textTheme.labelMedium),
                  ),
                  TextButton(
                    onPressed: posts.isEmpty || _jumping
                        ? null
                        : _openJumpDialog,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                    ),
                    child: const Text('跳转'),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final post in posts.take(24))
                    ActionChip(
                      label: Text('${post.number} 楼'),
                      visualDensity: VisualDensity.compact,
                      onPressed: _jumping ? null : () => _jumpTo(post.number),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _cssColor(Color color) =>
      '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  Widget _postCard(ForumPost p) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final highlighted = _highlight == p.number;
    final tint = avatarTint(p.username, scheme, theme.brightness);
    final initial = p.username.isEmpty
        ? '?'
        : p.username.characters.first.toUpperCase();
    final displayName = p.displayName?.trim() ?? '';
    final subtitle = displayName.isNotEmpty && displayName != p.username
        ? displayName
        : null;
    final time = formatRelativeTime(p.createdAt);
    final accent = categoryAccent(_category, theme.brightness);
    final baseSide = scheme.outlineVariant.withValues(alpha: dark ? 0.55 : 0.7);
    return KeyedSubtree(
      key: _postKeys.putIfAbsent(p.id, () => GlobalKey()),
      child: Card(
        margin: const EdgeInsets.only(bottom: 12),
        color: highlighted
            ? Color.alphaBlend(
                scheme.primary.withValues(alpha: dark ? 0.16 : 0.06),
                dark ? scheme.surfaceContainerLow : Colors.white,
              )
            : null,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: highlighted ? scheme.primary : baseSide,
            width: highlighted ? 1.4 : 1,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: tint.bg,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      initial,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: tint.fg,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              p.username,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (p.number == 1 || p.yours)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: p.number == 1
                                      ? accent.withValues(
                                          alpha: dark ? 0.24 : 0.14,
                                        )
                                      : scheme.tertiaryContainer.withValues(
                                          alpha: dark ? 0.6 : 0.9,
                                        ),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  p.number == 1 ? '楼主' : '我',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0,
                                    color: p.number == 1
                                        ? accent
                                        : scheme.onTertiaryContainer,
                                  ),
                                ),
                              ),
                            if (p.replyToPostNumber != null)
                              Tooltip(
                                message: '跳到第 ${p.replyToPostNumber} 楼',
                                child: Material(
                                  color: scheme.surfaceContainerHigh,
                                  shape: const StadiumBorder(),
                                  clipBehavior: Clip.antiAlias,
                                  child: InkWell(
                                    customBorder: const StadiumBorder(),
                                    onTap: () => _followFloor(p.number,p.replyToPostNumber!),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2.5,
                                      ),
                                      child: Text(
                                        '回复 #${p.replyToPostNumber}',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w600,
                                              letterSpacing: 0,
                                            ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            if (time.isNotEmpty)
                              Text(
                                time,
                                key: ValueKey('post-time-${p.number}'),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 11.5,
                                  color: scheme.onSurfaceVariant,
                                  letterSpacing: 0,
                                ),
                              ),
                          ],
                        ),
                        if (subtitle != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: highlighted
                          ? scheme.primary
                          : (dark
                                ? scheme.surfaceContainerHigh
                                : scheme.surfaceContainer),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '#${p.number}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.2,
                        color: highlighted
                            ? scheme.onPrimary
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              HtmlWidget(
                _prepared.putIfAbsent(
                  p.id,
                  () => rewriteMediaUrls(
                    prepareCooked(p.cooked, topicId: _topic.id, linkQuotes:true),
                    origin: communityOrigin,
                    proxy: widget.state.backendUri,
                  ),
                ),
                textStyle: theme.textTheme.bodyLarge?.copyWith(
                  fontSize: 15.5 * _contentScale,
                  height: 1.68,
                  color: scheme.onSurface,
                ),
                customStylesBuilder: (element) => switch (element.localName) {
                  'a' => {
                    'color': _cssColor(scheme.primary),
                    'font-weight': '600',
                    'text-decoration': 'none',
                  },
                  'h1' || 'h2' || 'h3' || 'h4' => {
                    'font-weight': '700',
                    'color': _cssColor(scheme.onSurface),
                  },
                  'code' => {
                    'background-color': _cssColor(scheme.surfaceContainerHigh),
                    'color': _cssColor(scheme.onSurface),
                  },
                  'blockquote' => {'color': _cssColor(scheme.onSurfaceVariant)},
                  _ => null,
                },
                onTapUrl: (url) async {
                  await openForumLink(context,widget.state,url,
                    currentTopicId:_topic.id,
                    jump:(floor)=>_followFloor(p.number,floor == -1 ? highest : floor));
                  return true;
                },
                factoryBuilder: () => CommunityWidgetFactory(
                  auth: widget.state.mediaAuth,
                  origin: communityOrigin,
                ),
                onTapImage: (meta) => _openImage(p, meta),
                onErrorBuilder: (context, element, error) =>
                    element.localName == 'img'
                    ? _mediaInlineError(context, error)
                    : null,
                customWidgetBuilder: (element) =>
                    source.isDemo &&
                        [
                          'img',
                          'iframe',
                          'video',
                          'audio',
                        ].contains(element.localName)
                    ? const Text('离线体验不加载外部媒体')
                    : null,
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  _likeButton(p),
                  const Spacer(),
                  IconButton(
                    tooltip: '复制楼层链接',
                    visualDensity: VisualDensity.compact,
                    iconSize: 18,
                    color: scheme.onSurfaceVariant,
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(
                          text:
                              '$communityOrigin/t/${_topic.id}/${p.number}',
                        ),
                      );
                      if (context.mounted) showMessage(context, '楼层链接已复制');
                    },
                    icon: const Icon(Icons.link_rounded),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 跳楼对话框：输入 1–highest 的楼层号，非法输入就地提示。
class _JumpFloorDialog extends StatefulWidget {
  final int highest;
  final int? resume;
  const _JumpFloorDialog({required this.highest, this.resume});
  @override
  State<_JumpFloorDialog> createState() => _JumpFloorDialogState();
}

class _JumpFloorDialogState extends State<_JumpFloorDialog> {
  final controller = TextEditingController();
  String? errorText;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void submit() {
    final raw=controller.text.trim();
    if(parseFloorLink(raw)!=null){
      Navigator.pop(context,raw);
      return;
    }
    final value = int.tryParse(raw.startsWith('#')?raw.substring(1):raw);
    if (value == null || value < 1 || value > widget.highest) {
      setState(() => errorText = '请输入 1–${widget.highest} 之间的楼层号');
      return;
    }
    Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('跳转到楼层'),
    content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(
      key: const Key('jump-floor'),
      controller: controller,
      autofocus: true,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        hintText: '楼层号或粘贴水源话题链接',
        suffixIcon: IconButton(tooltip:'粘贴链接',icon:const Icon(Icons.content_paste),onPressed:()async{
          final data=await Clipboard.getData(Clipboard.kTextPlain);
          if(!mounted)return;
          controller.text=data?.text?.trim()??'';
          submit();
        }),
        errorText: errorText,
      ),
      onSubmitted: (_) => submit(),
      ),
      Wrap(children: [
        TextButton(onPressed: () => Navigator.pop(context, 1), child: const Text('首楼')),
        if (widget.highest > 1)
          TextButton(onPressed: () => Navigator.pop(context, widget.highest), child: const Text('末楼')),
        if ((widget.resume ?? 0) > 1 && widget.resume! <= widget.highest)
          TextButton(onPressed: () => Navigator.pop(context, widget.resume),
            child: Text('继续阅读 · ${widget.resume} 楼')),
      ]),
    ])),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(onPressed: submit, child: const Text('跳转')),
    ],
  );
}

class ComposerPage extends StatefulWidget {
  final AppState state;
  final List<ForumCategory> categories;
  final Draft? draft;
  const ComposerPage({
    super.key,
    required this.state,
    required this.categories,
    this.draft,
  });
  @override
  State<ComposerPage> createState() => _ComposerPageState();
}

class _ComposerPageState extends State<ComposerPage> {
  late final title = TextEditingController(text: widget.draft?.title ?? '');
  late final body = TextEditingController(text: widget.draft?.body ?? '');
  late final id =
      widget.draft?.id ?? 'draft-${DateTime.now().microsecondsSinceEpoch}';
  late int categoryId =
      widget.draft?.categoryId ?? (widget.categories.firstOrNull?.id ?? 0);
  bool saving = false, leaving = false;
  bool _showPreview = false;
  late String savedTitle = widget.draft?.title ?? '';
  late String savedBody = widget.draft?.body ?? '';
  late int savedCategory = categoryId;
  bool get dirty =>
      title.text != savedTitle ||
      body.text != savedBody ||
      categoryId != savedCategory;
  Draft get draft => Draft(
    id: id,
    title: title.text.trim(),
    body: body.text,
    categoryId: categoryId,
    topicId: widget.draft?.topicId,
  );
  Future<bool> save() async {
    if (title.text.trim().isEmpty && body.text.trim().isEmpty) {
      showMessage(context, '先写下一点内容吧');
      return false;
    }
    setState(() => saving = true);
    final snapshot = draft;
    try {
      await widget.state.saveDraft(snapshot);
      savedTitle = snapshot.title;
      savedBody = snapshot.body;
      savedCategory = snapshot.categoryId;
      return true;
    } catch (e) {
      if (mounted) showMessage(context, e);
      return false;
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> back() async {
    if (saving || leaving) return;
    if (dirty) {
      final decision = await showDialog<String>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('保留这次编辑？'),
          content: const Text('保存草稿后，可以随时继续。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, 'cancel'),
              child: const Text('继续编辑'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c, 'discard'),
              child: const Text('放弃修改'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, 'save'),
              child: const Text('保存草稿'),
            ),
          ],
        ),
      );
      if (decision == null ||
          decision == 'cancel' ||
          (decision == 'save' && !await save()))
        return;
    }
    if (!mounted) return;
    setState(() => leaving = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context);
    });
  }

  Future<void> publish() async {
    if (body.text.trim().isEmpty ||
        (widget.draft?.topicId == null && title.text.trim().isEmpty)) {
      showMessage(context, '请填写标题和正文');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('发布到水源社区？'),
        content: const Text('发布后，其他社区用户将能够看到内容。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('确认发布'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (!await save() || !mounted) return;
    setState(() => saving = true);
    try {
      await widget.state.repository.publish(draft);
      await widget.state.deleteDraft(id);
      if (!mounted) return;
      showMessage(context, '发布成功');
      setState(() {
        saving = false;
        leaving = true;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pop(context);
      });
    } catch (e) {
      if (mounted) {
        setState(() => saving = false);
        showMessage(context, '$e\n内容已保留在本地草稿中。');
      }
    }
  }

  @override
  void dispose() {
    title.dispose();
    body.dispose();
    super.dispose();
  }

  /// Markdown 快捷输入：用成对标记包裹选中文本；无选中时插入占位并选中其中文字。
  void _wrapSelection(String before, String after, String placeholder) {
    final text = body.text;
    final selection = body.selection;
    final start = selection.start < 0 ? text.length : selection.start;
    final end = selection.end < 0 ? text.length : selection.end;
    final inner = end > start ? text.substring(start, end) : placeholder;
    final next = text.replaceRange(start, end, '$before$inner$after');
    final innerStart = start + before.length;
    body.value = TextEditingValue(
      text: next,
      selection: TextSelection(
        baseOffset: innerStart,
        extentOffset: innerStart + inner.length,
      ),
    );
    setState(() {});
  }

  /// Markdown 快捷输入：给选区（或光标所在行）覆盖的每一行加上前缀。
  void _prefixLines(String prefix) {
    final text = body.text;
    final selection = body.selection;
    final start = selection.start < 0 ? text.length : selection.start;
    final end = selection.end < 0 ? text.length : selection.end;
    final lineStart = start == 0 ? 0 : text.lastIndexOf('\n', start - 1) + 1;
    // 选区恰好在换行符前结束时，不把下一行也算进去。
    final touchedEnd = end > start && text[end - 1] == '\n' ? end - 1 : end;
    final nextBreak = text.indexOf(
      '\n',
      touchedEnd.clamp(lineStart, text.length),
    );
    final lineEnd = nextBreak < 0 ? text.length : nextBreak;
    final upgraded = text
        .substring(lineStart, lineEnd)
        .split('\n')
        .map((line) => '$prefix$line')
        .join('\n');
    body.value = TextEditingValue(
      text: text.replaceRange(lineStart, lineEnd, upgraded),
      selection: TextSelection(
        baseOffset: lineStart,
        extentOffset: lineStart + upgraded.length,
      ),
    );
    setState(() {});
  }

  /// 正文 Markdown 快捷工具栏 + 字数统计；工具横向滚动，窄屏与大字体下不挤压输入区。
  Widget _markdownToolbar(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    Widget action(Key key, IconData icon, String tooltip, VoidCallback onTap) =>
        IconButton(
          key: key,
          tooltip: tooltip,
          icon: Icon(icon, size: 19),
          color: scheme.onSurfaceVariant,
          visualDensity: VisualDensity.compact,
          onPressed: saving ? null : onTap,
        );
    return Container(
      key: const Key('md-toolbar'),
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: theme.brightness == Brightness.dark
            ? scheme.surfaceContainerLow
            : scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  action(
                    const Key('md-bold'),
                    Icons.format_bold_rounded,
                    '粗体',
                    () => _wrapSelection('**', '**', '粗体文字'),
                  ),
                  action(
                    const Key('md-italic'),
                    Icons.format_italic_rounded,
                    '斜体',
                    () => _wrapSelection('*', '*', '斜体文字'),
                  ),
                  action(
                    const Key('md-quote'),
                    Icons.format_quote_rounded,
                    '引用',
                    () => _prefixLines('> '),
                  ),
                  action(
                    const Key('md-code'),
                    Icons.code_rounded,
                    '行内代码',
                    () => _wrapSelection('`', '`', '代码'),
                  ),
                  action(
                    const Key('md-list'),
                    Icons.format_list_bulleted_rounded,
                    '列表',
                    () => _prefixLines('- '),
                  ),
                  action(
                    const Key('md-link'),
                    Icons.link_rounded,
                    '链接',
                    () => _wrapSelection('[', '](https://)', '链接文字'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 4),
          Text(
            '${body.text.characters.length} 字',
            key: const Key('draft-body-count'),
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
    );
  }

  Widget _editorForm(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
    children: [
      if (widget.state.repository.isDemo)
        const _InfoBanner('离线体验：内容只保存为本地草稿，不会发送到社区。'),
      if (widget.draft?.topicId == null) ...[
        TextField(
          key: const Key('draft-title'),
          controller: title,
          enabled: !saving,
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontSize: 18, fontWeight: FontWeight.w700),
          decoration: const InputDecoration(
            labelText: '标题',
            hintText: '用一句话说清主题，方便大家找到你',
          ),
          maxLength: 255,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<int>(
          initialValue: widget.categories.any((c) => c.id == categoryId)
              ? categoryId
              : null,
          decoration: const InputDecoration(labelText: '分类'),
          items: widget.categories
              .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
              .toList(),
          onChanged: saving
              ? null
              : (v) => setState(() => categoryId = v ?? categoryId),
        ),
        const SizedBox(height: 16),
      ],
      TextField(
        key: const Key('draft-body'),
        controller: body,
        enabled: !saving,
        minLines: 8,
        maxLines: null,
        decoration: const InputDecoration(
          labelText: '正文',
          hintText: '记录你的想法，支持 Markdown…',
          alignLabelWithHint: true,
        ),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 10),
      _markdownToolbar(context),
      const SizedBox(height: 20),
      FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        onPressed: saving
            ? null
            : widget.state.repository.isDemo
            ? () async {
                if (await save() && context.mounted)
                  showMessage(context, '草稿已保存');
              }
            : publish,
        icon: Icon(
          widget.state.repository.isDemo
              ? Icons.save_outlined
              : Icons.send_outlined,
        ),
        label: Text(
          saving
              ? '正在保存…'
              : widget.state.repository.isDemo
              ? '保存为本地草稿'
              : '发布',
        ),
      ),
      const SizedBox(height: 16),
    ],
  );

  Widget _previewPane(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final prepared = rewriteMediaUrls(
      markdownToPreviewHtml(body.text),
      origin: communityOrigin,
      proxy: widget.state.backendUri,
    );
    return Container(
      color: groupedSurface(theme),
      child: ListView(
        key: const Key('composer-preview'),
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 40),
        children: [
          Row(
            children: [
              Icon(Icons.visibility_outlined, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(child: Text('实时预览', style: theme.textTheme.titleMedium)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  'Markdown',
                  style: theme.textTheme.labelSmall?.copyWith(letterSpacing: 0),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title.text.trim().isNotEmpty) ...[
                    Text(
                      title.text.trim(),
                      style: theme.textTheme.headlineSmall,
                    ),
                    const Divider(height: 26),
                  ],
                  HtmlWidget(
                    prepared,
                    factoryBuilder: () => CommunityWidgetFactory(
                      auth: widget.state.mediaAuth,
                      origin: communityOrigin,
                    ),
                    onErrorBuilder: (context, element, error) =>
                        element.localName == 'img'
                        ? _mediaInlineError(context, error)
                        : null,
                    textStyle: theme.textTheme.bodyLarge?.copyWith(
                      height: 1.65,
                    ),
                    customStylesBuilder: (element) =>
                        switch (element.localName) {
                          'a' => {
                            'color': _previewCssColor(scheme.primary),
                            'text-decoration': 'none',
                          },
                          'code' => {
                            'background-color': _previewCssColor(
                              scheme.surfaceContainerHigh,
                            ),
                          },
                          _ => null,
                        },
                    onTapUrl: (url) async {
                      await openForumLink(context, widget.state, url);
                      return true;
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _previewCssColor(Color color) =>
      '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: leaving || !dirty,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) back();
    },
    child: Scaffold(
      appBar: AppBar(
        title: Text(widget.draft?.topicId == null ? '写点什么' : '回复话题'),
        leading: IconButton(
          tooltip: '返回',
          icon: Icon(adaptiveBackIcon()),
          onPressed: back,
        ),
        actions: [
          Builder(
            builder: (context) {
              final split =
                  MediaQuery.sizeOf(context).width >=
                  AppBreakpoints.editorPreview;
              if (split) return const SizedBox.shrink();
              return TextButton(
                onPressed: () => setState(() => _showPreview = !_showPreview),
                child: Text(_showPreview ? '编辑正文' : '预览'),
              );
            },
          ),
          TextButton(
            onPressed: saving
                ? null
                : () async {
                    if (await save() && context.mounted)
                      showMessage(context, '草稿已保存');
                  },
            child: const Text('保存'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= AppBreakpoints.editorPreview) {
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1360),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _editorForm(context)),
                    const VerticalDivider(width: 1),
                    Expanded(child: _previewPane(context)),
                  ],
                ),
              ),
            );
          }
          return _showPreview ? _previewPane(context) : _editorForm(context);
        },
      ),
    ),
  );
}

class SettingsPage extends StatelessWidget {
  final AppState state;
  const SettingsPage({super.key, required this.state});

  Widget _sectionTitle(BuildContext context, IconData icon, String title) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: scheme.primaryContainer.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 17, color: scheme.primary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }

  Widget _themeChip(BuildContext context, ThemeMode mode) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final selected = state.themeMode == mode;
    final (label, icon) = switch (mode) {
      ThemeMode.system => ('跟随系统', Icons.brightness_auto_outlined),
      ThemeMode.light => ('浅色', Icons.light_mode_outlined),
      ThemeMode.dark => ('深色', Icons.dark_mode_outlined),
    };
    return ChoiceChip(
      avatar: Icon(
        icon,
        size: 16,
        color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
      ),
      label: Text(label),
      labelStyle: TextStyle(
        fontSize: 13,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
        color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
      ),
      selected: selected,
      side: BorderSide(
        color: selected ? Colors.transparent : scheme.outlineVariant,
      ),
      onSelected: (_) async {
        try {
          await state.setTheme(mode);
        } catch (e) {
          if (context.mounted) showMessage(context, e);
        }
      },
    );
  }

  Widget _scaleChip(
    BuildContext context,
    double scale,
    String label,
    String keyName,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final selected = state.contentScale == scale;
    return ChoiceChip(
      key: ValueKey('content-scale-$keyName'),
      label: Text(label),
      labelStyle: TextStyle(
        fontSize: 13,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
        color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
      ),
      selected: selected,
      side: BorderSide(
        color: selected ? Colors.transparent : scheme.outlineVariant,
      ),
      onSelected: (_) async {
        try {
          await state.setContentScale(scale);
        } catch (e) {
          if (context.mounted) showMessage(context, e);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final captionStyle = theme.textTheme.labelMedium?.copyWith(
      fontWeight: FontWeight.w700,
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
      children: [
        Text('让源流更适合你', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 6),
        Text('外观、社区连接与开源许可', style: theme.textTheme.bodySmall),
        const SizedBox(height: 18),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionTitle(context, Icons.palette_outlined, '外观'),
                const SizedBox(height: 14),
                Text('主题', style: captionStyle),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: ThemeMode.values
                      .map((mode) => _themeChip(context, mode))
                      .toList(),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: theme.colorScheme.outlineVariant,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.park_rounded,
                        size: 20,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('圣诞节日主题', style: theme.textTheme.titleSmall),
                            const SizedBox(height: 2),
                            Text(
                              '节日配色、松枝与灯串装饰；关闭后回到源流经典墨绿主题。',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Switch(
                        key: const Key('festive-theme-switch'),
                        value: state.festiveTheme,
                        onChanged: (value) async {
                          try {
                            await state.setFestiveTheme(value);
                          } catch (e) {
                            if (context.mounted) showMessage(context, e);
                          }
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text('内容字号', style: captionStyle),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (i, name) in const [
                      ('standard', '标准'),
                      ('large', '大'),
                      ('xlarge', '特大'),
                    ].indexed)
                      _scaleChip(
                        context,
                        AppState.contentScales[i],
                        name.$2,
                        name.$1,
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text('只调整帖子正文字号，标题与列表不受影响。', style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        ),
        if (desktopShortcutsPlatform) ...[
          const SizedBox(height: 12),
          Card(
            key: const Key('shortcut-help-card'),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _sectionTitle(context, Icons.keyboard_outlined, '快捷操作'),
                  const SizedBox(height: 12),
                  for (final entry in shortcutHelpEntries())
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              entry.action,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          KeyHint(entry.keys),
                        ],
                      ),
                    ),
                  const SizedBox(height: 6),
                  Text(
                    '桌面端可用；Esc 优先关闭弹层或返回上一页，在首页搜索框内先清空搜索词、再取消焦点。',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionTitle(context, Icons.link_rounded, '社区连接'),
                const SizedBox(height: 12),
                Text(
                  state.repository.isDemo
                      ? '当前为离线体验，未连接真实社区。'
                      : '已连接水源社区：${state.username}',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '真实访问需要社区书面许可、站方接口配置和用户授权。客户端不会收集 jAccount 密码。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 13,
                    height: 1.6,
                  ),
                ),
                const SizedBox(height: 12),
                if (!communityAccessEnabled) const Text('此构建未启用真实社区接入。'),
                if (communityAccessEnabled && state.repository.isDemo)
                  FilledButton.tonalIcon(
                    onPressed: () => Navigator.push(
                      context,
                      appRoute((_) => ConnectPage(state: state)),
                    ),
                    icon: const Icon(Icons.key_rounded, size: 18),
                    label: const Text('配置访问密钥'),
                  ),
                if (!state.repository.isDemo)
                  OutlinedButton(
                    onPressed: () => confirmDisconnect(context, state),
                    child: const Text('退出并清除本机凭据'),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () =>
                        openExternal(context, '$communityOrigin/tos'),
                    child: const Text('查看水源社区协议'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionTitle(
                  context,
                  Icons.info_outline_rounded,
                  '源流 · Shuiyuan Flow',
                ),
                const SizedBox(height: 12),
                Text(
                  '版本 $flowVersion · 非官方客户端\nAndroid / iOS / Windows / macOS / Linux',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 10),
                Text(
                  '采用 Flutter Material 3 自适应框架与 Discourse User API Key 协议独立实现；保留开源社区协议研究的来源说明。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 13,
                    height: 1.6,
                  ),
                ),
                const SizedBox(height: 10),
                if (hasFileActions)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.file_download_outlined),
                    title: const Text('导出收藏和草稿'),
                    subtitle: const Text('保存为明文 JSON，包含草稿正文，不含登录凭据。'),
                    onTap: () => exportCollections(context, state),
                  ),
                Text(
                  '隐私：收藏、草稿和设置保存在本机；访问密钥保存到系统安全存储。无广告、无分析上报、仅在打开应用更新页时检查新版本。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 13,
                    height: 1.6,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 4,
                  children: [
                    TextButton(
                      onPressed: () => openExternal(
                        context,
                        'https://github.com/Lingyan000/fluxdo',
                      ),
                      child: const Text('参考项目 fluxdo'),
                    ),
                    TextButton(
                      onPressed: () => showLicensePage(
                        context: context,
                        applicationName: '源流 · Shuiyuan Flow',
                        applicationVersion: flowVersion,
                      ),
                      child: const Text('开源许可证'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class ConnectPage extends StatefulWidget {
  final AppState state;
  const ConnectPage({super.key, required this.state});
  @override
  State<ConnectPage> createState() => _ConnectPageState();
}

class _ConnectPageState extends State<ConnectPage> {
  final keyInput = TextEditingController(), clientId = TextEditingController();
  final cipherInput = TextEditingController(),
      backendInput = TextEditingController();
  ShuiyuanAuthSession? session;
  bool busy = false;
  bool showManual = false;

  @override
  void initState() {
    super.initState();
    backendInput.text = widget.state.backendUri?.toString() ?? '';
  }

  @override
  void dispose() {
    keyInput.dispose();
    clientId.dispose();
    cipherInput.dispose();
    backendInput.dispose();
    super.dispose();
  }

  Future<bool> _applyBackend() async {
    final ok = await widget.state.setBackendUri(backendInput.text);
    if (!ok && mounted) showMessage(context, '代理地址无效，请填写 http(s) 开头的完整地址');
    return ok;
  }

  Future<void> _startAuth() async {
    if (!await _applyBackend()) return;
    setState(() => busy = true);
    try {
      final next = ShuiyuanAuthSession.create();
      session = next;
      final uri = next.authorizeUri();
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        throw const ForumException('无法打开系统浏览器，请检查设备浏览器设置');
      }
      if (mounted) showMessage(context, '授权页已打开，登录后复制密文粘贴到下方');
    } catch (e) {
      if (mounted) showMessage(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _bindCipher() async {
    if (!await _applyBackend()) return;
    final active = session;
    if (active == null) {
      showMessage(context, '请先点击「发起授权」');
      return;
    }
    setState(() => busy = true);
    try {
      final key = active.decryptKey(cipherInput.text);
      await widget.state.connect(key, active.clientId);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        showMessage(context, e);
      }
    }
  }

  Future<void> _bindManual() async {
    if (!await _applyBackend()) return;
    if (keyInput.text.trim().isEmpty || clientId.text.trim().isEmpty) {
      showMessage(context, '请填写密钥和 Client ID');
      return;
    }
    setState(() => busy = true);
    try {
      await widget.state.connect(keyInput.text, clientId.text);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() => busy = false);
        showMessage(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('社区授权配置')),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 780),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.verified_user_outlined,
                            color: scheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '使用 User API Key 安全授权',
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '本机生成 RSA-2048 密钥对，浏览器完成 jAccount 登录后，将授权页密文复制回来，仅在本机内存解密，私钥不落盘。',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          height: 1.6,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '需要站方书面许可与 read/write 权限；请勿输入 jAccount 密码或管理员 API Key。',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.tertiary,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('1. 网络与代理（可选）', style: theme.textTheme.titleSmall),
                      const SizedBox(height: 12),
                      TextField(
                        controller: backendInput,
                        decoration: const InputDecoration(
                          labelText: '同源代理地址（可选）',
                          helperText: '留空直连水源；填写 http(s) 地址可复用代理缓存与额度保护',
                        ),
                        autocorrect: false,
                        enableSuggestions: false,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('2. 浏览器授权与密钥回填', style: theme.textTheme.titleSmall),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        onPressed: busy ? null : _startAuth,
                        icon: const Icon(Icons.open_in_browser),
                        label: Text(busy ? '处理中…' : '发起授权并打开浏览器'),
                      ),
                      if (session != null) ...[
                        const SizedBox(height: 18),
                        TextField(
                          controller: cipherInput,
                          maxLines: 4,
                          minLines: 2,
                          decoration: const InputDecoration(
                            labelText: '粘贴授权页密文',
                            helperText: '包含 BEGIN/END 或中间 base64 内容均可，请整段复制',
                          ),
                          autocorrect: false,
                          enableSuggestions: false,
                        ),
                        const SizedBox(height: 12),
                        FilledButton.tonal(
                          onPressed: busy ? null : _bindCipher,
                          child: const Text('解密并连接'),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: () =>
                              setState(() => showManual = !showManual),
                          child: Text(
                            showManual
                                ? '收起手动填写'
                                : '已有密钥？手动填写 Client ID / API Key',
                          ),
                        ),
                      ),
                      if (showManual) ...[
                        const SizedBox(height: 6),
                        TextField(
                          controller: clientId,
                          decoration: const InputDecoration(
                            labelText: 'Client ID',
                          ),
                          autocorrect: false,
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: keyInput,
                          obscureText: true,
                          enableSuggestions: false,
                          autocorrect: false,
                          decoration: const InputDecoration(
                            labelText: 'User API Key',
                          ),
                        ),
                        const SizedBox(height: 14),
                        OutlinedButton(
                          onPressed: busy ? null : _bindManual,
                          child: Text(busy ? '正在验证授权…' : '验证并连接'),
                        ),
                      ],
                    ],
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

/// 应用设置独立页：从「我的」进入，保留原有设置内容与滚动。
class SettingsRoute extends StatelessWidget {
  final AppState state;
  const SettingsRoute({super.key, required this.state});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('应用设置')),
    body: ListenableBuilder(
      listenable: state,
      builder: (context, _) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 850),
          child: SettingsPage(state: state),
        ),
      ),
    ),
  );
}

/// 退出账号：按 Dela 协议先撤销 User API Key 再清除本机凭据；撤销失败时保留凭据并如实提示。
Future<void> confirmDisconnect(BuildContext context, AppState state) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('退出当前账号？'),
      content: const Text(
        '将向水源社区撤销当前 User API Key，并清除本机保存的凭据与登录状态。若撤销失败，本机凭据会保留，可稍后重试。',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(c, true),
          child: const Text('退出'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  try {
    await state.disconnect();
    if (context.mounted) showMessage(context, '已退出并清除本机凭据');
  } catch (e) {
    if (context.mounted) showMessage(context, '$e\n本机凭据已保留，可稍后重试。');
  }
}

/// 生成站内头像地址：`avatar_template` 中的 `{size}` 替换为像素尺寸。
String? avatarUrl(String? template, {int size = 120}) {
  final raw = template?.trim() ?? '';
  if (raw.isEmpty) return null;
  final replaced = raw.replaceAll('{size}', '$size');
  final uri = Uri.tryParse(replaced);
  if (uri == null) return null;
  if (uri.hasScheme) return uri.toString();
  return Uri.parse(communityOrigin).resolve(replaced).toString();
}

/// 个人统计数字展示：一万以上显示为 `2.0w`。
String formatStat(int value) =>
    value >= 10000 ? '${(value / 10000).toStringAsFixed(1)}w' : '$value';

class ProfilePage extends StatefulWidget {
  final AppState state;
  final ValueChanged<int> onSelectTab;
  const ProfilePage({
    super.key,
    required this.state,
    required this.onSelectTab,
  });
  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.state.loadStats();
    });
  }

  void _open(Widget page) => Navigator.push(context, appRoute((_) => page));

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final theme = Theme.of(context);
    final live = !state.repository.isDemo;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 100),
      children: [
        _header(context, state),
        const SizedBox(height: 12),
        _statsCard(context, state),
        const SizedBox(height: 10),
        _quickGrid(context),
        const SizedBox(height: 10),
        _rowsCard(context, state),
        const SizedBox(height: 14),
        if (live)
          Center(
            child: TextButton.icon(
              key: const Key('logout'),
              onPressed: () => confirmDisconnect(context, state),
              icon: const Icon(Icons.logout, size: 18),
              style: TextButton.styleFrom(
                foregroundColor: theme.colorScheme.error,
              ),
              label: const Text('退出当前账号'),
            ),
          )
        else
          Center(
            child: Text('离线体验模式 · 未登录社区账号', style: theme.textTheme.bodySmall),
          ),
      ],
    );
  }

  Widget _header(BuildContext context, AppState state) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final festive = isFestiveTheme(context);
    final user = state.account;
    final image = avatarUrl(user.avatarTemplate);
    final isDemo = state.repository.isDemo;
    final status = isDemo ? '正在做什么？离线体验中，内容只保存在本机' : '已连接水源社区 · 浏览记录只保存在本机';
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 6, 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: festive
              ? (dark
                    ? const [Color(0xFF38171C), Color(0xFF15251D)]
                    : const [Color(0xFFFFE7DF), Color(0xFFFFFBF3)])
              : (dark
                    ? const [Color(0xFF133431), Color(0xFF15201E)]
                    : const [Color(0xFFDCF2ED), Color(0xFFFFFFFF)]),
        ),
        border: Border.all(
          color: festive
              ? scheme.primary.withValues(alpha: dark ? 0.4 : 0.24)
              : scheme.primary.withValues(alpha: dark ? 0.26 : 0.16),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: festive
                    ? (dark
                          ? const [Color(0xFFF4C764), Color(0xFFC62828)]
                          : const [Color(0xFFE6B04A), Color(0xFFB91C1C)])
                    : (dark
                          ? const [Color(0xFF2AA79C), Color(0xFF145C57)]
                          : const [Color(0xFF17A398), Color(0xFF0A6763)]),
              ),
            ),
            child: CircleAvatar(
              radius: 31,
              backgroundColor: scheme.primaryContainer,
              foregroundImage: image == null
                  ? null
                  : imageProviderFor(image, state.mediaAuth),
              onForegroundImageError: image == null ? null : (_, __) {},
              child: image != null
                  ? null
                  : Text(
                      user.displayName.isEmpty
                          ? '源'
                          : user.displayName.characters.first,
                      style: TextStyle(
                        fontSize: 25,
                        fontWeight: FontWeight.w800,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      user.displayName,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        height: 1.25,
                      ),
                    ),
                    _levelBadge(context, user.trustLevel),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '@${user.username}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 15,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        status,
                        style: theme.textTheme.bodySmall?.copyWith(
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: '应用设置',
            onPressed: () => _open(SettingsRoute(state: state)),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
    );
  }

  Widget _levelBadge(BuildContext context, int? level) {
    if (level == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.25)),
      ),
      child: Text(
        'L$level',
        style: theme.textTheme.labelSmall?.copyWith(
          color: scheme.onPrimaryContainer,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.2,
        ),
      ),
    );
  }

  Widget _statsCard(BuildContext context, AppState state) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final festive = isFestiveTheme(context);
    final stats = state.stats;
    String value(int Function(UserStats stats) pick) {
      if (stats == null) return state.statsLoading ? '…' : '—';
      return formatStat(pick(stats));
    }

    Widget tile(String value, String label, IconData icon, Color accent) {
      final color = theme.brightness == Brightness.dark
          ? Color.lerp(accent, Colors.white, 0.35)!
          : accent;
      return Expanded(
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
          decoration: BoxDecoration(
            color: theme.brightness == Brightness.dark
                ? scheme.surfaceContainerHigh.withValues(alpha: 0.7)
                : scheme.surfaceContainer,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 16, color: color),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      label,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                value,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  height: 1.1,
                  letterSpacing: -0.3,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              children: [
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      tile(
                        value((s) => s.daysVisited),
                        '访问天数',
                        Icons.calendar_today_rounded,
                        festive
                            ? const Color(0xFFC62828)
                            : const Color(0xFF3B6FE0),
                      ),
                      const SizedBox(width: 6),
                      tile(
                        value((s) => s.postsRead),
                        '已读帖子',
                        Icons.auto_stories_outlined,
                        festive
                            ? const Color(0xFF1F7A4C)
                            : const Color(0xFF0E8F86),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      tile(
                        value((s) => s.likesReceived),
                        '获赞',
                        Icons.favorite_rounded,
                        festive
                            ? const Color(0xFFC98A1B)
                            : const Color(0xFFD1556B),
                      ),
                      const SizedBox(width: 6),
                      tile(
                        value((s) => s.likesGiven),
                        '送赞',
                        Icons.thumb_up_alt_outlined,
                        festive
                            ? const Color(0xFFA23B72)
                            : const Color(0xFF8E44AD),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        if (state.repository.isDemo)
          Text('以上为虚构演示数据', style: theme.textTheme.bodySmall)
        else if (state.statsUnavailable)
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('暂未获取到社区统计', style: theme.textTheme.bodySmall),
              TextButton(
                onPressed: () => state.loadStats(force: true),
                child: const Text('重试'),
              ),
            ],
          ),
      ],
    );
  }

  Widget _quickGrid(BuildContext context) {
    final festive = isFestiveTheme(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        child: Row(
          children: [
            _quickTile(
              context,
              icon: Icons.article_outlined,
              label: '我的话题',
              color: festive
                  ? const Color(0xFFC62828)
                  : const Color(0xFF3B6FE0),
              background: festive
                  ? const Color(0xFFFFE4DF)
                  : const Color(0xFFE3EDFF),
              onTap: () => _open(MyTopicsPage(state: widget.state)),
            ),
            _quickTile(
              context,
              icon: Icons.bookmark_border,
              label: '我的书签',
              color: festive
                  ? const Color(0xFFB7791F)
                  : const Color(0xFFC77A12),
              background: festive
                  ? const Color(0xFFFFF0D4)
                  : const Color(0xFFFFEFD8),
              onTap: () => widget.onSelectTab(1),
            ),
            _quickTile(
              context,
              icon: Icons.edit_note,
              label: '我的草稿',
              color: festive
                  ? const Color(0xFF1F7A4C)
                  : const Color(0xFF0E8F86),
              background: festive
                  ? const Color(0xFFDDF2E5)
                  : const Color(0xFFDFF5F1),
              onTap: () => widget.onSelectTab(2),
            ),
            _quickTile(
              context,
              icon: Icons.history,
              label: '浏览历史',
              color: const Color(0xFF8E44AD),
              background: const Color(0xFFF3E5FA),
              onTap: () => _open(HistoryPage(state: widget.state)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _quickTile(
    BuildContext context, {
    required IconData icon,
    required String label,
    required Color color,
    required Color background,
    required VoidCallback onTap,
  }) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fg = dark ? Color.lerp(color, Colors.white, 0.45)! : color;
    final bg = dark ? color.withValues(alpha: 0.22) : background;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
          child: Column(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: fg, size: 23),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _rowsCard(BuildContext context, AppState state) {
    final live = !state.repository.isDemo;
    final festive = isFestiveTheme(context);
    return Card(
      child: Column(
        children: [
          _row(
            context,
            icon: Icons.settings_outlined,
            color: festive
                ? const Color(0xFF8A5A3C)
                : const Color(0xFF546E7A),
            background: festive
                ? const Color(0xFFF5E9DC)
                : const Color(0xFFECEFF1),
            label: '应用设置',
            onTap: () => _open(SettingsRoute(state: state)),
          ),
          const Divider(height: 1, indent: 64),
          _row(
            context,
            icon: Icons.link,
            color: festive
                ? const Color(0xFF1F7A4C)
                : const Color(0xFF0E8F86),
            background: festive
                ? const Color(0xFFDDF2E5)
                : const Color(0xFFDFF5F1),
            label: '社区连接',
            trailing: live ? (state.username ?? '已连接') : '离线体验',
            onTap: () => _open(SettingsRoute(state: state)),
          ),
          const Divider(height: 1, indent: 64),
          if (defaultTargetPlatform == TargetPlatform.android)
            _row(
              context,
              icon: Icons.system_update_rounded,
              color: const Color(0xFF0E8F86),
              background: const Color(0xFFDFF5F1),
              label: '应用更新',
              trailing: flowVersion,
              onTap: () => _open(const UpdatePage()),
            ),
          _row(
            context,
            icon: Icons.privacy_tip_outlined,
            color: festive
                ? const Color(0xFFC62828)
                : const Color(0xFF3B6FE0),
            background: festive
                ? const Color(0xFFFFE4DF)
                : const Color(0xFFE3EDFF),
            label: '隐私与开源许可',
            onTap: () => showLicensePage(
              context: context,
              applicationName: '源流 · Shuiyuan Flow',
              applicationVersion: flowVersion,
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required Color background,
    required String label,
    String? trailing,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final fg = dark ? Color.lerp(color, Colors.white, 0.45)! : color;
    final bg = dark ? color.withValues(alpha: 0.22) : background;
    return ListTile(
      onTap: onTap,
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: fg, size: 20),
      ),
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (trailing != null)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 120),
              child: Text(
                trailing,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ),
          const SizedBox(width: 4),
          Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}

/// 「我的话题」：联网后读取 `/topics/created-by/<username>.json`，离线体验展示虚构演示数据。
class MyTopicsPage extends StatefulWidget {
  final AppState state;
  final String? username;
  const MyTopicsPage({super.key, required this.state,this.username});
  @override
  State<MyTopicsPage> createState() => _MyTopicsPageState();
}

class _MyTopicsPageState extends State<MyTopicsPage> {
  List<Topic> topics = [];
  List<ForumCategory> categories = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final source = widget.state.repository;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await source.myTopics(widget.username ?? widget.state.account.username);
      List<ForumCategory> cats = [];
      try {
        cats = await source.categories();
      } catch (_) {
        // 分类名只用于卡片装饰，失败时回退为「话题」。
      }
      if (!mounted || !identical(source, widget.state.repository)) return;
      setState(() {
        topics = result;
        categories = cats;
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

  ForumCategory _category(int id) => categories.firstWhere(
    (e) => e.id == id,
    orElse: () => const ForumCategory(0, '话题', '607D8B'),
  );

  void _open(Topic topic) {
    widget.state.recordVisit(topic);
    Navigator.push(
      context,
      appRoute(
        (_) => ThreadPage(
          state: widget.state,
          topic: topic,
          category: _category(topic.categoryId),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.username==null?'我的话题':'@${widget.username} 的话题')),
    body: loading
        ? const Center(child: CircularProgressIndicator())
        : error != null && topics.isEmpty
        ? EmptyState(
            icon: Icons.error_outline,
            title: '加载失败',
            message: error!,
            action: _load,
          )
        : topics.isEmpty
        ? EmptyState(
            icon: Icons.article_outlined,
            title: '还没有发布过话题',
            message: widget.username==null?'你在社区发布的话题会显示在这里。':'暂无可见的公开话题。',
          )
        : Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 850),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  for (final topic in topics)
                    TopicCard(
                      state: widget.state,
                      topic: topic,
                      category: _category(topic.categoryId),
                      onTap: () => _open(topic),
                    ),
                ],
              ),
            ),
          ),
  );
}

/// 「浏览历史」：仅展示保存在本机的最近阅读话题，可清空。
class HistoryPage extends StatelessWidget {
  final AppState state;
  const HistoryPage({super.key, required this.state});

  Future<void> _confirmClear(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('清空浏览历史？'),
        content: const Text('只清除本机的阅读记录，不影响社区账号与收藏。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('清空'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await state.clearHistory();
    } catch (e) {
      if (context.mounted) showMessage(context, e);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('浏览历史'),
      actions: [
        ListenableBuilder(
          listenable: state,
          builder: (context, _) => state.history.isEmpty
              ? const SizedBox.shrink()
              : TextButton(
                  onPressed: () => _confirmClear(context),
                  child: const Text('清空'),
                ),
        ),
      ],
    ),
    body: ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final items = state.history;
        if (items.isEmpty) {
          return const EmptyState(
            icon: Icons.history,
            title: '还没有阅读记录',
            message: '打开过的话题会按时间保留在这里，仅保存在本机。',
          );
        }
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 850),
            child: LocalCollection<Topic>(
              key: ValueKey(('历史', state.username)),
              name: '浏览历史',
              items: items,
              searchText: topicSearchText,
              orders: topicOrders,
              heading: Text(
                '最近阅读 ${items.length} 条 · 仅保存在本机',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              card: (topic) => TopicCard(
                state: state,
                topic: topic,
                category: const ForumCategory(0, '话题', '607D8B'),
                onTap: () {
                  state.recordVisit(topic);
                  Navigator.push(
                    context,
                    appRoute(
                      (_) => ThreadPage(
                        state: state,
                        topic: topic,
                        category: const ForumCategory(0, '话题', '607D8B'),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    ),
  );
}

/// 顶栏连接状态胶囊：离线演示用琥珀色系，联网用墨绿主色系。
class _StatusPill extends StatelessWidget {
  final bool demo;
  final String label;
  const _StatusPill({required this.demo, required this.label});
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final dot = demo ? scheme.tertiary : scheme.primary;
    final bg = demo
        ? scheme.tertiaryContainer.withValues(alpha: dark ? 0.9 : 0.85)
        : scheme.primaryContainer.withValues(alpha: dark ? 0.9 : 0.85);
    final fg = demo ? scheme.onTertiaryContainer : scheme.onPrimaryContainer;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: dot.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 110),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.2,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 离线演示横幅：圣诞节日主题使用绯红雪夜渐变、灯串、飘雪与圣诞树；
/// 经典主题保持墨绿渐变与流动水纹。文案保持与既有测试一致。
class _HeroBanner extends StatelessWidget {
  const _HeroBanner();
  @override
  Widget build(BuildContext context) => isFestiveTheme(context)
      ? const _ChristmasHeroBanner()
      : const _ClassicHeroBanner();
}

class _ClassicHeroBanner extends StatelessWidget {
  const _ClassicHeroBanner();
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.only(top: 4, bottom: 18),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [Color(0xFF0E4F4B), Color(0xFF0F635D), Color(0xFF137A72)]
              : const [Color(0xFF0A5F5B), Color(0xFF0E7A74), Color(0xFF14938A)],
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0A5F5B)
                .withValues(alpha: dark ? 0.35 : 0.22),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          const Positioned.fill(
            child: CustomPaint(painter: _HeroWavesPainter()),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: Color(0xFFFFD58A),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          '离线演示 · 虚构内容',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.3,
                            color: Colors.white.withValues(alpha: 0.92),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  '让交流，自然发生。',
                  style: TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                    letterSpacing: 0.2,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '一处连接校园日常与奇思妙想的空间。\n以下内容为虚构演示，收藏与草稿保存在本机。',
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.6,
                    color: Colors.white.withValues(alpha: 0.82),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 圣诞主题离线横幅：雪夜绯红渐变、顶部灯串、右侧圣诞树与静态飘雪。
class _ChristmasHeroBanner extends StatelessWidget {
  const _ChristmasHeroBanner();

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final textScaler = MediaQuery.textScalerOf(context);
    return Container(
      key: const Key('christmas-hero'),
      margin: const EdgeInsets.only(top: 4, bottom: 18),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [Color(0xFF4A1016), Color(0xFF7C1622), Color(0xFF3E1118)]
              : const [Color(0xFF7A101C), Color(0xFFB7212E), Color(0xFF8E1522)],
        ),
        boxShadow: [
          BoxShadow(
            color: ChristmasColors.crimson.withValues(alpha: dark ? 0.3 : 0.26),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final compact = w < 520;
          final showTree = w >= 310 && textScaler.scale(1) <= 1.15;
          final treeWidth = compact
              ? (w * 0.22).clamp(64.0, 100.0).toDouble()
              : (w * 0.26).clamp(104.0, 138.0).toDouble();
          final treeHeight = treeWidth * 1.28;
          final rightInset = showTree ? treeWidth + (compact ? 12 : 18) : 22.0;
          final swags = (w / 150).ceil().clamp(2, 7);
          return Stack(
            children: [
              Positioned.fill(
                child: SnowfallBackdrop(
                  count: compact ? 16 : 26,
                  seed: 12,
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: GarlandLights(height: 20, swags: swags),
              ),
              if (showTree)
                Positioned(
                  right: compact ? 6 : 10,
                  bottom: compact ? -6 : -10,
                  child: ChristmasTree(width: treeWidth, height: treeHeight),
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(22, 28, rightInset, 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        const _HeroPill(
                          icon: Icons.circle,
                          iconSize: 7,
                          iconColor: Color(0xFFFFD58A),
                          label: '离线演示 · 虚构内容',
                        ),
                        _HeroPill(
                          icon: Icons.star_rounded,
                          iconSize: 13,
                          iconColor: const Color(0xFFFFE08A),
                          label: compact
                              ? '圣诞快乐'
                              : 'MERRY CHRISTMAS · 圣诞快乐',
                          background: const Color(
                            0xFFFFD76A,
                          ).withValues(alpha: 0.16),
                          foreground: const Color(0xFFFFE9B0),
                          border: const Color(
                            0xFFFFD76A,
                          ).withValues(alpha: 0.36),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      '让交流，自然发生。',
                      style: TextStyle(
                        fontSize: compact ? 22 : 25,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                        letterSpacing: 0.2,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '一处连接校园日常与奇思妙想的空间。\n以下内容为虚构演示，收藏与草稿保存在本机。',
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.6,
                        color: Colors.white.withValues(alpha: 0.86),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// 圣诞横幅上的胶囊标签：可自定义底色、文字色与描边。
class _HeroPill extends StatelessWidget {
  final IconData icon;
  final double iconSize;
  final Color iconColor;
  final String label;
  final Color? background;
  final Color? foreground;
  final Color? border;

  const _HeroPill({
    required this.icon,
    required this.iconSize,
    required this.iconColor,
    required this.label,
    this.background,
    this.foreground,
    this.border,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background ?? Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: border == null ? null : Border.all(color: border!),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: iconSize, color: iconColor),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.3,
                color: foreground ?? Colors.white.withValues(alpha: 0.92),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroWavesPainter extends CustomPainter {
  const _HeroWavesPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    // 右上角柔和光晕与同心涟漪。
    canvas.drawCircle(
      Offset(w * 0.9, h * 0.18),
      w * 0.2,
      Paint()..color = Colors.white.withValues(alpha: 0.05),
    );
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;
    for (var i = 0; i < 4; i++) {
      ring.color = Colors.white.withValues(alpha: 0.07 + i * 0.02);
      canvas.drawCircle(
        Offset(w * 0.93, h * 0.12),
        w * (0.14 + i * 0.11),
        ring,
      );
    }
    // 右下角两道流动的曲线。
    for (var i = 0; i < 2; i++) {
      final y = h * (0.74 + i * 0.1);
      final path = Path()
        ..moveTo(w * 0.46, y)
        ..cubicTo(
          w * 0.6,
          y - h * 0.14,
          w * 0.74,
          y + h * 0.1,
          w * 1.02,
          y - h * 0.06,
        );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round
          ..color = Colors.white.withValues(alpha: 0.14 - i * 0.05),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _HeroWavesPainter oldDelegate) => false;
}

/// 提示横幅：用于页面内的离线说明、合规提示等。
class _InfoBanner extends StatelessWidget {
  final String text;
  const _InfoBanner(this.text);
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.18)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, size: 18, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurface,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 正文内图片加载失败时的占位：说明原因，不渲染成「❌」。
Widget _mediaInlineError(BuildContext context, Object? error) {
  final scheme = Theme.of(context).colorScheme;
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: scheme.outlineVariant),
    ),
    child: Row(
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
            mediaErrorText(error ?? ''),
            style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
          ),
        ),
      ],
    ),
  );
}
