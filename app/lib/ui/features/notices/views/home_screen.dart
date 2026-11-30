// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../../../core/constants/notice_sources.dart';
import '../../../../data/repositories/notice_repository.dart';
import '../../../../domain/models/notice.dart';
import '../view_models/notice_interaction_controller.dart';
import 'notice_tab_view.dart';

/// 홈 화면: 확장형 상단 스크롤 탭바(`TabBar`), 제목 검색창, 북마크 필터 및 우측 상단 알림 설정 진입점.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.sources,
    required this.noticeRepository,
    required this.interactionController,
    required this.onOpenNotice,
    required this.onOpenSettings,
  });

  final List<NoticeSource> sources;
  final NoticeRepository noticeRepository;
  final NoticeInteractionController interactionController;
  final ValueChanged<Notice> onOpenNotice;
  final VoidCallback onOpenSettings;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _searchController = TextEditingController();
  bool _isSearching = false;
  String _searchQuery = '';
  bool _onlyBookmarked = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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

    return DefaultTabController(
      length: widget.sources.length,
      child: Scaffold(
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
                    Flexible(
                      child: Text('알림', overflow: TextOverflow.ellipsis),
                    ),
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
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            tabs: <Widget>[
              for (final source in widget.sources) Tab(text: source.name),
            ],
          ),
        ),
        body: Column(
          children: <Widget>[
            // 상단 필터 바 (전체 보기 / 북마크 필터 / 현재 검색어 표시)
            Material(
              color: colorScheme.surface,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: colorScheme.outlineVariant.withValues(alpha: 0.45),
                    ),
                  ),
                ),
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
                            bookmarkCount > 0 ? '북마크 ($bookmarkCount)' : '북마크',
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
            ),
            Expanded(
              child: TabBarView(
                children: <Widget>[
                  for (final source in widget.sources)
                    NoticeTabView(
                      key: ValueKey<String>('tab_${source.id}'),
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
      ),
    );
  }
}
