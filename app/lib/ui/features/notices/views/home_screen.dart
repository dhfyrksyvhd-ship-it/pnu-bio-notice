// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../../core/constants/notice_sources.dart';
import '../../../../data/repositories/notice_repository.dart';
import '../../../../domain/models/notice.dart';
import '../view_models/notice_interaction_controller.dart';
import '../view_models/tab_layout_controller.dart';
import 'notice_tab_view.dart';

/// 홈 화면: 동적 `TabBar`·`TabBarView`, 탭별 일괄 '모두 읽음' 버튼,
/// 제목 검색창, 북마크 필터 및 우측 상단 알림 설정 진입점을 제공합니다.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.tabLayoutController,
    required this.noticeRepository,
    required this.interactionController,
    required this.onOpenNotice,
    required this.onOpenSettings,
  });

  final TabLayoutController tabLayoutController;
  final NoticeRepository noticeRepository;
  final NoticeInteractionController interactionController;
  final ValueChanged<Notice> onOpenNotice;
  final VoidCallback onOpenSettings;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  final TextEditingController _searchController = TextEditingController();
  final List<TabController> _retiredControllers = <TabController>[];
  final Map<String, GlobalKey<NoticeTabViewState>> _tabKeys =
      <String, GlobalKey<NoticeTabViewState>>{};

  late List<NoticeSource> _visibleSources;
  late TabController _tabController;
  String? _selectedSourceId;

  bool _isSearching = false;
  String _searchQuery = '';
  bool _onlyBookmarked = false;

  @override
  void initState() {
    super.initState();
    _visibleSources = widget.tabLayoutController.visibleSources;
    _ensureTabKeys(_visibleSources);
    _selectedSourceId = _visibleSources.isNotEmpty
        ? _visibleSources.first.id
        : null;
    _tabController = TabController(length: _visibleSources.length, vsync: this);
    _tabController.addListener(_onTabSelectionChanged);
    widget.tabLayoutController.addListener(_handleTabLayoutChanged);
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tabLayoutController != widget.tabLayoutController) {
      oldWidget.tabLayoutController.removeListener(_handleTabLayoutChanged);
      widget.tabLayoutController.addListener(_handleTabLayoutChanged);
      _handleTabLayoutChanged();
    }
  }

  @override
  void dispose() {
    widget.tabLayoutController.removeListener(_handleTabLayoutChanged);
    _tabController.removeListener(_onTabSelectionChanged);
    _tabController.dispose();
    for (final controller in _retiredControllers) {
      controller.dispose();
    }
    _retiredControllers.clear();
    _searchController.dispose();
    super.dispose();
  }

  void _ensureTabKeys(List<NoticeSource> sources) {
    for (final source in sources) {
      _tabKeys.putIfAbsent(
        source.id,
        () => GlobalKey<NoticeTabViewState>(debugLabel: 'tab_${source.id}'),
      );
    }
  }

  /// 탭 전환 애니메이션 도중 불필요한 `setState` 호출을 배제하고 선택 ID만 갱신합니다.
  void _onTabSelectionChanged() {
    if (_tabController.indexIsChanging) {
      return;
    }
    final index = _tabController.index;
    if (index >= 0 && index < _visibleSources.length) {
      _selectedSourceId = _visibleSources[index].id;
    }
  }

  void _handleTabLayoutChanged() {
    final nextVisible = widget.tabLayoutController.visibleSources;
    if (nextVisible.isEmpty) {
      return;
    }
    _ensureTabKeys(nextVisible);

    final previousSelectedId = _selectedSourceId;
    final previousIndex = _tabController.index;

    var nextIndex = previousSelectedId == null
        ? -1
        : nextVisible.indexWhere((s) => s.id == previousSelectedId);
    if (nextIndex < 0) {
      nextIndex = previousIndex.clamp(0, nextVisible.length - 1);
    }

    if (_tabController.length != nextVisible.length) {
      final oldController = _tabController;
      oldController.removeListener(_onTabSelectionChanged);
      _retiredControllers.add(oldController);

      _visibleSources = nextVisible;
      _selectedSourceId = _visibleSources[nextIndex].id;
      _tabController = TabController(
        length: _visibleSources.length,
        vsync: this,
        initialIndex: nextIndex,
      )..addListener(_onTabSelectionChanged);

      setState(() {});

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_retiredControllers.remove(oldController)) {
          oldController.dispose();
        }
      });
    } else {
      _visibleSources = nextVisible;
      _selectedSourceId = _visibleSources[nextIndex].id;
      if (_tabController.index != nextIndex) {
        _tabController.index = nextIndex;
      }
      setState(() {});
    }
  }

  void _toggleSearch() {
    setState(() {
      _isSearching = !_isSearching;
      if (!_isSearching) {
        _searchController.clear();
        _searchQuery = '';
      }
    });
  }

  Future<void> _markCurrentTabAllAsRead() async {
    if (_visibleSources.isEmpty) {
      return;
    }
    final activeIndex = _tabController.index.clamp(
      0,
      _visibleSources.length - 1,
    );
    final activeSource = _visibleSources[activeIndex];
    final tabState = _tabKeys[activeSource.id]?.currentState;
    if (tabState == null) {
      return;
    }

    final markedCount = await tabState.markAllTabNoticesAsRead();
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          content: Text(
            markedCount > 0 ? '현재 탭의 글을 모두 읽음 처리했습니다.' : '읽지 않은 글이 없습니다.',
          ),
        ),
      );
  }

  void _openLiveBoardAsWebView(NoticeSource source) {
    widget.onOpenNotice(
      Notice(
        id: 'board_${source.id}',
        idNum: 0,
        source: source.id,
        title: source.subtitle,
        author: source.name,
        date: '',
        url: source.boardUrl,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: _isSearching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                style: const TextStyle(color: Colors.white, fontSize: 16),
                cursorColor: Colors.white,
                decoration: InputDecoration(
                  hintText: '공지 제목·작성자 키워드 검색...',
                  hintStyle: TextStyle(
                    color: Colors.white.withValues(alpha: 0.72),
                  ),
                  border: InputBorder.none,
                ),
                onChanged: (value) {
                  setState(() {
                    _searchQuery = value;
                  });
                },
              )
            : const Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(Icons.notifications_active_outlined, size: 22),
                  SizedBox(width: 8),
                  Flexible(child: Text('알림', overflow: TextOverflow.ellipsis)),
                ],
              ),
        actions: <Widget>[
          IconButton(
            tooltip: _isSearching ? '검색 닫기' : '제목 키워드 검색',
            onPressed: _toggleSearch,
            icon: Icon(
              _isSearching ? Icons.close_rounded : Icons.search_rounded,
            ),
          ),
          IconButton(
            tooltip: '알림 설정',
            onPressed: widget.onOpenSettings,
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          tabs: <Widget>[
            for (final source in _visibleSources)
              Tab(
                key: ValueKey<String>('tab_item_${source.id}'),
                text: source.name,
              ),
          ],
        ),
      ),
      body: Column(
        children: <Widget>[
          Material(
            color: colorScheme.surface,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.45),
                  ),
                ),
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: ListenableBuilder(
                      listenable: widget.interactionController,
                      builder: (context, _) {
                        final bookmarkCount =
                            widget.interactionController.bookmarkedCount;
                        return Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: <Widget>[
                            ChoiceChip(
                              label: const Text('전체 공지'),
                              selected: !_onlyBookmarked,
                              onSelected: (_) {
                                setState(() {
                                  _onlyBookmarked = false;
                                });
                              },
                            ),
                            FilterChip(
                              avatar: Icon(
                                _onlyBookmarked
                                    ? Icons.bookmark_rounded
                                    : Icons.bookmark_border_rounded,
                                size: 18,
                              ),
                              label: Text(
                                bookmarkCount > 0
                                    ? '북마크 ($bookmarkCount)'
                                    : '북마크',
                              ),
                              selected: _onlyBookmarked,
                              onSelected: (selected) {
                                setState(() {
                                  _onlyBookmarked = selected;
                                });
                              },
                            ),
                            if (_searchQuery.trim().isNotEmpty)
                              InputChip(
                                label: Text('검색: ${_searchQuery.trim()}'),
                                onDeleted: () {
                                  setState(() {
                                    _searchController.clear();
                                    _searchQuery = '';
                                  });
                                },
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 6),
                  TextButton.icon(
                    onPressed: _markCurrentTabAllAsRead,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                    ),
                    icon: const Icon(Icons.done_all_rounded, size: 18),
                    label: const Text(
                      '모두 읽음',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: <Widget>[
                for (final source in _visibleSources)
                  NoticeTabView(
                    key: _tabKeys[source.id],
                    source: source,
                    repository: widget.noticeRepository,
                    interactionController: widget.interactionController,
                    searchQuery: _searchQuery,
                    onlyBookmarked: _onlyBookmarked,
                    onOpenNotice: widget.onOpenNotice,
                    onOpenLiveBoard: _openLiveBoardAsWebView,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
